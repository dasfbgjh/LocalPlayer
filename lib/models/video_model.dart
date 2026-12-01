class VideoModel {
  final int id;
  final String title;
  final String path;
  final String folder;
  final String folderPath;
  final int duration;
  final int size;
  final int? width;
  final int? height;

  VideoModel({
    required this.id,
    required this.title,
    required this.path,
    this.folder = '未知文件夹',
    this.folderPath = '',
    this.duration = 0,
    this.size = 0,
    this.width,
    this.height,
  });

  bool get isContentUri => path.startsWith('content://');

  factory VideoModel.fromJson(Map<String, dynamic> json) {
    return VideoModel(
      id: json['id'] as int,
      title: json['title'] as String? ?? '未知视频',
      path: json['path'] as String? ?? '',
      folder: json['folder'] as String? ?? '未知文件夹',
      folderPath: json['folderPath'] as String? ?? '',
      duration: json['duration'] as int? ?? 0,
      size: json['size'] as int? ?? 0,
      width: json['width'] as int?,
      height: json['height'] as int?,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'title': title,
      'path': path,
      'folder': folder,
      'folderPath': folderPath,
      'duration': duration,
      'size': size,
      'width': width,
      'height': height,
    };
  }

  String get folderName {
    if (folderPath.isEmpty) return folder;
    final parts = folderPath.split(RegExp(r'[/\\]')).where((e) => e.isNotEmpty);
    return parts.isEmpty ? folder : parts.last;
  }

  String get durationFormatted {
    final total = duration ~/ 1000;
    final hours = total ~/ 3600;
    final minutes = (total % 3600) ~/ 60;
    final seconds = total % 60;
    final mm = minutes.toString().padLeft(2, '0');
    final ss = seconds.toString().padLeft(2, '0');
    if (hours > 0) {
      return '${hours.toString().padLeft(2, '0')}:$mm:$ss';
    }
    return '$mm:$ss';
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

  String get resolutionFormatted {
    final w = width ?? 0;
    final h = height ?? 0;
    if (w <= 0 || h <= 0) return '';
    return '${w}x$h';
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is VideoModel &&
          runtimeType == other.runtimeType &&
          path == other.path;

  @override
  int get hashCode => path.hashCode;
}
