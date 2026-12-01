import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../providers/music_library_provider.dart';
import '../../utils/pinyin_utils.dart';
import '../../widgets/alphabet_index_list.dart';
import '../../widgets/lp_search_page.dart';
import '../../widgets/lp_style.dart';
import 'songs_screen.dart';

class AlbumsScreen extends StatelessWidget {
  const AlbumsScreen({super.key});

  static const double _rowHeight = 60;

  @override
  Widget build(BuildContext context) {
    final library = context.watch<MusicLibraryProvider>();

    return LpSearchPage(
      title: '专辑',
      subtitle: '共 ${library.albums.length} 张专辑',
      searchHint: '搜索专辑',
      bodyBuilder: (context, query) => _buildBody(context, library, query),
    );
  }

  Widget _buildBody(
    BuildContext context,
    MusicLibraryProvider library,
    String? query,
  ) {
    if (library.isLoading) {
      return const Center(child: CircularProgressIndicator());
    }

    if (!library.hasPermission) {
      return const LpEmptyState(
        icon: Icons.lock_outline,
        message: '需要文件访问权限',
        hint: '授权后才能读取专辑',
      );
    }

    final all = library.albums;
    if (all.isEmpty) {
      return const LpEmptyState(
        icon: Icons.album_outlined,
        message: '还没有识别到专辑',
        hint: '重新扫描试试',
      );
    }

    final lowerQuery = query?.toLowerCase();
    final albums = query == null
        ? all
        : all
            .where((album) => PinyinUtils.matches(album, lowerQuery!))
            .toList();

    if (albums.isEmpty) {
      return const LpEmptyState(
        icon: Icons.search_off,
        message: '没有找到相关专辑',
        hint: '换个关键词试试',
      );
    }

    return Column(
      children: [
        LpCountBar(
          text: query == null
              ? '共 ${albums.length} 张专辑'
              : '搜索结果 · ${albums.length} 张',
        ),
        Expanded(
          child: LpAlphabetIndexList<String>(
            items: albums,
            rowHeight: _rowHeight,
            letterOf: PinyinUtils.indexLetter,
            itemBuilder: (context, index, album) => LpSectionTile(
              icon: Icons.album,
              title: album,
              height: _rowHeight,
              onTap: () => _showAlbumSongs(context, library, album),
            ),
          ),
        ),
      ],
    );
  }

  void _showAlbumSongs(
    BuildContext context,
    MusicLibraryProvider library,
    String album,
  ) {
    final songs = library.songs.where((song) => song.album == album).toList();
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => SongsScreen(
          title: album,
          songs: songs,
        ),
      ),
    );
  }
}
