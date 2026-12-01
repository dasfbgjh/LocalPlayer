import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

// 给下载完成的音频文件写入标签：封面（专辑图）、歌名、歌手、专辑。
// 只处理 mp3（ID3v2.3 APIC 帧）与 flac（PICTURE 元数据块），其余格式原样保留。
// 写入过程统一走临时文件，全部成功后才替换原文件，避免中途失败把音频弄坏。
class AudioTagWriter {
  static const List<int> _flacMagic = <int>[0x66, 0x4C, 0x61, 0x43];

  // 返回是否真的写入了标签，失败不抛异常，交给调用方忽略即可
  static Future<bool> embed({
    required String path,
    required String title,
    String artist = '',
    String album = '',
    Uint8List? cover,
  }) async {
    final file = File(path);
    if (!await file.exists()) return false;

    final head = await _readHead(file, 4);
    if (head.length < 4) return false;

    final tag = _Tag(title: title, artist: artist, album: album);

    // flac 以 fLaC 魔数开头
    if (_startsWith(head, _flacMagic)) {
      return _writeFlac(file, tag, cover);
    }
    // mp3 可能带 ID3v2 头，也可能是直接以帧同步开头
    final hasId3 = head[0] == 0x49 && head[1] == 0x44 && head[2] == 0x33;
    // 帧同步后 Layer 位不能为保留值，否则是 ADTS AAC 这类同样以 0xFF 开头的格式
    final hasSync =
        head[0] == 0xFF && (head[1] & 0xE0) == 0xE0 && (head[1] & 0x06) != 0;
    if (hasId3 || hasSync) {
      return _writeMp3(file, tag, cover);
    }
    return false;
  }

  static Future<bool> _writeMp3(File file, _Tag tag, Uint8List? cover) async {
    RandomAccessFile? raf;
    File? temp;
    try {
      raf = await file.open();
      final audioStart = await _mp3AudioStart(raf);

      temp = File('${file.path}.tagtmp');
      final sink = temp.openWrite();
      try {
        sink.add(_id3v2(tag, cover));
        await _copyRange(raf, audioStart, sink);
      } finally {
        await sink.flush();
        await sink.close();
      }

      await raf.close();
      raf = null;
      await file.delete();
      await temp.rename(file.path);
      temp = null;
      return true;
    } catch (_) {
      return false;
    } finally {
      try {
        await raf?.close();
      } catch (_) {}
      if (temp != null) {
        try {
          if (await temp.exists()) await temp.delete();
        } catch (_) {}
      }
    }
  }

  static Future<bool> _writeFlac(File file, _Tag tag, Uint8List? cover) async {
    RandomAccessFile? raf;
    File? temp;
    try {
      raf = await file.open();

      // 逐个读取元数据块，跳过旧的 VORBIS_COMMENT(4) 与 PICTURE(6)
      final blocks = <Uint8List>[];
      var pos = 4;
      var audioStart = -1;
      for (var i = 0; i < 64; i += 1) {
        await raf.setPosition(pos);
        final head = await raf.read(4);
        if (head.length < 4) return false;
        final isLast = (head[0] & 0x80) != 0;
        final type = head[0] & 0x7F;
        final length = (head[1] << 16) | (head[2] << 8) | head[3];
        pos += 4;
        final payload = await _readRange(raf, pos, length);
        if (payload == null) return false;
        pos += length;

        if (type != 4 && type != 6) {
          blocks.add(_flacBlock(type, payload, false));
        }
        if (isLast) {
          audioStart = pos;
          break;
        }
      }
      if (audioStart < 0) return false;

      final out = BytesBuilder(copy: false);
      out.add(_flacMagic);
      final written = <Uint8List>[
        ...blocks,
        _vorbisCommentBlock(tag),
        if (cover != null) _pictureBlock(cover),
      ];
      for (var i = 0; i < written.length; i += 1) {
        final raw = written[i];
        // 只有最后一块带 isLast 标记，告诉解码器元数据到此结束
        raw[0] = i == written.length - 1 ? raw[0] | 0x80 : raw[0] & 0x7F;
        out.add(raw);
      }

      temp = File('${file.path}.tagtmp');
      final sink = temp.openWrite();
      try {
        sink.add(out.takeBytes());
        await _copyRange(raf, audioStart, sink);
      } finally {
        await sink.flush();
        await sink.close();
      }

      await raf.close();
      raf = null;
      await file.delete();
      await temp.rename(file.path);
      temp = null;
      return true;
    } catch (_) {
      return false;
    } finally {
      try {
        await raf?.close();
      } catch (_) {}
      if (temp != null) {
        try {
          if (await temp.exists()) await temp.delete();
        } catch (_) {}
      }
    }
  }

