import 'dart:io';
import 'dart:typed_data';

Future<List<int>> decodeZlibBytes(Uint8List compressed) async {
  return zlib.decode(compressed);
}
