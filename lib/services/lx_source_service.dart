import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app_logger.dart';
import 'storage/app_database.dart';

// 单个自定义音源脚本
class LxSource {
  final String id;
  final String name;
  final String code;
  // 从网络链接添加时记录来源地址，用于后续重新拉取更新；手动添加的为 null
  final String? url;

  const LxSource({
    required this.id,
    required this.name,
    required this.code,
    this.url,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'code': code,
        'url': url,
      };

  LxSource copyWith({String? name, String? code}) {
    return LxSource(
      id: id,
      name: name ?? this.name,
      code: code ?? this.code,
      url: url,
    );
  }

  static LxSource? fromJson(Object? json) {
    if (json is! Map) return null;
    final id = json['id']?.toString() ?? '';
    final code = json['code']?.toString() ?? '';
    if (id.isEmpty || code.isEmpty) return null;
    final name = json['name']?.toString() ?? '';
    final url = json['url']?.toString() ?? '';
    return LxSource(
      id: id,
      name: name.isEmpty ? id : name,
      code: code,
      url: url.isEmpty ? null : url,
    );
  }
}

// 音源集合与当前选中项
class LxSourceStore {
  final List<LxSource> sources;
  final String? selectedId;

  const LxSourceStore({this.sources = const [], this.selectedId});

  LxSource? get selected {
    for (final source in sources) {
      if (source.id == selectedId) return source;
    }
    return null;
  }

  LxSourceStore copyWith({List<LxSource>? sources, String? selectedId}) {
    return LxSourceStore(
      sources: sources ?? this.sources,
      selectedId: selectedId,
    );
  }
}

// 自定义音源的本地存储：脚本源码放 SQLite，选中项这种小配置仍留在 prefs。
// 新增/更新/删除都只影响对应行，不再把全部脚本整体重写一遍。
class LxSourceService {
  static const String _selectedKey = 'lx_selected_source_id';

  static Future<LxSourceStore> load() async {
    try {
      final db = await AppDatabase.instance;
      final rows = await db.query('lx_sources', orderBy: 'position ASC');

      final items = <LxSource>[];
      for (final row in rows) {
        final source = LxSource(
          id: row['id'] as String,
          name: row['name'] as String? ?? '',
          code: row['code'] as String? ?? '',
          url: row['url'] as String?,
        );
        if (source.id.isEmpty || source.code.isEmpty) continue;
        items.add(source);
      }

      final selectedId = await _loadSelectedId();
      final valid =
          selectedId != null && items.any((source) => source.id == selectedId);
      AppLog.debug('加载自定义音源：${items.length} 个', tag: '音源');
      return LxSourceStore(
        sources: items,
        selectedId: valid ? selectedId : null,
      );
    } catch (e, s) {
      AppLog.warn('加载自定义音源失败', tag: '音源', error: e, stackTrace: s);
      return const LxSourceStore();
    }
  }

