import 'dart:typed_data';

/// Browser download on web; elsewhere returns false and the caller shares
/// the file through the system share sheet instead.
Future<bool> downloadFile(Uint8List bytes, String name, String mime) async =>
    false;
