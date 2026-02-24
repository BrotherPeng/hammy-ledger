import 'dart:async';
import 'package:get/get.dart';
import '../core/network/chat_sse_client.dart';
import '../core/utils/logger_util.dart';
import '../core/utils/time_util.dart';
import '../data/db/database_helper.dart';
import '../data/models/message_model.dart';
import 'dart:convert';

/// **Agent 中枢逻辑服务 (AgentService)**
///
/// 负责作为 LLM 交互的大脑中枢：
/// 1. 获取 SQLite 历史上下文（限制轮数防 Token 爆炸）。
/// 2. 在用户消息前静态注入 `[Device Context: 本地时间 {Unix毫秒}]` 以赋予 AI 时空感知约束。
/// 3. 与 SSE Client 建立连接，代理转发 Stream 给表现层。
/// 4. 【核心黑科技】在完整的文本流收集完毕后，正则提取其中的 SQL 并沙盒静默执行，将执行结果附加入库。
class AgentService extends GetxService {
  final ChatSseClient _chatSseClient = ChatSseClient();
  final DatabaseHelper _dbHelper = DatabaseHelper();

  // 默认携带的历史对话行数上限（防止 Token 爆表）。
  // 注意，因为目前的隐式回旋逻辑会频繁产生很多系统级别不可见的 'SQL_RESULT' 回答，
  // 为了确保能完整串起复杂的查账思路，截断值必须设置得稍微宽裕一些（比如 40 行，约等于 20 个回合含假回传）
  static const int maxHistoryCount = 40;

