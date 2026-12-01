import 'dart:convert';

import 'package:flutter/services.dart';

import '../models/live_channel.dart';

class LiveChannelService {
  static const String _directory = 'assets/channels/';
  static List<LiveCategory>? _cache;

  static Future<List<LiveCategory>> loadCategories() async {
    final cached = _cache;
    if (cached != null) return cached;

    final manifest = await AssetManifest.loadFromAssetBundle(rootBundle);
    final keys = manifest
        .listAssets()
        .where((key) => key.startsWith(_directory) && key.endsWith('.json'))
        .toList()
      ..sort();

    final categories = <LiveCategory>[];
    for (final key in keys) {
      final category = await _parseCategory(key);
      if (category != null) categories.add(category);
    }

    _cache = categories;
    return categories;
  }

  static Future<LiveCategory?> _parseCategory(String key) async {
    try {
      final data = json.decode(await rootBundle.loadString(key));
      if (data is! Map<String, dynamic>) return null;

      final rawChannels = data['channels'];
      if (rawChannels is! List) return null;

      final channels = <LiveChannel>[];
      for (final item in rawChannels) {
        if (item is! Map<String, dynamic>) continue;
        final name = item['name'];
        final url = item['url'];
        if (name is! String || url is! String) continue;
        if (name.isEmpty || url.isEmpty) continue;
        final ua = item['ua'];
        channels.add(
          LiveChannel(
            name: name,
            url: url,
            ua: ua is String && ua.isNotEmpty ? ua : null,
          ),
        );
      }
      if (channels.isEmpty) return null;

      final fileName = key.split('/').last;
      return LiveCategory(
        tag: data['tag'] is String ? data['tag'] as String : '',
        name: data['name'] is String ? data['name'] as String : fileName,
        assetPath: key,
        channels: channels,
      );
    } catch (_) {
      return null;
    }
  }
}