  // 已有 ID3v2 标签需要整体丢弃，避免出现两个标签头
  static Future<int> _mp3AudioStart(RandomAccessFile raf) async {
    await raf.setPosition(0);
    final head = await raf.read(10);
    if (head.length < 10) return 0;
    if (head[0] != 0x49 || head[1] != 0x44 || head[2] != 0x33) return 0;

    final flags = head[5];
    final size = (head[6] & 0x7F) << 21 |
        (head[7] & 0x7F) << 14 |
        (head[8] & 0x7F) << 7 |
        (head[9] & 0x7F);
    var total = 10 + size;
    // ID3v2.4 的 footer 额外占 10 字节
    if ((flags & 0x10) != 0) total += 10;

    final length = await raf.length();
    // 头部大小异常时按无标签处理，避免把整个文件当成标签切掉
    if (total <= 0 || total >= length) return 0;
    return total;
  }

  static Uint8List _id3v2(_Tag tag, Uint8List? cover) {
    final frames = BytesBuilder(copy: false);

    void addText(String id, String value) {
      if (value.isEmpty) return;
      final payload = BytesBuilder(copy: false);
      payload.addByte(0x01); // 编码 0x01 = UTF-16（带 BOM），兼容中文
      payload.add(_utf16(value));
      frames.add(_id3Frame(id, payload.takeBytes()));
    }

    addText('TIT2', tag.title);
    addText('TPE1', tag.artist);
    addText('TALB', tag.album);
    if (cover != null && cover.isNotEmpty) {
      final image = _imageInfo(cover);
      final mime = image?.mime ?? 'image/jpeg';
      final payload = BytesBuilder(copy: false);
      payload.addByte(0x00); // APIC 的 mime / 描述用 ISO-8859-1
      payload.add(ascii.encode(mime));
      payload.addByte(0x00);
      payload.addByte(0x03); // 图片类型 3 = 专辑封面
      payload.addByte(0x00); // 空描述
      payload.add(cover);
      frames.add(_id3Frame('APIC', payload.takeBytes()));
    }

    final body = frames.takeBytes();
    final out = BytesBuilder(copy: false);
    out.add(<int>[0x49, 0x44, 0x33, 0x03, 0x00, 0x00]);
    out.add(_syncSafe(body.length));
    out.add(body);
    return out.takeBytes();
  }

  static Uint8List _id3Frame(String id, Uint8List payload) {
    final out = BytesBuilder(copy: false);
    out.add(ascii.encode(id));
    out.add(_uint32BE(payload.length)); // ID3v2.3 帧长度是普通大端
    out.add(<int>[0x00, 0x00]);
    out.add(payload);
    return out.takeBytes();
  }

  static Uint8List _vorbisCommentBlock(_Tag tag) {
    const vendor = 'LocalPlayer';
    final comments = <String>[];
    if (tag.title.isNotEmpty) comments.add('TITLE=${tag.title}');
    if (tag.artist.isNotEmpty) comments.add('ARTIST=${tag.artist}');
    if (tag.album.isNotEmpty) comments.add('ALBUM=${tag.album}');

    final payload = BytesBuilder(copy: false);
    payload.add(_uint32LE(vendor.length));
    payload.add(ascii.encode(vendor));
    payload.add(_uint32LE(comments.length));
    for (final comment in comments) {
      final bytes = utf8.encode(comment);
      payload.add(_uint32LE(bytes.length));
      payload.add(bytes);
    }
    return _flacBlock(4, payload.takeBytes(), false);
  }

