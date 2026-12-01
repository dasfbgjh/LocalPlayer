class LiveChannel {
  final String name;
  final String url;

  // 频道指定的 User-Agent 类型，为空表示使用 PC 端标识
  final String? ua;

  const LiveChannel({required this.name, required this.url, this.ua});

  bool get isHls =>
      RegExp(r'\.m3u8(?:$|\?)', caseSensitive: false).hasMatch(url);

  bool get isMp4 =>
      RegExp(r'\.mp4(?:$|\?)', caseSensitive: false).hasMatch(url);

  bool get useMobileUserAgent => ua == 'mobile';
}

class LiveCategory {
  final String tag;
  final String name;
  final String assetPath;
  final List<LiveChannel> channels;

  const LiveCategory({
    required this.tag,
    required this.name,
    required this.assetPath,
    required this.channels,
  });

  bool get featured => assetPath.split('/').last.startsWith('10-');

  String get groupLabel => featured ? '精选频道' : '地方频道';
}
