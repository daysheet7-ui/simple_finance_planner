import 'dart:typed_data';

import 'package:share_plus/share_plus.dart';

Future<void> shareExcelBytes({
  required Uint8List bytes,
  required String filename,
  required String subject,
}) async {
  await Share.shareXFiles(
    [
      XFile.fromData(
        bytes,
        mimeType:
            'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
        name: filename,
      ),
    ],
    subject: subject,
  );
}