  static Uint8List _pictureBlock(Uint8List cover) {
    final image = _imageInfo(cover);
    final mime = image?.mime ?? 'image/jpeg';
    final payload = BytesBuilder(copy: false);
    payload.add(_uint32BE(3)); // 3 = Front Cover，即专辑封面
    payload.add(_uint32BE(mime.length));
    payload.add(ascii.encode(mime));
    payload.add(_uint32BE(0)); // 空描述
    payload.add(_uint32BE(image?.width ?? 0));
    payload.add(_uint32BE(image?.height ?? 0));
    payload.add(_uint32BE(image?.depth ?? 24));
    payload.add(_uint32BE(0)); // 索引色数量，非调色板图片为 0
    payload.add(_uint32BE(cover.length));
    payload.add(cover);
    return _flacBlock(6, payload.takeBytes(), false);
  }

  static Uint8List _flacBlock(int type, Uint8List payload, bool isLast) {
    final length = payload.length;
    final head = <int>[
      (isLast ? 0x80 : 0x00) | (type & 0x7F),
      (length >> 16) & 0xFF,
      (length >> 8) & 0xFF,
      length & 0xFF,
    ];
    final out = BytesBuilder(copy: false);
    out.add(head);
    out.add(payload);
    return out.takeBytes();
  }

  // 只解析封面尺寸与格式，拿不到尺寸时按 jpeg 24 位兜底
  static _ImageInfo? _imageInfo(Uint8List bytes) {
    if (bytes.length > 26 &&
        bytes[0] == 0x89 &&
        bytes[1] == 0x50 &&
        bytes[2] == 0x4E &&
        bytes[3] == 0x47) {
      final width = _readUint32BE(bytes, 16);
      final height = _readUint32BE(bytes, 20);
      final colorType = bytes[25];
      final depth = colorType == 4 || colorType == 6 ? 32 : 24;
      return _ImageInfo('image/png', width, height, depth);
    }

    if (bytes.length > 4 && bytes[0] == 0xFF && bytes[1] == 0xD8) {
      var pos = 2;
      while (pos + 9 < bytes.length) {
        if (bytes[pos] != 0xFF) {
          pos += 1;
          continue;
        }
        final marker = bytes[pos + 1];
        if (marker == 0xFF) {
          pos += 1;
          continue;
        }
        // 无长度字段的标记直接跳过
        if (marker == 0xD8 ||
            marker == 0x01 ||
            (marker >= 0xD0 && marker <= 0xD7)) {
          pos += 2;
          continue;
        }
        final length = _readUint16BE(bytes, pos + 2);
        final isSof = marker >= 0xC0 &&
            marker <= 0xCF &&
            marker != 0xC4 &&
            marker != 0xC8 &&
            marker != 0xCC;
        if (isSof) {
          final height = _readUint16BE(bytes, pos + 5);
          final width = _readUint16BE(bytes, pos + 7);
          return _ImageInfo('image/jpeg', width, height, 24);
        }
        if (length < 2) break;
        pos += 2 + length;
      }
      return const _ImageInfo('image/jpeg', 0, 0, 24);
    }
    if (bytes.length > 30 &&
        bytes[0] == 0x52 &&
        bytes[1] == 0x49 &&
        bytes[2] == 0x46 &&
        bytes[3] == 0x46 &&
        bytes[8] == 0x57 &&
        bytes[9] == 0x45 &&
        bytes[10] == 0x42 &&
        bytes[11] == 0x50) {
      // VP8X 扩展格式的宽高在画布字段里，其它 webp 变体解析较复杂，先只给格式
      if (bytes[12] == 0x56 &&
          bytes[13] == 0x50 &&
          bytes[14] == 0x38 &&
          bytes[15] == 0x58) {
        final width = _readUint24LE(bytes, 24) + 1;
        final height = _readUint24LE(bytes, 27) + 1;
        return _ImageInfo('image/webp', width, height, 32);
      }
      return const _ImageInfo('image/webp', 0, 0, 32);
    }
    return null;
  }

