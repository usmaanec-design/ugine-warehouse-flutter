import 'dart:typed_data';
import 'package:printing/printing.dart';

Future<void> downloadBytesFile({
  required Uint8List bytes,
  required String filename,
  required String mimeType,
}) async {
  // On mobile/desktop fallback, share/save via printing share helper
  await Printing.sharePdf(bytes: bytes, filename: filename);
}
