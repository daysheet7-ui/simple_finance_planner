import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

const String _fallbackPrefsPayloadKey = 'fimo_reset_undo_payload_v1';
const String _snapshotFileName = 'fimo_reset_undo_snapshot_v1.json.gz';

Future<File?> _resolveSnapshotFile() async {
  // Saat berjalan di `flutter test`, gunakan SharedPreferences mock agar tidak
  // menyentuh disk AppData asli maupun memblokir zona fake-async WidgetTester.
  if (Platform.environment.containsKey('FLUTTER_TEST')) {
    return null;
  }
  try {
    final dir = await getApplicationSupportDirectory();
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return File(p.join(dir.path, _snapshotFileName));
  } catch (_) {
    // Fallback otomatis pada environment tanpa path_provider plugin
    return null;
  }
}

/// Menyimpan payload JSON snapshot Undo secara terkompresi (GZIP) di penyimpanan privat app.
/// Mengembalikan string payload fallback jika tersimpan di SharedPreferences agar ikut dijaga setelah `prefs.clear()`.
Future<String?> writeResetUndoPayload(
  String jsonPayload,
  SharedPreferences prefs,
) async {
  final file = await _resolveSnapshotFile();
  if (file != null) {
    final gzBytes = gzip.encode(utf8.encode(jsonPayload));
    await file.writeAsBytes(gzBytes, flush: true);
    await prefs.remove(_fallbackPrefsPayloadKey);
    return null;
  }
  await prefs.setString(_fallbackPrefsPayloadKey, jsonPayload);
  return jsonPayload;
}

Future<String?> readResetUndoPayload(SharedPreferences prefs) async {
  final file = await _resolveSnapshotFile();
  if (file != null && await file.exists()) {
    try {
      final gzBytes = await file.readAsBytes();
      return utf8.decode(gzip.decode(gzBytes));
    } catch (_) {
      return null;
    }
  }
  return prefs.getString(_fallbackPrefsPayloadKey);
}

Future<void> deleteResetUndoPayload(SharedPreferences prefs) async {
  await prefs.remove(_fallbackPrefsPayloadKey);
  final file = await _resolveSnapshotFile();
  if (file != null && await file.exists()) {
    try {
      await file.delete();
    } catch (_) {}
  }
}

Future<void> restoreFallbackPayloadIfNeeded(
  SharedPreferences prefs,
  String? fallbackPayload,
) async {
  if (fallbackPayload != null && fallbackPayload.isNotEmpty) {
    await prefs.setString(_fallbackPrefsPayloadKey, fallbackPayload);
  }
}
