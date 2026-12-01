class ScanOptions {
  final bool excludeShortSongs;
  final bool excludeAmrMid;
  final bool excludeHiddenFolders;
  final int minDurationSeconds;
  final List<String> excludePaths;

  const ScanOptions({
    this.excludeShortSongs = true,
    this.excludeAmrMid = true,
    this.excludeHiddenFolders = true,
    this.minDurationSeconds = 60,
    this.excludePaths = const [],
  });

  ScanOptions copyWith({
    bool? excludeShortSongs,
    bool? excludeAmrMid,
    bool? excludeHiddenFolders,
    int? minDurationSeconds,
    List<String>? excludePaths,
  }) {
    return ScanOptions(
      excludeShortSongs: excludeShortSongs ?? this.excludeShortSongs,
      excludeAmrMid: excludeAmrMid ?? this.excludeAmrMid,
      excludeHiddenFolders: excludeHiddenFolders ?? this.excludeHiddenFolders,
      minDurationSeconds: minDurationSeconds ?? this.minDurationSeconds,
      excludePaths: excludePaths ?? this.excludePaths,
    );
  }
}