  static Future<Uint8List> _readHead(File file, int count) async {
    final raf = await file.open();
    try {
      return await raf.read(count);
    } catch (_) {
      return Uint8List(0);
    } finally {
      try {
        await raf.close();
      } catch (_) {}
    }
  }

  static Future<Uint8List?> _readRange(
    RandomAccessFile raf,
    int offset,
    int length,
  ) async {
    if (length < 0 || length > 32 * 1024 * 1024) return null;
    if (length == 0) return Uint8List(0);
    await raf.setPosition(offset);
    final buffer = BytesBuilder(copy: false);
    var remaining = length;
    while (remaining > 0) {
      final chunk = await raf.read(math.min(remaining, 1 << 16));
      if (chunk.isEmpty) return null;
      buffer.add(chunk);
      remaining -= chunk.length;
    }
    return buffer.takeBytes();
  }

  static Future<void> _copyRange(
    RandomAccessFile raf,
    int start,
    IOSink sink,
  ) async {
    final length = await raf.length();
    var pos = start;
    while (pos < length) {
      await raf.setPosition(pos);
      final chunk = await raf.read(math.min(1 << 16, length - pos));
      if (chunk.isEmpty) break;
      sink.add(chunk);
      pos += chunk.length;
    }
  }

  static Uint8List _utf16(String value) {
    final out = BytesBuilder(copy: false);
    out.add(<int>[0xFF, 0xFE]); // 小端 BOM
    for (final unit in value.codeUnits) {
      out.addByte(unit & 0xFF);
      out.addByte((unit >> 8) & 0xFF);
    }
    return out.takeBytes();
  }

  static Uint8List _syncSafe(int value) {
    final out = Uint8List(4);
    out[0] = (value >> 21) & 0x7F;
    out[1] = (value >> 14) & 0x7F;
    out[2] = (value >> 7) & 0x7F;
    out[3] = value & 0x7F;
    return out;
  }

  static Uint8List _uint32BE(int value) {
    final out = Uint8List(4);
    out[0] = (value >> 24) & 0xFF;
    out[1] = (value >> 16) & 0xFF;
    out[2] = (value >> 8) & 0xFF;
    out[3] = value & 0xFF;
    return out;
  }

  static Uint8List _uint32LE(int value) {
    final out = Uint8List(4);
    out[0] = value & 0xFF;
    out[1] = (value >> 8) & 0xFF;
    out[2] = (value >> 16) & 0xFF;
    out[3] = (value >> 24) & 0xFF;
    return out;
  }

  static int _readUint16BE(Uint8List bytes, int offset) =>
      (bytes[offset] << 8) | bytes[offset + 1];

  static int _readUint24LE(Uint8List bytes, int offset) =>
      bytes[offset] | (bytes[offset + 1] << 8) | (bytes[offset + 2] << 16);

  static int _readUint32BE(Uint8List bytes, int offset) =>
      (bytes[offset] << 24) |
      (bytes[offset + 1] << 16) |
      (bytes[offset + 2] << 8) |
      bytes[offset + 3];

  static bool _startsWith(Uint8List bytes, List<int> prefix) {
    if (bytes.length < prefix.length) return false;
    for (var i = 0; i < prefix.length; i += 1) {
      if (bytes[i] != prefix[i]) return false;
    }
    return true;
  }
}

class _Tag {
  final String title;
  final String artist;
  final String album;

  const _Tag({required this.title, this.artist = '', this.album = ''});
}

class _ImageInfo {
  final String mime;
  final int width;
  final int height;
  final int depth;

  const _ImageInfo(this.mime, this.width, this.height, this.depth);
}
