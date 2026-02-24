import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import '../../core/network/asr_socket_client.dart';
import '../../core/utils/audio_recorder_helper.dart';
import '../../core/utils/logger_util.dart';
import 'chat_controller.dart';
import 'package:uuid/uuid.dart';

/// **录音与流式语音大脑中环控制区 (RecordController)**
///
/// 该层负责整合原生的录音插件流(`AudioRecorderHelper`) 与 语音后端 (`AsrSocketClient`)，
/// 实现按下说话时，音频切片无缝 Base64 抛流给 Node.js，进而实现：
/// “实时对讲式录音与文本飞速上屏” 的极客体验。
class RecordController extends GetxController {
  final AudioRecorderHelper _audioHelper = AudioRecorderHelper();
  final AsrSocketClient _asrSocket = AsrSocketClient();

  // 被关联起来用来投递最后生成文本的那一层主管
  ChatController get _chatController => Get.find<ChatController>();

  /// UI响应：当前正在发声的音量振幅 (范围 0.0 - 1.0，用于绑定光晕扩散动画)
  final RxDouble amplitude = 0.0.obs;

  /// 状态机：idle (闲置), recording (沉浸录音中), releasing (松手发送中)
  final RxString status = 'idle'.obs;

  /// 实时收集到（被服务端抛回）的半成品文本，用来展现在屏幕输入框中给用户确认
  final RxString streamingText = "".obs;

  /// 每回合对讲独一无二的随机 ID
  String _currentSessionId = "";

  /// 已经确定的（之前句子的）文本，用来拼接本次最新的识别
  String _finalizedText = "";

  @override
  void onInit() {
    super.onInit();
    // 监听实时振幅回调，映射到 RxDouble 后立刻引流 UI 刷新
    _audioHelper.onAmplitudeChanged = (amp) {
      if (status.value == 'recording') {
        amplitude.value = amp;
      }
    };
  }

  /// 第一阶段：【用户按下】这黑金深渊般的圆圈按钮，正式开流！
  Future<void> startTouchRecord() async {
    if (status.value != 'idle') return;

    // 索取或者强制核验麦克风授权
    bool hasPermission = await _audioHelper.checkPermission();
    if (!hasPermission) {
      Get.snackbar('权限缺失', '请前往系统设置允许"仓鼠记账"使用麦克风，否则对讲无法生效哦。');
      return;
    }

    status.value = 'recording';
    streamingText.value = "我正在听..."; // 友好的初始占位等待提示
    amplitude.value = 0.0;
    _finalizedText = ""; // 每次录音清空已累积文本

    // 生成一次全新的会话标志
    _currentSessionId = const Uuid().v4();

    // 通知服务端 Socket.io 开启阿里云 DashScope 流式管道
    _asrSocket.startSession(
      sessionId: _currentSessionId,
      language: 'zh',
      onSpeechStart: () {
        // 服务端端点检测到人在真正发声
        LoggerUtil.info('[RecordController] VAD 告警：人声开始了。');
        streamingText.value = _finalizedText; // 不要再保持空字符串，强制渲染多行空行或清空首状态
      },
      onSpeechStop: () {
        // 服务端端点检测到断流发声（但并未关断 Session）
        LoggerUtil.info('[RecordController] VAD 告警：人声似乎停止了。');
      },
      onResult: (text, isFinal) {
        if (isFinal) {
          _finalizedText += text;
          streamingText.value = _finalizedText;
        } else {
          streamingText.value = _finalizedText + text;
        }
        LoggerUtil.debug('[RecordController] 实时识别进展流: $text (完毕: $isFinal)');
      },
      onError: (errMsg) {
        LoggerUtil.error('[RecordController] 录音通道服务抛出事故: $errMsg');
        streamingText.value = "抱歉，由于环境嘈杂或断网，识别滑坡了。";
      },
    );

    // 录音机开始收 PCM 并一通乱送给 _asrSocket
    await _audioHelper.startStreamRecord((uint8Data) {
      if (status.value == 'recording') {
        // 将原生的 PCM 16Bit 流粗暴转换 Base64
        final String base64Chunk = base64Encode(uint8Data);
        _asrSocket.sendAudioData(_currentSessionId, base64Chunk);
      }
    });
  }

  /// 第二阶段：【用户松手】封转流体收成并转移给 Chat 代理
  Future<void> endTouchRecord() async {
    if (status.value != 'recording') return;

    status.value = 'releasing';
    amplitude.value = 0.0;

    try {
      // 关口麦克风流
      await _audioHelper.stopStreamRecord();

      // 远端通知立刻结算
      _asrSocket.stopSession(_currentSessionId);

      // 我们假设到这里经过不到一秒钟的时间，`streamingText.value` 已经获取到了 final text
      // 简单延迟等待最后一块 final 包飞奔到端上（极端情况下也许可以等待）
      await Future.delayed(const Duration(milliseconds: 300));

      final finalResult = streamingText.value;
      if (finalResult.isNotEmpty &&
          finalResult != "我正在听..." &&
          finalResult != "抱歉，由于环境嘈杂或断网，识别滑坡了。") {
        // 将辛勤劳动摘录的声音转文字战果，推给聊天中枢去渲染发送！
        _chatController.submitAndStream(finalResult);
      } else {
        // 杂音或完全未收集到声音导致空壳，抛弃重来
        LoggerUtil.warn('[RecordController] 收听失败，这段录音被降级舍弃。');
        Get.snackbar(
          '未听到有效内容',
          '抱歉没听清，请长按麦克风大声说话。环境过于嘈杂也会导致声音被降噪器丢弃。',
          snackPosition: SnackPosition.TOP,
          colorText: const Color(0xFFE0E0E0),
          backgroundColor: const Color(0xFF141414).withValues(alpha: 0.9),
          margin: const EdgeInsets.all(12),
        );
      }
    } catch (e) {
      LoggerUtil.error('[RecordController] 强制掐毁松开录音时异常', error: e);
    } finally {
      streamingText.value = "";
      status.value = 'idle';
    }
  }

  @override
  void onClose() {
    _audioHelper.dispose();
    _asrSocket.dispose();
    super.onClose();
  }
}
