import 'package:shared_preferences/shared_preferences.dart';

const String _fallbackPrefsPayloadKey = 'fimo_reset_undo_payload_v1';

Future<String?> writeResetUndoPayload(
  String jsonPayload,
  SharedPreferences prefs,
) async {
  await prefs.setString(_fallbackPrefsPayloadKey, jsonPayload);
  return jsonPayload;
}

Future<String?> readResetUndoPayload(SharedPreferences prefs) async {
  return prefs.getString(_fallbackPrefsPayloadKey);
}

Future<void> deleteResetUndoPayload(SharedPreferences prefs) async {
  await prefs.remove(_fallbackPrefsPayloadKey);
}

Future<void> restoreFallbackPayloadIfNeeded(
  SharedPreferences prefs,
  String? fallbackPayload,
) async {
  if (fallbackPayload != null && fallbackPayload.isNotEmpty) {
    await prefs.setString(_fallbackPrefsPayloadKey, fallbackPayload);
  }
}
