import 'package:flutter/material.dart';

import '../../services/receipt_ai_service.dart';
import '../../services/receipt_parser.dart';

class ReceiptCameraOutcome {
  const ReceiptCameraOutcome({
    required this.receipt,
    this.fallbackNotice,
  });

  final ParsedReceipt receipt;
  final String? fallbackNotice;
}

/// Stub aman untuk Web Preview.
class ReceiptCameraScreen extends StatelessWidget {
  const ReceiptCameraScreen({
    super.key,
    required this.initialEngine,
    required this.resolvedApiKey,
    this.initialGalleryImagePath,
    this.onEngineChanged,
  });

  final ReceiptScanEngine initialEngine;
  final String resolvedApiKey;
  final String? initialGalleryImagePath;
  final ValueChanged<ReceiptScanEngine>? onEngineChanged;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Foto Struk')),
      body: const Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Text(
            'Kamera Scan Struk kustom aktif di perangkat Android/iOS APK. Di Web preview gunakan "Contoh Struk" atau "Tempel Teks".',
            textAlign: TextAlign.center,
          ),
        ),
      ),
    );
  }
}
