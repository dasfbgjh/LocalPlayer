import 'package:flutter/material.dart';

import '../models/song_model.dart';
import '../services/media_metadata_service.dart';
import 'lp_style.dart';

// 歌曲详情弹层：各页面的歌曲菜单共用，避免重复实现
Future<void> showSongDetailSheet(BuildContext context, SongModel song) {
  return showModalBottomSheet<void>(
    context: context,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(14)),
    ),
    builder: (ctx) => _SongDetailSheet(song: song),
  );
}

class _SongDetailSheet extends StatefulWidget {
  const _SongDetailSheet({required this.song});

  final SongModel song;

  @override
  State<_SongDetailSheet> createState() => _SongDetailSheetState();
}

class _SongDetailSheetState extends State<_SongDetailSheet> {
  // 原生读到的码率与采样率，桌面端没有实现时保持 0，展示上退回按文件大小估算
  int _bitrate = 0;
  int _sampleRate = 0;

  @override
  void initState() {
    super.initState();
    _loadAudioInfo();
  }

  Future<void> _loadAudioInfo() async {
    final metadata = await MediaMetadataService.loadAudio(widget.song.path);
    if (!mounted || !metadata.hasAudioInfo) return;
    setState(() {
      _bitrate = metadata.bitrate;
      _sampleRate = metadata.sampleRate;
    });
  }

  @override
  Widget build(BuildContext context) {
    final palette = LpPalette.of(context);
    final song = widget.song;

    return SafeArea(
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 18, 20, 14),
              child: Text(
                '歌曲详情',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  color: palette.textPrimary,
                ),
              ),
            ),
            Divider(height: 1, color: palette.divider),
            _DetailRow(label: '标题', value: song.title),
            _DetailRow(label: '艺术家', value: song.artist),
            _DetailRow(label: '专辑', value: song.album),
            _DetailRow(label: '时长', value: song.durationFormatted),
            _DetailRow(label: '文件大小', value: song.sizeFormatted),
            _DetailRow(
              label: '音质',
              value: song.qualityLabel(
                bitrate: _bitrate,
                sampleRate: _sampleRate,
              ),
            ),
            _DetailRow(label: '修改时间', value: _formatTime(song.createdAt)),
            _DetailRow(label: '文件名', value: song.fileName),
            _DetailRow(label: '文件路径', value: song.path, multiline: true),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }

  String _formatTime(int? millis) {
    if (millis == null || millis <= 0) return '未知';
    final time = DateTime.fromMillisecondsSinceEpoch(millis);
    String two(int value) => value.toString().padLeft(2, '0');
    return '${time.year}-${two(time.month)}-${two(time.day)} '
        '${two(time.hour)}:${two(time.minute)}';
  }
}

class _DetailRow extends StatelessWidget {
  const _DetailRow({
    required this.label,
    required this.value,
    this.multiline = false,
  });

  final String label;
  final String value;
  final bool multiline;

  @override
  Widget build(BuildContext context) {
    final palette = LpPalette.of(context);

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
      child: Row(
        crossAxisAlignment:
            multiline ? CrossAxisAlignment.start : CrossAxisAlignment.center,
        children: [
          SizedBox(
            width: 68,
            child: Text(
              label,
              style: TextStyle(fontSize: 12, color: palette.textSecondary),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              value.isEmpty ? '未知' : value,
              maxLines: multiline ? 4 : 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 12,
                height: 1.5,
                color: palette.textPrimary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
