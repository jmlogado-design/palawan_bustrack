// lib/utils/file_save_web.dart — browser download, no package needed.
//
// A downloadable file on the web is a Blob + an <a download> click. dart:html
// is deprecated in favour of package:web, but this project adds no packages,
// so we use it and silence the deprecation notice for this one file.
// ignore_for_file: deprecated_member_use, avoid_web_libraries_in_flutter
import 'dart:html' as html;
import 'dart:typed_data';

Future<String> saveBytesFile(String fileName, Uint8List bytes) async {
  final blob = html.Blob(
    <Object>[bytes],
    'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
  );
  final url = html.Url.createObjectUrlFromBlob(blob);
  final anchor = html.AnchorElement(href: url)
    ..download = fileName
    ..style.display = 'none';
  html.document.body?.children.add(anchor);
  anchor.click();
  anchor.remove();
  html.Url.revokeObjectUrl(url);
  return 'Download started: $fileName (check your Downloads folder)';
}
