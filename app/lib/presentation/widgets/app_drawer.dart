import 'package:flutter/material.dart';
import 'package:get/get.dart';
import '../../core/theme/app_theme.dart';
import '../../routes/app_routes.dart';
import '../controllers/chat_controller.dart';
import '../../data/models/session_model.dart';

/// **抽屉组件 (AppDrawer)**
///
/// 独立拆分的侧边栏，用于管理曾经所有的光阴故事和进入设置。
class AppDrawer extends StatelessWidget {
  const AppDrawer({super.key});

  @override
  Widget build(BuildContext context) {
    return Drawer(
      backgroundColor: AppTheme.surfaceBlack,
      child: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.all(24.0),
              child: Text(
                '记账回溯',
                style: AppTheme.displayLarge.copyWith(fontSize: 20),
              ),
            ),
            const Divider(color: Color(0xFF333333)),

            // 从控制器监听真实的历史记录池
            Expanded(
              child: Obx(() {
                final chatController = Get.find<ChatController>();
                final list = chatController.sessionList;
                if (list.isEmpty) {
                  return const Center(
                    child: Text(
                      '暂无会话历史',
                      style: TextStyle(color: AppTheme.textMuted),
                    ),
                  );
                }
                return RefreshIndicator(
                  color: AppTheme.primaryGold,
                  backgroundColor: AppTheme.surfaceBlack,
                  onRefresh: () async {
                    await chatController.loadSessionList(isRefresh: true);
                  },
                  child: NotificationListener<ScrollNotification>(
                    onNotification: (ScrollNotification scrollInfo) {
                      // 优化：提前 50 个像素触发，使得上拉加载过渡更为流畅
                      if (!chatController.isLoadingMoreSessions.value &&
                          scrollInfo.metrics.pixels >= scrollInfo.metrics.maxScrollExtent - 50 &&
                          chatController.hasMoreSessions.value) {
                        chatController.loadMoreSessions();
                      }
                      return false;
                    },
                    child: ListView.builder(
                      physics: const AlwaysScrollableScrollPhysics(),
                      itemCount: list.length + 1,
                      itemBuilder: (context, index) {
                        if (index == list.length) {
                          if (chatController.isLoadingMoreSessions.value) {
                            return const Padding(
                              padding: EdgeInsets.symmetric(vertical: 20),
                              child: Center(
                                child: SizedBox(
                                  width: 20,
                                  height: 20,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: AppTheme.primaryGold,
                                  ),
                                ),
                              ),
                            );
                          } else if (!chatController.hasMoreSessions.value && list.length >= 10) {
                            return const Padding(
                              padding: EdgeInsets.symmetric(vertical: 30),
                              child: Center(
                                child: Text(
                                  '- 已经到底啦 -',
                                  style: TextStyle(color: AppTheme.textMuted, fontSize: 12),
                                ),
                              ),
                            );
                          } else {
                            return const SizedBox.shrink();
                          }
                        }
                        
                        final session = list[index];
                        final isSelected =
                            session.id == chatController.currentSessionId.value;
                        final isFirstSession = index == 0;
                        return _drawerItem(session, isSelected, isFirstSession, chatController);
                      },
                    ),
                  ),
                );
              }),
            ),

            const Divider(color: Color(0xFF333333)),
            InkWell(
              onTap: () {
                Get.back(); // 先关闭抽屉
                Get.toNamed(AppRoutes.SETTINGS); // 再跳转设置页面
              },
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 24,
                  vertical: 16,
                ),
                child: Row(
                  children: const [
                    Icon(Icons.settings, color: AppTheme.textMuted, size: 20),
                    SizedBox(width: 12),
                    Text(
                      '偏好设置 / 账本导出',
                      style: TextStyle(color: AppTheme.textMuted),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
          ],
        ),
      ),
    );
  }

  Widget _drawerItem(
    SessionModel session,
    bool isSelected,
    bool isFirstSession,
    ChatController chatController,
  ) {
    // 简易时间格式化：MM-dd HH:mm
    final dt = DateTime.fromMillisecondsSinceEpoch(session.createdAt);
    final dateStr =
        '${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')} '
        '${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';

    return ListTile(
      minLeadingWidth: 10,
      horizontalTitleGap: 12,
      leading: Icon(
        Icons.circle,
        size: 10,
        color: isSelected ? AppTheme.primaryGold : Colors.transparent,
      ),
      title: Text(
        session.title,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          color: isSelected ? AppTheme.primaryGold : AppTheme.textWhite,
          fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
          fontSize: 15,
        ),
      ),
      subtitle: Text(
        isFirstSession ? dateStr : '$dateStr · ${session.messageCount} 条记录',
        style: const TextStyle(color: AppTheme.textMuted, fontSize: 12),
      ),
      onTap: () {
        chatController.switchToSession(session.id);
        Get.back(); // 关闭抽屉
      },
      onLongPress: () {
        Get.dialog(
          Dialog(
            backgroundColor: AppTheme.surfaceBlack,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
              side: BorderSide(color: AppTheme.primaryGold.withOpacity(0.1), width: 1),
            ),
            child: Padding(
              padding: const EdgeInsets.all(24.0),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: const Color(0xFFD32F2F).withOpacity(0.1),
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(
                          Icons.delete_outline,
                          color: Color(0xFFD32F2F),
                          size: 24,
                        ),
                      ),
                      const SizedBox(width: 16),
                      const Text(
                        '删除会话',
                        style: TextStyle(
                          color: AppTheme.textWhite,
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  const Text(
                    '确定要彻底删除该会话及其所有历史记录吗？此操作无法撤销。',
                    style: TextStyle(color: AppTheme.textMuted, fontSize: 14, height: 1.5),
                  ),
                  const SizedBox(height: 32),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      TextButton(
                        onPressed: () => Get.back(),
                        style: TextButton.styleFrom(
                          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(8),
                          ),
                        ),
                        child: const Text(
                          '取消',
                          style: TextStyle(
                            color: AppTheme.textMuted,
                            fontSize: 14,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      ElevatedButton(
                        onPressed: () {
                          chatController.removeSession(session.id);
                          Get.back();
                        },
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFFD32F2F),
                          foregroundColor: Colors.white,
                          elevation: 0,
                          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(8),
                          ),
                        ),
                        child: const Text(
                          '确认删除',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        );
      },
      contentPadding: const EdgeInsets.symmetric(horizontal: 24),
    );
  }
}
