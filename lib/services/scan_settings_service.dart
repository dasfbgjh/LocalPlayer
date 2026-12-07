import 'package:shared_preferences/shared_preferences.dart';
import '../models/scan_options.dart';
import 'app_logger.dart';

class ScanSettingsService {
  static const String _excludeShortSongsKey = 'scan_exclude_short_songs';
  static const String _excludeAmrMidKey = 'scan_exclude_amr_mid';
  static const String _excludeHiddenKey = 'scan_exclude_hidden';
  static const String _minDurationKey = 'scan_min_duration';
  static const String _excludePathsKey = 'scan_exclude_paths';

  Future<ScanOptions> load() async {
    final prefs = await SharedPreferences.getInstance();
    return ScanOptions(
      excludeShortSongs: prefs.getBool(_excludeShortSongsKey) ?? true,
      excludeAmrMid: prefs.getBool(_excludeAmrMidKey) ?? true,
      excludeHiddenFolders: prefs.getBool(_excludeHiddenKey) ?? true,
      minDurationSeconds: prefs.getInt(_minDurationKey) ?? 60,
      excludePaths: prefs.getStringList(_excludePathsKey) ?? const [],
    );
  }

  Future<void> save(ScanOptions options) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_excludeShortSongsKey, options.excludeShortSongs);
    await prefs.setBool(_excludeAmrMidKey, options.excludeAmrMid);
    await prefs.setBool(_excludeHiddenKey, options.excludeHiddenFolders);
    await prefs.setInt(_minDurationKey, options.minDurationSeconds);
    AppLog.debug('保存扫描设置：最短时长 ${options.minDurationSeconds}s', tag: '设置');
  }

  Future<List<String>> getExcludePaths() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getStringList(_excludePathsKey) ?? [];
  }

  Future<void> setExcludePaths(List<String> paths) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(_excludePathsKey, paths);
  }

  Future<void> addExcludePath(String path) async {
    final paths = await getExcludePaths();
    if (!paths.contains(path)) {
      paths.add(path);
      await setExcludePaths(paths);
    }
  }

  Future<void> removeExcludePath(String path) async {
    final paths = await getExcludePaths();
    paths.remove(path);
    await setExcludePaths(paths);
  }
}
