import 'dart:async';
import 'package:flutter/foundation.dart';
import '../models/song_model.dart';
import '../models/play_mode.dart';
import '../models/lyric_model.dart';
import '../services/audio_player_service.dart';
import '../services/lyric_service.dart';
import '../services/playback_coordinator.dart';
import '../services/recently_played_service.dart';

class PlayerProvider with ChangeNotifier {
  final AudioPlayerService _playerService = AudioPlayerService();
  final LyricService _lyricService = LyricService();

  List<SongModel> _queue = [];
  int _currentIndex = 0;
  SongModel? _currentSong;
  PlayMode _playMode = PlayMode.sequential;
  Duration _position = Duration.zero;
  Duration? _duration;
  bool _isPlaying = false;
  LyricModel? _lyric;
  bool _showLyric = false;
  int _lyricRequestId = 0;
  List<SongModel> _recentSongs = [];

  Timer? _sleepTimer;
  int? _sleepTimerMinutes;
  int _sleepTimerFiredCount = 0;

  StreamSubscription<Duration>? _positionSub;
  StreamSubscription<Duration?>? _durationSub;
  StreamSubscription<bool>? _playingSub;
  StreamSubscription<SongModel>? _songSub;

  List<SongModel> get queue => _queue;
  int get currentIndex => _currentIndex;
  SongModel? get currentSong => _currentSong;
  PlayMode get playMode => _playMode;
  Duration get position => _position;
  Duration? get duration => _duration;
  bool get isPlaying => _isPlaying;
  LyricModel? get lyric => _lyric;
  bool get showLyric => _showLyric;
  List<SongModel> get recentSongs => _recentSongs;
  int? get sleepTimerMinutes => _sleepTimerMinutes;
  int get sleepTimerFiredCount => _sleepTimerFiredCount;

  Future<void> init() async {
    await _playerService.init();

    _playMode = _playerService.playMode;

    // 播放服务可能已从持久化数据恢复队列，这里同步一份给界面
    _queue = List.from(_playerService.queue);
    _currentIndex = _playerService.currentIndex;
    _currentSong = _playerService.currentSong;
    _position = _playerService.position;
    _duration = _playerService.duration;
    if (_currentSong != null) unawaited(_loadLyric());
    unawaited(_loadRecentSongs());
    notifyListeners();

    _positionSub = _playerService.positionStream.listen((pos) {
      _position = pos;
      notifyListeners();
    });

    _durationSub = _playerService.durationStream.listen((dur) {
      _duration = dur;
      notifyListeners();
    });

    _playingSub = _playerService.playingStream.listen((playing) {
      _isPlaying = playing;
      notifyListeners();
    });

    _songSub = _playerService.songStream.listen((_) {
      _syncCurrentSong();
    });
  }

  Future<void> playSongs(List<SongModel> songs, {int startIndex = 0}) async {
    if (songs.isEmpty) return;

    _queue = songs;
    _currentIndex = startIndex;
    _currentSong = songs[startIndex];
    _recordRecent(songs[startIndex]);

    // 音乐开始播放时暂停视频，两者互斥
    PlaybackCoordinator.instance.musicStarted();

    // 先通知界面，让 mini 播放器立刻出现，不必等待音频源加载完成
    notifyListeners();

    await _playerService.setQueue(songs, startIndex: startIndex);
    await _loadLyric();
    notifyListeners();
  }

  Future<void> play() async {
    PlaybackCoordinator.instance.musicStarted();
    await _playerService.play();
  }

  Future<void> pause() async {
    await _playerService.pause();
  }

  Future<void> togglePlayPause() async {
    if (!_isPlaying) {
      PlaybackCoordinator.instance.musicStarted();
    }
    await _playerService.togglePlayPause();
  }

  Future<void> seek(Duration position) async {
    await _playerService.seek(position);
  }

  Future<bool> playNext() async {
    final advanced = await _playerService.playNext();
    if (advanced) {
      PlaybackCoordinator.instance.musicStarted();
    }
    _syncCurrentSong();
    return advanced;
  }

  Future<bool> playPrevious() async {
    final moved = await _playerService.playPrevious();
    if (moved) {
      PlaybackCoordinator.instance.musicStarted();
    }
    _syncCurrentSong();
    return moved;
  }

  Future<void> playAtIndex(int index) async {
    if (index < 0 || index >= _queue.length) return;
    PlaybackCoordinator.instance.musicStarted();
    await _playerService.playAtIndex(index);
    _currentIndex = index;
    _currentSong = _queue[index];
    _recordRecent(_queue[index]);
    notifyListeners();
    await _loadLyric();
  }

