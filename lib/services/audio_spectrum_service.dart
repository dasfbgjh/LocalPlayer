import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:permission_handler/permission_handler.dart';

import 'audio_player_service.dart';

class AudioSpectrumService {
  AudioSpectrumService._();

  static final AudioSpectrumService instance = AudioSpectrumService._();

  static const MethodChannel _methods =
      MethodChannel('com.example.lp/audio_spectrum/methods');
  static const EventChannel _events =
      EventChannel('com.example.lp/audio_spectrum/events');

  static const int bandCount = 36;

  final StreamController<List<double>> _levelsController =
      StreamController<List<double>>.broadcast();

  StreamSubscription<dynamic>? _dataSubscription;
  StreamSubscription<int?>? _sessionSubscription;
  StreamSubscription<bool>? _playingSubscription;

  bool _activated = false;
  bool _restarting = false;
  bool _permissionGranted = false;
  bool _running = false;
  int? _sessionId;
  int? _runningSessionId;
  bool _playing = false;

  Stream<List<double>> get levels => _levelsController.stream;

  bool get _isSupported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  void activate() {
    if (_activated || !_isSupported) return;
    _activated = true;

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
      _restart();
    });
    _playingSubscription = service.playingStream.listen((playing) {
      _playing = playing;
      _restart();
    });

    _sessionId = service.androidAudioSessionId;
    _playing = service.isPlaying;
    _restart();
  }

  Future<void> _restart() async {
    if (_restarting) return;
    _restarting = true;

    try {
      final sessionId = _sessionId;
      if (!_playing || sessionId == null || sessionId <= 0) {
        await _stop();
        return;
      }

      if (_running && _runningSessionId == sessionId) return;

      if (!await _ensurePermission()) return;

      await _stop();
      final started = await _methods.invokeMethod<bool>('start', {
        'sessionId': sessionId,
        'bandCount': bandCount,
      });
      _running = started ?? false;
      _runningSessionId = _running ? sessionId : null;
    } catch (_) {
      _running = false;
      _runningSessionId = null;
    } finally {
      _restarting = false;
    }
  }

  Future<void> _stop() async {
    if (!_running) return;
    _running = false;
    _runningSessionId = null;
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
    } catch (_) {
      _permissionGranted = false;
    }
    return _permissionGranted;
  }

  Future<void> dispose() async {
    await _dataSubscription?.cancel();
    await _sessionSubscription?.cancel();
    await _playingSubscription?.cancel();
    _dataSubscription = null;
    _sessionSubscription = null;
    _playingSubscription = null;
    await _stop();
    _activated = false;
  }
}
