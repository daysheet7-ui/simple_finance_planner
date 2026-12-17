import 'dart:async';

import 'package:device_preview/device_preview.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/date_symbol_data_local.dart';

import 'app.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Pelindung stabilitas global agar pengecualian ringan asinkron/UI di release
  // tidak langsung menutup paksa aplikasi ke layar utama Android.
  FlutterError.onError = (FlutterErrorDetails details) {
    FlutterError.presentError(details);
  };
  PlatformDispatcher.instance.onError = (Object error, StackTrace stack) {
    debugPrint('Uncaught platform error: $error');
    return true;
  };

  await initializeDateFormatting('id_ID', null);
  await initializeDateFormatting('en_US', null);

  runApp(
    DevicePreview(
      enabled: kIsWeb,
      defaultDevice: Devices.android.samsungGalaxyS20,
      builder: (_) => const ProviderScope(
        child: SimpleFinancialPlannerApp(),
      ),
    ),
  );
}
