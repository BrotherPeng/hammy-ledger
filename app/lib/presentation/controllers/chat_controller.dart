import 'package:flutter/material.dart';
import 'package:get/get.dart';
import '../../data/models/message_model.dart';
import '../../data/models/session_model.dart';
import '../../domain/agent_service.dart';
import '../../core/utils/logger_util.dart';
import '../../data/db/database_helper.dart';
import 'package:uuid/uuid.dart';

/// **全局对话与状态池管理核心 (ChatController)**
///
/// 负责作为 UI 表现层与 Agent 业务黑盒的中介。
/// 提供核心的状态绑定，尤其是流式对白时的局部文本变动 (`RxList` / `RxString`)，
/// 防止不科学的 setState 导致瀑布流列表疯狂重绘掉帧。
class ChatController extends GetxController {
  final AgentService _agentService = Get.put(AgentService());
  final DatabaseHelper _dbHelper = DatabaseHelper();

  /// 当前所处的唯一 Session 对话空间 ID
  final RxString currentSessionId = ''.obs;

  /// 侧边栏所有缓存的过往会话池
  final RxList<SessionModel> sessionList = <SessionModel>[].obs;

  /// 分页状态控制区
  int _sessionOffset = 0;
  final int _sessionLimit = 15;
  final RxBool isLoadingMoreSessions = false.obs;
  final RxBool hasMoreSessions = true.obs;

  /// 全局 UI 会话池，为了防卡顿，该池仅持有没有在执行动态绘制的“死对象卡片”和一条热的活跃卡片
  final RxList<MessageModel> messages = <MessageModel>[].obs;

  /// 唯一的动态流式渲染寄存器（最关键的单点重绘热区）
  final RxString activeAssistantText = "".obs;

  /// 标志位：大模型当前是否正在思考/输出打字
  final RxBool isThinking = false.obs;

  /// 标志位：是否正在异步构建和初始化新的会话上下文（防抖/防连点状态锁）
  final RxBool isCreatingSession = false.obs;

  final _uuid = const Uuid();

  @override
  void onInit() {
    super.onInit();
    _initializeDayAndSession();
    loadSessionList(isRefresh: true);
  }

  /// 启动时检测跨天并拉起当前有效的 Session
  Future<void> _initializeDayAndSession() async {
    final latestSession = await _dbHelper.getLatestSession();
    final now = DateTime.now();

    if (latestSession == null) {
      // 从未有过会话，直接开新
      await _startTotallyNewSession();
    } else {
      final sessionDate = DateTime.fromMillisecondsSinceEpoch(
        latestSession.createdAt,
      );
      // 判断是否跨天
      if (sessionDate.year == now.year &&
          sessionDate.month == now.month &&
          sessionDate.day == now.day) {
        // 同一天
        currentSessionId.value = latestSession.id;
        await loadHistory(latestSession.id);
      } else {
        // 跨天了
        if (latestSession.messageCount <= 1) {
          // 当前最后一个会话连话都没说过（仅有系统问候语），清理它并重开新的
          await _dbHelper.deleteEmptySessions();
          await _startTotallyNewSession();
        } else {
          // 对前一个跨天的会话要求 AI 进行短文总结
          if (latestSession.title == '当前会话') {
            await _summarizeOldSessionInBackground(latestSession.id);
          }
          await _startTotallyNewSession();
        }
      }
    }
  }

