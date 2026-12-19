import 'dart:convert';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:device_info_plus/device_info_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

import '../core/config/app_config.dart';

/// Mengirim metadata teknis device anonim ke panel `wms.daysheet.id`
/// (`POST /api/public/fimo/device-sync`) — tanpa perlu menanam kunci Supabase di APK.
///
/// - Tidak pernah memblokir startup aplikasi.
/// - Tidak pernah gagal/crash saat offline.
/// - Tidak pernah mengirimkan data keuangan pengguna (hanya metadata teknis HP, Sub Versi, & Free/Pro).
class DeviceTrackerService {
  DeviceTrackerService._();

  static const _installIdKey = 'sfp_device_install_id';
  static const _lastSyncedSignatureKey = 'sfp_device_last_synced_version';
  static const _lastSyncedAtKey = 'sfp_device_last_synced_at_ms';
  static const _planPrefKey = 'fimo_app_plan_tier_v1';
  static const _storageChannel =
      MethodChannel('com.simplefinancialplanner.app/local_storage');
  static String? _cachedStableId;
  static bool _checkedNativeStableId = false;

  /// Mengembalikan ID perangkat unik yang persisten di Android (berbasis hash SHA-256 `ANDROID_ID`
  /// sehingga 1 HP fisik tetap terhitung 1 perangkat meskipun aplikasi di-uninstall lalu install ulang),
  /// dengan fallback aman ke UUID tersimpan di SharedPreferences pada Web/iOS/Test.
  static Future<String> getOrCreateInstallId() async {
    final prefs = await SharedPreferences.getInstance();
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      if (!_checkedNativeStableId) {
        _checkedNativeStableId = true;
        try {
          final stableId =
              (await _storageChannel.invokeMethod<String>('getStableDeviceId'))
                  ?.trim();
          if (stableId != null && stableId.isNotEmpty) {
            _cachedStableId = stableId;
          }
        } catch (_) {
          // Fallback aman di environment test / perangkat tanpa channel
        }
      }
      final stable = _cachedStableId;
      if (stable != null && stable.isNotEmpty) {
        if (prefs.getString(_installIdKey) != stable) {
          await prefs.setString(_installIdKey, stable);
        }
        return stable;
      }
    }

    var id = prefs.getString(_installIdKey);
    if (id == null || id.isEmpty) {
      id = const Uuid().v4();
      await prefs.setString(_installIdKey, id);
    }
    return id;
  }

  static Future<bool> syncDeviceIfOnline({
    bool force = false,
    String? planTierOverride,
    http.Client? client,
    bool? forceOnline,
    String? appVersionOverride,
    String? buildNumberOverride,
  }) async {
    try {
      // Tetap buat install_id lokal meskipun offline agar siap saat nanti online
      final installId = await getOrCreateInstallId();

      final useWmsEndpoint = AppConfig.isDeviceSyncConfigured;
      final useDirectSupabase =
          !useWmsEndpoint && AppConfig.isSupabaseConfigured;
      if (!useWmsEndpoint && !useDirectSupabase) return false;

      final online = forceOnline ??
          !(await Connectivity().checkConnectivity())
              .every((c) => c == ConnectivityResult.none);
      if (!online) return false;

      String appVersion = appVersionOverride ?? '';
      String buildNumber = buildNumberOverride ?? '';
      if (appVersion.isEmpty || buildNumber.isEmpty) {
        final pkg = await PackageInfo.fromPlatform();
        if (appVersion.isEmpty) appVersion = pkg.version;
        if (buildNumber.isEmpty) buildNumber = pkg.buildNumber;
      }

      final prefs = await SharedPreferences.getInstance();
      final planTier = (planTierOverride ??
              prefs.getString(_planPrefKey) ??
              'free')
          .trim()
          .toLowerCase();
      final normalizedPlan = planTier == 'pro' ? 'pro' : 'free';
      final buildInt = int.tryParse(buildNumber) ?? 0;
      final subVersion = AppConfig.formatSubVersionCode(buildInt);
      final syncSignature = '$appVersion+$buildNumber|$normalizedPlan';

      final lastSignature = prefs.getString(_lastSyncedSignatureKey);
      final lastSyncedMs = prefs.getInt(_lastSyncedAtKey) ?? 0;
      final nowMs = DateTime.now().millisecondsSinceEpoch;

      // Sync ulang hanya jika dipaksa (mis. baru upgrade Pro), versi/plan berubah, atau lewat 24 jam
      const oneDayMs = 24 * 60 * 60 * 1000;
      if (!force &&
          lastSignature == syncSignature &&
          (nowMs - lastSyncedMs) < oneDayMs) {
        return false;
      }

      final deviceInfo = await _readDeviceInfo();

      String cap(String s, int max) =>
          s.length <= max ? s : s.substring(0, max);

      final httpClient = client ?? http.Client();
      final shouldClose = client == null;
      try {
        late final http.Response res;
        if (useWmsEndpoint) {
          final uri = Uri.tryParse(AppConfig.deviceSyncUrl.trim());
          if (uri == null || uri.scheme != 'https' || uri.host.isEmpty) {
            return false;
          }
          res = await httpClient
              .post(
                uri,
                headers: const {
                  'Content-Type': 'application/json',
                  'Accept': 'application/json',
                },
                body: jsonEncode({
                  'install_id': cap(installId, 64),
                  'platform': cap(deviceInfo.platform, 32),
                  'brand': cap(deviceInfo.brand, 64),
                  'model': cap(deviceInfo.model, 80),
                  'os_version': cap(deviceInfo.osVersion, 80),
                  'app_version': cap(appVersion, 32),
                  'build_number': cap(buildNumber, 16),
                  'sub_version': cap(subVersion, 16),
                  'plan_tier': normalizedPlan,
                }),
              )
              .timeout(const Duration(seconds: 6));
        } else {
          final baseUrl =
              AppConfig.supabaseUrl.trim().replaceAll(RegExp(r'/+$'), '');
          final uri =
              Uri.tryParse('$baseUrl/rest/v1/rpc/register_device_install');
          if (uri == null || uri.scheme != 'https' || uri.host.isEmpty) {
            return false;
          }
          res = await httpClient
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
                  'p_app_version': cap(appVersion, 32),
                  'p_build_number': cap(buildNumber, 16),
                }),
              )
              .timeout(const Duration(seconds: 6));
        }

        if (res.statusCode >= 200 && res.statusCode < 300) {
          await prefs.setString(_lastSyncedSignatureKey, syncSignature);
          await prefs.setInt(_lastSyncedAtKey, nowMs);
          return true;
        }
        return false;
      } finally {
        if (shouldClose) httpClient.close();
      }
    } catch (_) {
      // Gagal diam-diam saat offline / timeout agar UX offline-first tidak terganggu
      return false;
    }
  }

  static Future<_DeviceMeta> _readDeviceInfo() async {
    try {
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
          osVersion:
              'Android ${info.version.release} (SDK ${info.version.sdkInt})',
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
    } catch (_) {
      // Fallback aman pada environment unit test / platform desktop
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
