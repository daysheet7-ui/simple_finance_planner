import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform, kIsWeb;
import 'package:flutter/services.dart';

/// Mencegah layar privasi hijau (Recent Apps Privacy Shield) muncul ketika pengguna
/// secara sengaja membuka pemilih foto galeri / file picker bawaan HP dari dalam aplikasi.
class PrivacyShieldGuard {
  PrivacyShieldGuard._();

  static const MethodChannel _channel = MethodChannel(
    'com.simplefinancialplanner.app/privacy_shield',
  );

  static int _suppressDepth = 0;

  static bool get isSuppressed => _suppressDepth > 0;

  static Future<void> _notifyNative(bool suppressed) async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;
    try {
      await _channel.invokeMethod<void>('setSuppressed', suppressed);
    } catch (_) {
      // Aman diabaikan di lingkungan test atau perangkat tanpa channel native
    }
  }

  /// Menjalankan [action] (mis. membuka galeri foto atau pemilih file `.sqlite`)
  /// tanpa menampilkan tabir privasi hijau di belakang modal sistem HP.
  static Future<T> runWithoutShield<T>(Future<T> Function() action) async {
    _suppressDepth++;
    if (_suppressDepth == 1) {
      await _notifyNative(true);
    }
    try {
      return await action();
    } finally {
      _suppressDepth = _suppressDepth > 0 ? _suppressDepth - 1 : 0;
      if (_suppressDepth == 0) {
        // Beri jeda singkat agar event onWindowFocusChanged/onResume dari penutupan
        // dialog sistem sudah selesai sebelum shield diaktifkan kembali.
        await Future<void>.delayed(const Duration(milliseconds: 220));
        if (_suppressDepth == 0) {
          await _notifyNative(false);
        }
      }
    }
  }
}
