import 'dart:async';

import 'package:flutter/services.dart';

class AudioMetadata {
  final String title;
  final String artist;
  final String album;
  final int duration;
  // 原生读取的码率（bps）与采样率（Hz），桌面端无实现时为 0
  final int bitrate;
  final int sampleRate;

  const AudioMetadata({
    this.title = '',
    this.artist = '',
    this.album = '',
    this.duration = 0,
    this.bitrate = 0,
    this.sampleRate = 0,
  });

  bool get hasAudioInfo => bitrate > 0 || sampleRate > 0;

  static const AudioMetadata empty = AudioMetadata();
}

class VideoMetadata {
  final int duration;
  final int width;
  final int height;

  const VideoMetadata({
    this.duration = 0,
    this.width = 0,
    this.height = 0,
  });

  static const VideoMetadata empty = VideoMetadata();
}

class ImageMetadata {
  final int width;
  final int height;

  const ImageMetadata({
    this.width = 0,
    this.height = 0,
  });

  static const ImageMetadata empty = ImageMetadata();
}

class MediaMetadataService {
  static const MethodChannel _channel =
      MethodChannel('com.example.lp/media/methods');

  static const int _maxConcurrent = 4;
  static const int _maxArtworkEntries = 240;

  static int _active = 0;
  static final List<Completer<void>> _waiters = [];

  static final Map<String, AudioMetadata> _audioCache = {};
  static final Map<String, Future<AudioMetadata>> _audioPending = {};

  static final Map<String, VideoMetadata> _videoCache = {};
  static final Map<String, Future<VideoMetadata>> _videoPending = {};

  static final Map<String, ImageMetadata> _imageCache = {};
  static final Map<String, Future<ImageMetadata>> _imagePending = {};

  static final Map<String, Uint8List?> _artworkCache = {};
  static final Map<String, Future<Uint8List?>> _artworkPending = {};

  static Future<AudioMetadata> loadAudio(String path) {
    final cached = _audioCache[path];
    if (cached != null) return Future.value(cached);

    final pending = _audioPending[path];
    if (pending != null) return pending;

    final future = _guard(() => _fetchAudio(path));
    _audioPending[path] = future;
    return future;
  }

  static Future<VideoMetadata> loadVideo(String path) {
    final cached = _videoCache[path];
    if (cached != null) return Future.value(cached);

    final pending = _videoPending[path];
    if (pending != null) return pending;

    final future = _guard(() => _fetchVideo(path));
    _videoPending[path] = future;
    return future;
  }

  static Future<ImageMetadata> loadImage(String path) {
    final cached = _imageCache[path];
    if (cached != null) return Future.value(cached);

    final pending = _imagePending[path];
    if (pending != null) return pending;

    final future = _guard(() => _fetchImage(path));
    _imagePending[path] = future;
    return future;
  }

  static Future<Uint8List?> loadArtwork(String path, {int size = 320}) {
    final bucket = _artworkBucket(size);
    final key = '$path|$bucket';

    if (_artworkCache.containsKey(key)) {
      return Future.value(_artworkCache[key]);
    }

    final pending = _artworkPending[key];
    if (pending != null) return pending;

    final future = _guard(() => _fetchArtwork(path, key, bucket));
    _artworkPending[key] = future;
    return future;
  }

  static int _artworkBucket(int size) {
    if (size <= 64) return 64;
    if (size <= 128) return 128;
    if (size <= 256) return 256;
    return 512;
  }

  static Future<AudioMetadata> _fetchAudio(String path) async {
    try {
      final raw = await _channel.invokeMethod<Map<dynamic, dynamic>>(
        'audioMetadata',
        {'path': path},
      );
      if (raw == null) return AudioMetadata.empty;

      final metadata = AudioMetadata(
        title: (raw['title'] as String?)?.trim() ?? '',
        artist: (raw['artist'] as String?)?.trim() ?? '',
        album: (raw['album'] as String?)?.trim() ?? '',
        duration: (raw['duration'] as num?)?.toInt() ?? 0,
        bitrate: (raw['bitrate'] as num?)?.toInt() ?? 0,
        sampleRate: (raw['sampleRate'] as num?)?.toInt() ?? 0,
      );
      _audioCache[path] = metadata;
      return metadata;
    } on PlatformException {
      return AudioMetadata.empty;
    } on MissingPluginException {
      return AudioMetadata.empty;
    } finally {
      _audioPending.remove(path);
    }
  }

  static Future<VideoMetadata> _fetchVideo(String path) async {
    try {
      final raw = await _channel.invokeMethod<Map<dynamic, dynamic>>(
        'videoMetadata',
        {'path': path},
      );
      if (raw == null) return VideoMetadata.empty;

      final metadata = VideoMetadata(
        duration: (raw['duration'] as num?)?.toInt() ?? 0,
        width: (raw['width'] as num?)?.toInt() ?? 0,
        height: (raw['height'] as num?)?.toInt() ?? 0,
      );
      _videoCache[path] = metadata;
      return metadata;
    } on PlatformException {
      return VideoMetadata.empty;
    } on MissingPluginException {
      return VideoMetadata.empty;
    } finally {
      _videoPending.remove(path);
    }
  }

  static Future<ImageMetadata> _fetchImage(String path) async {
    try {
      final raw = await _channel.invokeMethod<Map<dynamic, dynamic>>(
        'imageSize',
        {'path': path},
      );
      if (raw == null) return ImageMetadata.empty;

      final metadata = ImageMetadata(
        width: (raw['width'] as num?)?.toInt() ?? 0,
        height: (raw['height'] as num?)?.toInt() ?? 0,
      );
      _imageCache[path] = metadata;
      return metadata;
    } on PlatformException {
      return ImageMetadata.empty;
    } on MissingPluginException {
      return ImageMetadata.empty;
    } finally {
      _imagePending.remove(path);
    }
  }

  static Future<Uint8List?> _fetchArtwork(
    String path,
    String cacheKey,
    int size,
  ) async {
    try {
      final bytes = await _channel.invokeMethod<Uint8List>(
        'audioArtwork',
        {'path': path, 'size': size},
      );
      if (_artworkCache.length >= _maxArtworkEntries &&
          !_artworkCache.containsKey(cacheKey)) {
        _artworkCache.remove(_artworkCache.keys.first);
      }
      _artworkCache[cacheKey] = bytes;
      return bytes;
    } on PlatformException {
      return null;
    } on MissingPluginException {
      return null;
    } finally {
      _artworkPending.remove(cacheKey);
    }
  }

  static Future<T> _guard<T>(Future<T> Function() task) async {
    if (_active >= _maxConcurrent) {
      final completer = Completer<void>();
      _waiters.add(completer);
      await completer.future;
    }

    _active++;
    try {
      return await task();
    } finally {
      _active--;
      if (_waiters.isNotEmpty) {
        _waiters.removeAt(0).complete();
      }
    }
  }
}