  static Future<String?> _loadSelectedId() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final value = prefs.getString(_selectedKey);
      return (value == null || value.isEmpty) ? null : value;
    } catch (_) {
      return null;
    }
  }

  // 只写选中项，不触碰脚本数据
  static Future<void> saveSelectedId(String? id) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (id == null || id.isEmpty) {
        await prefs.remove(_selectedKey);
      } else {
        await prefs.setString(_selectedKey, id);
      }
    } catch (_) {
      // 写入失败不影响本次使用
    }
  }

  // 新增或更新若干音源：按 id 判断走 insert 还是 update，位置保持不变
  static Future<void> upsertSources(List<LxSource> sources) async {
    if (sources.isEmpty) return;
    try {
      final db = await AppDatabase.instance;
      await db.transaction((txn) async {
        // 只取 id 与位置，避免为了排序把脚本内容也读一遍
        final rows = await txn.query('lx_sources', columns: ['id', 'position']);
        final positions = <String, int>{};
        var maxPosition = -1;
        for (final row in rows) {
          final id = row['id'] as String;
          final position = (row['position'] as int?) ?? 0;
          positions[id] = position;
          if (position > maxPosition) maxPosition = position;
        }

        final batch = txn.batch();
        final now = DateTime.now().millisecondsSinceEpoch;
        for (final source in sources) {
          final values = <String, Object?>{
            'name': source.name,
            'code': source.code,
            'url': source.url,
            'updated_at': now,
          };
          final existing = positions[source.id];
          if (existing != null) {
            batch.update(
              'lx_sources',
              values,
              where: 'id = ?',
              whereArgs: [source.id],
            );
          } else {
            maxPosition += 1;
            positions[source.id] = maxPosition;
            batch.insert('lx_sources', {
              'id': source.id,
              'position': maxPosition,
              ...values,
            });
          }
        }
        await batch.commit(noResult: true);
      });
      AppLog.info('保存自定义音源：${sources.length} 个', tag: '音源');
    } catch (e, s) {
      AppLog.warn('保存自定义音源失败', tag: '音源', error: e, stackTrace: s);
    }
  }

  static Future<void> removeSource(String id) async {
    try {
      final db = await AppDatabase.instance;
      await db.delete('lx_sources', where: 'id = ?', whereArgs: [id]);
      AppLog.info('删除自定义音源：$id', tag: '音源');
    } catch (e, s) {
      AppLog.warn('删除自定义音源失败：$id', tag: '音源', error: e, stackTrace: s);
    }
  }

  static String newId() => DateTime.now().microsecondsSinceEpoch.toString();

  // 导出文件格式标识，导入时用于校验文件类型
  static const String _exportFormat = 'local_player_lx_sources';
  static const String _exportFolderName = 'LocalPlayer';
  static const String _androidDownloadRoot = '/storage/emulated/0/Download';

  // 把整个音源列表编码成 JSON 文本，便于备份或跨设备迁移
  static String encodeExport(LxSourceStore store) {
    return const JsonEncoder.withIndent('  ').convert({
      'format': _exportFormat,
      'version': 1,
      'exportedAt': DateTime.now().toIso8601String(),
      'items': store.sources.map((source) => source.toJson()).toList(),
    });
  }

  // 解析导入文件，兼容完整导出文件和纯音源数组两种写法
  static List<LxSource> decodeImport(String raw) {
    Object? decoded;
    try {
      decoded = json.decode(raw);
    } catch (_) {
      throw const FormatException('文件不是有效的 JSON');
    }

    Object? list;
    if (decoded is List) {
      list = decoded;
    } else if (decoded is Map) {
      final format = decoded['format']?.toString();
      if (format != null && format != _exportFormat) {
        throw const FormatException('不是音源列表文件');
      }
      list = decoded['items'];
    } else {
      throw const FormatException('不是音源列表文件');
    }

    if (list is! List) throw const FormatException('文件中缺少音源列表');

    final items = <LxSource>[];
    for (final item in list) {
      if (item is! Map) continue;
      // 兼容手写列表：缺少 id 时自动补一个，避免整条被丢弃
      final id = item['id']?.toString() ?? '';
      final normalized = id.isEmpty
          ? <String, dynamic>{
              for (final entry in item.entries)
                entry.key.toString(): entry.value,
              'id': '${newId()}-${items.length}',
            }
          : item;
      final source = LxSource.fromJson(normalized);
      if (source == null) continue;
      // 同一文件内 id 重复时保留后面的版本
      items.removeWhere((existing) => existing.id == source.id);
      items.add(source);
    }
    if (items.isEmpty) throw const FormatException('文件中没有可导入的音源');
    return items;
  }

  // 导出到公共下载目录，写入失败时退回应用专属目录，返回实际文件路径
  static Future<String> exportToFile(LxSourceStore store) async {
    final content = encodeExport(store);
    final directory = await _resolveExportDirectory();
    final file = File(
      '${directory.path}${Platform.pathSeparator}'
      'lx_sources_${_timestamp(DateTime.now())}.json',
    );
    await file.writeAsString(content, flush: true);
    return file.path;
  }

  static Future<Directory> _resolveExportDirectory() async {
    if (Platform.isAndroid) {
      if (await _ensureStoragePermission()) {
        final publicDir = Directory('$_androidDownloadRoot/$_exportFolderName');
        if (await _isWritable(publicDir)) return publicDir;
      }
      final external = await getExternalStorageDirectory();
      final fallback = Directory(
        '${external?.path ?? (await getApplicationDocumentsDirectory()).path}'
        '/$_exportFolderName',
      );
      await fallback.create(recursive: true);
      return fallback;
    }

    final downloads = await getDownloadsDirectory();
    final base =
        downloads?.path ?? (await getApplicationDocumentsDirectory()).path;
    final dir = Directory('$base/$_exportFolderName');
    await dir.create(recursive: true);
    return dir;
  }

  static Future<bool> _ensureStoragePermission() async {
    try {
      if (await Permission.manageExternalStorage.isGranted) return true;
      if (await Permission.storage.isGranted) return true;
      final status = await Permission.manageExternalStorage.request();
      if (status.isGranted) return true;
      return await Permission.storage.request().isGranted;
    } catch (_) {
      return false;
    }
  }

  static Future<bool> _isWritable(Directory dir) async {
    try {
      await dir.create(recursive: true);
      final probe = File('${dir.path}/.probe');
      await probe.writeAsString('ok', flush: true);
      await probe.delete();
      return true;
    } catch (_) {
      return false;
    }
  }

  static String _timestamp(DateTime time) {
    String two(int value) => value.toString().padLeft(2, '0');
    return '${time.year}${two(time.month)}${two(time.day)}_'
        '${two(time.hour)}${two(time.minute)}${two(time.second)}';
  }

  // 从网络链接拉取脚本内容。走 dart:io 的 HttpClient，
  // 与在线音乐页的请求代理保持一致，不额外引入 http 依赖
  static Future<String> fetchCode(String url) async {
    final uri = Uri.tryParse(url.trim());
    if (uri == null || !uri.hasScheme || uri.host.isEmpty) {
      throw const FormatException('链接格式不正确');
    }
    if (uri.scheme != 'http' && uri.scheme != 'https') {
      throw const FormatException('仅支持 http/https 链接');
    }

    const timeout = Duration(seconds: 15);
    final client = HttpClient()..connectionTimeout = timeout;
    try {
      final request = await client.getUrl(uri).timeout(timeout);
      request.headers.set(HttpHeaders.userAgentHeader, 'LocalPlayer');
      final response = await request.close().timeout(timeout);
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw HttpException('服务器返回 HTTP ${response.statusCode}');
      }

      final bytes = await response.fold<List<int>>(
          <int>[], (buffer, chunk) => buffer..addAll(chunk)).timeout(timeout);
      final text = utf8.decode(bytes, allowMalformed: true);
      if (text.trim().isEmpty) throw const HttpException('链接内容为空');
      return text;
    } finally {
      client.close(force: true);
    }
  }

  // 脚本头部注释里通常带 @name，未填写名称时用它兜底
  static String guessName(String code) {
    final match = RegExp(r'@name\s+([^\r\n*]+)').firstMatch(code);
    final name = match?.group(1)?.trim() ?? '';
    if (name.isNotEmpty) return name;

    final versionMatch = RegExp(r'@version\s+([^\r\n*]+)').firstMatch(code);
    final version = versionMatch?.group(1)?.trim() ?? '';
    return version.isEmpty ? '自定义音源' : '自定义音源 $version';
  }
}
