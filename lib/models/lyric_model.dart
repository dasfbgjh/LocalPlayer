class LyricLine {
  final Duration time;
  final String text;

  LyricLine({required this.time, required this.text});

  factory LyricLine.parse(String line) {
    final regex = RegExp(r'\[(\d{2}):(\d{2})\.(\d{2,3})\](.*)');
    final match = regex.firstMatch(line);
    if (match == null) return LyricLine(time: Duration.zero, text: '');
    
    final minutes = int.parse(match.group(1)!);
    final seconds = int.parse(match.group(2)!);
    final millisStr = match.group(3)!;
    final millis = int.parse(millisStr.padRight(3, '0'));
    
    return LyricLine(
      time: Duration(minutes: minutes, seconds: seconds, milliseconds: millis),
      text: match.group(4)?.trim() ?? '',
    );
  }
}

class LyricModel {
  final List<LyricLine> lines;
  final String? title;
  final String? artist;

  LyricModel({
    required this.lines,
    this.title,
    this.artist,
  });

  factory LyricModel.parse(String lrcContent) {
    final lines = <LyricLine>[];
    String? title;
    String? artist;

    for (final line in lrcContent.split('\n')) {
      if (line.startsWith('[ti:')) {
        title = line.substring(4, line.length - 1);
      } else if (line.startsWith('[ar:')) {
        artist = line.substring(4, line.length - 1);
      } else if (line.trim().isNotEmpty) {
        final lyricLine = LyricLine.parse(line);
        if (lyricLine.text.isNotEmpty) {
          lines.add(lyricLine);
        }
      }
    }

    return LyricModel(
      lines: lines,
      title: title,
      artist: artist,
    );
  }

  int getCurrentLineIndex(Duration position) {
    int index = -1;
    for (int i = 0; i < lines.length; i++) {
      if (lines[i].time <= position) {
        index = i;
      } else {
        break;
      }
    }
    return index;
  }
}
