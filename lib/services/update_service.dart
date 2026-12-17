import 'dart:convert';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:package_info_plus/package_info_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/config/app_config.dart';
import 'apk_updater_helper.dart';

export 'apk_updater_helper.dart' show ApkInstallLaunchStatus;

class AppUpdateInfo {
  const AppUpdateInfo({
    required this.currentVersion,
    required this.currentBuildNumber,
    required this.latestVersion,
    required this.latestBuildNumber,
    required this.currentSubVersion,
    required this.latestSubVersion,
    required this.downloadUrl,
    required this.changelog,
    required this.forceUpdate,
    required this.isUpdateAvailable,
  });

  final String currentVersion;
  final int currentBuildNumber;
  final String latestVersion;
  final int latestBuildNumber;
  final String currentSubVersion;
  final String latestSubVersion;
  final String downloadUrl;
  final List<String> changelog;
  final bool forceUpdate;
  final bool isUpdateAvailable;

  String formattedCurrentLabel({bool isEn = false}) =>
      AppConfig.formatFullVersion(
        currentVersion,
        currentBuildNumber,
        explicitSubVersion: currentSubVersion,
        isEn: isEn,
      );

  String formattedLatestSubLabel({bool isEn = false}) =>
      AppConfig.formatSubVersionLabel(
        latestBuildNumber,
        explicitSubVersion: latestSubVersion,
        isEn: isEn,
      );
}

class UpdateService {
  UpdateService._();

  static const int _maxManifestBytes = 64 * 1024; // 64 KB batas aman manifest JSON

  static bool _isValidHttpsUri(Uri? uri) =>
      uri != null && uri.scheme == 'https' && uri.host.isNotEmpty;

  /// Mengembalikan daftar kandidat URL manifest update (Cloudflare R2 -> WMS fallback)
  /// tanpa ketergantungan pada repository GitHub private.
  static List<Uri> _candidateManifestUris() {
    final candidates = <Uri>[];
    final seen = <String>{};
    for (final raw in [
      AppConfig.updateManifestUrl.trim(),
      AppConfig.updateManifestFallbackUrl.trim(),
    ]) {
      final uri = Uri.tryParse(raw);
      if (_isValidHttpsUri(uri) && seen.add(uri.toString())) {
        candidates.add(uri!);
      }
    }
    return candidates;
  }

