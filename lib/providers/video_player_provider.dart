import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:video_player/video_player.dart';

import '../models/video_model.dart';
import '../services/playback_coordinator.dart';

// 全局视频播放器：退出播放页后继续播放，并供底部 mini 播放器复用
class VideoPlayerProvider extends ChangeNotifier {
  VideoPlayerController? _controller;
  VideoModel? _current;
  List<VideoModel> _playlist = const [];
  bool _initialized = false;
  bool _playing = false;
  String? _error;
  double _speed = 1.0;
  int _loadToken = 0;
  // 新视频加载期间忽略控制器状态回调，避免播放按钮在初始化过程中反复切换
  bool _loading = false;

  VideoPlayerController? get controller => _controller;
  VideoModel? get currentVideo => _current;
  List<VideoModel> get playlist => _playlist;
  bool get isInitialized => _initialized;
  bool get isPlaying => _playing;
  String? get error => _error;
  double get speed => _speed;

  Duration get position => _controller?.value.position ?? Duration.zero;
  Duration get duration => _controller?.value.duration ?? Duration.zero;

  double get aspectRatio {
    final ratio = _controller?.value.aspectRatio ?? 0;
    return ratio > 0 ? ratio : 16 / 9;
  }

  int get currentIndex {
    final current = _current;
    if (current == null) return -1;
    return _playlist.indexWhere((item) => item.path == current.path);
  }

  bool get hasPrevious => currentIndex > 0;

  bool get hasNext {
    final index = currentIndex;
    return index >= 0 && index + 1 < _playlist.length;
  }

  Future<void> open(VideoModel video, {List<VideoModel>? playlist}) async {
    _playlist = (playlist != null && playlist.isNotEmpty)
        ? List<VideoModel>.from(playlist)
        : <VideoModel>[video];

    final token = ++_loadToken;
    _loading = true;

    final previous = _controller;
    // 切换视频时保留旧控制器，避免 mini 播放器因控制器为空瞬间塌陷而闪烁
    _initialized = false;
    // 首次打开才重置播放状态，切换视频时沿用上一次状态，按钮不闪
    if (previous == null) _playing = false;
    _error = null;
    _current = video;

    // 视频开始播放前先暂停音乐，两者互斥
    PlaybackCoordinator.instance.videoStarted();
    notifyListeners();

    if (token != _loadToken) return;

    final controller = video.path.startsWith('content://')
        ? VideoPlayerController.contentUri(Uri.parse(video.path))
        : VideoPlayerController.file(File(video.path));
    controller.addListener(_onControllerChanged);
    _controller = controller;
    notifyListeners();

    // 新控制器就位后再释放旧控制器，保证画面与 mini 播放器始终有内容
    if (previous != null) {
      previous.removeListener(_onControllerChanged);
      unawaited(previous.dispose());
    }

    try {
      await controller.initialize();
      if (token != _loadToken) return;
      await controller.setPlaybackSpeed(_speed);
      await controller.play();
      if (token != _loadToken) return;
      _loading = false;
      _initialized = true;
      _playing = true;
      notifyListeners();
    } catch (_) {
      if (token != _loadToken) return;
      _loading = false;
      _error = '无法播放该视频';
      _initialized = false;
      _playing = false;
      notifyListeners();
    }
  }

  Future<void> play() async {
    final controller = _controller;
    if (controller == null) return;
    PlaybackCoordinator.instance.videoStarted();
    await controller.play();
  }

  Future<void> pause() async {
    await _controller?.pause();
  }

  Future<void> togglePlayPause() async {
    final controller = _controller;
    if (controller == null) return;
    if (controller.value.isPlaying) {
      await pause();
    } else {
      await play();
    }
  }

  Future<void> seek(Duration position) async {
    await _controller?.seekTo(position);
  }

  // 后退播放：向前回退固定时长，不会越过视频开头
  Future<void> rewind([Duration step = const Duration(seconds: 10)]) async {
    final controller = _controller;
    if (controller == null) return;
    final target = controller.value.position - step;
    await controller.seekTo(target.isNegative ? Duration.zero : target);
  }

  Future<void> setSpeed(double speed) async {
    if (_speed == speed) return;
    _speed = speed;
    notifyListeners();
    await _controller?.setPlaybackSpeed(speed);
  }

  Future<bool> playNext() async {
    final index = currentIndex;
    if (index < 0 || index + 1 >= _playlist.length) return false;
    await open(_playlist[index + 1], playlist: _playlist);
    return true;
  }

  Future<bool> playPrevious() async {
    final index = currentIndex;
    if (index <= 0) return false;
    await open(_playlist[index - 1], playlist: _playlist);
    return true;
  }

  // 关闭视频播放：释放播放器并让 mini 播放器回到音乐来源
  Future<void> close() async {
    _loadToken++;
    _loading = false;
    final controller = _controller;
    _controller = null;
    _initialized = false;
    _playing = false;
    _error = null;
    _current = null;
    _playlist = const [];
    PlaybackCoordinator.instance.videoCleared();
    notifyListeners();

    if (controller != null) {
      controller.removeListener(_onControllerChanged);
      await controller.pause();
      await controller.dispose();
    }
  }

  void _onControllerChanged() {
    final controller = _controller;
    if (controller == null) return;
    // 加载新视频期间忽略状态回调，最终状态在 open() 中统一刷新
    if (_loading) return;

    final value = controller.value;
    var changed = false;

    if (_playing != value.isPlaying) {
      _playing = value.isPlaying;
      changed = true;
    }
    if (_initialized != value.isInitialized) {
      _initialized = value.isInitialized;
      changed = true;
    }
    if (value.hasError && _error == null) {
      _error = '无法播放该视频';
      changed = true;
    }

    if (changed) notifyListeners();
  }

  @override
  void dispose() {
    _loadToken++;
    final controller = _controller;
    _controller = null;
    if (controller != null) {
      controller.removeListener(_onControllerChanged);
      unawaited(controller.dispose());
    }
    super.dispose();
  }
}
