import 'package:shared_preferences/shared_preferences.dart';

class EqualizerPreset {
  final String name;
  final List<double> bands; // 5-band equalizer: 60Hz, 230Hz, 910Hz, 3.6kHz, 14kHz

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
      final list = bandsStr.split(',').map((e) => double.tryParse(e) ?? 0.0).toList();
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
  }

  Future<void> setCustomBands(List<double> bands) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_customBandsKey, bands.join(','));
  }

  Future<void> setEnabled(bool enabled) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_enabledKey, enabled);
  }

  Future<EqualizerPreset> getCurrentPreset() async {
    final index = await getCurrentPresetIndex();
    if (index < EqualizerPreset.presets.length) {
      return EqualizerPreset.presets[index];
    }
    return EqualizerPreset.presets[0];
  }
}
