import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'core/theme/app_theme.dart';
import 'routes/app_routes.dart';
import 'data/db/database_helper.dart';

void main() async {
  // 确保 Flutter 绑定并强制全黑屏显示系统UI (对齐黑金美学基调)
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      systemNavigationBarColor: AppTheme.backgroundBlack,
      statusBarIconBrightness: Brightness.light,
    ),
  );

  // 1. 初始化核心沙盒数据库
  final dbHelper = DatabaseHelper();
  await dbHelper.database; // 触发生建表与预填充种子数据

  // 2. 运行基于 GetX 驱动的高性能页面托管容器
  runApp(const HammyLedgerApp());
}

class HammyLedgerApp extends StatelessWidget {
  const HammyLedgerApp({super.key});

  @override
  Widget build(BuildContext context) {
    return GetMaterialApp(
      title: '仓鼠记账 - Hammy Ledger',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.darkTheme,
      initialRoute: AppRoutes.SPLASH,
      getPages: AppRoutes.pages,

      // 添加统一的默认加载或骨架错误页占位等
      builder: (context, child) {
        return MediaQuery(
          // 禁止应用字体受系统设置放大，保持高冷设计的原汁原味排版
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: const TextScaler.linear(1.0)),
          child: child ?? const SizedBox.shrink(),
        );
      },
    );
  }
}
