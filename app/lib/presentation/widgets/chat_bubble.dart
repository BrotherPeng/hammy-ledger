import 'package:flutter/material.dart';
import '../../core/theme/app_theme.dart';
import '../../data/models/message_model.dart';
import 'markdown_card.dart';
import 'dynamic_chart.dart';

/// **长廊幽光对白气泡 (ChatBubble)**
///
/// 呈现列表流里的单条数据。具备黑金质感的双边排布阵列。
/// 左侧是冰冷、暗黑理性的仓鼠回复机能（搭载 markdown 支持）；
/// 右侧是克制、深邃的用户语音转译纯文本陈述。
class ChatBubble extends StatelessWidget {
  final MessageModel message;
  final bool isStreaming;

  const ChatBubble({
    super.key,
    required this.message,
    this.isStreaming = false, // 当处于激烈的服务端持续吐字挂靠时
  });

  /// 内部拦截器：探测回复中是否伴生了图表定义代码块
  List<Widget> _buildAssistantContent() {
    List<Widget> children = [
      MarkdownCard(content: message.content, isStreaming: isStreaming),
    ];

    // 探测图表 JSON (支持 ```chart 这种特殊的标识块)
    final RegExp chartRegExp = RegExp(
      r'```chart\s*\n([\s\S]*?)\n?\s*```',
      multiLine: true,
    );
    final Iterable<RegExpMatch> matches = chartRegExp.allMatches(
      message.content,
    );

    for (var match in matches) {
      final jsonStr = match.group(1)?.trim();
      if (jsonStr != null && jsonStr.isNotEmpty) {
        children.add(DynamicChart(jsonData: jsonStr));
      }
    }

    // 当这条气泡正在承受 Socket 下发阵痛时，悬持闪灼标记
    if (isStreaming) {
      children.add(
        const Padding(
          padding: EdgeInsets.only(top: 8.0),
          child: SizedBox(
            width: 12,
            height: 12,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              color: AppTheme.primaryGold,
            ),
          ),
        ),
      );
    }

    return children;
  }

  @override
  Widget build(BuildContext context) {
    if (!message.isVisible && !isStreaming) {
      return const SizedBox.shrink();
    }

    bool isUser = message.role == 'user';

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: isUser
            ? MainAxisAlignment.end
            : MainAxisAlignment.start,
        children: [
          // 若为仓鼠则在左侧置入科技棱角头像（纯黑表面，无尽沉稳）
          if (!isUser) ...[
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: AppTheme.surfaceBlack,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: AppTheme.primaryGold.withValues(alpha: 0.3),
                  width: 1,
                ),
              ),
              child: const Center(
                child: Icon(
                  Icons.auto_awesome,
                  color: AppTheme.primaryGold,
                  size: 18,
                ),
              ),
            ),
            const SizedBox(width: 12),
          ],

          // 气泡宽广承载层（响应式防止撑爆）
          Flexible(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              decoration: BoxDecoration(
                color: isUser
                    ? AppTheme.primaryGold.withValues(alpha: 0.1)
                    : AppTheme.surfaceBlack,
                borderRadius: BorderRadius.only(
                  topLeft: const Radius.circular(16),
                  topRight: const Radius.circular(16),
                  bottomLeft: isUser
                      ? const Radius.circular(16)
                      : const Radius.circular(4),
                  bottomRight: isUser
                      ? const Radius.circular(4)
                      : const Radius.circular(16),
                ),
                border: isUser
                    ? Border.all(
                        color: AppTheme.primaryGold.withValues(alpha: 0.5),
                        width: 1,
                      )
                    : Border.all(color: const Color(0xFF222222), width: 1),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.2),
                    blurRadius: 10,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: isUser
                  // 对于用户端，无须做复杂的流式和 Markdown，直接输出
                  ? Text(
                      message.content.replaceAll(
                        RegExp(r'^\[.*?\]\n?'),
                        '',
                      ), // 隐藏旧数据和意外带出的所有前置 [xxx时间戳xxx]
                      style: const TextStyle(
                        color: AppTheme.textWhite,
                        fontSize: 15,
                        height: 1.5,
                      ),
                    )
                  // 对于正在深思输出的机器端，挂载智能 Markdown，并尝试抽出隐藏图表块组装
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: _buildAssistantContent(),
                    ),
            ),
          ),

          // 用户的高级纯金素雅头像挂右侧
          if (isUser) ...[
            const SizedBox(width: 12),
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: AppTheme.primaryGold,
                shape: BoxShape.circle,
                boxShadow: [
                  BoxShadow(
                    color: AppTheme.primaryGold.withValues(alpha: 0.3),
                    blurRadius: 8,
                  ),
                ],
              ),
              child: const Center(
                child: Icon(
                  Icons.person,
                  color: AppTheme.backgroundBlack,
                  size: 20,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