  /// 后台异步为没有名字的旧会话生成标题
  Future<void> _summarizeOldSessionInBackground(String oldSessionId) async {
    try {
      final db = await _dbHelper.database;
      final rawMsgs = await db.query(
        'messages',
        where: 'session_id = ? AND (intent IS NULL OR intent != ?)',
        whereArgs: [oldSessionId, 'hidden_system'],
        orderBy: 'created_at ASC',
        limit: 30, // 取前30条进行推理足够总结
      );

      if (rawMsgs.isEmpty) return;

      final historyText = rawMsgs
          .map((m) => "${m['role']}: ${m['content']}")
          .join("\n");
      final prompt =
          "请根据以下用户的记账及聊天记录，提炼出一个不超过15个字的短标题，用来代表当前账本话题。不要输出其他无用废话。\n\n$historyText";

      final titleResult = await _agentService.sendSystemRequest([
        {
          'role': 'user',
          'content': '[SYSTEM_EVENT: SUMMARIZE_SESSION]\n$prompt',
        },
      ]);

      if (titleResult.isNotEmpty) {
        // 将结果去掉多余的引号等符号
        final cleanTitle = titleResult.replaceAll(
          RegExp(r'^["\s]+|["\s]+$'),
          '',
        );
        await _dbHelper.updateSessionTitle(oldSessionId, cleanTitle);
        // 刷新侧边栏
        loadSessionList(isRefresh: true);
      }
    } catch (e) {
      LoggerUtil.error('后台总结会话标题失败', error: e);
    }
  }

  /// 完全开辟一个新的会话状态并发送静默问候请求
  Future<void> _startTotallyNewSession() async {
    final newId = _uuid.v4();
    final session = SessionModel(id: newId);
    await _dbHelper.insertSession(session);

    currentSessionId.value = newId;
    messages.clear(); // 新会话界面净空

    await loadSessionList(isRefresh: true); // 列表马上拉取最新的数据库信息

    // 发起新一天的向导词欢迎加载
    await _requestGreeting();
  }

  /// 后台获取今日问候语并写入聊天面板
  Future<void> _requestGreeting() async {
    isThinking.value = true;
    try {
      final prompt = "开启了一个全新的记账会话。请用简短灵动的语气打个招呼，带上一个记账或者查账的例子即可。";
      final greeting = await _agentService.sendSystemRequest([
        {
          'role': 'user',
          'content': '[SYSTEM_EVENT: NEW_DAY_STARTED_GREETING]\n$prompt',
        },
      ]);

      if (greeting.isNotEmpty) {
        final greetingMsg = MessageModel(
          sessionId: currentSessionId.value,
          role: 'assistant',
          content: greeting,
          intent: 'greeting',
        );
        // 我们需要显示它，并且记录到数据库
        await _dbHelper.executeRawSql(
          'INSERT INTO messages (session_id, role, content, intent, created_at) VALUES (?, ?, ?, ?, ?)',
          [
            greetingMsg.sessionId,
            greetingMsg.role,
            greetingMsg.content,
            greetingMsg.intent,
            greetingMsg.createdAt,
          ],
        );
        // 修复：上面直接手写 SQL 插表，绕过 AgentSrv 导致不会刷新 session 的计数器，这里手工补发一个通知递增计数。
        await _dbHelper.executeRawSql(
          'UPDATE sessions SET message_count = message_count + 1, updated_at = ? WHERE id = ?',
          [greetingMsg.createdAt, currentSessionId.value],
        );
        // 在 UI 头部加载
        messages.insert(0, greetingMsg);

        // 顺便让侧边栏同步一下该会话的最新数据（例如时间戳）
        loadSessionList(isRefresh: true);
      }
    } catch (e) {
      LoggerUtil.error('获取欢迎词失败', error: e);
    } finally {
      isThinking.value = false;
    }
  }

