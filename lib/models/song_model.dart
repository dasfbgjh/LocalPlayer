class SongModel {
  final int id;
  final String title;
  final String artist;
  final String album;
  final String? albumArt;
  final String path;
  final int duration;
  final int size;
  final int? createdAt;

  SongModel({
    required this.id,
    required this.title,
    required this.artist,
    required this.album,
    this.albumArt,
    required this.path,
    required this.duration,
    required this.size,
    this.createdAt,
  });

  int get createdTime => createdAt ?? 0;

  factory SongModel.fromJson(Map<String, dynamic> json) {
    return SongModel(
      id: json['id'] as int,
      title: json['title'] as String? ?? '未知歌曲',
      artist: json['artist'] as String? ?? '未知艺术家',
      album: json['album'] as String? ?? '未知专辑',
      albumArt: json['albumArt'] as String?,
      path: json['path'] as String? ?? '',
      duration: json['duration'] as int? ?? 0,
      size: json['size'] as int? ?? 0,
      createdAt: json['createdAt'] as int?,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'title': title,
      'artist': artist,
      'album': album,
      'albumArt': albumArt,
      'path': path,
      'duration': duration,
      'size': size,
      'createdAt': createdAt,
    };
  }

  String get fileName {
    final separator = path.contains('\\') ? '\\' : '/';
    final name = path.split(separator).last;
    final dotIndex = name.lastIndexOf('.');
    return dotIndex > 0 ? name.substring(0, dotIndex) : name;
  }

  String get extension {
    final separator = path.contains('\\') ? '\\' : '/';
    final name = path.split(separator).last;
    final dotIndex = name.lastIndexOf('.');
    if (dotIndex <= 0) return '';
    return name.substring(dotIndex + 1).toLowerCase();
  }

  // 无损格式清单，命中时不看码率直接标无损；m4a 可能是 ALAC 也可能是 AAC，按有损处理
  static const Set<String> _losslessExtensions = <String>{
    'flac',
    'ape',
    'wav',
    'aif',
    'aiff',
    'alac',
    'tta',
    'wv',
    'dsf',
    'dff',
  };

  bool get isLossless => _losslessExtensions.contains(extension);

  // 平均码率（bps），用文件大小与时长反推，VBR 文件只能得到平均值
  int get estimatedBitrate {
    if (size <= 0 || duration <= 0) return 0;
    return size * 8 * 1000 ~/ duration;
  }

  // 音质描述：优先用原生读到的码率与采样率，缺失时按文件大小估算
  String qualityLabel({int bitrate = 0, int sampleRate = 0}) {
    final parts = <String>[isLossless ? '无损' : '有损'];

    final actual = bitrate > 0 ? bitrate : estimatedBitrate;
    if (actual > 0) {
      final kbps = actual / 1000;
      final text = bitrate > 0 ? '${kbps.round()}kbps' : '≈${kbps.round()}kbps';
      parts.add(text);
    }

    if (sampleRate > 0) {
      final khz = sampleRate / 1000;
      final text =
          khz % 1 == 0 ? '${khz.round()}kHz' : '${khz.toStringAsFixed(1)}kHz';
      parts.add(text);
    }

    final ext = extension;
    if (ext.isNotEmpty) parts.add(ext.toUpperCase());
    return parts.join(' · ');
  }

  String get durationFormatted {
    final minutes = (duration / 1000 ~/ 60).toString().padLeft(2, '0');
    final seconds = ((duration / 1000) % 60).toInt().toString().padLeft(2, '0');
    return '$minutes:$seconds';
  }

  String get sizeFormatted {
    if (size <= 0) return '0 B';
    const units = ['B', 'KB', 'MB', 'GB', 'TB'];
    var value = size.toDouble();
    var unit = 0;
    while (value >= 1024 && unit < units.length - 1) {
      value /= 1024;
      unit++;
    }
    if (unit == 0) return '$size B';
    return '${value.toStringAsFixed(value >= 100 ? 0 : 1)} ${units[unit]}';
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is SongModel && runtimeType == other.runtimeType && id == other.id;

  @override
  int get hashCode => id.hashCode;
}
