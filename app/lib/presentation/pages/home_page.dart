import 'package:flutter/material.dart';
import 'package:get/get.dart';
import '../../core/theme/app_theme.dart';
import '../controllers/chat_controller.dart';
import '../controllers/record_controller.dart';
import '../widgets/chat_bubble.dart';
import '../widgets/record_button.dart';
import '../widgets/app_drawer.dart';
import '../../data/models/message_model.dart';

/// **总归主页——仓鼠交互长廊 (HomePage)**
///
/// 遵循 "All in Chat" 无界交互主张。
/// 全屏皆是对话流体，抛弃传统点击填写记账信息的繁琐页面。
/// 最下方仅留出那颗标志着权力与智识的单色深金色录音圈圈。
class HomePage extends StatelessWidget {
  HomePage({super.key});

  final ChatController chatController = Get.put(ChatController());
  final RecordController recordController = Get.put(RecordController());

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.backgroundBlack,
      // 极简顶部，隐隐的网格深色沉淀风格，左侧为汉堡菜单
      appBar: AppBar(
        title: const Text('MOUTH LEDGER'),
        elevation: 0,
        backgroundColor: Colors.transparent,
        leading: Builder(
          builder: (context) {
            return IconButton(
              icon: const Icon(Icons.menu, color: AppTheme.primaryGold),
              onPressed: () => Scaffold.of(context).openDrawer(),
            );
          },
        ),
        actions: [
          IconButton(
            icon: const Icon(
              Icons.add_circle_outline,
              color: AppTheme.primaryGold,
            ),
            tooltip: '开始新一天/新会话',
            onPressed: () {
              chatController.startNewSessionManually();
            },
          ),
          IconButton(
            icon: const Icon(
              Icons.bar_chart_rounded,
              color: AppTheme.primaryGold,
            ),
            onPressed: () {
              // 待补充：跳转动态图表仪表板
            },
          ),
        ],
      ),

      // 暗夜深渊抽屉，独立模块 AppDrawer
      drawer: const AppDrawer(),

      body: SafeArea(
        child: Column(
          children: [
            // 上半区：流光溢彩的巨幅对话流长卷
            Expanded(
              child: Obx(() {
                // 这个 ListView 被设定成由下至上（reverse），以便天然契合滚动聊天交互。
                // 且对于性能防爆尤其友好
                return ListView.builder(
                  reverse: true,
                  physics: const BouncingScrollPhysics(),
                  padding: const EdgeInsets.only(bottom: 24, top: 12),
                  // itemCount 是: 实体总历史条数 + 1 个流缓冲区气泡（如果大模型正在逼逼的话）
                  itemCount:
                      chatController.messages.length +
                      (chatController.isThinking.value ? 1 : 0),
                  itemBuilder: (context, index) {
                    // 最底端（屏幕视觉的最下方），如果是处在大模型思考输入状态
                    if (chatController.isThinking.value && index == 0) {
                      return Obx(
                        () => ChatBubble(
                          message: MessageModel(
                            sessionId: chatController.currentSessionId.value,
                            role: 'assistant',
                            content: chatController.activeAssistantText.value,
                          ),
                          isStreaming: true,
                        ),
                      );
                    }

                    // 真实历史气泡拉取渲染
                    // 需要平移 index：如果处于思考中，真实的底层 index 必须往上+1 获取
                    final listIndex = chatController.isThinking.value
                        ? index - 1
                        : index;
                    final msg = chatController.messages[listIndex];
                    return ChatBubble(message: msg);
                  },
                );
              }),
            ),

            // 下半区：发光的深渊操作环区域与反馈区
            _buildActionArea(),
          ],
        ),
      ),
    );
  }

  /// 构建底层操作互动区域 (极简输入栏优化版)
  Widget _buildActionArea() {
    return Container(
      width: double.infinity,
      // 进一步压榨极简主义底侧边距，让渡给聊天视觉
      padding: const EdgeInsets.only(top: 6, bottom: 6, left: 16, right: 16),
      decoration: BoxDecoration(
        color: AppTheme.surfaceBlack.withValues(alpha: 0.95),
        border: Border(
          top: BorderSide(
            color: AppTheme.primaryGold.withValues(alpha: 0.15),
            width: 1,
          ),
        ),
      ),
      child: Stack(
        clipBehavior: Clip.none,
        alignment: Alignment.center,
        children: [
          // 吸附在底部的即时反显文本区（半透明浮雕样式，不再硬占用纵向区块高度）
          Obx(() {
            final text = recordController.streamingText.value;
            if (text.isEmpty) return const SizedBox.shrink();
            return Positioned(
              bottom: 86, // 悬浮于录音球上方，向上随内容自然拔高
              child: AnimatedOpacity(
                duration: const Duration(milliseconds: 300),
                opacity: text.isEmpty ? 0.0 : 1.0,
                child: Container(
                  constraints: BoxConstraints(
                    maxWidth: Get.width * 0.85,
                    maxHeight: 120, // 限制最高高度防止遮挡太多
                  ),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: AppTheme.primaryGold.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: AppTheme.primaryGold.withValues(alpha: 0.3),
                      width: 0.5,
                    ),
                  ),
                  child: SingleChildScrollView(
                    child: Text(
                      text,
                      style: const TextStyle(
                        color: AppTheme.primaryGold,
                        fontSize: 13,
                        fontStyle: FontStyle.italic,
                        height: 1.4,
                      ),
                      textAlign: TextAlign.left,
                    ),
                  ),
                ),
              ),
            );
          }),

          // 将高度占用交给 RecordButton 自身的容器，保持 76 高度即可包容波纹
          const SizedBox(
            height: 76,
            child: Align(
              alignment: Alignment.bottomCenter,
              child: RecordButton(),
            ),
          ),
        ],
      ),
    );
  }
}
