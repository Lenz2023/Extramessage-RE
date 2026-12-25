import 'dart:convert';
import 'dart:typed_data';

import 'asset_zlib_io.dart'
    if (dart.library.js_interop) 'asset_zlib_web.dart';

/// In-memory asset container decryptor with integrity verification.
/// Mirrors tools/pack_encrypted_assets.py so plaintext JSON never ships in APK/IPA/Web.
class AssetCipher {
  static const List<int> _kPartA = [
    0x4D,
    0x69,
    0x6B,
    0x6F,
    0x2D,
    0x59,
    0x53,
    0x4A,
  ];
  static const List<int> _kPartB = [
    0x32,
    0x30,
    0x32,
    0x36,
    0x23,
    0x44,
    0x65,
    0x6D,
  ];
  static const int _kMask = 0x5A;
  static const int _headerLen = 28; // 4 magic + 4 len + 4 adler32 + 16 salt

  static Uint8List _deriveBaseKey() {
    final out = Uint8List(16);
    for (var i = 0; i < 8; i++) {
      out[i] = (_kPartA[i] ^ _kMask ^ (i * 17)) & 0xFF;
      out[i + 8] = (_kPartB[i] ^ (_kMask ^ 0x3C) ^ ((i + 8) * 31)) & 0xFF;
    }
    return out;
  }

  /// Exact unsigned 32-bit multiplication safe on both Dart VM (64-bit int)
  /// and Flutter Web / JavaScript (53-bit IEEE-754 double).
  static int _mul32(int a, int b) {
    final ua = a & 0xFFFFFFFF;
    final ub = b & 0xFFFFFFFF;
    final al = ua & 0xFFFF;
    final ah = (ua >>> 16) & 0xFFFF;
    return ((al * ub) + (((ah * ub) & 0xFFFF) << 16)) & 0xFFFFFFFF;
  }

  static int _mix32(int x) {
    var v = x & 0xFFFFFFFF;
    v ^= (v >>> 16);
    v = _mul32(v, 0x7FEB352D);
    v ^= (v >>> 15);
    v = _mul32(v, 0x846CA68B);
    v ^= (v >>> 16);
    return v & 0xFFFFFFFF;
  }

  static int _readU32Be(Uint8List data, int offset) {
    return ((data[offset] << 24) |
            (data[offset + 1] << 16) |
            (data[offset + 2] << 8) |
            data[offset + 3]) &
        0xFFFFFFFF;
  }

  static void _writeU32Be(Uint8List dst, int offset, int value) {
    dst[offset] = (value >>> 24) & 0xFF;
    dst[offset + 1] = (value >>> 16) & 0xFF;
    dst[offset + 2] = (value >>> 8) & 0xFF;
    dst[offset + 3] = value & 0xFF;
  }

  static Uint8List _keystream(Uint8List baseKey, Uint8List salt, int length) {
    var s0 = _readU32Be(baseKey, 0) ^ _readU32Be(salt, 0);
    var s1 = _readU32Be(baseKey, 4) ^ _readU32Be(salt, 4);
    var s2 = _readU32Be(baseKey, 8) ^ _readU32Be(salt, 8);
    var s3 = _readU32Be(baseKey, 12) ^ _readU32Be(salt, 12);

    final out = Uint8List(length);
    final block = Uint8List(16);
    var pos = 0;
    var counter = 0;
    while (pos < length) {
      s0 = _mix32(s0 + 0x9E3779B9 + counter);
      s1 = _mix32(s1 ^ s0 ^ 0x85EBCA6B);
      s2 = _mix32(s2 + s1 + 0xC2B2AE35);
      s3 = _mix32(s3 ^ s2 ^ counter);
      _writeU32Be(block, 0, s0 ^ s2);
      _writeU32Be(block, 4, s1 ^ s3);
      _writeU32Be(block, 8, (s0 + s3) & 0xFFFFFFFF);
      _writeU32Be(block, 12, (s1 + s2) & 0xFFFFFFFF);
      final remaining = length - pos;
      final take = remaining < 16 ? remaining : 16;
      for (var i = 0; i < take; i++) {
        out[pos + i] = block[i];
      }
      pos += take;
      counter = (counter + 1) & 0xFFFFFFFF;
    }
    return out;
  }

  static int _adler32(Uint8List bytes) {
    const mod = 65521;
    var a = 1;
    var b = 0;
    for (var i = 0; i < bytes.length; i++) {
      a = (a + bytes[i]) % mod;
      b = (b + a) % mod;
    }
    return ((b << 16) | a) & 0xFFFFFFFF;
  }

  /// Decrypts a packed YSC1 blob in memory and verifies its integrity checksum.
  static Future<String> decryptToUtf8(Uint8List packed) async {
    if (packed.length < _headerLen) {
      throw const FormatException('Corrupted asset container (truncated)');
    }
    if (packed[0] != 0x59 ||
        packed[1] != 0x53 ||
        packed[2] != 0x43 ||
        packed[3] != 0x31) {
      throw const FormatException('Invalid asset container signature');
    }
    final expectedLen = _readU32Be(packed, 4);
    final expectedChecksum = _readU32Be(packed, 8);
    if (packed.length - _headerLen != expectedLen) {
      throw const FormatException('Asset container length mismatch');
    }

    final salt = Uint8List.sublistView(packed, 12, _headerLen);
    final cipher = Uint8List.sublistView(packed, _headerLen);
    final ks = _keystream(_deriveBaseKey(), salt, expectedLen);

    final compressed = Uint8List(expectedLen);
    for (var i = 0; i < expectedLen; i++) {
      compressed[i] = cipher[i] ^ ks[i];
    }

    final actualChecksum = _adler32(compressed);
    if (actualChecksum != expectedChecksum) {
      throw const FormatException('Asset integrity verification failed');
    }

    final rawBytes = await decodeZlibBytes(compressed);
    return utf8.decode(rawBytes);
  }
}
