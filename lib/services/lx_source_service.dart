import 'dart:convert';
import 'dart:io';

import 'package:shared_preferences/shared_preferences.dart';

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

// 自定义音源的本地存储：添加、删除、设置选中
class LxSourceService {
  static const String _key = 'lx_sources';

  static Future<LxSourceStore> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_key);
      if (raw == null || raw.isEmpty) return const LxSourceStore();

      final decoded = json.decode(raw);
      if (decoded is! Map) return const LxSourceStore();

      final items = <LxSource>[];
      final list = decoded['items'];
      if (list is List) {
        for (final item in list) {
          final source = LxSource.fromJson(item);
          if (source != null) items.add(source);
        }
      }

      final selectedId = decoded['selectedId']?.toString();
      final valid =
          selectedId != null && items.any((source) => source.id == selectedId);
      return LxSourceStore(
        sources: items,
        selectedId: valid ? selectedId : null,
      );
    } catch (_) {
      return const LxSourceStore();
    }
  }

  static Future<void> save(LxSourceStore store) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        _key,
        json.encode({
          'selectedId': store.selectedId,
          'items': store.sources.map((source) => source.toJson()).toList(),
        }),
      );
    } catch (_) {
      // 写入失败不影响本次使用
    }
  }

  static String newId() => DateTime.now().microsecondsSinceEpoch.toString();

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
