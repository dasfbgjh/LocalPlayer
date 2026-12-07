import 'dart:convert';

import 'package:flutter/services.dart';

import 'app_logger.dart';

// 直播播放页构建：把 hls.js 内联进本地播放页，
// 页面 origin 取自直播源地址，使 m3u8 请求变为同源请求，避免跨域限制。
class LivePlayerService {
  static const String _pageAsset = 'assets/server/video/m3u8.html';
  static const String _videoAsset = 'assets/server/video/video.html';
  static const String _hlsAsset = 'assets/server/video/hls.js';
  static const String _injectAsset = 'assets/server/video/inject.js';

  // 宿主桥接的 JS 通道名，需与 Dart 侧 addJavaScriptChannel 保持一致
  static const String hostChannel = 'TvHost';

  static String? _pageTemplate;
  static String? _videoTemplate;
  static String? _hlsSource;
  static String? _injectSource;

  static Future<String> buildHlsPage(String streamUrl) async {
    AppLog.debug('构建 HLS 直播页：$streamUrl', tag: '直播');
    _pageTemplate ??= await rootBundle.loadString(_pageAsset);
    _hlsSource ??= await rootBundle.loadString(_hlsAsset);

    final page = _pageTemplate!;
    final inlineHls = '<script>${_hlsSource!}</script>';
    final sourceLine = 'var src = ${jsonEncode(streamUrl)};';

    return page
        .replaceFirst('<script src="hls.js"></script>', inlineHls)
        .replaceFirst(
          "var src = params.get('url') || params.get('src') || '';",
          sourceLine,
        )
        // 页面自带控制条会与 Flutter 控制层重复，改为点击视频切换播放
        .replaceFirst(
          '<video id="player" controls autoplay></video>',
          '<video id="player" playsinline autoplay></video>',
        )
        .replaceFirst(
          '</body>',
          '<script>(function () {'
              "var v = document.getElementById('player');"
              'if (!v) return;'
              'v.addEventListener("click", function () {'
              'if (v.paused) v.play(); else v.pause();'
              '});'
              '})();</script></body>',
        );
  }

  // 直链视频（mp4 等）包装页：WebView 直接打开媒体文件的行为各机型不一致，
  // 统一包一层带 <video> 的本地页面，让 inject.js 与轮询兜底都有确定的作用对象。
  static Future<String> buildVideoPage(String streamUrl) async {
    AppLog.debug('构建直链视频页：$streamUrl', tag: '直播');
    _videoTemplate ??= await rootBundle.loadString(_videoAsset);

    final sourceLine = 'var src = ${jsonEncode(streamUrl)};';

    return _videoTemplate!.replaceFirst(
      "var src = params.get('url') || params.get('src') || '';",
      sourceLine,
    );
  }

  // 注入脚本：先安装 window.native 桥接，再执行原项目的 inject.js
  static Future<String> buildHostBridge() async {
    _injectSource ??= await rootBundle.loadString(_injectAsset);

    return '(function () {'
        'window.native = window.native || {'
        'sendIpcMessage: function (target, payload) {'
        'try { $hostChannel.postMessage(JSON.stringify(payload)); } catch (e) {}'
        '}'
        '};'
        '})();\n'
        '${_injectSource!}';
  }

  static String originOf(String url) {
    final uri = Uri.tryParse(url);
    if (uri == null || uri.host.isEmpty) return '';
    return '${uri.scheme}://${uri.authority}/';
  }
}