  /// 供 UI 侧边栏按钮点击：手动新建一个会话
  Future<void> startNewSessionManually() async {
    // 1. 拦截：大模型正在思考，或者正在执行创建加载状态时，全部无视点击！
    if (isThinking.value || isCreatingSession.value) return;

    // 2. 加锁
    isCreatingSession.value = true;

    try {
      final currentId = currentSessionId.value;

      // 如果当前会话什么都没聊过，就不需要再开新了
      final db = await _dbHelper.database;
      final res = await db.query(
        'sessions',
        where: 'id = ?',
        whereArgs: [currentId],
      );
      if (res.isNotEmpty && (res.first['message_count'] as int) <= 1) {
        LoggerUtil.info('[ChatController] 按加号触发：但当前本来就是空新会话，无需重复创建。');
        return; // 将进入 finally 解锁
      }

      // 【核心修复】：必须使用 await 等待旧会话总结完成。
      // 因为底层 flutter_client_sse 库不支持同时并发订阅多个 SSE Stream，
      // 如果不等待直接重开新会话去请求“问候语”，这俩后台请求就会串流，
      // 导致 AI 的总结内容和问候内容相互粘连并重复打印在UI上！
      // 此后台操作现受 isCreatingSession 原生锁保护，避免了因网络延迟而导致的连击重复触发灾难。
      await _summarizeOldSessionInBackground(currentId);

      // 重开一个新的
      await _startTotallyNewSession();
    } finally {
      // 3. 解锁：无论成功还是抛异常，务必在最终释放锁
      isCreatingSession.value = false;
    }
  }

  /// 给侧边栏点击用的，切到历史会话
  Future<void> switchToSession(String sessionId) async {
    if (isThinking.value) return;
    if (sessionId == currentSessionId.value) return; // 就是当前页，无影响

    // TODO: 目前没有强行阻断用户正在聊了一半就切走导致的混乱。为了 MVP 我们认为用户是安静状态下才切侧边栏的。
    currentSessionId.value = sessionId;
    await loadHistory(sessionId);
  }

  /// 给侧边栏长按用的，删除指定会话
  Future<void> removeSession(String sessionId) async {
    if (isThinking.value) return;

    await _dbHelper.deleteSession(sessionId);

    // 如果删除了当前正在查看的会话，需要刷新出新会话
    if (sessionId == currentSessionId.value) {
      await _startTotallyNewSession();
    } else {
      // 否则只需要局部更新列表即可
      await loadSessionList(isRefresh: true);
    }
  }

  /// 分页刷新侧边栏数据 (首屏/下拉刷新)
  Future<void> loadSessionList({bool isRefresh = false}) async {
    if (isRefresh) {
      _sessionOffset = 0;
      hasMoreSessions.value = true;
    }

    final list = await _dbHelper.getSessionsPaged(
      _sessionLimit,
      _sessionOffset,
    );
    if (list.length < _sessionLimit) {
      hasMoreSessions.value = false;
    }

    if (isRefresh || _sessionOffset == 0) {
      sessionList.value = list;
    } else {
      sessionList.addAll(list);
    }
    _sessionOffset = sessionList.length;
  }

  /// 供侧边栏底部触发的加载更多方法
  Future<void> loadMoreSessions() async {
    if (isLoadingMoreSessions.value || !hasMoreSessions.value) return;

    isLoadingMoreSessions.value = true;
    try {
      // 增加短促延迟，确保底部精美的加载动画有足够的时间向用户展示（本地 SQLite 太快会导致动画只闪一帧）
      await Future.delayed(const Duration(milliseconds: 400));
      await loadSessionList();
    } finally {
      isLoadingMoreSessions.value = false;
    }
  }

  /// 纯本地 SQLite `messages` 历史对话游走与分页拉取能力。
  /// （为简单起见，这里暴力拉了该 Session 的最后 50 条用来上墙渲染）
  Future<void> loadHistory(String sessionId) async {
    final db = await _dbHelper.database;
    final data = await db.query(
      'messages',
      where: 'session_id = ? AND (intent IS NULL OR intent != ?)',
      whereArgs: [sessionId, 'hidden_system'],
      orderBy: 'created_at DESC', // 注意历史需要由下往上推拉时通常为倒叙，前端展示根据 reverse属性决定
      limit: 50,
    );

    // 将数据库列表转换，这里为了后续 ListView.builder(reverse: true) ,保持新消息在上
    // 【修复】：在此处过滤掉纯 SQL 代码块产生的幽灵气泡，防止历史列表里的空气泡污染 UI
    messages.value = data
        .map((json) => MessageModel.fromMap(json))
        .where((m) => m.isVisible)
        .toList();
    LoggerUtil.info(
      '[ChatController] 为会话($sessionId) 找回了 ${messages.length} 条已完结历史对白。',
    );
  }

