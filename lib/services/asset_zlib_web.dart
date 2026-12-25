import 'dart:js_interop';
import 'dart:typed_data';

import 'package:web/web.dart' as web;

Future<List<int>> decodeZlibBytes(Uint8List compressed) async {
  final ds = web.DecompressionStream('deflate');
  final writer = ds.writable.getWriter();
  writer.write(compressed.toJS);
  writer.close();
  final resp = web.Response(ds.readable as JSAny?);
  final buf = await resp.arrayBuffer().toDart;
  return buf.toDart.asUint8List();
}
