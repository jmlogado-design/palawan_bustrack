// lib/utils/file_save_stub.dart — used only when neither web nor IO exists.
import 'dart:typed_data';

/// No file system at all: tell the caller instead of pretending it worked.
Future<String> saveBytesFile(String fileName, Uint8List bytes) async =>
    'Cannot save $fileName on this platform.';
