import 'dart:io';

import 'package:device_info_plus/device_info_plus.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

enum ApkInstallLaunchStatus {
  launched,
  needsPermission,
}

const _installerChannel =
    MethodChannel('com.simplefinancialplanner.app/apk_installer');

bool get isInAppApkInstallSupported => Platform.isAndroid;

/// Deteksi ABI CPU Android agar bisa mengunduh APK ringan (~40-45 MB) alih-alih Universal (~111 MB).
Future<String?> getPreferredAndroidAbi() async {
  if (!Platform.isAndroid) return null;
  try {
    final info = await DeviceInfoPlugin().androidInfo;
    final abis = info.supportedAbis;
    if (abis.contains('arm64-v8a')) return 'arm64-v8a';
    if (abis.contains('armeabi-v7a')) return 'armeabi-v7a';
    return null;
  } catch (_) {
    return null;
  }
}

/// Mengunduh file APK secara streaming langsung ke cache lokal (`apk_updates/fimo_update.apk`)
/// dengan pelaporan progres realtime dan dukungan pembatalan aman.
Future<String> downloadApkToCache({
  required String url,
  required void Function(int receivedBytes, int totalBytes) onProgress,
  required bool Function() isCancelled,
}) async {
  final uri = Uri.tryParse(url.trim());
  if (uri == null || uri.scheme != 'https' || uri.host.isEmpty) {
    throw Exception('Link unduhan pembaruan tidak valid.');
  }

  final cacheDir = await getTemporaryDirectory();
  final updatesDir = Directory(p.join(cacheDir.path, 'apk_updates'));
  if (!await updatesDir.exists()) {
    await updatesDir.create(recursive: true);
  }

  final partFile = File(p.join(updatesDir.path, 'fimo_update.apk.part'));
  final finalFile = File(p.join(updatesDir.path, 'fimo_update.apk'));

  if (await partFile.exists()) {
    await partFile.delete();
  }

  final client = HttpClient()
    ..connectionTimeout = const Duration(seconds: 20);

  IOSink? sink;
  try {
    final request = await client.getUrl(uri);
    request.followRedirects = true;
    request.maxRedirects = 8;
    request.headers.set(HttpHeaders.userAgentHeader, 'fimo-by-daysheet-updater');

    final response = await request.close().timeout(const Duration(seconds: 25));
    if (response.statusCode != HttpStatus.ok) {
      throw Exception(
        'Gagal mengunduh pembaruan (HTTP ${response.statusCode}).',
      );
    }

    final totalBytes = response.contentLength; // -1 jika server tidak mengirim Content-Length
    sink = partFile.openWrite();

    var receivedBytes = 0;
    var lastReportMs = 0;
    final headerMagic = <int>[];

    await for (final chunk in response) {
      if (isCancelled()) {
        throw const _DownloadCancelledException();
      }
      if (headerMagic.length < 4) {
        final take = 4 - headerMagic.length;
        headerMagic.addAll(chunk.take(take));
      }
      sink.add(chunk);
      receivedBytes += chunk.length;

      final nowMs = DateTime.now().millisecondsSinceEpoch;
      if (nowMs - lastReportMs >= 80 ||
          (totalBytes > 0 && receivedBytes >= totalBytes)) {
        lastReportMs = nowMs;
        onProgress(receivedBytes, totalBytes);
      }
    }

    await sink.flush();
    await sink.close();
    sink = null;

    if (isCancelled()) {
      throw const _DownloadCancelledException();
    }

    // Validasi integritas dasar: APK adalah arsip ZIP (magic bytes PK 0x50 0x4B 0x03 0x04)
    final validZipMagic = headerMagic.length >= 4 &&
        headerMagic[0] == 0x50 &&
        headerMagic[1] == 0x4B &&
        headerMagic[2] == 0x03 &&
        headerMagic[3] == 0x04;
    if (!validZipMagic || receivedBytes < 1024 * 1024) {
      throw Exception(
        'File pembaruan tidak valid atau unduhan terputus. Coba lagi.',
      );
    }

    if (await finalFile.exists()) {
      await finalFile.delete();
    }
    await partFile.rename(finalFile.path);
    onProgress(receivedBytes, totalBytes > 0 ? totalBytes : receivedBytes);
    return finalFile.path;
  } on _DownloadCancelledException {
    await sink?.close();
    if (await partFile.exists()) {
      await partFile.delete();
    }
    rethrow;
  } catch (_) {
    await sink?.close();
    if (await partFile.exists()) {
      await partFile.delete();
    }
    rethrow;
  } finally {
    client.close(force: true);
  }
}

class _DownloadCancelledException implements Exception {
  const _DownloadCancelledException();
}

bool isDownloadCancelledError(Object error) =>
    error is _DownloadCancelledException;

Future<ApkInstallLaunchStatus> triggerNativeApkInstall(String apkPath) async {
  if (!Platform.isAndroid) {
    throw Exception('Instalasi APK langsung hanya tersedia di Android.');
  }
  final status = await _installerChannel.invokeMethod<String>(
    'installApk',
    {'filePath': apkPath},
  );
  if (status == 'needs_permission') {
    return ApkInstallLaunchStatus.needsPermission;
  }
  return ApkInstallLaunchStatus.launched;
}

Future<void> openAndroidInstallPermissionSettings() async {
  if (!Platform.isAndroid) return;
  await _installerChannel.invokeMethod<bool>('openInstallPermissionSettings');
}
