import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';

import 'app_logger.dart';

// 在线音乐页构建与请求代理：
// 页面内的 globalThis.lx（洛雪音乐自定义源规范）由 lx_host.js 提供，
// 其中 lx.request 统一转发到 Dart 侧 HttpClient 执行，规避 WebView 的跨域限制。
class OnlineMusicService {
  static const String _pageAsset = 'assets/server/music/index.html';
  static const String _assetDir = 'assets/server/music/';

  // 宿主桥接的 JS 通道名，需与 lx_host.js 中的 CHANNEL 保持一致
  static const String hostChannel = 'LxHost';
  // 页面通过这两个通道向宿主索取样式与脚本内容
  static const String styleChannel = 'LxStyle';
  static const String scriptChannel = 'LxScript';

  // 页面文档使用非安全上下文，避免 http 音源地址被当作混合内容拦截
  static const String pageBaseUrl = 'http://localhost/';

  // 页面可索取的资源白名单：key 为页面传入的文件名
  static const Map<String, String> _assets = <String, String>{
    'index.css': '${_assetDir}index.css',
    'lx_host.js': '${_assetDir}lx_host.js',
    'music_sdk.js': '${_assetDir}music_sdk.js',
    'index.js': '${_assetDir}index.js',
  };

  static String? _pageTemplate;

  static Future<String> buildPage() async {
    _pageTemplate ??= await rootBundle.loadString(_pageAsset);
    return _pageTemplate!;
  }

  // 读取页面请求的资源内容，页面拿到后自行注入样式或执行脚本
  static Future<String> loadAsset(String? name) async {
    final path = _assets[name];
    if (path == null) throw HttpException('未知页面资源：${name ?? ''}');
    return rootBundle.loadString(path);
  }

  // 执行页面转发过来的请求，返回与 lx.request 回调结构一致的结果
  static Future<Map<String, dynamic>> proxyRequest(
    Map<String, dynamic> payload,
  ) async {
    final url = payload['url']?.toString() ?? '';
    if (url.isEmpty) throw const HttpException('缺少请求地址');

    final options = (payload['options'] as Map?)?.cast<String, dynamic>() ??
        const <String, dynamic>{};
    final method = (options['method']?.toString() ?? 'get').toUpperCase();
    final headers = (options['headers'] as Map?) ?? const <String, dynamic>{};
    final body = options['body']?.toString() ?? '';
    final timeout = Duration(
      milliseconds: (options['timeout'] as num?)?.toInt() ?? 15000,
    );

    final client = HttpClient()..connectionTimeout = timeout;
    try {
      AppLog.debug('在线音乐代理请求：$method $url', tag: '在线音乐');
      final request =
          await client.openUrl(method, Uri.parse(url)).timeout(timeout);
      headers.forEach((key, value) {
        if (value == null) return;
        request.headers.set(key.toString(), value.toString());
      });
      if (body.isNotEmpty) request.add(utf8.encode(body));

      final response = await request.close().timeout(timeout);
      final bytes = await response.fold<List<int>>(
          <int>[], (buffer, chunk) => buffer..addAll(chunk)).timeout(timeout);
      AppLog.debug(
        '在线音乐代理响应：$method $url -> ${response.statusCode}（${bytes.length} 字节）',
        tag: '在线音乐',
      );

      final responseHeaders = <String, String>{};
      response.headers.forEach((name, values) {
        responseHeaders[name] = values.join(', ');
      });

      return <String, dynamic>{
        'statusCode': response.statusCode,
        'statusMessage': response.reasonPhrase,
        'headers': responseHeaders,
        'body': utf8.decode(bytes, allowMalformed: true),
        // 歌词等接口返回二进制（gzip/加密）内容，需保留原始字节供 JS 侧解密
        'rawBase64': base64Encode(bytes),
      };
    } finally {
      client.close(force: true);
    }
  }
}
