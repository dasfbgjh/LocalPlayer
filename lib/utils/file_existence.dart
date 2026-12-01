import 'dart:io';

// 批量检查媒体文件是否仍然存在，避免逐条同步阻塞
Future<Set<String>> findMissingPaths(
  List<String> paths, {
  int batchSize = 24,
}) async {
  final missing = <String>{};

  for (var i = 0; i < paths.length; i += batchSize) {
    final end = i + batchSize > paths.length ? paths.length : i + batchSize;
    final batch = paths.sublist(i, end);
    final results = await Future.wait(batch.map(_exists));
    for (var j = 0; j < batch.length; j++) {
      if (!results[j]) missing.add(batch[j]);
    }
  }

  return missing;
}

Future<bool> _exists(String path) async {
  if (path.isEmpty) return false;
  if (path.startsWith('content://')) return true;
  try {
    return await File(path).exists();
  } catch (_) {
    return true;
  }
}
