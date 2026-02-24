import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:fl_chart/fl_chart.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/logger_util.dart';

/// **动态可配置图表渲染器 (DynamicChart)**
///
/// 接受大模型侧抛出的由 JSON 规定的“图表规范定义”，
/// 根据传入的结构渲染高颜值的黑金质感 `fl_chart` 组件。
/// 支持的数据结构示例：
/// ```json
/// {
///   "type": "pie",
///   "title": "当月支出分布",
///   "data": [
///     {"label": "餐饮", "value": 1500, "color": "#C9A962"},
///     {"label": "交通", "value": 450, "color": "#888888"}
///   ]
/// }
/// ```
class DynamicChart extends StatelessWidget {
  final String jsonData;

  const DynamicChart({super.key, required this.jsonData});

  @override
  Widget build(BuildContext context) {
    try {
      final Map<String, dynamic> config = jsonDecode(jsonData);
      final String type = config['type'] ?? 'pie';
      final String title = config['title'] ?? '数据分析';
      final List<dynamic> dataList = config['data'] ?? [];

      return TweenAnimationBuilder<double>(
        tween: Tween<double>(begin: 0.0, end: 1.0),
        duration: const Duration(milliseconds: 600),
        curve: Curves.easeOutQuart,
        builder: (context, value, child) {
          return Opacity(
            opacity: value,
            child: Transform.translate(
              offset: Offset(0, 20 * (1 - value)),
              child: child,
            ),
          );
        },
        child: Container(
          margin: const EdgeInsets.only(top: 16),
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: AppTheme.backgroundBlack.withValues(alpha: 0.5),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: AppTheme.primaryGold.withValues(alpha: 0.2),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // 图表名称
              Text(
                title,
                style: const TextStyle(
                  color: AppTheme.primaryGold,
                  fontSize: 13,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 1.0,
                ),
              ),
              const SizedBox(height: 24),

              // 依据类型分配渲染引擎：给柱状图增加弹性自适应宽度和滚动条
              LayoutBuilder(
                builder: (context, constraints) {
                  return SizedBox(
                    height: 200,
                    child: type == 'bar'
                        ? SingleChildScrollView(
                            scrollDirection: Axis.horizontal,
                            physics: const BouncingScrollPhysics(),
                            child: SizedBox(
                              // 保证每个柱子享有最小舒适排布宽度(45宽度)
                              width:
                                  dataList.length * 45.0 > constraints.maxWidth
                                  ? dataList.length * 45.0
                                  : constraints.maxWidth,
                              child: _buildBarChart(dataList),
                            ),
                          )
                        : _buildPieChart(dataList),
                  );
                },
              ),

              // 下发饼图或者柱状图的图例说明
              if (type == 'pie') ...[
                const SizedBox(height: 16),
                _buildLegend(dataList),
              ],
            ],
          ),
        ),
      );
    } catch (e) {
      LoggerUtil.error('图表 JSON 解析渲染失败', error: e);
      return const SizedBox.shrink(); // 失效时直接静默塌缩
    }
  }

  /// 渲染高级暗黑饼图
  Widget _buildPieChart(List<dynamic> dataList) {
    if (dataList.isEmpty) {
      return const Center(
        child: Text("暂无数据", style: TextStyle(color: AppTheme.textMuted)),
      );
    }

    List<PieChartSectionData> sections = [];
    int index = 0;

    // 内置一套奢华的备调色板，防止 LLM 未返回 color 字段
    List<Color> fallbackColors = [
      AppTheme.primaryGold,
      const Color(0xFFE0E0E0),
      const Color(0xFF888888),
      const Color(0xFF555555),
      const Color(0xFF333333),
    ];

    for (var item in dataList) {
      final double val = (item['value'] ?? 0).toDouble();
      final String colorHex = item['color'] ?? '';

      Color sectionColor = fallbackColors[index % fallbackColors.length];
      if (colorHex.isNotEmpty && colorHex.startsWith('#')) {
        sectionColor = Color(
          int.parse(colorHex.substring(1, 7), radix: 16) + 0xFF000000,
        );
      }

      sections.add(
        PieChartSectionData(
          color: sectionColor,
          value: val,
          title: '${val.toInt()}',
          radius: 50,
          titleStyle: const TextStyle(
            fontSize: 10,
            fontWeight: FontWeight.bold,
            color: AppTheme.backgroundBlack,
          ),
          borderSide: const BorderSide(
            color: AppTheme.backgroundBlack,
            width: 2,
          ),
        ),
      );
      index++;
    }

    return PieChart(
      PieChartData(sectionsSpace: 2, centerSpaceRadius: 40, sections: sections),
    );
  }

  /// 渲染简单质感的柱状图
  Widget _buildBarChart(List<dynamic> dataList) {
    if (dataList.isEmpty) {
      return const Center(
        child: Text("暂无数据", style: TextStyle(color: AppTheme.textMuted)),
      );
    }

    List<BarChartGroupData> barGroups = [];
    int xIndex = 0;
    double maxY = 0;

    for (var item in dataList) {
      final double val = (item['value'] ?? 0).toDouble();
      if (val > maxY) maxY = val;

      barGroups.add(
        BarChartGroupData(
          x: xIndex,
          barRods: [
            BarChartRodData(
              toY: val,
              color: AppTheme.primaryGold,
              width: 16,
              borderRadius: const BorderRadius.only(
                topLeft: Radius.circular(4),
                topRight: Radius.circular(4),
              ),
              // 加入背景轨道以便有高级阴影感
              backDrawRodData: BackgroundBarChartRodData(
                show: true,
                toY: maxY * 1.2 > 0 ? maxY * 1.2 : 100,
                color: AppTheme.surfaceBlack,
              ),
            ),
          ],
        ),
      );
      xIndex++;
    }

    return BarChart(
      BarChartData(
        alignment: BarChartAlignment.spaceAround,
        maxY: maxY * 1.2,
        barTouchData: BarTouchData(enabled: false), // 保持极简，暂闭互交提示
        titlesData: FlTitlesData(
          show: true,
          bottomTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              getTitlesWidget: (double value, TitleMeta meta) {
                if (value.toInt() >= 0 && value.toInt() < dataList.length) {
                  return Padding(
                    padding: const EdgeInsets.only(top: 8.0),
                    child: SizedBox(
                      width: 40, // 限制文字占据宽度避免无缝挤压
                      child: Text(
                        dataList[value.toInt()]['label'] ?? '',
                        style: const TextStyle(
                          color: AppTheme.textMuted,
                          fontSize: 9,
                        ),
                        textAlign: TextAlign.center,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  );
                }
                return const SizedBox.shrink();
              },
              reservedSize: 28,
            ),
          ),
          leftTitles: const AxisTitles(
            sideTitles: SideTitles(showTitles: false),
          ),
          topTitles: const AxisTitles(
            sideTitles: SideTitles(showTitles: false),
          ),
          rightTitles: const AxisTitles(
            sideTitles: SideTitles(showTitles: false),
          ),
        ),
        gridData: FlGridData(
          show: true,
          drawVerticalLine: false,
          horizontalInterval: maxY / 4 > 0 ? maxY / 4 : 1,
          getDrawingHorizontalLine: (value) => FlLine(
            color: AppTheme.textMuted.withValues(alpha: 0.1),
            strokeWidth: 1,
            dashArray: [5, 5],
          ),
        ),
        borderData: FlBorderData(show: false),
        barGroups: barGroups,
      ),
    );
  }

  /// 绘制环形图配套的底部图例阵列
  Widget _buildLegend(List<dynamic> dataList) {
    List<Color> fallbackColors = [
      AppTheme.primaryGold,
      const Color(0xFFE0E0E0),
      const Color(0xFF888888),
      const Color(0xFF555555),
      const Color(0xFF333333),
    ];

    return Wrap(
      spacing: 12,
      runSpacing: 8,
      children: List.generate(dataList.length, (index) {
        var item = dataList[index];
        final String label = item['label'] ?? '';
        final String colorHex = item['color'] ?? '';

        Color legendColor = fallbackColors[index % fallbackColors.length];
        if (colorHex.isNotEmpty && colorHex.startsWith('#')) {
          legendColor = Color(
            int.parse(colorHex.substring(1, 7), radix: 16) + 0xFF000000,
          );
        }

        return Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 8,
              height: 8,
              decoration: BoxDecoration(
                color: legendColor,
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 6),
            Text(
              label,
              style: const TextStyle(color: AppTheme.textWhite, fontSize: 11),
            ),
          ],
        );
      }),
    );
  }
}
