import 'dart:convert';
import 'package:flutter_client_sse/constants/sse_request_type_enum.dart';
import 'package:flutter_client_sse/flutter_client_sse.dart';
import '../config/app_config.dart';

/// **聊天流式客户端 (Chat SSE Client)**
///
/// 负责与后端 Node.js 服务进行单轨 Server-Sent Events (SSE) 长连接通信。
/// 将用户的语音转文本（或直接输入的文本）以及隐式的本地上下文环境传递给服务端，
/// 并以数据流 (`Stream`) 的形式实时接收 AI 大模型返回的切片内容。
class ChatSseClient {
  /// 服务端流式对话端点。
  /// 注意：在 Android 物理机或 iOS 物理机真机调试时，需将此替换为局域网 IP (例如 http://192.168.x.x:3000)
  /// 如果在 Android 模拟器测试，请使用 http://10.0.2.2:3000
  static String get baseUrl => '${AppConfig.apiUrl}/v1/chat/stream';

  /// 发起与服务端的大模型流式对话请求。
  ///
  /// 此方法将本地封装好的上下文 [messages] 序列化后通过 POST 请求发送给服务端，
  /// 并建立 SSE 连接持续接收 `data:` 块。
  ///
  /// [messages] 历史会话列表，必须符合 `[{"role": "user"/"assistant", "content": "..."}]` 标准格式。
  /// 返回值为 `Stream<String>`，每次释放一个服务端新下发的文本片段（chunk），方便上层做打字机效果或 Markdown 的即时渲染。
  Stream<String> sendChatRequest(List<Map<String, dynamic>> messages) {
    // 1. 设置请求载荷，适配服务端的 req.body 结构
    final body = {"messages": messages};

    // 2. 发起 POST 类型订阅，这是基于 HTTP/1.1 的流式文本持久连接
    return SSEClient.subscribeToSSE(
      method: SSERequestType.POST,
      url: baseUrl,
      header: {
        "Content-Type": "application/json",
        "Accept": "text/event-stream",
      },
      body: body,
    ).map((event) {
      // 3. 拦截心跳包或空数据
      if (event.data == null || event.data!.isEmpty) {
        return "";
      }

      // 4. 拦截结束标识信号标记
      // 服务端成功下发完毕后会返回包含 'data: [DONE]' 的特殊包
      if (event.id == '[DONE]' ||
          event.event == 'done' ||
          (event.data?.trim() == '[DONE]')) {
        SSEClient.unsubscribeFromSSE();
        return "___STREAM_DONE___";
      }

      // 5. 反序列化服务端下发的数据结构
      // 根据 server/src/routes/chat.js 规则，下发格式为 `data: {"text": "chunk"}`
      try {
        final parsed = jsonDecode(event.data!);
        final textChunk = parsed['text'] ?? "";
        return textChunk as String;
      } catch (e) {
        // 若在极端情况下未能解析出纯净的 JSON（例如底层粘包等原因抛出异常）
        // 这里进行优雅降级容错，确保气泡流依然可用
        return "";
      }
    });
  }

  /// 终止并取消当前与后端的流式长连接。
  ///
  /// 适用于：
  /// 1. 当前对话流突然中断
  /// 2. 页面销毁时的资源回收防泄漏
  void unsubscribe() {
    SSEClient.unsubscribeFromSSE();
  }
}
