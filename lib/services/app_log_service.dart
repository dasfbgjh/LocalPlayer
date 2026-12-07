import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';

/// 日志级别：决定控制台输出的等级、悬浮窗中的着色与筛选
///
/// [severity] 沿用 java.util.logging 的惯例（数值越大越严重），
/// 与 dart:developer 的 log() 等级参数一致，便于在 DevTools 中按级别过滤
enum AppLogLevel {
  debug(500, 'D'),
  info(800, 'I'),
  warn(900, 'W'),
  error(1000, 'E');

  const AppLogLevel(this.severity, this.label);

  final int severity;
  final String label;
}

class AppLogEntry {
  AppLogEntry({
    required this.time,
    required this.message,
    required this.level,
    required this.source,
  });

  final DateTime time;
  final String message;
  final AppLogLevel level;

  /// 日志来源，即写入时指定的 tag，便于定位模块
  final String source;
}

/// 应用内日志缓冲区：收集 AppLog 写入的日志，供悬浮日志窗实时展示
class AppLogService extends ChangeNotifier {
  AppLogService._();

  static final AppLogService instance = AppLogService._();

  /// 缓冲区上限，超出后丢弃最早的日志，避免长时间运行占用内存
  static const int maxEntries = 500;

  /// 单条日志长度上限，超长堆栈截断，避免一条日志撑爆缓冲区
  static const int maxMessageLength = 3000;

  final List<AppLogEntry> _entries = <AppLogEntry>[];

  bool _visible = false;
  bool _paused = false;
  bool _notifyPending = false;

  List<AppLogEntry> get entries => _entries;

  bool get visible => _visible;

  bool get paused => _paused;

  void setVisible(bool value) {
    if (_visible == value) return;
    _visible = value;
    notifyListeners();
  }

  void setPaused(bool value) {
    if (_paused == value) return;
    _paused = value;
    notifyListeners();
  }

  void add(
    String message, {
    required AppLogLevel level,
    required String source,
  }) {
    if (_paused) return;
    var text = message.trimRight();
    if (text.isEmpty) return;
    if (text.length > maxMessageLength) {
      text = '${text.substring(0, maxMessageLength)}…（已截断）';
    }

    _entries.add(
      AppLogEntry(
        time: DateTime.now(),
        message: text,
        level: level,
        source: source,
      ),
    );
    if (_entries.length > maxEntries) {
      _entries.removeRange(0, _entries.length - maxEntries);
    }
    _notifySafely();
  }

  void clear() {
    if (_entries.isEmpty) return;
    _entries.clear();
    _notifySafely();
  }

  /// 构建阶段触发通知会让监听者 setState 冲突，统一推迟到帧末合并成一次
  void _notifySafely() {
    final binding = SchedulerBinding.instance;
    if (binding.schedulerPhase == SchedulerPhase.persistentCallbacks) {
      if (_notifyPending) return;
      _notifyPending = true;
      binding.addPostFrameCallback((_) {
        _notifyPending = false;
        notifyListeners();
      });
      return;
    }
    notifyListeners();
  }
}
