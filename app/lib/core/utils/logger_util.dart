import 'package:flutter/foundation.dart';

/// **日志打印工具 (LoggerUtil)**
///
/// 负责在开发环境下统一输出格式化日志，包含各种级别的日志输出。
/// 可在生产环境中自动禁用或根据需求对接日志上报系统（如 Bugly, Firebase 等）。
class LoggerUtil {
  /// 是否启用日志输出
  static bool enableLog = kDebugMode;

  /// 全局唯一标识，方便过滤日志
  static const String _tag = 'HammyLedger';

  /// 打印基本信息类型日志
  static void info(dynamic message, {String? tag}) {
    if (enableLog) {
      final String filterTag = tag ?? _tag;
      debugPrint('🟢 [INFO] [$filterTag] $message');
    }
  }

  /// 打印调试类型日志
  static void debug(dynamic message, {String? tag}) {
    if (enableLog) {
      final String filterTag = tag ?? _tag;
      debugPrint('🔵 [DEBUG] [$filterTag] $message');
    }
  }

  /// 打印警告信息类型日志
  static void warn(dynamic message, {String? tag}) {
    if (enableLog) {
      final String filterTag = tag ?? _tag;
      debugPrint('🟠 [WARN] [$filterTag] $message');
    }
  }

  /// 打印错误类型日志
  static void error(
    dynamic message, {
    String? tag,
    Object? error,
    StackTrace? stackTrace,
  }) {
    if (enableLog) {
      final String filterTag = tag ?? _tag;
      debugPrint('🔴 [ERROR] [$filterTag] $message');
      if (error != null) {
        debugPrint('Exception: $error');
      }
      if (stackTrace != null) {
        debugPrint('StackTrace: $stackTrace');
      }
    }
  }
}
