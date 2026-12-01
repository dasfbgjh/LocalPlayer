import 'song_model.dart';

class PlaylistModel {
  final String id;
  final String name;
  final List<SongModel> songs;
  final DateTime createdAt;

  PlaylistModel({
    required this.id,
    required this.name,
    required this.songs,
    required this.createdAt,
  });

  PlaylistModel copyWith({
    String? id,
    String? name,
    List<SongModel>? songs,
    DateTime? createdAt,
  }) {
    return PlaylistModel(
      id: id ?? this.id,
      name: name ?? this.name,
      songs: songs ?? this.songs,
      createdAt: createdAt ?? this.createdAt,
    );
  }
}
