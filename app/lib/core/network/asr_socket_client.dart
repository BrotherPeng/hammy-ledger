import 'package:socket_io_client/socket_io_client.dart' as IO;
import '../utils/logger_util.dart';
import '../config/app_config.dart';

/// 回调相关的类型定义
typedef ProcessResultCallback = void Function(String text, bool isFinal);
typedef ErrorCallback = void Function(String error);
typedef SimpleCallback = void Function();

/// **实时语音识别客户端 (ASR Socket Client)**
///
/// 负责与后端 Node.js 的 Socket.IO 服务进行双向 WebSocket 长连接通信。
/// 将用户的语音采集数据（Base64流）实时上报给后端，并接收后端下发的实时流式文本识别结果。
class AsrSocketClient {
  /// 服务端 Socket.IO 终点。
  /// 注意：在 Android 真机或 iOS 真机调试时，需将此替换为对应局域网 IP (例如 http://192.168.x.x:3000)
  /// 如果在 Android 模拟器测试，请使用 http://10.0.2.2:3000
  static String get baseUrl => AppConfig.apiUrl;

  IO.Socket? _socket;

  // 状态标志位，是否正在录音识别中
  bool _isRecognizing = false;

  /// 获取当前是否处在识别状态
  bool get isRecognizing => _isRecognizing;

  /// 初始化并建立 Socket 连接
  ///
  /// 此方法会自动连上服务端的 Socket.IO 并设置好核心的生命周期监听回调
  void initConnection() {
    if (_socket != null && _socket!.connected) return;

    _socket = IO.io(baseUrl, <String, dynamic>{
      'transports': ['websocket'],
      'autoConnect': false,
    });

    // 连接成功监听
    _socket!.onConnect((_) {
      LoggerUtil.info('[ASR Socket] 连接后端服务成功 - socketId: ${_socket!.id}');
    });

    // 连接中断监听
    _socket!.onDisconnect((_) {
      LoggerUtil.info('[ASR Socket] 客户端连接已断开');
      _isRecognizing = false;
    });

    _socket!.on('pong', (data) {
      // 保持心跳处理 (暂不深究，主要防止网关掐断)
    });

    _socket!.connect();
  }

  /// 发起一轮语音识别会话请求 (asr:start)
  ///
  /// 调用此方法后，服务端会自动使用阿里云实时转写流接口，并处于等待 [sendAudioData] 的状态。
  ///
  /// [sessionId]      当前对话的 UUID/时间戳标识，必须保证客户端闭环内全局唯一
  /// [language]       设置上行识别方言语种，默认为中文 `zh`
  /// [onResult]       当服务器不断下发流式中间态识别结果 `{"text": "...", "isFinal": bool}` 时触发
  /// [onError]        遇到任何网络异常或者服务端识别断裂时触发
  /// [onSpeechStart]  服务端 VAD 断音检测发现用户正式开口讲话时的回调
  /// [onSpeechStop]   服务端 VAD 断音检测发现用户停在讲话时的回调
  void startSession({
    required String sessionId,
    String language = 'zh',
    required ProcessResultCallback onResult,
    ErrorCallback? onError,
    SimpleCallback? onSpeechStart,
    SimpleCallback? onSpeechStop,
  }) {
    if (_socket == null || !_socket!.connected) {
      LoggerUtil.warn('[ASR Socket] Socket 未连接，尝试补发重连...');
      initConnection();
    }

    // 监听：开始识别成功
    _socket!.off('asr:started');
    _socket!.on('asr:started', (data) {
      if (data['sessionId'] == sessionId) {
        _isRecognizing = true;
        LoggerUtil.info('[ASR Socket] [$sessionId] 服务端 ASR 已就绪');
      }
    });

    // 监听：识别结果推送
    _socket!.off('asr:result');
    _socket!.on('asr:result', (data) {
      if (data['sessionId'] == sessionId) {
        final text = data['text'] as String?;
        final isFinal = data['isFinal'] as bool? ?? false;
        if (text != null && text.isNotEmpty) {
          onResult(text, isFinal);
        }
      }
    });

    // 监听：业务报错
    _socket!.off('asr:error');
    _socket!.on('asr:error', (data) {
      if (data['sessionId'] == sessionId) {
        _isRecognizing = false;
        final errMsg = data['error'] as String? ?? 'Unknown ASR error';
        LoggerUtil.error('[ASR Socket] [$sessionId] 异常: $errMsg');
        if (onError != null) onError(errMsg);
        dispose(); // 断开并归零资源
      }
    });

    // 监听：服务端 VAD 断句检测相关
    _socket!.off('asr:speech_started');
    _socket!.on('asr:speech_started', (_) => onSpeechStart?.call());

    _socket!.off('asr:speech_stopped');
    _socket!.on('asr:speech_stopped', (_) => onSpeechStop?.call());

    // 正式发起创建 session 握手信号
    _socket!.emit('asr:start', {'sessionId': sessionId, 'language': language});
  }

  /// 发送切片 PCM 音频数据给后端 (主要供给 [dart:record] 流的采集回调使用)
  ///
  /// [sessionId]  必须要对应正在 start 的 sessionId
  /// [base64Audio] 前端由 Uint8List(PCM) -> base64Encode 转成的切段字符串
  void sendAudioData(String sessionId, String base64Audio) {
    if (_socket == null || !_socket!.connected || !_isRecognizing) return;

    _socket!.emit('asr:audio', {'sessionId': sessionId, 'audio': base64Audio});
  }

  /// 主动停止一回合语音识别
  ///
  /// 例如：用户松手不再按压底部麦克风时调用
  /// [sessionId] 告知服务器哪个 session 可以封板并关闭
  void stopSession(String sessionId) {
    if (_socket == null || !_socket!.connected) return;

    _socket!.off('asr:stopped');
    _socket!.on('asr:stopped', (data) {
      if (data['sessionId'] == sessionId) {
        LoggerUtil.info('[ASR Socket] [$sessionId] 当前回合 ASR 已彻底封口停止，节约资源断开长连接。');
        _isRecognizing = false;
        dispose(); // 断开并归零资源
      }
    });

    _socket!.emit('asr:stop', {'sessionId': sessionId});
  }

  /// 主动销毁整个 Socket 并在端上杀进程（比如整个页面销毁时）
  void dispose() {
    _socket?.disconnect();
    _socket?.dispose();
    _socket = null;
    _isRecognizing = false;
  }
}
