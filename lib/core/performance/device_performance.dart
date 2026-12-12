import 'package:device_info_plus/device_info_plus.dart';
import 'package:flutter/foundation.dart';

import 'device_performance_web.dart'
    if (dart.library.io) 'device_performance_io.dart' as cpu_info;

/// Mode performa & rendering adaptif agar aplikasi mulus di semua kelas perangkat
/// mulai dari HP entry-level (RAM 2-3 GB / GPU ringan) hingga flagship & tablet.
enum AppPerformanceMode {
  /// Deteksi otomatis berdasarkan SDK Android, flag Low-RAM, dan jumlah core CPU.
  auto,

  /// Mode Hemat / Ringan: menonaktifkan shader GPU blur real-time yang berat
  /// dan menyederhanakan efek bayangan agar tetap 60 FPS stabil di HP spek rendah.
  low,

  /// Mode Visual Maksimal: mengaktifkan penuh efek Liquid Glass & bayangan halus.
  high,
}

class DevicePerformanceDetector {
  DevicePerformanceDetector._();

  static bool? _cachedAutoLowEnd;

  /// Mendeteksi secara non-blocking apakah perangkat tergolong entry-level / low-RAM.
  static Future<bool> detectIsLowEndDevice() async {
    if (_cachedAutoLowEnd != null) return _cachedAutoLowEnd!;

    try {
      if (kIsWeb) {
        _cachedAutoLowEnd = false;
        return false;
      }

      final cores = await cpu_info.getPlatformProcessorCount();
      if (defaultTargetPlatform == TargetPlatform.android) {
        final android = await DeviceInfoPlugin().androidInfo;
        final isLowRam = android.data['isLowRamDevice'] == true;
        // Android 9 (SDK 28) ke bawah, perangkat Android Go / Low-RAM, atau CPU <= 4 core
        final lowSpec =
            isLowRam || android.version.sdkInt < 29 || cores <= 4;
        _cachedAutoLowEnd = lowSpec;
        return lowSpec;
      }

      _cachedAutoLowEnd = cores <= 2;
      return _cachedAutoLowEnd!;
    } catch (_) {
      _cachedAutoLowEnd = false;
      return false;
    }
  }
}
