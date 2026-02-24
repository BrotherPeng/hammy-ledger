import 'dart:async';
import 'dart:typed_data';
import 'package:record/record.dart';
import 'package:permission_handler/permission_handler.dart';
import 'logger_util.dart';

/// **录音采集助手 (AudioRecorderHelper)**
///
/// 负责处理 Android/iOS 的麦克风权限，并通过 `record` 插件提供
/// 实时 PCM 16kHz 流，以供后续服务将 Base64 切片实时发至后端，
/// 同时监听计算音量振幅 (Amplitude) 供高级波纹 UI 使用。
class AudioRecorderHelper {
  final AudioRecorder _audioRecorder = AudioRecorder();

  // 用于向外暴露音频流
  StreamSubscription<Uint8List>? _recordSub;

  // 用于抛出音量振幅变化
  Timer? _amplitudeTimer;
  Function(double)? onAmplitudeChanged;

  bool _isRecording = false;
  bool get isRecording => _isRecording;

  /// 动态申请或检查麦克风权限
  Future<bool> checkPermission() async {
    final status = await Permission.microphone.request();
    if (status != PermissionStatus.granted) {
      LoggerUtil.warn('[Audio] 麦克风权限被拒绝');
      return false;
    }
    return true;
  }

  /// 开启流式录音 (实时语音转文字专用)
  ///
  /// [onData] 每当采集到一个小小的 Uint8List 音频分片时回调，
  /// 用于外界转 Base64 发送到 Socket.IO
  Future<void> startStreamRecord(Function(Uint8List data) onData) async {
    try {
      if (await _audioRecorder.hasPermission()) {
        if (_isRecording) {
          await stopStreamRecord();
        }

        // 以 PCM 16Bit, 16kHz 流形式启动采集
        final stream = await _audioRecorder.startStream(
          const RecordConfig(
            encoder: AudioEncoder.pcm16bits,
            sampleRate: 16000,
            numChannels: 1,
          ),
        );

        _isRecording = true;
        LoggerUtil.info('[Audio] 🎙 流式录音 (PCM 16kHz) 开启...');

        // 监听分片数据并回调
        _recordSub = stream.listen((data) {
          onData(data);
        });

        // 开启振幅轮询
        _startAmplitudeTimer();
      } else {
        LoggerUtil.warn('[Audio] 启动录音失败：无录音权限');
      }
    } catch (e) {
      LoggerUtil.error('[Audio] 启动录音抛出异常', error: e);
    }
  }

  /// 开启音量振幅监控服务（每 100ms 拉取一次）
  void _startAmplitudeTimer() {
    _amplitudeTimer?.cancel();
    _amplitudeTimer = Timer.periodic(const Duration(milliseconds: 100), (
      timer,
    ) async {
      if (_isRecording) {
        final amplitude = await _audioRecorder.getAmplitude();
        if (onAmplitudeChanged != null) {
          // 当前 amplitude.current 范围一般从 -160 (安静) 到 0 (最大音量) 左右。
          // 粗略归一化到 0.0 ~ 1.0 的振幅倍率供流体光晕动画驱动：
          double normalized = (amplitude.current + 60) / 60;
          // 比如我们把可感知的噪声下限提升到 -60dB 开始算。
          if (normalized < 0.0) normalized = 0.0;
          if (normalized > 1.0) normalized = 1.0;

          onAmplitudeChanged!(normalized);
        }
      }
    });
  }

  /// 停止流式录音
  Future<void> stopStreamRecord() async {
    try {
      if (!_isRecording) return;
      _isRecording = false;

      _amplitudeTimer?.cancel();
      _amplitudeTimer = null;

      await _recordSub?.cancel();
      _recordSub = null;

      await _audioRecorder.stop();
      LoggerUtil.info('[Audio] 录音流已彻底切断并停止。');
    } catch (e) {
      LoggerUtil.error('[Audio] 停止录音时报错', error: e);
    }
  }

  /// 清理并释放资源
  void dispose() {
    _amplitudeTimer?.cancel();
    _recordSub?.cancel();
    _audioRecorder.dispose();
  }
}
