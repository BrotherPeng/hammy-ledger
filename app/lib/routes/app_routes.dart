import 'package:get/get.dart';
import '../presentation/pages/home_page.dart';
import '../presentation/pages/splash_page.dart';
import '../presentation/pages/settings_page.dart';

/// **App 路由表 (AppRoutes)**
///
/// 管理本项目所有的页面跳转逻辑，保持极其精简的结构（本项目本质为单页富互联网应用形态）。
class AppRoutes {
  static const String SPLASH = '/splash';
  static const String HOME = '/home';
  static const String SETTINGS = '/settings'; // 新增设置页面路由

  static final List<GetPage> pages = [
    GetPage(
      name: SPLASH,
      page: () => const SplashPage(),
      transition: Transition.fade,
      transitionDuration: const Duration(milliseconds: 800),
    ),
    GetPage(
      name: HOME,
      page: () => HomePage(),
      transition: Transition.fadeIn,
      transitionDuration: const Duration(milliseconds: 600),
    ),
    GetPage(
      name: SETTINGS,
      page: () => const SettingsPage(),
      transition: Transition.rightToLeftWithFade,
      transitionDuration: const Duration(milliseconds: 300),
    ),
  ];
}
