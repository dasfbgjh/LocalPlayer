import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:just_audio/just_audio.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/song_model.dart';
import '../models/play_mode.dart';
import 'app_logger.dart';
import 'playback_state_service.dart';

class AudioPlayerService {
  static final AudioPlayerService _instance = AudioPlayerService._internal();

  factory AudioPlayerService() => _instance;

  AudioPlayerService._internal();

  static const MethodChannel _equalizerChannel =
      MethodChannel('com.example.lp/equalizer/methods');

  late final AudioPlayer _player = AudioPlayer();

  final StreamController<SongModel> _songController =
      StreamController<SongModel>.broadcast();

  final Random _random = Random();

  List<SongModel> _queue = [];
  int _currentIndex = 0;
  PlayMode _playMode = PlayMode.sequential;
  bool _isLoadingSource = false;
  // 音频源加载期间被暂停时置位，避免加载完成后自动播放把暂停顶掉
  bool _playSuppressed = false;
  bool _notificationPermissionChecked = false;

  final List<int> _shuffleOrder = [];
  int _shufflePosition = 0;

  bool _equalizerEnabled = false;
  List<double> _equalizerGains = const [0.0, 0.0, 0.0, 0.0, 0.0];

  // 播放现场持久化：定时保存进度，用上次保存值做比对避免无意义的写盘
  static const Duration _stateSaveInterval = Duration(seconds: 5);
  Timer? _stateSaveTimer;
  int _lastSavedSongId = -1;
  int _lastSavedPositionMs = -1;

  AudioPlayer get player => _player;
  List<SongModel> get queue => _queue;
  int get currentIndex => _currentIndex;
  SongModel? get currentSong =>
      _queue.isNotEmpty && _currentIndex < _queue.length
          ? _queue[_currentIndex]
          : null;
  PlayMode get playMode => _playMode;
  bool get isPlaying => _player.playing;
  Duration get position => _player.position;
  Duration? get duration => _player.duration;

  Stream<Duration> get positionStream => _player.positionStream;
  Stream<Duration?> get durationStream => _player.durationStream;
  Stream<bool> get playingStream => _player.playingStream;
  Stream<PlayerState> get playerStateStream => _player.playerStateStream;
  Stream<int?> get currentIndexStream => _player.currentIndexStream;
  Stream<SongModel> get songStream => _songController.stream;
  int? get androidAudioSessionId => _player.androidAudioSessionId;
  Stream<int?> get androidAudioSessionIdStream =>
      _player.androidAudioSessionIdStream;

  bool get _supportsEqualizer =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  StreamSubscription<int?>? _audioSessionSub;
  StreamSubscription<bool>? _playingSub;
  // 已把增益下发给原生效果的音频会话 id，避免同一会话重复创建效果
  int? _equalizerSessionId;

  Future<void> init() async {
    final prefs = await SharedPreferences.getInstance();
    final savedMode = prefs.getInt('playMode') ?? 0;
    _playMode = PlayMode.values[savedMode];
    AppLog.info('音频播放服务初始化，播放模式：${_playMode.displayName}', tag: '播放');

    _player.playerStateStream.listen((state) {
      if (state.processingState == ProcessingState.completed) {
        _onSongComplete();
      }
    });

    // 音频会话建立/变化时才去创建原生效果，并且由原生侧保证
    // "先写增益、再启用"，避免设备默认频段值造成的瞬时大音量
    _audioSessionSub ??= _player.androidAudioSessionIdStream.listen((id) {
      // 换源时会话 id 会先置空、随后又复用同一个值。这里不能跟着销毁原生效果：
      // 音效链一旦被移除再重建，重新挂到音频轨道上时又会出现"音效链音量尚未同步"
      // 的窗口，表现为首次出声开头一瞬间的大音量
      if (id == null) return;
      if (id == _equalizerSessionId) return;
      unawaited(_applyEqualizer(sessionId: id));
    });

    // 部分设备在会话还没有音频轨道时不允许创建音效，
    // 真正开始输出声音后再补一次下发，避免均衡器悄悄失效
    _playingSub ??= _player.playingStream.listen((playing) {
      if (!playing) return;
      final id = _player.androidAudioSessionId;
      if (id == null || id <= 0 || id == _equalizerSessionId) return;
      unawaited(_applyEqualizer(sessionId: id));
    });

    // 会话可能在监听建立之前就已经创建，这里补一次下发
    final existingSessionId = _player.androidAudioSessionId;
    if (existingSessionId != null &&
        existingSessionId > 0 &&
        existingSessionId != _equalizerSessionId) {
      unawaited(_applyEqualizer(sessionId: existingSessionId));
    }

    await _restorePlaybackState();
    _startStateSaver();
  }

