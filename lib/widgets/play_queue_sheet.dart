import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../providers/player_provider.dart';
import 'lp_style.dart';

void showPlayQueueSheet(BuildContext context) {
  final palette = LpPalette.of(context);
  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: palette.sheet,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(14)),
    ),
    builder: (context) => DraggableScrollableSheet(
      initialChildSize: 0.6,
      minChildSize: 0.3,
      maxChildSize: 0.9,
      expand: false,
      builder: (context, scrollController) => Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 8, 4),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  '播放队列',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                TextButton(
                  onPressed: () {
                    context.read<PlayerProvider>().clearQueue();
                    Navigator.pop(context);
                  },
                  child: const Text('清空'),
                ),
              ],
            ),
          ),
          Expanded(
            child: Consumer<PlayerProvider>(
              builder: (context, player, child) {
                if (player.queue.isEmpty) {
                  return Center(
                    child: Text(
                      '播放队列为空',
                      style: TextStyle(
                        fontSize: 13,
                        color: palette.textSecondary,
                      ),
                    ),
                  );
                }

                return ListView.separated(
                  controller: scrollController,
                  itemCount: player.queue.length,
                  separatorBuilder: (context, index) => Divider(
                    height: 1,
                    thickness: 0.6,
                    indent: 16,
                    endIndent: 16,
                    color: palette.divider,
                  ),
                  itemBuilder: (context, index) {
                    final song = player.queue[index];
                    final isPlaying = player.currentIndex == index;
                    return ListTile(
                      dense: true,
                      leading: LpArtworkBox(
                        key: ValueKey(song.path),
                        path: song.path,
                        size: 36,
                        radius: 4,
                      ),
                      title: Text(
                        song.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontWeight:
                              isPlaying ? FontWeight.bold : FontWeight.normal,
                          color: isPlaying
                              ? Theme.of(context).colorScheme.primary
                              : null,
                        ),
                      ),
                      subtitle: Text(
                        song.artist,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      trailing: IconButton(
                        icon: const Icon(Icons.close, size: 18),
                        onPressed: () => player.removeFromQueue(index),
                      ),
                      onTap: () => player.playAtIndex(index),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    ),
  );
}
