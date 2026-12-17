import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';

const int _maxWebCustomImageBytes = 8 * 1024 * 1024;

Widget? buildCustomCardImageWidget(
  String? customImagePath, {
  int cacheWidth = 720,
}) {
  if (customImagePath == null || !customImagePath.startsWith('data:image')) {
    return null;
  }
  final comma = customImagePath.indexOf(',');
  if (comma == -1) return null;
  try {
    final bytes = base64Decode(customImagePath.substring(comma + 1));
    return Image.memory(
      bytes,
      key: ValueKey<String>(customImagePath),
      fit: BoxFit.cover,
      cacheWidth: cacheWidth,
      filterQuality: FilterQuality.low,
      gaplessPlayback: true,
      errorBuilder: (_, _, _) => const SizedBox.shrink(),
    );
  } catch (_) {
    return null;
  }
}

Future<String?> persistCustomCardImage({
  String? sourcePath,
  Uint8List? bytes,
}) async {
  if (bytes == null || bytes.isEmpty) return null;
  if (bytes.length > _maxWebCustomImageBytes) {
    throw Exception('Ukuran gambar kartu terlalu besar (maksimal 8 MB).');
  }
  final encoded = base64Encode(bytes);
  return 'data:image/png;base64,$encoded';
}
