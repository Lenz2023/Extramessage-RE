import 'dart:convert';
import 'dart:typed_data';

import 'save_zlib_io.dart' if (dart.library.js_interop) 'save_zlib_web.dart';

/// Pure-Dart PKZIP 2.0 archive encoder/decoder (STORE & DEFLATE, UTF-8 names,
/// IEEE 802.3 CRC-32). Produces universal `.zip` archives compatible with
/// Android, Windows, macOS, and standard zip tools with zero extra plugins.
class SaveArchive {
  static final Uint32List _crcTable = _buildCrcTable();

  static Uint32List _buildCrcTable() {
    final table = Uint32List(256);
    for (int i = 0; i < 256; i++) {
      int c = i;
      for (int k = 0; k < 8; k++) {
        c = (c & 1) != 0 ? (0xEDB88320 ^ (c >>> 1)) : (c >>> 1);
      }
      table[i] = c;
    }
    return table;
  }

  static int crc32(Uint8List bytes) {
    int c = 0xFFFFFFFF;
    for (int i = 0; i < bytes.length; i++) {
      c = _crcTable[(c ^ bytes[i]) & 0xFF] ^ (c >>> 8);
    }
    return (c ^ 0xFFFFFFFF) & 0xFFFFFFFF;
  }

  static bool looksLikeZip(Uint8List bytes) {
    return bytes.length >= 22 &&
        bytes[0] == 0x50 &&
        bytes[1] == 0x4B &&
        (bytes[2] == 0x03 || bytes[2] == 0x05) &&
        (bytes[3] == 0x04 || bytes[3] == 0x06);
  }

  static (int dosTime, int dosDate) _dosTimestamp(DateTime dt) {
    final year = dt.year.clamp(1980, 2107);
    final dosTime =
        ((dt.hour & 0x1F) << 11) |
        ((dt.minute & 0x3F) << 5) |
        ((dt.second ~/ 2) & 0x1F);
    final dosDate =
        (((year - 1980) & 0x7F) << 9) |
        ((dt.month & 0x0F) << 5) |
        (dt.day & 0x1F);
    return (dosTime, dosDate);
  }

  static void _u16(BytesBuilder b, int v) {
    b.addByte(v & 0xFF);
    b.addByte((v >> 8) & 0xFF);
  }

  static void _u32(BytesBuilder b, int v) {
    b.addByte(v & 0xFF);
    b.addByte((v >> 8) & 0xFF);
    b.addByte((v >> 16) & 0xFF);
    b.addByte((v >> 24) & 0xFF);
  }

  static int _readU16(ByteData d, int offset) =>
      d.getUint16(offset, Endian.little);

  static int _readU32(ByteData d, int offset) =>
      d.getUint32(offset, Endian.little);

  /// Encodes `{filename: rawBytes}` into a standard PKZIP 2.0 archive.
  static Future<Uint8List> encodeZip(
    Map<String, Uint8List> files, {
    DateTime? timestamp,
  }) async {
    final now = timestamp ?? DateTime.now();
    final (dosTime, dosDate) = _dosTimestamp(now);
    final body = BytesBuilder(copy: false);
    final central = BytesBuilder(copy: false);
    int entryCount = 0;

    for (final entry in files.entries) {
      final nameBytes = Uint8List.fromList(utf8.encode(entry.key));
      final raw = entry.value;
      final crc = crc32(raw);

      int method = 0; // STORE
      Uint8List payload = raw;
      if (raw.length > 64) {
        final deflated = await deflateRawBytes(raw);
        if (deflated != null && deflated.length < raw.length) {
          method = 8; // DEFLATE
          payload = deflated;
        }
      }

      final localOffset = body.length;
      // Local File Header (30 bytes + name)
      _u32(body, 0x04034B50);
      _u16(body, 20); // version needed 2.0
      _u16(body, 0x0800); // UTF-8 filename flag
      _u16(body, method);
      _u16(body, dosTime);
      _u16(body, dosDate);
      _u32(body, crc);
      _u32(body, payload.length);
      _u32(body, raw.length);
      _u16(body, nameBytes.length);
      _u16(body, 0); // extra len
      body.add(nameBytes);
      body.add(payload);

      // Central Directory File Header (46 bytes + name)
      _u32(central, 0x02014B50);
      _u16(central, 20); // version made by
      _u16(central, 20); // version needed
      _u16(central, 0x0800); // UTF-8 filename flag
      _u16(central, method);
      _u16(central, dosTime);
      _u16(central, dosDate);
      _u32(central, crc);
      _u32(central, payload.length);
      _u32(central, raw.length);
      _u16(central, nameBytes.length);
      _u16(central, 0); // extra len
      _u16(central, 0); // comment len
      _u16(central, 0); // disk start
      _u16(central, 0); // internal attrs
      _u32(central, 0); // external attrs
      _u32(central, localOffset);
      central.add(nameBytes);
      entryCount++;
    }

    final centralOffset = body.length;
    final centralBytes = central.toBytes();
    body.add(centralBytes);

    // End of Central Directory Record (22 bytes)
    _u32(body, 0x06054B50);
    _u16(body, 0); // disk number
    _u16(body, 0); // central dir start disk
    _u16(body, entryCount);
    _u16(body, entryCount);
    _u32(body, centralBytes.length);
    _u32(body, centralOffset);
    _u16(body, 0); // comment len

    return body.toBytes();
  }