  // 恢复上次的队列与曲目，只准备音频源并定位，不自动播放
  Future<void> _restorePlaybackState() async {
    final snapshot = await PlaybackStateService.load();
    if (snapshot == null) {
      AppLog.debug('没有可恢复的播放现场', tag: '播放');
      return;
    }

    final songs = snapshot.songs;
    var index = snapshot.index;
    if (index < 0 || index >= songs.length) index = 0;

    // 队列顺序可能变过，优先按上次播放的歌曲 id 定位
    final byId = songs.indexWhere((song) => song.id == snapshot.songId);
    if (byId >= 0) index = byId;

    _queue = songs;
    _currentIndex = index;
    if (_playMode == PlayMode.shuffle) {
      _rebuildShuffleOrder(startIndex: index);
    }

    final song = _queue[index];
    _songController.add(song);

    _isLoadingSource = true;
    try {
      await _player.setAudioSource(_buildAudioSource(song));
      final duration = _player.duration;
      var position = Duration(milliseconds: snapshot.positionMs);
      if (position < Duration.zero) position = Duration.zero;
      // 文件被替换成更短的版本时，避免恢复到超出结尾的位置
      if (duration != null && position > duration) position = duration;
      await _player.seek(position);
      AppLog.info(
        '恢复上次播放：${song.title}，位置 ${position.inSeconds}s',
        tag: '播放',
      );
    } catch (e, s) {
      // 文件可能已被删除，保留队列但把进度归零
      AppLog.warn('恢复上次播放失败，进度归零：${song.title}',
          tag: '播放', error: e, stackTrace: s);
      _lastSavedSongId = -1;
      _lastSavedPositionMs = -1;
      unawaited(PlaybackStateService.saveProgress(
        songId: song.id,
        index: index,
        positionMs: 0,
      ));
    } finally {
      _isLoadingSource = false;
    }
  }

  void _startStateSaver() {
    _stateSaveTimer ??= Timer.periodic(
      _stateSaveInterval,
      (_) => _persistProgress(),
    );
  }

  void _persistProgress({bool force = false}) {
    final song = currentSong;
    if (song == null || _queue.isEmpty) return;

    final positionMs = _player.position.inMilliseconds;
    // 暂停时位置不变，跳过重复写盘；切歌或手动保存时强制写入
    if (!force &&
        song.id == _lastSavedSongId &&
        (positionMs - _lastSavedPositionMs).abs() < 1000) {
      return;
    }

    _lastSavedSongId = song.id;
    _lastSavedPositionMs = positionMs;
    unawaited(PlaybackStateService.saveProgress(
      songId: song.id,
      index: _currentIndex,
      positionMs: positionMs,
    ));
  }

  Future<void> updateEqualizer({
    required bool enabled,
    required List<double> gains,
  }) async {
    _equalizerEnabled = enabled;
    _equalizerGains = List<double>.from(gains);
    await _applyEqualizer();
  }

