import 'dart:js_interop';

import 'package:web/web.dart' as web;

/// Saves [content] as a text file through the browser's download mechanism.
void downloadTextFile(String fileName, String content) {
  final blob = web.Blob([content.toJS].toJS, web.BlobPropertyBag(type: 'text/plain'));
  final url = web.URL.createObjectURL(blob);
  final anchor = web.HTMLAnchorElement()
    ..href = url
    ..download = fileName;
  anchor.click();
  web.URL.revokeObjectURL(url);
}
