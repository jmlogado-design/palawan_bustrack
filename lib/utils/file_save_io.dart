// lib/utils/file_save_io.dart — Android / iOS / desktop: write the bytes and
// tell the user the exact path.
import 'dart:io';
import 'dart:typed_data';

Future<String> saveBytesFile(String fileName, Uint8List bytes) async {
  // Try the phone's Downloads folder first (works on most devices where the
  // app may write there); fall back to the app's own cache directory, which is
  // always allowed.
  final candidates = <Directory>[
    Directory('/storage/emulated/0/Download'),
    Directory('/storage/emulated/0/Downloads'),
    Directory.systemTemp,
  ];

  for (final dir in candidates) {
    try {
      if (!dir.existsSync()) continue;
      final file = File('${dir.path}${Platform.pathSeparator}$fileName');
      await file.writeAsBytes(bytes, flush: true);
      return 'Saved: ${file.path}';
    } catch (_) {
      // try the next one
    }
  }

  final fallback = File(
      '${Directory.systemTemp.path}${Platform.pathSeparator}$fileName');
  await fallback.writeAsBytes(bytes, flush: true);
  return 'Saved: ${fallback.path}';
}
