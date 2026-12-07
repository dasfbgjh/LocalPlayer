import 'dart:async';
import 'dart:io';

import 'package:audio_service/audio_service.dart';
import 'package:just_audio/just_audio.dart';
import 'package:path_provider/path_provider.dart';

import '../models/song_model.dart';
import 'app_logger.dart';
import 'audio_player_service.dart';
import 'media_metadata_service.dart';
import 'playback_coordinator.dart';

// 系统媒体控制（通知栏 / 锁屏 / 蓝牙）与本地播放器之间的桥接。
// 播放状态由 just_audio 推送，上一首/下一首交给播放服务按播放模式处理。
class LpAudioHandler extends BaseAudioHandler {
  LpAudioHandler(this._service) {
    _service.player.playbackEventStream.listen(
      (_) => _broadcastState(),
      onError: (Object error, StackTrace stackTrace) {},
    );
    _service.player.playerStateStream.listen((_) => _broadcastState());
    _service.songStream.listen(_onSongChanged);
  }

  final AudioPlayerService _service;

  AudioPlayer get _player => _service.player;

  final Map<String, Uri?> _artUriCache = {};
  int _artRequestId = 0;

  @override
  Future<void> play() async {
    AppLog.info('系统媒体控制：播放', tag: '播放');
    PlaybackCoordinator.instance.musicStarted();
    unawaited(_service.play());
    _broadcastState();
  }

  @override
  Future<void> pause() async {
    AppLog.info('系统媒体控制：暂停', tag: '播放');
    await _service.pause();
    _broadcastState();
  }

  @override
  Future<void> seek(Duration position) => _service.seek(position);

  @override
  Future<void> skipToNext() async {
    AppLog.info('系统媒体控制：下一首', tag: '播放');
    PlaybackCoordinator.instance.musicStarted();
    await _service.playNext();
    _broadcastState();
  }

  @override
  Future<void> skipToPrevious() async {
    AppLog.info('系统媒体控制：上一首', tag: '播放');
    PlaybackCoordinator.instance.musicStarted();
    await _service.playPrevious();
    _broadcastState();
  }

  @override
  Future<void> stop() async {
    AppLog.info('系统媒体控制：停止', tag: '播放');
    try {
      await _player.stop();
    } catch (e) {
      // 未加载音频源时停止会抛异常，忽略即可
      AppLog.debug('停止时未加载音频源：$e', tag: '播放');
    }
    await super.stop();
  }

  Future<void> _onSongChanged(SongModel song) async {
    final requestId = ++_artRequestId;
    mediaItem.add(_buildMediaItem(song, _artUriCache[song.path]));
    _broadcastState();

    if (_artUriCache.containsKey(song.path)) return;

    final artUri = await _resolveArtUri(song);
    _artUriCache[song.path] = artUri;
    if (requestId != _artRequestId || artUri == null) return;
    mediaItem.add(_buildMediaItem(song, artUri));
  }

  MediaItem _buildMediaItem(SongModel song, Uri? artUri) {
    return MediaItem(
      id: song.path,
      title: song.title,
      artist: song.artist,
      album: song.album,
      duration:
          song.duration > 0 ? Duration(milliseconds: song.duration) : null,
      artUri: artUri,
    );
  }

  // 通知栏封面需要文件路径，先把内嵌封面写进缓存目录再交给系统
  Future<Uri?> _resolveArtUri(SongModel song) async {
    try {
      final bytes =
          await MediaMetadataService.loadArtwork(song.path, size: 512);
      if (bytes == null || bytes.isEmpty) return null;

      final tempDir = await getTemporaryDirectory();
      final artDir = Directory('${tempDir.path}/notification_art');
      if (!await artDir.exists()) {
        await artDir.create(recursive: true);
      }

      final file = File('${artDir.path}/${song.id}.jpg');
      await file.writeAsBytes(bytes, flush: false);
      return Uri.file(file.path);
    } catch (e, s) {
      AppLog.warn('通知栏封面写入失败：${song.title}',
          tag: '封面', error: e, stackTrace: s);
      return null;
    }
  }

  void _broadcastState() {
    final playing = _player.playing;
    playbackState.add(PlaybackState(
      controls: [
        MediaControl.skipToPrevious,
        playing ? MediaControl.pause : MediaControl.play,
        MediaControl.skipToNext,
      ],
      androidCompactActionIndices: const [0, 1, 2],
      systemActions: const {MediaAction.seek},
      processingState: _mapProcessingState(_player.processingState),
      playing: playing,
      updatePosition: _player.position,
      bufferedPosition: _player.bufferedPosition,
      speed: _player.speed,
    ));
  }

  AudioProcessingState _mapProcessingState(ProcessingState state) {
    switch (state) {
      case ProcessingState.idle:
        return AudioProcessingState.idle;
      case ProcessingState.loading:
        return AudioProcessingState.loading;
      case ProcessingState.buffering:
        return AudioProcessingState.buffering;
      case ProcessingState.ready:
        return AudioProcessingState.ready;
      case ProcessingState.completed:
        return AudioProcessingState.completed;
    }
  }
}