  Future<void> setPlayMode(PlayMode mode) async {
    await _playerService.setPlayMode(mode);
    _playMode = mode;
    notifyListeners();
  }

  Future<void> togglePlayMode() async {
    await _playerService.togglePlayMode();
    _playMode = _playerService.playMode;
    notifyListeners();
  }

  Future<void> addToQueue(SongModel song) async {
    await _playerService.addToQueue(song);
    _queue = List.from(_playerService.queue);
    notifyListeners();
  }

  Future<void> addAllToQueue(List<SongModel> songs) async {
    if (songs.isEmpty) return;
    await _playerService.addAllToQueue(songs);
    _queue = List.from(_playerService.queue);
    notifyListeners();
  }

  Future<void> removeFromQueue(int index) async {
    await _playerService.removeFromQueue(index);
    _queue = List.from(_playerService.queue);
    if (_currentIndex >= _queue.length) {
      _currentIndex = _queue.length - 1;
    }
    if (_queue.isNotEmpty && _currentIndex >= 0) {
      _currentSong = _queue[_currentIndex];
    } else {
      _currentSong = null;
    }
    notifyListeners();
  }

  Future<void> clearQueue() async {
    await _playerService.clearQueue();
    _queue = [];
    _currentIndex = 0;
    _currentSong = null;
    _lyric = null;
    PlaybackCoordinator.instance.musicCleared();
    notifyListeners();
  }

  void toggleLyric() {
    _showLyric = !_showLyric;
    notifyListeners();
  }

  void startSleepTimer(int minutes) {
    _sleepTimer?.cancel();
    _sleepTimerMinutes = minutes;
    notifyListeners();

    _sleepTimer = Timer(Duration(minutes: minutes), () async {
      _sleepTimer = null;
      _sleepTimerMinutes = null;
      _sleepTimerFiredCount++;
      await pause();
      notifyListeners();
    });
  }

  void cancelSleepTimer() {
    _sleepTimer?.cancel();
    _sleepTimer = null;
    if (_sleepTimerMinutes == null) return;
    _sleepTimerMinutes = null;
    notifyListeners();
  }

  void _syncCurrentSong() {
    final song = _playerService.currentSong;
    if (song == null) return;
    if (_currentSong?.id == song.id) return;

    _currentSong = song;
    final index = _queue.indexWhere((item) => item.id == song.id);
    _currentIndex = index >= 0 ? index : _playerService.currentIndex;
    _recordRecent(song);
    notifyListeners();
    _loadLyric();
  }

  Future<void> _loadRecentSongs() async {
    final songs = await RecentlyPlayedService.load();
    if (songs.isEmpty) return;
    // 启动后若已先记录过新歌，就不再覆盖内存中的记录
    if (_recentSongs.isNotEmpty) return;
    _recentSongs = songs;
    notifyListeners();
  }

  // 记录到最近播放：重复歌曲提到最前，超出上限时丢弃最早的记录。
  // 这里不通知界面，由调用方统一通知，避免同一次切歌触发多次重建。
  // 每次记录都换一个新列表，页面用 select 订阅该列表时能正确感知变化
  void _recordRecent(SongModel song) {
    if (_recentSongs.isNotEmpty && _recentSongs.first.id == song.id) return;

    final next = List<SongModel>.from(_recentSongs);
    next.removeWhere((item) => item.id == song.id);
    next.insert(0, song);
    if (next.length > RecentlyPlayedService.maxCount) {
      next.removeRange(RecentlyPlayedService.maxCount, next.length);
    }
    _recentSongs = next;
    unawaited(RecentlyPlayedService.save(next));
  }

  Future<void> _loadLyric() async {
    final song = _currentSong;
    final requestId = ++_lyricRequestId;

    if (song == null) {
      if (_lyric != null) {
        _lyric = null;
        notifyListeners();
      }
      return;
    }

    LyricModel? lyric;
    try {
      lyric = await _lyricService.loadLyric(song.path);
    } catch (e) {
      lyric = null;
    }

    if (requestId != _lyricRequestId) return;

    _lyric = lyric;
    notifyListeners();
  }

  int getCurrentLyricIndex() {
    if (_lyric == null) return -1;
    return _lyric!.getCurrentLineIndex(_position);
  }

  @override
  void dispose() {
    _sleepTimer?.cancel();
    _sleepTimer = null;
    _positionSub?.cancel();
    _durationSub?.cancel();
    _playingSub?.cancel();
    _songSub?.cancel();
    _playerService.dispose();
    super.dispose();
  }
}