  /// 核心通道：将用户的自然输入提交给大脑，并由 Controller 托管 `activeAssistantText` 的流状态变更。
  Future<void> submitAndStream(String userText) async {
    if (userText.trim().isEmpty || isThinking.value) return;

    final sessionId = currentSessionId.value;

    // 1. 将用户的本地发言推送到可视列表顶端（最前）
    final userMessage = MessageModel(
      sessionId: sessionId,
      role: 'user',
      content: userText,
    );
    messages.insert(0, userMessage);

    // 2. 清空并激活热缓冲响应池区
    activeAssistantText.value = '';
    isThinking.value = true;

    try {
      // 3. 开始唤醒中枢发包，并订阅截取流
      final stream = _agentService.sendChatMessage(userText, sessionId);

      await for (final chunk in stream) {
        // UI 使用 Obx 或者 GetX 的响应式颗粒仅监控 activeAssistantText 而不刷新外层 ListView!
        // 【注意】这里如果想要所谓的“隐式吞掉代码块”可以在此做基于特定 Token 截断的掩码替换，
        // 或者交给上层 Markdown 组件通过构建自定 Node 来遮蔽代码展示区域（推荐后者，防止残破标签损毁 AST 解析）。
        activeAssistantText.value += chunk;
      }

      // 4. 流已全部回流完毕，剥离活跃池数据落盘冷冻为历史对象
      if (activeAssistantText.value.isNotEmpty) {
        final finalizedModel = MessageModel(
          sessionId: sessionId,
          role: 'assistant',
          content: activeAssistantText.value,
        );
        // 【修复】：对于当次流结束后的实体气泡，如果经检测只有被掩码掉的纯血 SQL 或空白，我们坚决不到 UI 列表上占位。
        if (finalizedModel.isVisible) {
          messages.insert(0, finalizedModel);
        }
      }
    } catch (e) {
      LoggerUtil.error('发送文本流时底盘异常断链', error: e);
      // 容错处理：将降级提示作为气泡补充进去，避免用户以为 App 卡死了
      final errorModel = MessageModel(
        sessionId: sessionId,
        role: 'assistant',
        content:
            '📡 **通信严重异常**\n\n您的网络似乎已断开，或者云端大模型服务配额用尽（Token 限流越界）。请检查网络健康状况后再试。',
      );
      messages.insert(0, errorModel);

      Get.snackbar(
        '连接超时或中断',
        '无法连接到仓鼠核心智能服务，请确认设备是否联网。',
        snackPosition: SnackPosition.TOP,
        colorText: const Color(0xFFE0E0E0),
        backgroundColor: const Color(
          0xFFD32F2F,
        ).withValues(alpha: 0.9), // AppTheme.errorRed
        margin: const EdgeInsets.all(12),
      );
    } finally {
      activeAssistantText.value = '';
      isThinking.value = false;
      // 由于 AgentService 在底层静默解析了 SQL并有可能引发 SQLite 污染或变更动作
      // 控制器可以通过注册一个监听器专门做状态刷盘（例如要求首页的折线图组件刷新一下表源）
      LoggerUtil.info('[ChatController] 单回合交战（流）已彻底完毕，冷数据完成提取挂载结冰。');
    }
  }

  /// Markdown Card 点击 action 链接回调。
  /// 将抛给业务大中心专门去捕获 `action://confirm` 等特殊跨语言结构参数并强验证入库
  Future<void> handleActionUri(String uriString) async {
    await _agentService.executeActionUri(uriString);
    // 重绘部分组件（略）
  }
}
