import 'package:shared_preferences/shared_preferences.dart';

import 'app_logger.dart';

class EqualizerPreset {
  final String name;
  final List<double>
      bands; // 5-band equalizer: 60Hz, 230Hz, 910Hz, 3.6kHz, 14kHz

  const EqualizerPreset({
    required this.name,
    required this.bands,
  });

  static const List<EqualizerPreset> presets = [
    EqualizerPreset(name: '默认', bands: [0.0, 0.0, 0.0, 0.0, 0.0]),
    EqualizerPreset(name: '流行', bands: [-1.0, 4.0, 6.0, 4.0, -1.0]),
    EqualizerPreset(name: '摇滚', bands: [5.0, 3.0, -1.0, 2.0, 5.0]),
    EqualizerPreset(name: '爵士', bands: [4.0, 2.0, -2.0, 2.0, 4.0]),
    EqualizerPreset(name: '古典', bands: [4.0, 3.0, -1.0, 3.0, 4.0]),
    EqualizerPreset(name: '舞曲', bands: [5.0, 4.0, -2.0, -1.0, 4.0]),
    EqualizerPreset(name: '低沉', bands: [5.0, 4.0, 1.0, -1.0, -2.0]),
    EqualizerPreset(name: '清晰', bands: [-2.0, -1.0, 2.0, 4.0, 5.0]),
  ];
}

class EqualizerService {
  static const String _presetIndexKey = 'equalizer_preset';
  static const String _customBandsKey = 'equalizer_custom_bands';
  static const String _enabledKey = 'equalizer_enabled';

  Future<int> getCurrentPresetIndex() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getInt(_presetIndexKey) ?? 0;
  }

  Future<List<double>> getCustomBands() async {
    final prefs = await SharedPreferences.getInstance();
    final jsonString = prefs.getString(_customBandsKey);
    if (jsonString == null) {
      return [0.0, 0.0, 0.0, 0.0, 0.0];
    }
    try {
      final String bandsStr = jsonString;
      final list =
          bandsStr.split(',').map((e) => double.tryParse(e) ?? 0.0).toList();
      return list;
    } catch (e) {
      return [0.0, 0.0, 0.0, 0.0, 0.0];
    }
  }

  Future<bool> isEnabled() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_enabledKey) ?? false;
  }

  Future<void> setPresetIndex(int index) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_presetIndexKey, index);
    final name = index >= 0 && index < EqualizerPreset.presets.length
        ? EqualizerPreset.presets[index].name
        : '未知';
    AppLog.info('均衡器预设切换为：$name（索引 $index）', tag: '均衡器');
  }

  Future<void> setCustomBands(List<double> bands) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_customBandsKey, bands.join(','));
    AppLog.debug('均衡器自定义频段：${bands.join(', ')}', tag: '均衡器');
  }

  Future<void> setEnabled(bool enabled) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_enabledKey, enabled);
    AppLog.info('均衡器${enabled ? '已启用' : '已关闭'}', tag: '均衡器');
  }

  Future<EqualizerPreset> getCurrentPreset() async {
    final index = await getCurrentPresetIndex();
    if (index < EqualizerPreset.presets.length) {
      return EqualizerPreset.presets[index];
    }
    return EqualizerPreset.presets[0];
  }
}
