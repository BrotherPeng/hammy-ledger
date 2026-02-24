/// **时间工具类 (TimeUtil)**
///
/// 负责处理大模型上下文中所需要的设备时间戳，以及 UI 层的格式化。
class TimeUtil {
  /// 获取设备当前时间的 Unix 毫秒时间戳
  ///
  /// 必须绝对精准地记录于 `transactions` 等核心 SQLite 表中。
  static int getCurrentUnixTimeMs() {
    return DateTime.now().millisecondsSinceEpoch;
  }

  /// 基于给定的时间戳获取设备的结构化 ISO-8601 或自定格式（用于插入隐藏的 Device Context）
  ///
  /// 示例返回格式: 2026-02-21 16:30:15
  static String formatContextTime([int? unixTimeMs]) {
    final dt = unixTimeMs != null
        ? DateTime.fromMillisecondsSinceEpoch(unixTimeMs)
        : DateTime.now();

    // 补齐零位
    String twoDigits(int n) => n.toString().padLeft(2, "0");

    String year = dt.year.toString();
    String month = twoDigits(dt.month);
    String day = twoDigits(dt.day);
    String hour = twoDigits(dt.hour);
    String minute = twoDigits(dt.minute);
    String second = twoDigits(dt.second);

    return "$year-$month-$day $hour:$minute:$second";
  }

  /// 获取友好的相对时间显示（仅用于 UI，比如“刚才”、“15分钟前”、“昨天”）
  static String getFriendlyTime(int timestamp) {
    final now = DateTime.now();
    final time = DateTime.fromMillisecondsSinceEpoch(timestamp);
    final difference = now.difference(time);

    if (difference.inSeconds < 60) {
      return '刚才';
    } else if (difference.inMinutes < 60) {
      return '${difference.inMinutes}分钟前';
    } else if (difference.inHours < 24) {
      return '${difference.inHours}小时前';
    } else if (difference.inDays == 1) {
      return '昨天';
    } else {
      String twoDigits(int n) => n.toString().padLeft(2, "0");
      return '${time.year}-${twoDigits(time.month)}-${twoDigits(time.day)}';
    }
  }
}