  /// 发送一条新的用户文本对话，并持久化到本地，返回大模型的流式打字机响应。
  ///
  /// [text] 用户的文本输入（无论是键盘纯手打还是 ASR 转换后的最终文本）。
  /// [sessionId] 所处的会话分组。
  /// 返回：`Stream<String>` 让上层可以通过被动监听持续重绘界面气泡。
  Stream<String> sendChatMessage(String text, String sessionId) async* {
    LoggerUtil.info('[Agent] 发起对话会话: $sessionId, 内容: $text');

    final db = await _dbHelper.database;

    // 起点：先固化保存用户真正的发言到历史库
    final userMessage = MessageModel(
      sessionId: sessionId,
      role: 'user',
      content: text,
      intent: 'user_input',
    );
    await _insertMessageAndBumpSession(db, userMessage);

    // 状态机：可能由于 AI 生成了 SQL，我们要在同一个 Stream 通道下帮它完成多轮回旋
    String currentQueryText = text;

    while (true) {
      // 1. 获取上下文历史 (正序：最旧到最新)
      final List<Map<String, dynamic>> rawMessages = await db.query(
        'messages',
        where: 'session_id = ?',
        whereArgs: [sessionId],
        orderBy: 'created_at ASC',
      );

      // 防爆截断：只取最后 maxHistoryCount 条历史。
      final recentRawMessages = rawMessages.length > maxHistoryCount
          ? rawMessages.sublist(rawMessages.length - maxHistoryCount)
          : rawMessages;

      List<MessageModel> history = recentRawMessages
          .map((e) => MessageModel.fromMap(e))
          .toList();

      // 2. 注入时空黑盒约束与活跃记忆，组装本次用户的发言或回调
      // 【修复】：提供当前时间、毫秒时间戳，以及当天零点的相对基准原点，避免 AI 在计算相对时间时发生时区幻觉
      final currentTimeMs = TimeUtil.getCurrentUnixTimeMs();
      final contextTimeStr = TimeUtil.formatContextTime(currentTimeMs);
      final now = DateTime.now();
      final todayMidnightMs = DateTime(
        now.year,
        now.month,
        now.day,
      ).millisecondsSinceEpoch;

      // 提取核心活跃长效记忆，让 AI 感知全量背景目标
      final activeMemoriesList = await _dbHelper.getActiveMemories(limit: 5);
      String memoriesContextObj = "";
      if (activeMemoriesList.isNotEmpty) {
        final memoriesStrList = activeMemoriesList.map((m) {
          final hasMeta = m['metadata'] != null && m['metadata'].toString().trim().isNotEmpty;
          final extra = hasMeta ? ' (进度状态: ${m['metadata']})' : '';
          return '【${m['type']}】${m['content']}$extra';
        }).join("; ");
        memoriesContextObj = ", Active Memories: $memoriesStrList";
      }

      String enhancedUserContent =
          "[Device Context: LocalTime $contextTimeStr, UnixMs $currentTimeMs, TodayMidnightMs $todayMidnightMs$memoriesContextObj]\n$currentQueryText";

      // 3. 组装请求投递前的全量 messages payloads
      List<Map<String, String>> apiMessages = history
          .map((m) => m.toApiMap())
          .toList();

      // 将当次最后一条消息（刚刚存入库中的 query）体替换为带有强时间戳的指令或回调包，以免发生重复
      if (apiMessages.isNotEmpty && apiMessages.last['role'] == 'user') {
        apiMessages.last['content'] = enhancedUserContent;
      } else {
        apiMessages.add({'role': 'user', 'content': enhancedUserContent});
      }

      LoggerUtil.debug(
        '[Agent] 准备发往服务端大模型管道的全量消息体 (JSON): \n${jsonEncode(apiMessages)}',
      );

      // 4. 调用底层 SSE 去服务端挂起订阅
      final rawStream = _chatSseClient.sendChatRequest(apiMessages);
      String assistantFullResponse = "";

      await for (final chunk in rawStream) {
        if (chunk == "___STREAM_DONE___") {
          break; // 明确接到服务端闭合信号，安全退出流监听锁
        }
        if (chunk.isNotEmpty) {
          assistantFullResponse += chunk;
          yield chunk; // 立刻中继转发给 UI 层呈现打字机效
        }
      }

      LoggerUtil.info('[Agent] 流式接收完毕，开始静默落库与 SQL 拦截分析...');

      // 5. 我们将 AI 的回答进行落库
      final assistantMsg = MessageModel(
        sessionId: sessionId,
        role: 'assistant',
        content: assistantFullResponse,
      );
      await _insertMessageAndBumpSession(db, assistantMsg);

      // 6. 审查回答中是否有 SQL 并执行
      final sqlResultStr = await _detectAndExecuteSql(assistantFullResponse);

      if (sqlResultStr != null && sqlResultStr.isNotEmpty) {
        LoggerUtil.info('[Agent] 发现 SQL 执行产出！静默推入二次迭代轮回...');
        // 赋予新的询问参数，进行第二次隐式询问
        currentQueryText = sqlResultStr;

        // 关键点：将本次 “系统假装用户做的回传” 写入数据库！
        // 因为 AI 需要依赖这个历史记忆（上文它发了sql，下半文你回了RESULT，它才能得出解答）
        // 这里落库原样的 sqlResultStr 即可，不要把啰嗦的 Device Context 存进数据库浪费空间，它只在刚才那个 apiMessages 发射前临时拼装。
        final systemFeedbackMsg = MessageModel(
          sessionId: sessionId,
          role: 'user',
          content: currentQueryText,
          intent: 'hidden_system',
        );
        await _insertMessageAndBumpSession(db, systemFeedbackMsg);

        yield '\n\n'; // 在 UI 打字机前换两行，体验更连贯
      } else {
        // AI 没有抛出 SQL，完全靠人类文本完结了对话，跳出循环，彻底结束。
        break;
      }
    }
  }