  Future<void> _applyEqualizer({int? sessionId}) async {
    if (!_supportsEqualizer) return;
    final id = sessionId ?? _player.androidAudioSessionId ?? 0;
    // 音频会话还没建立，等 androidAudioSessionIdStream 通知后再下发
    if (id <= 0) return;

    try {
      // 各频段增益与启用状态一起交给原生侧处理：
      // 原生会先写入增益再启用效果，因此不会出现设备默认频段值（部分 ROM
      // 是带增益的厂商预设）被启用一瞬间放大的"首播大音量"问题。
      // prime 表示当前还没出声，让原生用一条静音音轨先把音效链挂到会话上预热，
      // 这样真正播放的第一帧就是同步好音量的状态
      final applied = await _equalizerChannel.invokeMethod<bool>(
        'setEqualizer',
        {
          'sessionId': id,
          'enabled': _equalizerEnabled,
          'gains': _equalizerGains,
          'prime': !_player.playing,
        },
      );
      if (applied == true) {
        _equalizerSessionId = id;
        AppLog.debug('均衡器已下发：会话 $id，启用=$_equalizerEnabled', tag: '均衡器');
      }
    } catch (e, s) {
      // Equalizer is unavailable on this platform or device.
      AppLog.warn('均衡器下发失败：会话 $id', tag: '均衡器', error: e, stackTrace: s);
    }
  }

  Future<void> _clearNativeEqualizer() async {
    if (!_supportsEqualizer) return;
    _equalizerSessionId = null;
    try {
      await _equalizerChannel.invokeMethod<bool>('clearEqualizer');
    } catch (e) {
      // Equalizer is unavailable on this platform or device.
      AppLog.debug('清除原生均衡器失败：$e', tag: '均衡器');
    }
  }

  Future<void> setQueue(List<SongModel> songs, {int startIndex = 0}) async {
    _queue = songs;
    _currentIndex = startIndex;
    if (songs.isEmpty) {
      AppLog.debug('设置播放队列为空', tag: '播放');
      return;
    }
    AppLog.info(
      '设置播放队列：共 ${songs.length} 首，从 ${songs[startIndex].title} 开始',
      tag: '播放',
    );

    _ensureNotificationPermission();

    if (_playMode == PlayMode.shuffle) {
      _rebuildShuffleOrder(startIndex: startIndex);
    }

    unawaited(PlaybackStateService.saveQueue(songs, startIndex));
    await _loadAndPlay(songs[startIndex]);
  }

  void _ensureNotificationPermission() {
    if (_notificationPermissionChecked) return;
    _notificationPermissionChecked = true;
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;
    unawaited(Permission.notification.request());
  }

  Future<void> _loadAndPlay(SongModel song) async {
    _playSuppressed = false;
    _songController.add(song);
    _isLoadingSource = true;
    AppLog.info('开始加载音频：${song.title}', tag: '播放');
    try {
      await _player.setAudioSource(_buildAudioSource(song));
      // 新曲目从 0 开始，直接写 0 而不是读 position，避免读到上一首的残留位置
      _lastSavedSongId = song.id;
      _lastSavedPositionMs = 0;
      unawaited(PlaybackStateService.saveProgress(
        songId: song.id,
        index: _currentIndex,
        positionMs: 0,
      ));
      if (!_playSuppressed) unawaited(_player.play());
      AppLog.debug('音频加载完成：${song.title}', tag: '播放');
    } catch (e, s) {
      // Handle error silently
      AppLog.error('音频加载失败：${song.title}（${song.path}）',
          tag: '播放', error: e, stackTrace: s);
    } finally {
      _isLoadingSource = false;
    }
  }

  AudioSource _buildAudioSource(SongModel song) {
    final uri = song.path.startsWith('content://')
        ? Uri.parse(song.path)
        : Uri.file(song.path);
    return AudioSource.uri(uri);
  }

  Future<void> play() async {
    _playSuppressed = false;
    AppLog.debug('继续播放：${currentSong?.title}', tag: '播放');
    await _player.play();
  }

  Future<void> pause() async {
    _playSuppressed = true;
    AppLog.debug('暂停播放：${currentSong?.title}', tag: '播放');
    await _player.pause();
    // 暂停是强杀前最常见的停留点，立即落盘一次
    _persistProgress(force: true);
  }

