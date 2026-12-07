import 'dart:async';

import 'package:flutter/foundation.dart';

import '../models/download_task.dart';
import 'app_logger.dart';
import 'music_download_service.dart';

// 全局下载任务表：页面提交任务后由宿主侧统一排队、下载、记录结果
class MusicDownloadManager extends ChangeNotifier {
  MusicDownloadManager._();

  static final MusicDownloadManager instance = MusicDownloadManager._();

  // 同时下载数，避免多任务抢带宽把进度拖成龟速
  static const int _maxConcurrent = 2;

  final List<DownloadTask> _tasks = <DownloadTask>[];
  final List<DownloadTask> _queue = <DownloadTask>[];
  int _active = 0;
  int _seq = 0;

  // 新的排在前面，符合下载列表从新到旧的浏览习惯
  List<DownloadTask> get tasks =>
      List<DownloadTask>.unmodifiable(_tasks.reversed);

  int get activeCount => _tasks.where((task) => task.isActive).length;

  bool get hasFinished => _tasks.any((task) => task.isFinished);

  DownloadTask enqueue({
    required String url,
    required String name,
    String singer = '',
    String album = '',
    String source = '',
    String quality = '',
    String lyric = '',
    String cover = '',
  }) {
    final task = DownloadTask(
      id: _nextId(),
      name: name,
      url: url,
      singer: singer,
      album: album,
      source: source,
      quality: quality,
      lyric: lyric,
      cover: cover,
      createdAt: DateTime.now(),
    );
    _tasks.add(task);
    _queue.add(task);
    AppLog.info('加入下载队列：${task.name}（来源 ${task.source}，队列 ${_queue.length}）',
        tag: '下载');
    notifyListeners();
    _pump();
    return task;
  }

  // 取播放地址失败时也记一条任务，让失败原因出现在下载列表里
  DownloadTask addFailure({
    required String error,
    required String name,
    String singer = '',
    String album = '',
    String source = '',
    String quality = '',
  }) {
    final task = DownloadTask(
      id: _nextId(),
      name: name,
      url: '',
      singer: singer,
      album: album,
      source: source,
      quality: quality,
      status: DownloadStatus.failed,
      error: error,
      createdAt: DateTime.now(),
    );
    _tasks.add(task);
    AppLog.warn('下载任务创建失败：${task.name}，原因：$error', tag: '下载');
    notifyListeners();
    return task;
  }

  void clearFinished() {
    final before = _tasks.length;
    _tasks.removeWhere((task) => task.isFinished);
    if (_tasks.length != before) {
      AppLog.debug('清理已结束的下载任务：${before - _tasks.length} 条', tag: '下载');
      notifyListeners();
    }
  }

  String _nextId() {
    _seq += 1;
    return 'dl-$_seq';
  }

  void _pump() {
    while (_active < _maxConcurrent && _queue.isNotEmpty) {
      final task = _queue.removeAt(0);
      _active += 1;
      unawaited(_run(task));
    }
  }

  Future<void> _run(DownloadTask task) async {
    _update(task.id, status: DownloadStatus.downloading);
    AppLog.info('开始下载：${task.name}', tag: '下载');

    try {
      final result = await MusicDownloadService.download(
        url: task.url,
        name: task.name,
        singer: task.singer,
        album: task.album,
        lyric: task.lyric,
        cover: task.cover,
        referer: MusicDownloadService.refererFor(task.source),
        onProgress: (received, total) =>
            _update(task.id, received: received, total: total),
      );

      if (result.error != null) {
        _update(task.id, status: DownloadStatus.failed, error: result.error);
        AppLog.warn('下载失败：${task.name}，原因：${result.error}', tag: '下载');
      } else {
        _update(
          task.id,
          status: DownloadStatus.completed,
          path: result.path,
          lyricPath: result.lyricPath,
        );
        AppLog.info('下载完成：${task.name} -> ${result.path}', tag: '下载');
      }
    } catch (e, s) {
      // 兜底：异常也要落成失败态，避免任务永远停在下载中
      _update(task.id, status: DownloadStatus.failed, error: e.toString());
      AppLog.error('下载异常：${task.name}', tag: '下载', error: e, stackTrace: s);
    } finally {
      _active -= 1;
      _pump();
    }
  }

  void _update(
    String id, {
    DownloadStatus? status,
    int? received,
    int? total,
    String? path,
    String? lyricPath,
    String? error,
  }) {
    final index = _tasks.indexWhere((task) => task.id == id);
    if (index < 0) return;
    _tasks[index] = _tasks[index].copyWith(
      status: status,
      received: received,
      total: total,
      path: path,
      lyricPath: lyricPath,
      error: error,
    );
    notifyListeners();
  }
}
