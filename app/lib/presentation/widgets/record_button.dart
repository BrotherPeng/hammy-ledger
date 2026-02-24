import 'package:flutter/material.dart';
import 'package:get/get.dart';
import '../../core/theme/app_theme.dart';
import '../controllers/record_controller.dart';

/// **深流光晕录音按键 (RecordButton)**
///
/// 遵循本项目的黑金奢华极简主义。
/// 当用户处于 `idle` 状态时，呈现暗金色的金属质感悬浮球；
/// 当用户按下录音进入 `recording` 状态时，球体下沉发光，并根据外界的声音物理振幅 (`amplitude`)，
/// 在其身后漾出一圈圈动态的深金色柔和渐变光斑，营造“仓鼠大脑正在倾听与思考”的神秘科技感。
class RecordButton extends StatefulWidget {
  const RecordButton({super.key});

  @override
  State<RecordButton> createState() => _RecordButtonState();
}

class _RecordButtonState extends State<RecordButton>
    with SingleTickerProviderStateMixin {
  final RecordController _recordController = Get.find<RecordController>();
  late AnimationController _pulseController;

  @override
  void initState() {
    super.initState();
    // 维持一个基础底噪心跳，即使没声音也能微微呼吸
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1500),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _pulseController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      // 捕获用户的手指触摸压发动作
      onTapDown: (_) => _recordController.startTouchRecord(),
      // 手指抬起或滑出视为录音封装完成
      onTapUp: (_) => _recordController.endTouchRecord(),
      onTapCancel: () => _recordController.endTouchRecord(),
      child: Obx(() {
        final bool isRecording = _recordController.status.value == 'recording';
        final double rawAmplitude =
            _recordController.amplitude.value; // 0.0 到 1.0 的平滑值

        // 计算光晕的极限张力。当按压并发声时，结合心跳和真实振幅。
        // 未说话时仅基础微弱呼吸，说话时波形激荡扩散。
        return AnimatedBuilder(
          animation: _pulseController,
          builder: (context, child) {
            double baseScale = isRecording
                ? 1.0 + (_pulseController.value * 0.05)
                : 1.0;
            // 光波扩散乘数，振幅最大时光晕可扩张至原先的 2 倍之大
            double haloScale = isRecording
                ? baseScale + (rawAmplitude * 0.8)
                : 0.0;

            return SizedBox(
              width: 90,
              height: 90,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  // 背景呼吸光晕层 (极简科技黑金涟漪)
                  if (isRecording)
                    Transform.scale(
                      scale: haloScale,
                      child: Container(
                        width: 56,
                        height: 56,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(
                            100,
                          ), // 使用 borderRadius 彻底解决外圈锯齿
                          gradient: RadialGradient(
                            colors: [
                              AppTheme.primaryGold.withValues(alpha: 0.4),
                              AppTheme.primaryGold.withValues(alpha: 0.0),
                            ],
                            stops: const [0.5, 1.0],
                          ),
                        ),
                      ),
                    ),

                  // 实体按钮阴影层（分离投影，防止它与实体颜色合并渲染导致边缘锯齿Bug）
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    curve: Curves.easeOutCubic,
                    width: isRecording ? 50 : 58,
                    height: isRecording ? 50 : 58,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      boxShadow: isRecording
                          ? [
                              BoxShadow(
                                color: AppTheme.primaryGold.withValues(
                                  alpha: 0.6,
                                ),
                                blurRadius: 20 + rawAmplitude * 10,
                                spreadRadius: 2 + rawAmplitude * 5,
                              ),
                            ]
                          : [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: 0.5),
                                offset: const Offset(0, 8),
                                blurRadius: 15,
                              ),
                            ],
                    ),
                  ),

                  // 实体按钮核心颜色与图标层（通过 ClipOval 彻底物理抗锯齿）
                  ClipOval(
                    clipBehavior: Clip.antiAlias,
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 200),
                      curve: Curves.easeOutCubic,
                      width: isRecording ? 50 : 58,
                      height: isRecording ? 50 : 58,
                      color: isRecording
                          ? AppTheme.surfaceBlack
                          : AppTheme.primaryGold,
                      child: Stack(
                        alignment: Alignment.center,
                        children: [
                          if (isRecording)
                            Container(
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: AppTheme.primaryGold,
                                  width: 2.0,
                                ),
                              ),
                            ),
                          Icon(
                            isRecording ? Icons.graphic_eq : Icons.mic_rounded,
                            color: isRecording
                                ? AppTheme.primaryGold
                                : AppTheme.backgroundBlack,
                            size: 26,
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            );
          },
        );
      }),
    );
  }
}
