import 'dart:async';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import '../../core/theme/app_theme.dart';
import '../../routes/app_routes.dart';

/// **初见闪屏 (SplashPage)**
///
/// 作为 App 启动的幕布，用黑底与仓鼠金（深金）交织出纯粹的高级感。
/// 附带极简的动质 Slogan，展示“记账不应是枷锁，而是一次理性的释放”。
class SplashPage extends StatefulWidget {
  const SplashPage({super.key});

  @override
  State<SplashPage> createState() => _SplashPageState();
}

class _SplashPageState extends State<SplashPage>
    with SingleTickerProviderStateMixin {
  late AnimationController _opacityController;

  @override
  void initState() {
    super.initState();
    // 定义文字幽浮入场的极度克制动画
    _opacityController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 2),
    )..forward();

    // 停留片刻，随后前往对话主长廊
    Timer(const Duration(milliseconds: 2800), () {
      Get.offNamed(AppRoutes.HOME);
    });
  }

  @override
  void dispose() {
    _opacityController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.backgroundBlack,
      body: FadeTransition(
        opacity: _opacityController,
        child: const Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              // 模拟巨大的高端腕表级实体金属旋钮或几何核心
              Icon(
                Icons.account_balance_wallet_rounded,
                color: AppTheme.primaryGold,
                size: 80,
              ),
              SizedBox(height: 32),

              // 项目的主视觉名：仓鼠系统
              Text(
                'Hammy Ledger',
                style: TextStyle(
                  color: AppTheme.textWhite,
                  fontSize: 28,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 4.0,
                ),
              ),
              SizedBox(height: 16),

              // 奢侈的反差 Slogan 品读
              Text(
                '快乐消费，让每一笔都值得。',
                style: TextStyle(
                  color: AppTheme.textMuted,
                  fontSize: 14,
                  fontWeight: FontWeight.w300,
                  letterSpacing: 2.0,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
