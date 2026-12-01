import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../widgets/lp_style.dart';

// 扫描设置页面
class ScanSettingsScreen extends StatefulWidget {
  const ScanSettingsScreen({super.key});

  @override
  State<ScanSettingsScreen> createState() => _ScanSettingsScreenState();
}

class _ScanSettingsScreenState extends State<ScanSettingsScreen> {
  bool _excludeShortSongs = true;
  bool _excludeAmrMid = true;
  bool _excludeHiddenFolders = true;
  int _minDurationSeconds = 60;

  @override
  void initState() {
    super.initState();
    _loadSettings();
  }

  Future<void> _loadSettings() async {
    final prefs = await SharedPreferences.getInstance();
    setState(() {
      _excludeShortSongs = prefs.getBool('scan_exclude_short_songs') ?? true;
      _excludeAmrMid = prefs.getBool('scan_exclude_amr_mid') ?? true;
      _excludeHiddenFolders = prefs.getBool('scan_exclude_hidden') ?? true;
      _minDurationSeconds = prefs.getInt('scan_min_duration') ?? 60;
    });
  }

  Future<void> _saveSettings() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('scan_exclude_short_songs', _excludeShortSongs);
    await prefs.setBool('scan_exclude_amr_mid', _excludeAmrMid);
    await prefs.setBool('scan_exclude_hidden', _excludeHiddenFolders);
    await prefs.setInt('scan_min_duration', _minDurationSeconds);
  }

  @override
  Widget build(BuildContext context) {
    final palette = LpPalette.of(context);

    return LpScaffold(
      child: SafeArea(
        bottom: false,
        child: Column(
          children: [
            LpPageHeader(
              title: '扫描设置',
              subtitle: '过滤规则',
              onBack: () => Navigator.of(context).pop(),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                children: [
                  _sectionTitle(palette, '过滤选项'),
                  _switchRow(
                    palette,
                    title: '不扫描60秒以下的歌曲',
                    subtitle: '当前设置: $_minDurationSeconds秒',
                    value: _excludeShortSongs,
                    onChanged: (value) async {
                      setState(() {
                        _excludeShortSongs = value;
                      });
                      await _saveSettings();
                      if (value && mounted) {
                        _showDurationDialog();
                      }
                    },
                  ),
                  _switchRow(
                    palette,
                    title: '不扫描AMR、MID格式歌曲',
                    subtitle: '过滤铃声和MIDI音乐',
                    value: _excludeAmrMid,
                    onChanged: (value) async {
                      setState(() {
                        _excludeAmrMid = value;
                      });
                      await _saveSettings();
                    },
                  ),
                  _switchRow(
                    palette,
                    title: '不扫描隐藏文件夹',
                    subtitle: '跳过以 . 开头的文件夹',
                    value: _excludeHiddenFolders,
                    onChanged: (value) async {
                      setState(() {
                        _excludeHiddenFolders = value;
                      });
                      await _saveSettings();
                    },
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 20, 16, 0),
                    child: Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: palette.glass,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: palette.divider,
                          width: 0.8,
                        ),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            Icons.info_outline,
                            color: palette.accent,
                            size: 18,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              '扫描设置更改后将在下次扫描时生效',
                              style: TextStyle(
                                fontSize: 12,
                                color: palette.textSecondary,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _sectionTitle(LpPalette palette, String title) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 18, 18, 8),
      child: Text(
        title,
        style: TextStyle(
          fontSize: 13,
          color: palette.accent,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }

  Widget _switchRow(
    LpPalette palette, {
    required String title,
    required String subtitle,
    required bool value,
    required ValueChanged<bool> onChanged,
  }) {
    return Container(
      padding: const EdgeInsets.fromLTRB(18, 4, 8, 4),
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(color: palette.divider, width: 0.6),
        ),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 14,
                    color: palette.textPrimary,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: TextStyle(
                    fontSize: 11,
                    color: palette.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          Switch(
            value: value,
            activeColor: palette.accent,
            onChanged: onChanged,
          ),
        ],
      ),
    );
  }

  void _showDurationDialog() {
    showDialog(
      context: context,
      builder: (context) {
        int tempDuration = _minDurationSeconds;
        return AlertDialog(
          title: const Text('设置最小时长'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('不扫描时长低于此值的歌曲'),
              const SizedBox(height: 16),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  IconButton(
                    icon: const Icon(Icons.remove),
                    onPressed: () {
                      if (tempDuration > 10) {
                        tempDuration -= 10;
                        setState(() {
                          _minDurationSeconds = tempDuration;
                        });
                      }
                    },
                  ),
                  Container(
                    width: 80,
                    alignment: Alignment.center,
                    child: Text(
                      '$tempDuration秒',
                      style: const TextStyle(
                          fontSize: 18, fontWeight: FontWeight.bold),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.add),
                    onPressed: () {
                      tempDuration += 10;
                      setState(() {
                        _minDurationSeconds = tempDuration;
                      });
                    },
                  ),
                ],
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('取消'),
            ),
            TextButton(
              onPressed: () async {
                await _saveSettings();
                if (context.mounted) {
                  Navigator.of(context).pop();
                }
              },
              child: const Text('确定'),
            ),
          ],
        );
      },
    );
  }
}
