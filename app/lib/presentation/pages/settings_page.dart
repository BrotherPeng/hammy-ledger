import 'package:flutter/material.dart';
import 'package:get/get.dart';
import '../../core/theme/app_theme.dart';
import '../controllers/settings_controller.dart';

/// **偏好设置页面 (SettingsPage)**
///
/// 呈现极简奢华风格，用于配置主题、语音、账本以及显示法律条款等基础信息。
class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key});

  @override
  Widget build(BuildContext context) {
    // 将状态管理权移交给专门的 SettingsController 进行托管
    final controller = Get.put(SettingsController());

    return Scaffold(
      backgroundColor: AppTheme.backgroundBlack,
      appBar: AppBar(
        title: const Text(
          '偏好设置',
          style: TextStyle(color: AppTheme.primaryGold),
        ),
        elevation: 0,
        backgroundColor: Colors.transparent,
        iconTheme: const IconThemeData(color: AppTheme.primaryGold),
      ),
      body: ListView(
        physics: const BouncingScrollPhysics(),
        padding: const EdgeInsets.symmetric(vertical: 16),
        children: [
          _buildSectionTitle('🎨 外观与体验'),
          Obx(
            () => _buildSettingsItem(
              icon: Icons.palette_outlined,
              title: '主题色彩',
              subtitle: controller.themeMode.value,
              onTap: controller.changeTheme,
            ),
          ),
          Obx(
            () => _buildSettingsItem(
              icon: Icons.language_outlined,
              title: '界面语言',
              subtitle: controller.language.value,
              onTap: controller.changeLanguage,
            ),
          ),
          const Divider(color: Color(0xFF333333), height: 32),

          _buildSectionTitle('🔔 智能辅助'),
          Obx(
            () => _buildSettingsItem(
              icon: Icons.notifications_active_outlined,
              title: '记账提醒',
              subtitle: controller.reminderTime.value,
              onTap: controller.changeReminderTime,
            ),
          ),
          _buildSettingsItem(
            icon: Icons.download_outlined,
            title: '账单数据导出',
            subtitle: '将账本导出为 Excel/CSV',
            onTap: controller.exportData,
          ),
          const Divider(color: Color(0xFF333333), height: 32),

          _buildSectionTitle('🔒 关于与支持'),
          _buildSettingsItem(
            icon: Icons.policy_outlined,
            title: '隐私协议',
            onTap: () {},
          ),
          _buildSettingsItem(
            icon: Icons.article_outlined,
            title: '服务条款',
            onTap: () {},
          ),
          Obx(
            () => _buildSettingsItem(
              icon: Icons.info_outline,
              title: '关于仓鼠记账',
              subtitle: 'Version ${controller.appVersion.value}',
              onTap: () {},
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSectionTitle(String title) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 8),
      child: Text(
        title,
        style: const TextStyle(
          color: AppTheme.primaryGold,
          fontSize: 13,
          fontWeight: FontWeight.bold,
          letterSpacing: 1.2,
        ),
      ),
    );
  }

  Widget _buildSettingsItem({
    required IconData icon,
    required String title,
    String? subtitle,
    VoidCallback? onTap,
  }) {
    return ListTile(
      leading: Icon(icon, color: AppTheme.textWhite),
      title: Text(title, style: const TextStyle(color: AppTheme.textWhite)),
      subtitle: subtitle != null
          ? Text(subtitle, style: const TextStyle(color: AppTheme.textMuted))
          : null,
      trailing: const Icon(Icons.chevron_right, color: AppTheme.textMuted),
      contentPadding: const EdgeInsets.symmetric(horizontal: 24),
      onTap: onTap,
    );
  }
}
