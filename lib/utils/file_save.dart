// lib/utils/file_save.dart — picks the right implementation at build time.
//
//   web    -> lib/utils/file_save_web.dart   (browser download)
//   mobile -> lib/utils/file_save_io.dart    (writes a real file)
//   other  -> lib/utils/file_save_stub.dart  (says it cannot)
//
// Nothing else in the app needs to know which one was chosen.
export 'file_save_stub.dart'
    if (dart.library.io) 'file_save_io.dart'
    if (dart.library.html) 'file_save_web.dart';
