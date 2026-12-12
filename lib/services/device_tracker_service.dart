import 'dart:convert';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:device_info_plus/device_info_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

import '../core/config/app_config.dart';

/// Mengirim metadata teknis device anonim ke Supabase (RPC register_device_install)
/// HANYA saat perangkat terhubung internet dan AppConfig Supabase telah diisi.
///
/// - Tidak pernah memblokir startup aplikasi.
/// - Tidak pernah gagal/crash saat offline.
/// - Tidak pernah mengirimkan data keuangan pengguna.
class DeviceTrackerService {
  DeviceTrackerService._();

  static const _installIdKey = 'sfp_device_install_id';
  static const _lastSyncedVersionKey = 'sfp_device_last_synced_version';
  static const _lastSyncedAtKey = 'sfp_device_last_synced_at_ms';

  static Future<String> getOrCreateInstallId() async {
    final prefs = await SharedPreferences.getInstance();
    var id = prefs.getString(_installIdKey);
    if (id == null || id.isEmpty) {
      id = const Uuid().v4();
      await prefs.setString(_installIdKey, id);
    }
    return id;
  }

  static Future<void> syncDeviceIfOnline() async {
    try {
      // Tetap buat install_id lokal meskipun offline agar siap saat nanti online
      final installId = await getOrCreateInstallId();

      if (!AppConfig.isSupabaseConfigured) return;

      final connectivity = await Connectivity().checkConnectivity();
      if (connectivity.every((c) => c == ConnectivityResult.none)) return;

      final pkg = await PackageInfo.fromPlatform();
      final versionTag = '${pkg.version}+${pkg.buildNumber}';

      final prefs = await SharedPreferences.getInstance();
      final lastVersion = prefs.getString(_lastSyncedVersionKey);
      final lastSyncedMs = prefs.getInt(_lastSyncedAtKey) ?? 0;
      final nowMs = DateTime.now().millisecondsSinceEpoch;

      // Sync ulang hanya jika belum pernah sync, versi app berubah, atau lewat 24 jam
      const oneDayMs = 24 * 60 * 60 * 1000;
      if (lastVersion == versionTag && (nowMs - lastSyncedMs) < oneDayMs) {
        return;
      }

      final deviceInfo = await _readDeviceInfo();

      final baseUrl = AppConfig.supabaseUrl.trim().replaceAll(RegExp(r'/+$'), '');
      final uri = Uri.tryParse('$baseUrl/rest/v1/rpc/register_device_install');
      if (uri == null || uri.scheme != 'https' || uri.host.isEmpty) return;

      String cap(String s, int max) =>
          s.length <= max ? s : s.substring(0, max);

      final res = await http
          .post(
            uri,
            headers: {
              'Content-Type': 'application/json',
              'apikey': AppConfig.supabaseAnonKey,
              'Authorization': 'Bearer ${AppConfig.supabaseAnonKey}',
            },
            body: jsonEncode({
              'p_install_id': cap(installId, 64),
              'p_platform': cap(deviceInfo.platform, 32),
              'p_brand': cap(deviceInfo.brand, 64),
              'p_model': cap(deviceInfo.model, 80),
              'p_os_version': cap(deviceInfo.osVersion, 80),
              'p_app_version': cap(pkg.version, 32),
              'p_build_number': cap(pkg.buildNumber, 16),
            }),
          )
          .timeout(const Duration(seconds: 6));

      if (res.statusCode >= 200 && res.statusCode < 300) {
        await prefs.setString(_lastSyncedVersionKey, versionTag);
        await prefs.setInt(_lastSyncedAtKey, nowMs);
      }
    } catch (_) {
      // Gagal diam-diam saat offline / timeout agar UX offline-first tidak terganggu
    }
  }

  static Future<_DeviceMeta> _readDeviceInfo() async {
    final plugin = DeviceInfoPlugin();
    if (kIsWeb) {
      final info = await plugin.webBrowserInfo;
      return _DeviceMeta(
        platform: 'web_preview',
        brand: info.browserName.name,
        model: info.platform ?? 'browser',
        osVersion: info.userAgent ?? 'web',
      );
    }
    if (defaultTargetPlatform == TargetPlatform.android) {
      final info = await plugin.androidInfo;
      return _DeviceMeta(
        platform: 'android',
        brand: info.brand,
        model: info.model,
        osVersion: 'Android ${info.version.release} (SDK ${info.version.sdkInt})',
      );
    }
    if (defaultTargetPlatform == TargetPlatform.iOS) {
      final info = await plugin.iosInfo;
      return _DeviceMeta(
        platform: 'ios',
        brand: 'Apple',
        model: info.utsname.machine,
        osVersion: '${info.systemName} ${info.systemVersion}',
      );
    }
    return _DeviceMeta(
      platform: defaultTargetPlatform.name,
      brand: 'Unknown',
      model: defaultTargetPlatform.name,
      osVersion: defaultTargetPlatform.name,
    );
  }
}

class _DeviceMeta {
  const _DeviceMeta({
    required this.platform,
    required this.brand,
    required this.model,
    required this.osVersion,
  });

  final String platform;
  final String brand;
  final String model;
  final String osVersion;
}