  /// Mengecek ketersediaan update dari version.json (Cloudflare R2 / WMS `wms.daysheet.id`).
  /// Mengembalikan null secara senyap jika offline atau server belum terjangkau.
  static Future<AppUpdateInfo?> checkForUpdate({
    bool throwOnError = false,
  }) async {
    final uris = _candidateManifestUris();
    if (uris.isEmpty) {
      if (throwOnError) {
        throw Exception('URL pembaruan harus menggunakan protokol aman HTTPS.');
      }
      return null;
    }

    try {
      final connectivity = await Connectivity().checkConnectivity();
      if (connectivity.every((c) => c == ConnectivityResult.none)) {
        if (throwOnError) {
          throw Exception(
            'Perangkat sedang offline. Sambungkan internet untuk cek update.',
          );
        }
        return null;
      }

      final pkg = await PackageInfo.fromPlatform();
      final currentBuild = int.tryParse(pkg.buildNumber) ?? 1;

      http.Response? okResponse;
      int? lastHttpStatus;
      Object? lastError;

      for (final manifestUri in uris) {
        try {
          final response = await http
              .get(
                manifestUri,
                headers: const {
                  'Accept': 'application/json',
                  'Cache-Control': 'no-cache',
                },
              )
              .timeout(const Duration(seconds: 5));

          if (response.statusCode == 200 &&
              response.bodyBytes.length <= _maxManifestBytes) {
            okResponse = response;
            break;
          }
          lastHttpStatus = response.statusCode;
        } catch (e) {
          lastError = e;
        }
      }

      if (okResponse == null) {
        if (throwOnError) {
          if (lastHttpStatus != null) {
            throw Exception(
              'Server pembaruan belum tersedia (HTTP $lastHttpStatus). Coba beberapa saat lagi.',
            );
          }
          throw Exception(
            'Tidak dapat menghubungi server pembaruan. Pastikan koneksi internet stabil.',
          );
        }
        if (lastError != null) {
          debugPrint('Silent update check skipped: $lastError');
        }
        return null;
      }

      final decoded = jsonDecode(utf8.decode(okResponse.bodyBytes));
      if (decoded is! Map<String, dynamic>) {
        return null;
      }
      final data = decoded;
      final rawLatestVer =
          (data['latest_version'] ?? pkg.version).toString().trim();
      final latestVersion = rawLatestVer.length > 32
          ? rawLatestVer.substring(0, 32)
          : rawLatestVer;
      final latestBuild =
          (data['latest_build_number'] as num?)?.toInt() ?? currentBuild;
      final explicitLatestSub =
          (data['latest_sub_version'] ?? data['sub_version'] ?? '')
              .toString()
              .trim();
      final forceUpdate = data['force_update'] == true;
      final rawChangelog = data['changelog'];
      final changelog = rawChangelog is List
          ? rawChangelog
              .take(15)
              .map((e) {
                final s = e.toString().trim();
                return s.length > 220 ? '${s.substring(0, 220)}…' : s;
              })
              .where((s) => s.isNotEmpty)
              .toList()
          : <String>[];

      var rawDownloadUrl =
          (!kIsWeb && defaultTargetPlatform == TargetPlatform.iOS)
              ? (data['ios_download_url'] ?? '').toString().trim()
              : (data['android_download_url'] ?? '').toString().trim();

      // Di Android, pilih otomatis APK khusus arsitektur CPU (arm64-v8a / armeabi-v7a)
      // jika tersedia di version.json agar unduhan in-app dari Cloudflare R2 ~2.5x lebih cepat!
      if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
        final abiUrls = data['android_abi_urls'];
        if (abiUrls is Map) {
          final preferredAbi = await getPreferredAndroidAbi();
          if (preferredAbi != null) {
            final abiRaw = (abiUrls[preferredAbi] ?? '').toString().trim();
            if (_isValidHttpsUri(Uri.tryParse(abiRaw))) {
              rawDownloadUrl = abiRaw;
            }
          }
        }
      }

      final dlUri = Uri.tryParse(rawDownloadUrl);
      final safeDownloadUrl = _isValidHttpsUri(dlUri) ? rawDownloadUrl : '';

      final hasNewer = latestBuild > currentBuild ||
          _compareSemver(latestVersion, pkg.version) > 0;

      final currentSubCode = AppConfig.formatSubVersionCode(currentBuild);
      final latestSubCode = AppConfig.formatSubVersionCode(
        latestBuild,
        explicitSubVersion: explicitLatestSub,
      );

      return AppUpdateInfo(
        currentVersion: pkg.version,
        currentBuildNumber: currentBuild,
        latestVersion: latestVersion,
        latestBuildNumber: latestBuild,
        currentSubVersion: currentSubCode,
        latestSubVersion: latestSubCode,
        downloadUrl: safeDownloadUrl,
        changelog: changelog,
        forceUpdate: forceUpdate,
        isUpdateAvailable: hasNewer,
      );
    } catch (e) {
      if (throwOnError) rethrow;
      return null;
    }
  }

  /// Hanya mengizinkan pembukaan link unduhan update berprotokol HTTPS.
  static Future<bool> openDownloadUrl(String url) async {
    final trimmed = url.trim();
    if (trimmed.isEmpty) return false;
    final uri = Uri.tryParse(trimmed);
    if (!_isValidHttpsUri(uri)) return false;
    return launchUrl(uri!, mode: LaunchMode.externalApplication);
  }

  static bool get canDownloadAndInstallInApp => isInAppApkInstallSupported;

  static Future<String> downloadUpdateApk({
    required String url,
    required void Function(int receivedBytes, int totalBytes) onProgress,
    required bool Function() isCancelled,
  }) {
    return downloadApkToCache(
      url: url,
      onProgress: onProgress,
      isCancelled: isCancelled,
    );
  }

  static bool isCancelled(Object error) => isDownloadCancelledError(error);

  static Future<ApkInstallLaunchStatus> installDownloadedApk(String apkPath) {
    return triggerNativeApkInstall(apkPath);
  }

  static Future<void> openInstallPermissionSettings() {
    return openAndroidInstallPermissionSettings();
  }

  static int _compareSemver(String a, String b) {
    final pa = a.split('.').map((s) => int.tryParse(s) ?? 0).toList();
    final pb = b.split('.').map((s) => int.tryParse(s) ?? 0).toList();
    final len = pa.length > pb.length ? pa.length : pb.length;
    for (var i = 0; i < len; i++) {
      final va = i < pa.length ? pa[i] : 0;
      final vb = i < pb.length ? pb[i] : 0;
      if (va != vb) return va.compareTo(vb);
    }
    return 0;
  }
}