  /// Decodes a standard PKZIP archive into `{filename: rawBytes}`.
  /// Supports STORE (0) and DEFLATE (8), plus archives with data descriptors.
  static Future<Map<String, Uint8List>> decodeZip(Uint8List zipBytes) async {
    if (zipBytes.length < 22) {
      throw const FormatException('压缩包不完整或已损坏');
    }
    final data = ByteData.sublistView(zipBytes);

    // Scan backwards for End of Central Directory signature (0x06054B50)
    final minOffset = zipBytes.length > 65557 ? zipBytes.length - 65557 : 0;
    int eocdOffset = -1;
    for (int i = zipBytes.length - 22; i >= minOffset; i--) {
      if (_readU32(data, i) == 0x06054B50) {
        final commentLen = _readU16(data, i + 20);
        if (i + 22 + commentLen == zipBytes.length) {
          eocdOffset = i;
          break;
        }
      }
    }
    if (eocdOffset < 0) {
      throw const FormatException('无法识别 ZIP 压缩包目录结构');
    }

    final totalEntries = _readU16(data, eocdOffset + 10);
    final cdSize = _readU32(data, eocdOffset + 12);
    final cdOffset = _readU32(data, eocdOffset + 16);
    if (cdOffset + cdSize > zipBytes.length) {
      throw const FormatException('ZIP 压缩包目录越界，文件可能已损坏');
    }

    final out = <String, Uint8List>{};
    int cursor = cdOffset;
    for (int i = 0; i < totalEntries; i++) {
      if (cursor + 46 > zipBytes.length ||
          _readU32(data, cursor) != 0x02014B50) {
        throw const FormatException('ZIP 压缩包条目头损坏');
      }
      final flags = _readU16(data, cursor + 8);
      if ((flags & 0x0001) != 0) {
        throw const FormatException('暂不支持加密的 ZIP 压缩包');
      }
      final method = _readU16(data, cursor + 10);
      final expectedCrc = _readU32(data, cursor + 16);
      final compSize = _readU32(data, cursor + 20);
      final uncompSize = _readU32(data, cursor + 24);
      final nameLen = _readU16(data, cursor + 28);
      final extraLen = _readU16(data, cursor + 30);
      final commentLen = _readU16(data, cursor + 32);
      final localOffset = _readU32(data, cursor + 42);

      if (cursor + 46 + nameLen + extraLen + commentLen > zipBytes.length) {
        throw const FormatException('ZIP 压缩包条目长度异常');
      }
      final name = utf8.decode(
        zipBytes.sublist(cursor + 46, cursor + 46 + nameLen),
        allowMalformed: true,
      );
      cursor += 46 + nameLen + extraLen + commentLen;

      if (name.endsWith('/')) continue; // skip directories
      if (uncompSize > 32 * 1024 * 1024) {
        throw const FormatException('压缩包内单文件超过 32MB 限制');
      }
      if (localOffset + 30 > zipBytes.length ||
          _readU32(data, localOffset) != 0x04034B50) {
        throw const FormatException('ZIP 本地文件头损坏');
      }
      final localNameLen = _readU16(data, localOffset + 26);
      final localExtraLen = _readU16(data, localOffset + 28);
      final payloadStart = localOffset + 30 + localNameLen + localExtraLen;
      final payloadEnd = payloadStart + compSize;
      if (payloadEnd > zipBytes.length) {
        throw const FormatException('ZIP 文件内容被截断');
      }
      final compressed = Uint8List.sublistView(zipBytes, payloadStart, payloadEnd);
      final Uint8List raw;
      if (method == 0) {
        raw = Uint8List.fromList(compressed);
      } else if (method == 8) {
        try {
          raw = await inflateRawBytes(compressed);
        } catch (_) {
          throw const FormatException('ZIP 内容解压失败，文件可能已损坏');
        }
      } else {
        throw FormatException('不支持的 ZIP 压缩算法 (method=$method)');
      }

      if (raw.length != uncompSize || crc32(raw) != expectedCrc) {
        throw const FormatException('ZIP 文件校验未通过，文件可能已损坏');
      }
      out[name] = raw;
    }

    return out;
  }
}
