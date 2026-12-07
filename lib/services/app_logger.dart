import 'dart:developer' as developer;

import 'package:flutter/foundation.dart';

import 'app_log_service.dart';

/// 使用示例：
/// ```dart
/// AppLog.info('开始下载：$title', tag: '下载');
/// AppLog.warn('封面下载失败，仅写入文本标签', tag: '封面');
/// AppLog.error('播放失败', tag: '视频', error: e, stackTrace: s);
/// ```
class AppLog {
  const AppLog._();

  /// 未指定 tag 时使用的默认来源
  static const String defaultTag = 'App';

  static void debug(String message, {String tag = defaultTag}) {
    _write(AppLogLevel.debug, message, tag: tag);
  }

  static void info(String message, {String tag = defaultTag}) {
    _write(AppLogLevel.info, message, tag: tag);
  }

  /// 警告通常伴随可恢复的异常，允许附带 [error] 与 [stackTrace]
  static void warn(
    String message, {
    String tag = defaultTag,
    Object? error,
    StackTrace? stackTrace,
  }) {
    _write(
      AppLogLevel.warn,
      message,
      tag: tag,
      error: error,
      stackTrace: stackTrace,
    );
  }

  /// [error] 与 [stackTrace] 会一并交给 dart:developer，
  /// DevTools 中可直接展开查看异常堆栈，无需手动拼进消息文本
  static void error(
    String message, {
    String tag = defaultTag,
    Object? error,
    StackTrace? stackTrace,
  }) {
    _write(
      AppLogLevel.error,
      message,
      tag: tag,
      error: error,
      stackTrace: stackTrace,
    );
  }

  static void _write(
    AppLogLevel level,
    String message, {
    required String tag,
    Object? error,
    StackTrace? stackTrace,
  }) {
    final text = message.trimRight();
    if (text.isEmpty) return;

    // 控制台输出：name 作为日志来源，level 决定 DevTools 中的严重程度着色
    developer.log(
      text,
      name: tag,
      level: level.severity,
      error: error,
      stackTrace: stackTrace,
      time: DateTime.now(),
    );

    // developer.log 只投递到 VM Service（DevTools 的 Logging 视图），
    // 不会出现在 flutter run 终端与 logcat，调试期镜像一份到 stdout
    if (kDebugMode) {
      final mirror = StringBuffer('[${level.label}][$tag] $text');
      if (error != null) mirror.write('\n$error');
      if (stackTrace != null) mirror.write('\n$stackTrace');
      debugPrint(mirror.toString());
    }

    // 悬浮窗没有单独的来源列，把 tag 拼进正文以保留模块信息
    final display = error == null ? '[$tag] $text' : '[$tag] $text\n$error';
    AppLogService.instance.add(display, level: level, source: tag);
  }
}
