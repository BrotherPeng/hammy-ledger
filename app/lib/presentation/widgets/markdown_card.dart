import 'package:flutter/material.dart';
import 'package:gpt_markdown/gpt_markdown.dart';
import 'package:google_fonts/google_fonts.dart';

/// **带动态干涉能力的会思考卡片 (MarkdownCard)**
///
/// 用于处理服务端回传并被 `ChatController` 热刷新的复杂结构化文本块。
/// 能够拦截特殊协议 (action://) URL，并隐藏不必要的沙盒后端细节数据。
class MarkdownCard extends StatelessWidget {
  final String content;
  final bool isStreaming;
  final Function(String)? onLinkTap;

  const MarkdownCard({
    super.key,
    required this.content,
    this.isStreaming = false,
    this.onLinkTap,
  });

  @override
  Widget build(BuildContext context) {
    // 【前置正则过滤器】将流中残存的 ```sql 代码块粗暴隐没过滤掉，以实现纯粹黑金商务界面感，
    // 只保留 Agent “贴近人话”的交流文字。
    final rawDisplayContent = _maskHiddenBlocks(content);

    return GptMarkdown(
      rawDisplayContent,
      style: GoogleFonts.outfit(
        color: Colors.white.withValues(alpha: 0.9),
        fontSize: 14,
        height: 1.5,
      ),
    );
  }

  /// 屏蔽不需要对外暴露的底噪：比如 Agent 自带产出的 SQL 语句快，或者图表 JSON 快。
  String _maskHiddenBlocks(String rawText) {
    // 隐藏 sql 块，防止侵吞到结束。去掉 multiLine 让 $ 表征字符串绝对末尾（适用于流未闭合时）
    final RegExp pendingSqlReg = RegExp(r'```sql[\s\S]*?(?:```|$)');
    String masked = rawText.replaceAll(
      pendingSqlReg,
      isStreaming ? '\n*[努力查阅与记账中...]*' : '',
    );

    // 屏蔽图表的数据承载块：```chart
    final RegExp pendingChartReg = RegExp(r'```chart[\s\S]*?(?:```|$)');
    masked = masked.replaceAll(
      pendingChartReg,
      isStreaming ? '\n*[努力绘制图表中...]*' : '',
    );

    return masked;
  }
}
