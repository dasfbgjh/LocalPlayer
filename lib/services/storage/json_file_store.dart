import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

// 媒体库这类派生缓存的体积会随文件数线性增长，
// 写成独立文件，避免和 shared_preferences 的小配置挤在同一个文件里被整体重写。
class JsonFileStore {
  static Future<File> _fileFor(String name) async {
    final baseDir = await getApplicationSupportDirectory();
    final cacheDir = Directory('${baseDir.path}${Platform.pathSeparator}cache');
    if (!await cacheDir.exists()) {
      await cacheDir.create(recursive: true);
    }
    return File('${cacheDir.path}${Platform.pathSeparator}$name.json');
  }

  static Future<List<Map<String, dynamic>>> readList(String name) async {
    try {
      final file = await _fileFor(name);
      if (!await file.exists()) return const [];
      final raw = await file.readAsString();
      if (raw.isEmpty) return const [];

      final decoded = jsonDecode(raw);
      if (decoded is! List) return const [];

      final items = <Map<String, dynamic>>[];
      for (final item in decoded) {
        if (item is Map) {
          items.add(Map<String, dynamic>.from(item));
        }
      }
      return items;
    } catch (_) {
      // 文件缺失或内容损坏时按空缓存处理，下次扫描会重新生成
      return const [];
    }
  }

  static Future<void> writeList(
    String name,
    List<Map<String, dynamic>> items,
  ) async {
    final file = await _fileFor(name);
    final temp = File('${file.path}.tmp');
    // 先写临时文件再改名，进程被杀时不会留下半截 JSON
    await temp.writeAsString(jsonEncode(items), flush: true);
    if (await file.exists()) {
      await file.delete();
    }
    await temp.rename(file.path);
  }

  static Future<void> delete(String name) async {
    try {
      final file = await _fileFor(name);
      if (await file.exists()) {
        await file.delete();
      }
    } catch (_) {}
  }
}
