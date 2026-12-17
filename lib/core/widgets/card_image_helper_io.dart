import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

const int _maxCustomImageBytes = 15 * 1024 * 1024; // 15 MB safety limit
const Set<String> _allowedExtensions = {
  '.jpg',
  '.jpeg',
  '.png',
  '.webp',
  '.heic',
};

Widget? buildCustomCardImageWidget(
  String? customImagePath, {
  int cacheWidth = 720,
}) {
  if (customImagePath == null || customImagePath.trim().isEmpty) return null;
  // Hindari file.existsSync() di UI thread agar tidak pernah memblokir frame 60/120Hz;
  // Image.file membaca di IO thread dan errorBuilder menangani jika file tidak ada.
  return Image.file(
    File(customImagePath),
    key: ValueKey<String>(customImagePath),
    fit: BoxFit.cover,
    cacheWidth: cacheWidth,
    filterQuality: FilterQuality.low,
    gaplessPlayback: true,
    errorBuilder: (_, _, _) => const SizedBox.shrink(),
  );
}

Future<String?> persistCustomCardImage({
  String? sourcePath,
  Uint8List? bytes,
}) async {
  final rawExt =
      sourcePath != null ? p.extension(sourcePath).toLowerCase() : '';
  final ext = _allowedExtensions.contains(rawExt) ? rawExt : '.jpg';

  final docs = await getApplicationDocumentsDirectory();
  final folder = Directory(p.join(docs.path, 'card_images'));
  if (!await folder.exists()) {
    await folder.create(recursive: true);
  }
  final filename = 'card_${DateTime.now().millisecondsSinceEpoch}$ext';
  final dest = File(p.join(folder.path, filename));

  // Prioritaskan bytes langsung (andal di Android Scoped Storage / Photo Picker
  // maupun desktop ketika sourcePath berupa URI sementara atau null).
  if (bytes != null && bytes.isNotEmpty) {
    if (bytes.length > _maxCustomImageBytes) {
      throw Exception('Ukuran gambar kartu terlalu besar (maksimal 15 MB).');
    }
    await dest.writeAsBytes(bytes, flush: true);
    return dest.path;
  }

  if (sourcePath == null || sourcePath.trim().isEmpty) return null;
  final srcFile = File(sourcePath);
  if (!await srcFile.exists()) return null;

  final len = await srcFile.length();
  if (len <= 0 || len > _maxCustomImageBytes) {
    throw Exception('Ukuran gambar kartu terlalu besar (maksimal 15 MB).');
  }

  await srcFile.copy(dest.path);
  return dest.path;
}
