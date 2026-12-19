import 'dart:typed_data';

import 'package:share_plus/share_plus.dart';

class SavedLocalFile {
  const SavedLocalFile({
    required this.fileName,
    required this.displayPath,
    required this.mimeType,
    this.localFilePath,
    this.bytes,
    this.savedToPublicFolder = false,
  });

  final String fileName;
  final String displayPath;
  final String mimeType;
  final String? localFilePath;
  final Uint8List? bytes;
  final bool savedToPublicFolder;
}

Future<void> requestDownloadNotificationPermissionIfNeeded() async {}

Future<SavedLocalFile> saveFileToAppFolder({
  required Uint8List bytes,
  required String fileName,
  required String mimeType,
  required String subFolder,
  bool showNotification = true,
  String? notificationTitle,
  bool replaceExisting = false,
}) async {
  await Share.shareXFiles(
    [XFile.fromData(bytes, mimeType: mimeType, name: fileName)],
    subject: fileName,
  );
  return SavedLocalFile(
    fileName: fileName,
    displayPath: 'Download/$fileName',
    mimeType: mimeType,
    bytes: bytes,
    savedToPublicFolder: false,
  );
}

Future<void> shareSavedLocalFile(
  SavedLocalFile saved, {
  required String subject,
}) async {
  if (saved.bytes == null) return;
  await Share.shareXFiles(
    [XFile.fromData(saved.bytes!, mimeType: saved.mimeType, name: saved.fileName)],
    subject: subject,
  );
}
