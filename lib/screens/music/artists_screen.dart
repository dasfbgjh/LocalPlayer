import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../providers/music_library_provider.dart';
import '../../utils/pinyin_utils.dart';
import '../../widgets/alphabet_index_list.dart';
import '../../widgets/lp_search_page.dart';
import '../../widgets/lp_style.dart';
import 'songs_screen.dart';

class ArtistsScreen extends StatelessWidget {
  const ArtistsScreen({super.key});

  static const double _rowHeight = 60;

  @override
  Widget build(BuildContext context) {
    final library = context.watch<MusicLibraryProvider>();

    return LpSearchPage(
      title: '歌手',
      subtitle: '共 ${library.artists.length} 位歌手',
      searchHint: '搜索歌手',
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
        hint: '授权后才能读取歌手',
      );
    }

    final all = library.artists;
    if (all.isEmpty) {
      return const LpEmptyState(
        icon: Icons.person_outline,
        message: '还没有识别到歌手',
        hint: '重新扫描试试',
      );
    }

    final lowerQuery = query?.toLowerCase();
    final artists = query == null
        ? all
        : all
            .where((artist) => PinyinUtils.matches(artist, lowerQuery!))
            .toList();

    if (artists.isEmpty) {
      return const LpEmptyState(
        icon: Icons.search_off,
        message: '没有找到相关歌手',
        hint: '换个关键词试试',
      );
    }

    return Column(
      children: [
        LpCountBar(
          text: query == null
              ? '共 ${artists.length} 位歌手'
              : '搜索结果 · ${artists.length} 位',
        ),
        Expanded(
          child: LpAlphabetIndexList<String>(
            items: artists,
            rowHeight: _rowHeight,
            letterOf: PinyinUtils.indexLetter,
            itemBuilder: (context, index, artist) => LpSectionTile(
              icon: Icons.person,
              title: artist,
              height: _rowHeight,
              onTap: () => _showArtistSongs(context, library, artist),
            ),
          ),
        ),
      ],
    );
  }

  void _showArtistSongs(
    BuildContext context,
    MusicLibraryProvider library,
    String artist,
  ) {
    final songs = library.songs.where((song) => song.artist == artist).toList();
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => SongsScreen(
          title: artist,
          songs: songs,
        ),
      ),
    );
  }
}