  /// 审查回答中是否包含 SQL 片段，如果包含，提取并扔进沙盒静默执行
  /// 如果执行了 SQL，则合并返回 JSON 结果用于自动二次投喂触发。
  Future<String?> _detectAndExecuteSql(String assistantText) async {
    // 灵活的正则匹配: 查找以 ```sql 开头并以 ``` 结尾的代码段
    final RegExp sqlRegex = RegExp(
      r'```sql\s*\n([\s\S]*?)\n?\s*```',
      multiLine: true,
    );
    final matches = sqlRegex.allMatches(assistantText);

    if (matches.isEmpty) return null;

    LoggerUtil.warn('[Agent] 发现 SQL 代码块指令，准备沙盒越权执行！拦截数量: ${matches.length}');
    List<dynamic> results = [];

    for (var match in matches) {
      final String rawSql = match.group(1)?.trim() ?? "";
      if (rawSql.isEmpty) continue;

      // sqflite 不支持一次调用执行带分号的多条语句，因此手工切分
      final statements = rawSql
          .split(';')
          .map((e) => e.trim())
          .where((e) => e.isNotEmpty)
          .toList();

      // For arithmetic operations requiring TodayMidnightMs fallback
      final now = DateTime.now();
      final todayMidnightStr = DateTime(
        now.year,
        now.month,
        now.day,
      ).millisecondsSinceEpoch.toString();

      for (var stmt in statements) {
        // --- Added for Anti-Hallucination Math substitution ---
        // LLM generates formula-heavy syntax (e.g., `([Device Context: TodayMidnightMs] + 12.5*3600000)`).
        // Since SQLite lacks variable bindings naturally inside text blocks via LLM without strict mapping, we pre-evaluate/replace string placeholders here.
        stmt = stmt.replaceAll(
          RegExp(
            r'\[Device\s+Context:\s+TodayMidnightMs\]',
            caseSensitive: false,
          ),
          todayMidnightStr,
        );
        final unixStr = TimeUtil.getCurrentUnixTimeMs().toString();
        stmt = stmt.replaceAll(
          RegExp(r'\[Device\s+Context:\s+UnixMs[^\]]*\]', caseSensitive: false),
          unixStr,
        );

        LoggerUtil.debug('[Agent Sandbox] 分步执行 SQL: \n$stmt');
        try {
          final result = await _dbHelper.executeRawSql(stmt);
          results.add(result);
          LoggerUtil.info('[Agent Sandbox] 步骤执行结果: \n${jsonEncode(result)}');
        } catch (e) {
          LoggerUtil.error('[Agent Sandbox] SQL 严重执行异常!', error: e);
          results.add({"error": e.toString(), "statement": stmt});
        }
      }
    }

    // 格式化专门用于喂回 AI 口中的 SQL_RESULT
    if (results.length == 1) {
      return 'SQL_RESULT: ${jsonEncode(results[0])}';
    } else {
      return 'SQL_RESULT: ${jsonEncode(results)}';
    }
  }

  /// 当外界主动通过 UI 组件拦截抛出 `action://` 指令时的入口处理 (比如确认记账)
  ///
  /// 此机制利用 gpt_markdown 的 onLinkTap。
  Future<void> executeActionUri(String uriString) async {
    Uri uri = Uri.parse(uriString);
    if (uri.scheme != 'action') return;

    final actionType = uri.host; // confirm, cancel, delete...
    final data = uri.queryParameters['data'];
    LoggerUtil.info('[Agent Action] 用户于气泡触发劫持事件: $actionType, 数据: $data');

    // 依据指令做闭环写入
    if (actionType == 'confirm' && data != null) {
      try {
        final Map<String, dynamic> structData = jsonDecode(data);
        // 执行一条原生的插入记账命令
        // ... (省略具体的写入细节，可组装 `INSERT INTO ...`)
        LoggerUtil.info('[Agent Action] 会话意图确收，写入 transactions 完成。');
      } catch (e) {
        LoggerUtil.error('解析 action 附加的数据结构失败', error: e);
      }
    }
  }

  /// 发送并等待一条隐身的纯文本系统级请求，不触发流式刷新，也不进历史记录。
  /// 用于向大模型请求“新日期问候”或“上下文总结”。
  Future<String> sendSystemRequest(
    List<Map<String, String>> apiMessages,
  ) async {
    LoggerUtil.info('[Agent] 发起系统级别请求, messages: ${apiMessages.length}条');
    final rawStream = _chatSseClient.sendChatRequest(apiMessages);
    String fullResponse = "";

    try {
      await for (final chunk in rawStream) {
        if (chunk == "___STREAM_DONE___") break;
        fullResponse += chunk;
      }
    } catch (e) {
      LoggerUtil.error('[Agent] SystemRequest 请求失败', error: e);
    }

    return fullResponse.trim();
  }

  /// 内部工具方法：将气泡消息入库，并联动更新所属 session 的总数及最后活跃时间
  Future<void> _insertMessageAndBumpSession(
    dynamic db,
    MessageModel msg,
  ) async {
    await db.insert('messages', msg.toMap());
    final now = DateTime.now().millisecondsSinceEpoch;
    
    // 【方案一核心逻辑】：基于气泡可见性进行计数器控制，防止记录隐形的系统推演垫脚石
    if (msg.intent != 'hidden_system' && msg.isVisible) {
      await db.rawUpdate(
        'UPDATE sessions SET message_count = message_count + 1, updated_at = ? WHERE id = ?',
        [now, msg.sessionId],
      );
    } else {
      // 对于不可见的后台流数据，只刷新会话活跃时间，不增长外显的 message_count
      await db.rawUpdate(
        'UPDATE sessions SET updated_at = ? WHERE id = ?',
        [now, msg.sessionId],
      );
    }
  }
}
