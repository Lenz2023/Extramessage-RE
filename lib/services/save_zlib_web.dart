import 'dart:js_interop';
import 'dart:typed_data';

import 'package:web/web.dart' as web;

/// Web writes standard uncompressed (STORE) ZIP entries so export is instant
/// everywhere; deflate-raw archives exported from Android are still inflated.
Future<Uint8List?> deflateRawBytes(Uint8List input) async => null;

Future<Uint8List> inflateRawBytes(Uint8List compressed) async {
  final ds = web.DecompressionStream('deflate-raw');
  final writer = ds.writable.getWriter();
  writer.write(compressed.toJS);
  writer.close();
  final resp = web.Response(ds.readable as JSAny?);
  final buf = await resp.arrayBuffer().toDart;
  return buf.toDart.asUint8List();
}