  Future<void> togglePlayPause() async {
    if (_player.playing) {
      await pause();
    } else {
      await play();
    }
  }

  Future<void> seek(Duration position) async {
    AppLog.debug('跳转进度：${position.inSeconds}s', tag: '播放');
    await _player.seek(position);
  }

  Future<bool> playNext() async {
    if (_queue.isEmpty) return false;

    switch (_playMode) {
      case PlayMode.repeatOne:
      case PlayMode.loop:
        // 单曲循环只约束"自动播完"的行为，手动下一曲按列表循环处理，
        // 否则按键会变成把当前歌曲从头重播，用户无法切到下一首
        _currentIndex = (_currentIndex + 1) % _queue.length;
        AppLog.debug('下一首：${_queue[_currentIndex].title}', tag: '播放');
        await _loadAndPlay(_queue[_currentIndex]);
        return true;
      case PlayMode.shuffle:
        _advanceShuffle();
        AppLog.debug('下一首（随机）：${_queue[_currentIndex].title}', tag: '播放');
        await _loadAndPlay(_queue[_currentIndex]);
        return true;
      case PlayMode.sequential:
        if (_currentIndex + 1 < _queue.length) {
          _currentIndex += 1;
          AppLog.debug('下一首：${_queue[_currentIndex].title}', tag: '播放');
          await _loadAndPlay(_queue[_currentIndex]);
          return true;
        }
        AppLog.debug('已到列表末尾，停止播放', tag: '播放');
        await _player.pause();
        return false;
    }
  }

  Future<bool> playPrevious() async {
    if (_queue.isEmpty) return false;

    if (_player.position.inSeconds > 3) {
      AppLog.debug('从头播放当前歌曲：${currentSong?.title}', tag: '播放');
      await _player.seek(Duration.zero);
      return true;
    }

    switch (_playMode) {
      case PlayMode.shuffle:
        if (_shuffleOrder.length != _queue.length) {
          _rebuildShuffleOrder(startIndex: _currentIndex);
        }
        _shufflePosition = _shufflePosition > 0
            ? _shufflePosition - 1
            : _shuffleOrder.length - 1;
        _currentIndex = _shuffleOrder[_shufflePosition];
        AppLog.debug('上一首（随机）：${_queue[_currentIndex].title}', tag: '播放');
        await _loadAndPlay(_queue[_currentIndex]);
        return true;
      case PlayMode.sequential:
        if (_currentIndex > 0) {
          _currentIndex -= 1;
          AppLog.debug('上一首：${_queue[_currentIndex].title}', tag: '播放');
          await _loadAndPlay(_queue[_currentIndex]);
          return true;
        }
        AppLog.debug('已到列表开头，从头播放', tag: '播放');
        await _player.seek(Duration.zero);
        return false;
      case PlayMode.loop:
      case PlayMode.repeatOne:
        _currentIndex = (_currentIndex - 1 + _queue.length) % _queue.length;
        AppLog.debug('上一首：${_queue[_currentIndex].title}', tag: '播放');
        await _loadAndPlay(_queue[_currentIndex]);
        return true;
    }
  }

  Future<void> playAtIndex(int index) async {
    if (index < 0 || index >= _queue.length) return;
    AppLog.info('播放指定曲目：${_queue[index].title}（第 ${index + 1} 首）', tag: '播放');

    _currentIndex = index;
    if (_playMode == PlayMode.shuffle) {
      if (_shuffleOrder.length != _queue.length) {
        _rebuildShuffleOrder(startIndex: index);
      } else {
        final position = _shuffleOrder.indexOf(index);
        if (position >= 0) {
          _shufflePosition = position;
        } else {
          _rebuildShuffleOrder(startIndex: index);
        }
      }
    }
    await _loadAndPlay(_queue[index]);
  }

