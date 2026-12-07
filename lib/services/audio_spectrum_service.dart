import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:permission_handler/permission_handler.dart';

import 'audio_player_service.dart';
import 'app_logger.dart';

class AudioSpectrumService with WidgetsBindingObserver {
  AudioSpectrumService._();

  static final AudioSpectrumService instance = AudioSpectrumService._();

  static const MethodChannel _methods =
      MethodChannel('com.example.lp/audio_spectrum/methods');
  static const EventChannel _events =
      EventChannel('com.example.lp/audio_spectrum/events');

  static const int bandCount = 36;

  // 原生侧启动失败（部分 ROM 在会话还没有音频轨道时不允许挂音效）时，
  // 稍后重试几次，避免一次失败后频谱永久不恢复
  static const Duration _retryDelay = Duration(milliseconds: 1200);
  static const int _maxRetryAttempts = 5;

  final StreamController<List<double>> _levelsController =
      StreamController<List<double>>.broadcast();

  StreamSubscription<dynamic>? _dataSubscription;
  StreamSubscription<int?>? _sessionSubscription;
  StreamSubscription<bool>? _playingSubscription;

  Timer? _retryTimer;

  bool _activated = false;
  int _refCount = 0;

  // 重入保护：正在重建时到来的状态变化只记录标记，等本轮结束后再跑一遍，
  // 否则换源时"会话置空 -> 复用同一个 id"的第二次通知会被直接丢弃，
  // 导致采集停止后不再恢复（频谱冻结在最后一帧）
  bool _restarting = false;
  bool _restartPending = false;

  bool _permissionGranted = false;
  bool _playing = false;
  int? _sessionId;
  int _retryAttempts = 0;

  Stream<List<double>> get levels => _levelsController.stream;

  bool get _isSupported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  /// 界面上的频谱组件在 initState 里调用，配合 [deactivate] 做引用计数，
  /// 离开播放页后停止原生采集，避免后台空转耗电
  void activate() {
    _refCount++;
    if (_activated || !_isSupported) return;
    _activated = true;
    AppLog.debug('频谱服务已激活', tag: '频谱');

    WidgetsBinding.instance.addObserver(this);

    _dataSubscription = _events.receiveBroadcastStream().listen(
      (event) {
        if (event is! List) return;
        final values = <double>[];
        for (final item in event) {
          if (item is num) values.add(item.toDouble());
        }
        if (values.isNotEmpty && !_levelsController.isClosed) {
          _levelsController.add(values);
        }
      },
      onError: (Object _) {},
      cancelOnError: false,
    );

    final service = AudioPlayerService();
    _sessionSubscription = service.androidAudioSessionIdStream.listen((id) {
      _sessionId = id;
      unawaited(_restart());
    });
    _playingSubscription = service.playingStream.listen((playing) {
      _playing = playing;
      unawaited(_restart());
    });

    _sessionId = service.androidAudioSessionId;
    _playing = service.isPlaying;
    unawaited(_restart());
  }

  /// 与 [activate] 配对调用，计数归零后释放原生采集并退订所有流
  void deactivate() {
    if (_refCount > 0) _refCount--;
    if (_refCount > 0 || !_activated) return;
    _activated = false;
    unawaited(_teardown());
  }

  // Activity 被系统重建（分屏、后台被回收后再进入）时原生 Visualizer 已被释放，
  // 而 Dart 侧并不知道，这里在回到前台时重建一次，避免频谱静默失效
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(_restart());
    }
  }

  Future<void> _restart() async {
    if (_restarting) {
      _restartPending = true;
      return;
    }
    _restarting = true;
    try {
      while (true) {
        _restartPending = false;
        await _applyState();
        if (!_restartPending) break;
      }
    } finally {
      _restarting = false;
    }
  }

  Future<void> _applyState() async {
    _retryTimer?.cancel();
    _retryTimer = null;

    final sessionId = _sessionId;
    if (!_playing || sessionId == null || sessionId <= 0) {
      _retryAttempts = 0;
      await _stop();
      return;
    }

    if (!await _ensurePermission()) return;

    // 等待权限期间界面可能已经释放（引用计数归零），此时不要再启动原生采集
    if (!_activated) return;

    // 权限弹框可能持续数秒，期间会话可能已经变化，这里重新读取一次
    final targetSessionId = _sessionId;
    if (!_playing || targetSessionId == null || targetSessionId <= 0) {
      await _stop();
      return;
    }

    // 不再用 Dart 侧状态判断"已在运行"：原生侧对同一会话做了幂等处理，
    // 始终下发一次 start，这样 Activity 重建后也能重新建立采集
    try {
      final started = await _methods.invokeMethod<bool>('start', {
        'sessionId': targetSessionId,
        'bandCount': bandCount,
      });
      if (started ?? false) {
        _retryAttempts = 0;
        AppLog.debug('频谱采集启动：session $targetSessionId', tag: '频谱');
        // 启动过程中界面可能已被释放，这里补一次关闭，避免原生继续空转
        if (!_activated) await _stop();
      } else {
        AppLog.warn('频谱采集启动失败：session $targetSessionId', tag: '频谱');
        _scheduleRetry();
      }
    } catch (e, s) {
      AppLog.warn('频谱采集异常', tag: '频谱', error: e, stackTrace: s);
      _scheduleRetry();
    }
  }

  void _scheduleRetry() {
    if (!_activated || _retryAttempts >= _maxRetryAttempts) return;
    _retryAttempts++;
    _retryTimer?.cancel();
    _retryTimer = Timer(_retryDelay, () {
      _retryTimer = null;
      if (!_activated) return;
      unawaited(_restart());
    });
  }

  Future<void> _stop() async {
    try {
      await _methods.invokeMethod<bool>('stop');
    } catch (_) {}
  }

  Future<bool> _ensurePermission() async {
    if (_permissionGranted) return true;
    try {
      var status = await Permission.microphone.status;
      if (!status.isGranted) {
        status = await Permission.microphone.request();
      }
      _permissionGranted = status.isGranted;
    } catch (e, s) {
      _permissionGranted = false;
      AppLog.warn('频谱麦克风权限检查失败', tag: '频谱', error: e, stackTrace: s);
    }
    if (!_permissionGranted) {
      AppLog.warn('频谱功能缺少麦克风权限', tag: '频谱');
    }
    return _permissionGranted;
  }

  Future<void> _teardown() async {
    WidgetsBinding.instance.removeObserver(this);
    _retryTimer?.cancel();
    _retryTimer = null;
    _retryAttempts = 0;

    // 先把字段置空再取消订阅：释放过程中界面可能重新激活，
    // 如果还持有旧引用会把新建的订阅一起取消掉
    final dataSubscription = _dataSubscription;
    final sessionSubscription = _sessionSubscription;
    final playingSubscription = _playingSubscription;
    _dataSubscription = null;
    _sessionSubscription = null;
    _playingSubscription = null;

    await dataSubscription?.cancel();
    await sessionSubscription?.cancel();
    await playingSubscription?.cancel();

    // 期间若已经重新激活，说明新一轮启动已经决定好状态，这里不能再关闭
    if (!_activated) await _stop();
  }
}
