import 'dart:convert';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:package_info_plus/package_info_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/config/app_config.dart';

class AppUpdateInfo {
  const AppUpdateInfo({
    required this.currentVersion,
    required this.latestVersion,
    required this.latestBuildNumber,
    required this.downloadUrl,
    required this.changelog,
    required this.forceUpdate,
    required this.isUpdateAvailable,
  });

  final String currentVersion;
  final String latestVersion;
  final int latestBuildNumber;
  final String downloadUrl;
  final List<String> changelog;
  final bool forceUpdate;
  final bool isUpdateAvailable;
}

class UpdateService {
  UpdateService._();

  static const int _maxManifestBytes = 64 * 1024; // 64 KB batas aman manifest JSON

  static bool _isValidHttpsUri(Uri? uri) =>
      uri != null && uri.scheme == 'https' && uri.host.isNotEmpty;

  /// Mengecek ketersediaan update dari version.json (GitHub Releases / statis).
  /// Mengembalikan null secara senyap jika offline atau URL belum dikonfigurasi.
  static Future<AppUpdateInfo?> checkForUpdate({
    bool throwOnError = false,
  }) async {
    if (!AppConfig.isUpdateCheckerConfigured) {
      return null;
    }

    final manifestUri = Uri.tryParse(AppConfig.updateManifestUrl.trim());
    if (!_isValidHttpsUri(manifestUri)) {
      if (throwOnError) {
        throw Exception('URL update harus menggunakan protokol aman HTTPS.');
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

      final response = await http
          .get(
            manifestUri!,
            headers: const {'Cache-Control': 'no-cache'},
          )
          .timeout(const Duration(seconds: 5));

      if (response.statusCode != 200) {
        if (throwOnError) {
          throw Exception(
            'Gagal menghubungi info rilis (HTTP ${response.statusCode}).',
          );
        }
        return null;
      }

      if (response.bodyBytes.length > _maxManifestBytes) {
        if (throwOnError) {
          throw Exception('Ukuran respons manifest rilis tidak valid.');
        }
        return null;
      }

      final decoded = jsonDecode(utf8.decode(response.bodyBytes));
      if (decoded is! Map<String, dynamic>) {
        return null;
      }
      final data = decoded;
      final rawLatestVer = (data['latest_version'] ?? pkg.version).toString().trim();
      final latestVersion = rawLatestVer.length > 32
          ? rawLatestVer.substring(0, 32)
          : rawLatestVer;
      final latestBuild =
          (data['latest_build_number'] as num?)?.toInt() ?? currentBuild;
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

      final rawDownloadUrl =
          (!kIsWeb && defaultTargetPlatform == TargetPlatform.iOS)
              ? (data['ios_download_url'] ?? '').toString().trim()
              : (data['android_download_url'] ?? '').toString().trim();
      final dlUri = Uri.tryParse(rawDownloadUrl);
      final safeDownloadUrl = _isValidHttpsUri(dlUri) ? rawDownloadUrl : '';

      final hasNewer = latestBuild > currentBuild ||
          _compareSemver(latestVersion, pkg.version) > 0;

      return AppUpdateInfo(
        currentVersion: '${pkg.version} (Build $currentBuild)',
        latestVersion: latestVersion,
        latestBuildNumber: latestBuild,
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