  Future<void> setPlayMode(PlayMode mode) async {
    _playMode = mode;
    AppLog.info('播放模式切换为：${mode.displayName}', tag: '播放');
    if (mode == PlayMode.shuffle) {
      _rebuildShuffleOrder(startIndex: _currentIndex);
    }
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt('playMode', mode.index);
  }

  Future<void> togglePlayMode() async {
    await setPlayMode(_playMode.next);
  }

  void _onSongComplete() {
    if (_isLoadingSource) return;
    AppLog.debug('当前曲目播放结束：${currentSong?.title}', tag: '播放');
    if (_playMode == PlayMode.repeatOne) {
      AppLog.debug('单曲循环，重新播放', tag: '播放');
      _player.seek(Duration.zero);
      _player.play();
    } else {
      unawaited(playNext());
    }
  }

  void _rebuildShuffleOrder({int? startIndex}) {
    final order = List<int>.generate(_queue.length, (i) => i)..shuffle(_random);

    if (startIndex != null && startIndex >= 0 && startIndex < _queue.length) {
      order
        ..remove(startIndex)
        ..insert(0, startIndex);
    }

    _shuffleOrder
      ..clear()
      ..addAll(order);
    _shufflePosition = 0;
  }

  void _advanceShuffle() {
    if (_shuffleOrder.length != _queue.length) {
      _rebuildShuffleOrder(startIndex: _currentIndex);
    }

    if (_shufflePosition + 1 < _shuffleOrder.length) {
      _shufflePosition += 1;
    } else {
      _rebuildShuffleOrder();
      if (_shuffleOrder.length > 1 && _shuffleOrder.first == _currentIndex) {
        final first = _shuffleOrder[0];
        _shuffleOrder[0] = _shuffleOrder[1];
        _shuffleOrder[1] = first;
      }
    }

    _currentIndex = _shuffleOrder[_shufflePosition];
  }

  Future<void> addToQueue(SongModel song) async {
    _queue.add(song);
    AppLog.debug('加入播放队列：${song.title}', tag: '播放');
    unawaited(PlaybackStateService.saveQueue(_queue, _currentIndex));
  }

  // 批量入队只写一次持久化，避免多选时逐首落盘
  Future<void> addAllToQueue(List<SongModel> songs) async {
    if (songs.isEmpty) return;
    _queue.addAll(songs);
    AppLog.debug('批量加入播放队列：${songs.length} 首', tag: '播放');
    unawaited(PlaybackStateService.saveQueue(_queue, _currentIndex));
  }

  Future<void> removeFromQueue(int index) async {
    if (index < 0 || index >= _queue.length) return;
    AppLog.debug('移出播放队列：${_queue[index].title}', tag: '播放');
    _queue.removeAt(index);
    if (index < _currentIndex) {
      _currentIndex--;
    } else if (index == _currentIndex && _queue.isNotEmpty) {
      if (_currentIndex >= _queue.length) {
        _currentIndex = _queue.length - 1;
      }
    }
    if (_playMode == PlayMode.shuffle) {
      _rebuildShuffleOrder(startIndex: _currentIndex);
    }
    unawaited(PlaybackStateService.saveQueue(_queue, _currentIndex));
  }

  Future<void> clearQueue() async {
    AppLog.info('清空播放队列', tag: '播放');
    await _player.stop();
    _queue.clear();
    _currentIndex = 0;
    _shuffleOrder.clear();
    _shufflePosition = 0;
    _lastSavedSongId = -1;
    _lastSavedPositionMs = -1;
    unawaited(PlaybackStateService.clear());
  }

  void dispose() {
    AppLog.debug('释放音频播放服务', tag: '播放');
    _stateSaveTimer?.cancel();
    _stateSaveTimer = null;
    _audioSessionSub?.cancel();
    _audioSessionSub = null;
    _playingSub?.cancel();
    _playingSub = null;
    unawaited(_clearNativeEqualizer());
    _songController.close();
    _player.dispose();
  }
}
