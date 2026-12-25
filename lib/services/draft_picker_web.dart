import 'dart:async';
import 'dart:js_interop';

import 'package:web/web.dart' as web;

Future<Map<String, List<int>>> pickDraftFiles() async {
  final input = web.HTMLInputElement()
    ..type = 'file'
    ..multiple = true
    ..accept = '.json';
  final selection = Completer<web.FileList?>();
  input.addEventListener(
    'change',
    ((web.Event _) {
      selection.complete(input.files);
    }).toJS,
  );
  input.addEventListener(
    'cancel',
    ((web.Event _) {
      selection.complete(null);
    }).toJS,
  );
  input.click();
  final files = await selection.future;
  return {
    if (files != null)
      for (var i = 0; i < files.length; i++)
        files.item(i)!.name: (await files.item(i)!.arrayBuffer().toDart).toDart
            .asUint8List(),
  };
}
