import 'dart:io';
import 'dart:typed_data';

Future<Uint8List?> deflateRawBytes(Uint8List input) async {
  final encoded = ZLibEncoder(raw: true, level: 6).convert(input);
  return Uint8List.fromList(encoded);
}

Future<Uint8List> inflateRawBytes(Uint8List compressed) async {
  final decoded = ZLibDecoder(raw: true).convert(compressed);
  return Uint8List.fromList(decoded);
}
