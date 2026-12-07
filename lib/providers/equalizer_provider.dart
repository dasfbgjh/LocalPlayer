import 'package:flutter/foundation.dart';
import '../services/app_logger.dart';
import '../services/audio_player_service.dart';
import '../services/equalizer_service.dart';

class EqualizerProvider with ChangeNotifier {
  final EqualizerService _service = EqualizerService();
  final AudioPlayerService _audioService = AudioPlayerService();

  final List<EqualizerPreset> _presets = EqualizerPreset.presets;
  int _currentPresetIndex = 0;
  List<double> _customBands = [0.0, 0.0, 0.0, 0.0, 0.0];
  bool _isEnabled = false;

  List<EqualizerPreset> get presets => _presets;
  int get currentPresetIndex => _currentPresetIndex;
  EqualizerPreset get currentPreset => _presets[_currentPresetIndex];
  List<double> get customBands => _customBands;
  bool get isEnabled => _isEnabled;

  Future<void> loadSettings() async {
    _currentPresetIndex = await _service.getCurrentPresetIndex();
    _customBands = await _service.getCustomBands();
    _isEnabled = await _service.isEnabled();
    notifyListeners();
    await _applyToAudio();
  }

  Future<void> setPreset(int index) async {
    if (index < 0 || index >= _presets.length) return;
    await _service.setPresetIndex(index);
    _currentPresetIndex = index;
    _customBands = List<double>.from(_presets[index].bands);
    await _service.setCustomBands(_customBands);
    notifyListeners();
    await _applyToAudio();
  }

  Future<void> setCustomBands(List<double> bands) async {
    await _service.setCustomBands(bands);
    _customBands = bands;
    notifyListeners();
    await _applyToAudio();
  }

  Future<void> setBandValue(int bandIndex, double value) async {
    if (bandIndex < 0 || bandIndex >= _customBands.length) return;
    _customBands[bandIndex] = value.clamp(-12.0, 12.0);
    await _service.setCustomBands(_customBands);
    notifyListeners();
    await _applyToAudio();
  }

  Future<void> setEnabled(bool enabled) async {
    await _service.setEnabled(enabled);
    _isEnabled = enabled;
    notifyListeners();
    await _applyToAudio();
  }

  Future<void> toggleEnabled() async {
    await setEnabled(!_isEnabled);
  }

  List<double> get currentBands => _customBands;

  Future<void> _applyToAudio() async {
    AppLog.debug(
      '应用均衡器到播放器：${_isEnabled ? '启用' : '关闭'}，增益 ${_customBands.join(', ')}',
      tag: '均衡器',
    );
    await _audioService.updateEqualizer(
      enabled: _isEnabled,
      gains: _customBands,
    );
  }
}
