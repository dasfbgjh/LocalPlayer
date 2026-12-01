import 'package:flutter/foundation.dart';

// 下载任务状态：排队中 → 下载中 → 完成/失败
enum DownloadStatus { pending, downloading, completed, failed }

// 单个在线音乐下载任务，进度与结果由宿主侧维护，页面只负责提交任务
@immutable
class DownloadTask {
  final String id;
  final String name;
  final String singer;
  final String album;
  final String source;
  final String quality;
  final String url;
  final String lyric;
  final String cover;
  final DownloadStatus status;
  final int received;
  final int total;
  final String? path;
  final String? lyricPath;
  final String? error;
  final DateTime createdAt;

  const DownloadTask({
    required this.id,
    required this.name,
    required this.url,
    this.singer = '',
    this.album = '',
    this.source = '',
    this.quality = '',
    this.lyric = '',
    this.cover = '',
    this.status = DownloadStatus.pending,
    this.received = 0,
    this.total = 0,
    this.path,
    this.lyricPath,
    this.error,
    required this.createdAt,
  });

  bool get isActive =>
      status == DownloadStatus.pending || status == DownloadStatus.downloading;

  bool get isFinished =>
      status == DownloadStatus.completed || status == DownloadStatus.failed;

  double? get progress {
    if (total <= 0) return null;
    return (received / total).clamp(0.0, 1.0);
  }

  DownloadTask copyWith({
    DownloadStatus? status,
    int? received,
    int? total,
    String? path,
    String? lyricPath,
    String? error,
  }) {
    return DownloadTask(
      id: id,
      name: name,
      url: url,
      singer: singer,
      album: album,
      source: source,
      quality: quality,
      lyric: lyric,
      cover: cover,
      status: status ?? this.status,
      received: received ?? this.received,
      total: total ?? this.total,
      path: path ?? this.path,
      lyricPath: lyricPath ?? this.lyricPath,
      error: error ?? this.error,
      createdAt: createdAt,
    );
  }
}
