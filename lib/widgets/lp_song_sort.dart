import 'package:flutter/material.dart';

import '../models/song_model.dart';
import '../services/music_sort_service.dart';
import '../utils/pinyin_utils.dart';
import 'lp_style.dart';

enum SongSortField { title, artist, album, fileName, createdAt }

// 歌曲排序的公共状态：字段与升降序的持久化、排序、索引字母、搜索匹配都在这里
// 各音乐列表页共用一个 MusicSortService，所以三处页面的排序选择是一致的
class SongSortController extends ChangeNotifier {
  SongSortController({MusicSortService? service})
      : _service = service ?? MusicSortService();

  final MusicSortService _service;

  SongSortField _field = SongSortField.title;
  bool _ascending = true;
  bool _disposed = false;

  SongSortField get field => _field;
  bool get ascending => _ascending;

  // 异步读取本地设置，读取完成后再通知页面重建
  Future<void> load() async {
    final fieldName = await _service.loadField();
    final ascending = await _service.loadAscending();
    if (_disposed) {
      return;
    }

    _field = SongSortField.values.firstWhere(
      (item) => item.name == fieldName,
      orElse: () => SongSortField.title,
    );
    _ascending = ascending;
    notifyListeners();
  }

  void setField(SongSortField field) {
    if (_field == field) {
      return;
    }
    _field = field;
    _service.saveField(field.name);
    notifyListeners();
  }

  void setAscending(bool ascending) {
    if (_ascending == ascending) {
      return;
    }
    _ascending = ascending;
    _service.saveAscending(ascending);
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }

  int _compare(SongModel a, SongModel b) {
    final value = switch (_field) {
      SongSortField.title => PinyinUtils.compare(a.title, b.title),
      SongSortField.artist => PinyinUtils.compare(a.artist, b.artist),
      SongSortField.album => PinyinUtils.compare(a.album, b.album),
      SongSortField.fileName =>
        a.fileName.toLowerCase().compareTo(b.fileName.toLowerCase()),
      SongSortField.createdAt => a.createdTime.compareTo(b.createdTime),
    };

    if (value != 0) {
      return _ascending ? value : -value;
    }

    // 主字段相同时按歌名兜底，保证排序稳定
    final fallback = PinyinUtils.compare(a.title, b.title);
    return _ascending ? fallback : -fallback;
  }

  List<SongModel> sort(Iterable<SongModel> source) {
    final result = List<SongModel>.from(source);
    result.sort(_compare);
    return result;
  }

  String indexLetter(SongModel song) {
    return switch (_field) {
      SongSortField.title => PinyinUtils.indexLetter(song.title),
      SongSortField.artist => PinyinUtils.indexLetter(song.artist),
      SongSortField.album => PinyinUtils.indexLetter(song.album),
      SongSortField.fileName => PinyinUtils.indexLetter(song.fileName),
      SongSortField.createdAt => PinyinUtils.indexLetter(song.title),
    };
  }

  bool matches(SongModel song, String query) {
    final lowerQuery = query.toLowerCase();
    return PinyinUtils.matches(song.title, lowerQuery) ||
        PinyinUtils.matches(song.artist, lowerQuery) ||
        PinyinUtils.matches(song.album, lowerQuery);
  }
}

enum _SortAction {
  title,
  artist,
  album,
  fileName,
  createdAt,
  ascending,
  descending,
}

class LpSongSortButton extends StatelessWidget {
  const LpSongSortButton({super.key, required this.controller});

  final SongSortController controller;

  void _select(_SortAction action) {
    switch (action) {
      case _SortAction.ascending:
        controller.setAscending(true);
      case _SortAction.descending:
        controller.setAscending(false);
      case _SortAction.title:
        controller.setField(SongSortField.title);
      case _SortAction.artist:
        controller.setField(SongSortField.artist);
      case _SortAction.album:
        controller.setField(SongSortField.album);
      case _SortAction.fileName:
        controller.setField(SongSortField.fileName);
      case _SortAction.createdAt:
        controller.setField(SongSortField.createdAt);
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = LpPalette.of(context);

    return AnimatedBuilder(
      animation: controller,
      builder: (context, child) {
        PopupMenuItem<_SortAction> item(
          _SortAction option,
          IconData icon,
          String label, {
          required bool selected,
        }) {
          return PopupMenuItem<_SortAction>(
            value: option,
            height: 44,
            child: Row(
              children: [
                Icon(
                  icon,
                  size: 18,
                  color: selected ? palette.accent : palette.textSecondary,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    label,
                    style: TextStyle(
                      fontSize: 13,
                      color: selected ? palette.accent : palette.textPrimary,
                    ),
                  ),
                ),
                if (selected)
                  Icon(Icons.check, size: 16, color: palette.accent),
              ],
            ),
          );
        }

        return PopupMenuButton<_SortAction>(
          tooltip: '排序',
          offset: const Offset(0, 42),
          color: palette.sheet,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: BorderSide(color: palette.divider, width: 0.8),
          ),
          onSelected: _select,
          itemBuilder: (context) => [
            item(
              _SortAction.title,
              Icons.title,
              '歌名',
              selected: controller.field == SongSortField.title,
            ),
            item(
              _SortAction.artist,
              Icons.person_outline,
              '歌手',
              selected: controller.field == SongSortField.artist,
            ),
            item(
              _SortAction.album,
              Icons.album_outlined,
              '专辑',
              selected: controller.field == SongSortField.album,
            ),
            item(
              _SortAction.fileName,
              Icons.insert_drive_file_outlined,
              '文件名',
              selected: controller.field == SongSortField.fileName,
            ),
            item(
              _SortAction.createdAt,
              Icons.schedule,
              '创建时间',
              selected: controller.field == SongSortField.createdAt,
            ),
            const PopupMenuDivider(),
            item(
              _SortAction.ascending,
              Icons.arrow_upward,
              '升序',
              selected: controller.ascending,
            ),
            item(
              _SortAction.descending,
              Icons.arrow_downward,
              '降序',
              selected: !controller.ascending,
            ),
          ],
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
            child: Icon(Icons.sort, size: 21, color: palette.textPrimary),
          ),
        );
      },
    );
  }
}
