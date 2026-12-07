import 'dart:async';

import 'package:flutter/foundation.dart';

import 'app_logger.dart';

enum PlaybackSource { music, video }

// 音乐与视频播放的互斥协调者：
// 任何一方开始播放时自动暂停另一方，并记录当前活跃的媒体来源，
// 供底部 mini 播放器决定展示音乐还是视频。
class PlaybackCoordinator extends ChangeNotifier {
  PlaybackCoordinator();

  static final PlaybackCoordinator instance = PlaybackCoordinator();

  PlaybackSource? _active;
  PlaybackSource? get active => _active;

  // 由 Provider 装配，避免两者直接互相依赖
  Future<void> Function()? pauseMusic;
  Future<void> Function()? pauseVideo;

  void musicStarted() {
    if (_active == PlaybackSource.music) return;
    _active = PlaybackSource.music;
    AppLog.debug('播放来源切换为音乐，暂停视频', tag: '播放');
    final pause = pauseVideo;
    if (pause != null) unawaited(pause());
    notifyListeners();
  }

  void videoStarted() {
    if (_active == PlaybackSource.video) return;
    _active = PlaybackSource.video;
    AppLog.debug('播放来源切换为视频，暂停音乐', tag: '视频');
    final pause = pauseMusic;
    if (pause != null) unawaited(pause());
    notifyListeners();
  }

  // 音乐队列被清空后，回落到视频来源
  void musicCleared() {
    if (_active != PlaybackSource.music) return;
    _active = null;
    AppLog.debug('音乐队列已清空，释放活跃来源', tag: '播放');
    notifyListeners();
  }

  // 视频播放被关闭后，回落到音乐来源
  void videoCleared() {
    if (_active != PlaybackSource.video) return;
    _active = null;
    AppLog.debug('视频播放已关闭，释放活跃来源', tag: '视频');
    notifyListeners();
  }
}
