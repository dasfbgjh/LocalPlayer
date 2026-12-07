import 'dart:io';
import '../models/lyric_model.dart';
import 'app_logger.dart';

class LyricService {
  static const List<String> _lyricExtensions = ['.lrc', '.txt'];

  Future<LyricModel?> loadLyric(String songPath) async {
    final basePath = songPath.replaceAll(RegExp(r'\.[^.]+$'), '');

    for (final ext in _lyricExtensions) {
      final lrcPath = '$basePath$ext';
      final file = File(lrcPath);
      if (await file.exists()) {
        try {
          final content = await file.readAsString();
          final lyric = LyricModel.parse(content);
          AppLog.debug('加载歌词：$lrcPath（${lyric.lines.length} 行）', tag: '歌词');
          return lyric;
        } catch (e, s) {
          AppLog.warn('解析歌词失败：$lrcPath', tag: '歌词', error: e, stackTrace: s);
          return null;
        }
      }
    }

    AppLog.debug('未找到歌词文件：$basePath', tag: '歌词');
    return null;
  }

  Future<bool> saveLyric(String songPath, LyricModel lyric) async {
    try {
      final basePath = songPath.replaceAll(RegExp(r'\.[^.]+$'), '');
      final lrcPath = '$basePath.lrc';
      final file = File(lrcPath);

      final buffer = StringBuffer();
      if (lyric.title != null) {
        buffer.writeln('[ti:${lyric.title}]');
      }
      if (lyric.artist != null) {
        buffer.writeln('[ar:${lyric.artist}]');
      }
      for (final line in lyric.lines) {
        final minutes = (line.time.inMinutes).toString().padLeft(2, '0');
        final seconds = (line.time.inSeconds % 60).toString().padLeft(2, '0');
        final millis =
            (line.time.inMilliseconds % 1000).toString().padLeft(3, '0');
        buffer.writeln('[$minutes:$seconds.$millis]${line.text}');
      }

      await file.writeAsString(buffer.toString());
      AppLog.info('保存歌词：$lrcPath（${lyric.lines.length} 行）', tag: '歌词');
      return true;
    } catch (e, s) {
      AppLog.warn('保存歌词失败：$songPath', tag: '歌词', error: e, stackTrace: s);
      return false;
    }
  }
}
