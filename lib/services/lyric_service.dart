import 'dart:io';
import '../models/lyric_model.dart';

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
          return LyricModel.parse(content);
        } catch (e) {
          return null;
        }
      }
    }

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
      return true;
    } catch (e) {
      return false;
    }
  }
}
