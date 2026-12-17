import 'dart:io';

import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

const _storageChannel =
    MethodChannel('com.simplefinancialplanner.app/local_storage');

class SavedLocalFile {
  const SavedLocalFile({
    required this.fileName,
    required this.displayPath,
    required this.mimeType,
    this.localFilePath,
    this.bytes,
    this.savedToPublicFolder = true,
  });

  final String fileName;
  final String displayPath;
  final String mimeType;
  final String? localFilePath;
  final Uint8List? bytes;
  final bool savedToPublicFolder;
}

/// Menyimpan bytes file (Backup .sqlite, Rekening Koran .pdf / .xlsx) langsung
/// ke folder aplikasi `Download/fimo by daysheet/<subFolder>/` di HP Android
/// (tanpa izin tambahan di Android 10+) sekaligus menyiapkan salinan cache lokal
/// agar pengguna tetap bisa menekan tombol "Bagikan" bila dibutuhkan.
Future<SavedLocalFile> saveFileToAppFolder({
  required Uint8List bytes,
  required String fileName,
  required String mimeType,
  required String subFolder,
}) async {
  // 1. Siapkan salinan cache lokal untuk opsi "Bagikan" instan
  final tempDir = await getTemporaryDirectory();
  final exportCacheDir = Directory(p.join(tempDir.path, 'fimo_exports'));
  if (!await exportCacheDir.exists()) {
    await exportCacheDir.create(recursive: true);
  }
  final cacheFile = File(p.join(exportCacheDir.path, fileName));
  await cacheFile.writeAsBytes(bytes, flush: true);

  // 2. Simpan langsung ke folder publik Download/fimo by daysheet/... di Android
  if (Platform.isAndroid) {
    final fullSub = 'fimo by daysheet/$subFolder';
    final res = await _storageChannel.invokeMapMethod<String, dynamic>(
      'saveToPublicDownloads',
      <String, dynamic>{
        'fileName': fileName,
        'mimeType': mimeType,
        'subFolder': fullSub,
        'bytes': bytes,
      },
    );
    final displayPath =
        (res?['displayPath'] as String?) ?? 'Download/$fullSub/$fileName';
    return SavedLocalFile(
      fileName: fileName,
      displayPath: displayPath,
      mimeType: mimeType,
      localFilePath: cacheFile.path,
      bytes: bytes,
      savedToPublicFolder: res?['savedToPublicFolder'] == true,
    );
  }

  // 3. Platform IO selain Android (iOS / Windows / Desktop): simpan ke folder dokumen app
  final docsDir = await getApplicationDocumentsDirectory();
  final targetDir = Directory(p.join(docsDir.path, 'fimo by daysheet', subFolder));
  if (!await targetDir.exists()) {
    await targetDir.create(recursive: true);
  }
  final savedFile = File(p.join(targetDir.path, fileName));
  await savedFile.writeAsBytes(bytes, flush: true);

  return SavedLocalFile(
    fileName: fileName,
    displayPath: 'fimo by daysheet/$subFolder/$fileName',
    mimeType: mimeType,
    localFilePath: savedFile.path,
    bytes: bytes,
    savedToPublicFolder: true,
  );
}

/// Membagikan file yang sudah tersimpan melalui Share Sheet native (WA, Drive, Email, dll.).
Future<void> shareSavedLocalFile(
  SavedLocalFile saved, {
  required String subject,
}) async {
  final path = saved.localFilePath;
  if (path != null && await File(path).exists()) {
    await Share.shareXFiles(
      [XFile(path, mimeType: saved.mimeType, name: saved.fileName)],
      subject: subject,
    );
    return;
  }
  if (saved.bytes != null) {
    await Share.shareXFiles(
      [
        XFile.fromData(
          saved.bytes!,
          mimeType: saved.mimeType,
          name: saved.fileName,
        ),
      ],
      subject: subject,
    );
  }
}
