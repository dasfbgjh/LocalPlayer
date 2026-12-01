class PhotoModel {
  final int id;
  final String title;
  final String path;
  final String folder;
  final String folderPath;
  final int size;
  final int? width;
  final int? height;

  PhotoModel({
    required this.id,
    required this.title,
    required this.path,
    this.folder = '未知文件夹',
    this.folderPath = '',
    this.size = 0,
    this.width,
    this.height,
  });

  bool get hasSize =>
      width != null && height != null && width! > 0 && height! > 0;

  factory PhotoModel.fromJson(Map<String, dynamic> json) {
    return PhotoModel(
      id: json['id'] as int,
      title: json['title'] as String? ?? '未知图片',
      path: json['path'] as String? ?? '',
      folder: json['folder'] as String? ?? '未知文件夹',
      folderPath: json['folderPath'] as String? ?? '',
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
      'size': size,
      'width': width,
      'height': height,
    };
  }

  // 瀑布流排版用的宽高比，无法读取尺寸时按竖图比例兜底
  double get aspectRatio {
    if (!hasSize) return 0.78;
    return width! / height!;
  }

  String get folderName {
    if (folderPath.isEmpty) return folder;
    final parts = folderPath.split(RegExp(r'[/\\]')).where((e) => e.isNotEmpty);
    return parts.isEmpty ? folder : parts.last;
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
      other is PhotoModel &&
          runtimeType == other.runtimeType &&
          path == other.path;

  @override
  int get hashCode => path.hashCode;
}
