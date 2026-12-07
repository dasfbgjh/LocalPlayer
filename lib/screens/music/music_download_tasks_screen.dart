import 'package:flutter/material.dart';

import '../../models/download_task.dart';
import '../../services/music_download_manager.dart';
import '../../widgets/lp_style.dart';

// 独立的下载任务列表页，进度与结果都集中在这里展示
class MusicDownloadTasksScreen extends StatelessWidget {
  const MusicDownloadTasksScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final manager = MusicDownloadManager.instance;

    return LpScaffold(
      child: SafeArea(
        bottom: false,
        child: ListenableBuilder(
          listenable: manager,
          builder: (context, child) {
            final tasks = manager.tasks;

            return Column(
              children: [
                LpPageHeader(
                  title: '下载任务',
                  subtitle: tasks.isEmpty
                      ? '暂无下载任务'
                      : '共 ${tasks.length} 项 · 进行中 ${manager.activeCount}',
                  onBack: () => Navigator.of(context).pop(),
                  actions: [
                    if (manager.hasFinished)
                      LpIconButton(
                        icon: Icons.delete_sweep_outlined,
                        onPressed: manager.clearFinished,
                      ),
                  ],
                ),
                if (tasks.isEmpty)
                  const Expanded(
                    child: LpEmptyState(
                      icon: Icons.download_outlined,
                      message: '还没有下载任务',
                      hint: '在在线音乐页点歌曲右侧的 ↓ 选择音质即可下载',
                    ),
                  )
                else
                  Expanded(
                    child: ListView.builder(
                      itemCount: tasks.length,
                      itemBuilder: (context, index) =>
                          _DownloadRow(task: tasks[index]),
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _DownloadRow extends StatelessWidget {
  final DownloadTask task;

  const _DownloadRow({required this.task});

  @override
  Widget build(BuildContext context) {
    final palette = LpPalette.of(context);

    return Container(
      padding: const EdgeInsets.fromLTRB(16, 12, 14, 12),
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(color: palette.divider, width: 0.6),
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        task.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w500,
                          color: palette.textPrimary,
                        ),
                      ),
                    ),
                    if (task.quality.isNotEmpty) ...[
                      const SizedBox(width: 6),
                      _QualityTag(text: task.quality),
                    ],
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  _subtitle(),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    color: palette.textSecondary,
                  ),
                ),
                if (task.isActive) ...[
                  const SizedBox(height: 8),
                  _ProgressLine(task: task),
                ],
                if (task.status == DownloadStatus.failed) ...[
                  const SizedBox(height: 4),
                  Text(
                    task.error ?? '下载失败',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 12, color: palette.danger),
                  ),
                ],
                if (task.status == DownloadStatus.completed &&
                    task.path != null) ...[
                  const SizedBox(height: 4),
                  Text(
                    task.lyricPath == null ? task.path! : '${task.path!}（含歌词）',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11,
                      color: palette.textSecondary,
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 10),
          _StatusIcon(task: task),
        ],
      ),
    );
  }

  String _subtitle() {
    final parts = <String>[
      if (task.singer.isNotEmpty) task.singer,
      if (task.album.isNotEmpty) task.album,
      if (task.status == DownloadStatus.pending) '排队中',
    ];
    return parts.isEmpty ? '未知歌手' : parts.join(' · ');
  }
}

class _QualityTag extends StatelessWidget {
  final String text;

  const _QualityTag({required this.text});

  @override
  Widget build(BuildContext context) {
    final palette = LpPalette.of(context);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
      decoration: BoxDecoration(
        color: palette.glassStrong,
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: palette.divider, width: 0.6),
      ),
      child: Text(
        text,
        style: TextStyle(fontSize: 10, color: palette.textSecondary),
      ),
    );
  }
}

class _ProgressLine extends StatelessWidget {
  final DownloadTask task;

  const _ProgressLine({required this.task});

  @override
  Widget build(BuildContext context) {
    final palette = LpPalette.of(context);
    final percent = task.progress;

    return Row(
      children: [
        Expanded(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(2),
            child: LinearProgressIndicator(
              value: percent,
              minHeight: 3,
              backgroundColor: palette.barFill,
              valueColor: AlwaysStoppedAnimation<Color>(palette.accentFill),
            ),
          ),
        ),
        const SizedBox(width: 8),
        Text(
          percent == null ? '下载中' : '${(percent * 100).floor()}%',
          style: TextStyle(fontSize: 11, color: palette.textSecondary),
        ),
      ],
    );
  }
}

class _StatusIcon extends StatelessWidget {
  final DownloadTask task;

  const _StatusIcon({required this.task});

  @override
  Widget build(BuildContext context) {
    final palette = LpPalette.of(context);

    switch (task.status) {
      case DownloadStatus.pending:
      case DownloadStatus.downloading:
        return SizedBox(
          width: 18,
          height: 18,
          child: CircularProgressIndicator(
            strokeWidth: 2,
            valueColor: AlwaysStoppedAnimation<Color>(palette.accentFill),
          ),
        );
      case DownloadStatus.completed:
        return Icon(Icons.check_circle, size: 20, color: palette.accent);
      case DownloadStatus.failed:
        return Icon(Icons.error_outline, size: 20, color: palette.danger);
    }
  }
}
