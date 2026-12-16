import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:image_picker/image_picker.dart';

import 'receipt_image_processor.dart';
import 'receipt_parser.dart';

enum ReceiptImageSource { camera, gallery }

/// Output lengkap OCR lokal: hasil terstruktur + kotak koordinat per baris teks
/// (dipakai oleh animasi highlight pemindaian di layar kamera).
class OcrScanResult {
  const OcrScanResult({
    required this.receipt,
    required this.ocrLines,
    required this.imageWidth,
    required this.imageHeight,
  });

  final ParsedReceipt receipt;
  final List<OcrTextLine> ocrLines;
  final double imageWidth;
  final double imageHeight;
}

/// Service Scan Struk 100% Offline berbasis Google ML Kit (Latin script) +
/// Auto-Crop & Contrast Boost.
/// Lazy-loaded: TextRecognizer baru dibuat saat scan berjalan dan langsung
/// ditutup (`close()`) tepat setelah selesai sehingga 0 MB RAM saat idle.
class ReceiptOcrService {
  ReceiptOcrService._();

  static bool get isNativeOcrSupported => true;

  /// Memilih foto struk dari galeri perangkat tanpa mengubah ukuran berlebihan.
  static Future<String?> pickGalleryImagePath() async {
    final picker = ImagePicker();
    final picked = await picker.pickImage(
      source: ImageSource.gallery,
      maxWidth: 2200,
      maxHeight: 3000,
      imageQuality: 92,
    );
    return picked?.path;
  }

  /// Membaca teks dari gambar yang sudah di-auto-crop & contrast boost.
  /// Menggunakan dual-pass cerdas: bila hasil contrast-boost terdeteksi terlalu sedikit,
  /// otomatis menguji versi warna asli hasil crop dan memilih hasil terbaik.
  static Future<OcrScanResult> scanProcessedImage(
    ProcessedReceiptImages processed,
  ) async {
    final recognizer = TextRecognizer(script: TextRecognitionScript.latin);
    try {
      final enhancedPass = await _recognizePath(
        recognizer,
        processed.enhancedOcrPath,
      );

      var best = enhancedPass;
      var usedColor = false;
      final needsFallback = enhancedPass.ocrLines.length < 3 ||
          (enhancedPass.receipt.totalAmount == 0 &&
              enhancedPass.ocrLines.length < 6);

      if (needsFallback &&
          processed.croppedColorPath != processed.enhancedOcrPath) {
        final colorPass = await _recognizePath(
          recognizer,
          processed.croppedColorPath,
        );
        if (_scorePass(colorPass) > _scorePass(enhancedPass)) {
          best = colorPass;
          usedColor = true;
        }
      }

      return OcrScanResult(
        receipt: best.receipt,
        ocrLines: best.ocrLines,
        imageWidth:
            (usedColor ? processed.colorWidth : processed.ocrWidth).toDouble(),
        imageHeight: (usedColor ? processed.colorHeight : processed.ocrHeight)
            .toDouble(),
      );
    } finally {
      await recognizer.close();
    }
  }

  static Future<({ParsedReceipt receipt, List<OcrTextLine> ocrLines})>
      _recognizePath(TextRecognizer recognizer, String filePath) async {
    final inputImage = InputImage.fromFilePath(filePath);
    final recognized = await recognizer.processImage(inputImage);

    final ocrLines = <OcrTextLine>[];
    for (final block in recognized.blocks) {
      for (final line in block.lines) {
        final box = line.boundingBox;
        ocrLines.add(
          OcrTextLine(
            text: line.text,
            left: box.left,
            top: box.top,
            right: box.right,
            bottom: box.bottom,
          ),
        );
      }
    }

    final parsed = ocrLines.isEmpty && recognized.text.trim().isNotEmpty
        ? ReceiptParser.parseFromRawText(recognized.text)
        : ReceiptParser.parseFromOcrLines(ocrLines);

    return (receipt: parsed, ocrLines: ocrLines);
  }

  static int _scorePass(
    ({ParsedReceipt receipt, List<OcrTextLine> ocrLines}) pass,
  ) {
    var score = pass.ocrLines.length * 2;
    if (pass.receipt.totalAmount > 0) score += 20;
    score += pass.receipt.items.length * 6;
    if (pass.receipt.merchantName.isNotEmpty) score += 5;
    return score;
  }

  /// Alur cepat pilih foto (kamera sistem / galeri) lalu Auto-Contrast + OCR.
  static Future<ParsedReceipt?> pickAndScan(ReceiptImageSource source) async {
    final picker = ImagePicker();
    final picked = await picker.pickImage(
      source: source == ReceiptImageSource.camera
          ? ImageSource.camera
          : ImageSource.gallery,
      maxWidth: 2200,
      maxHeight: 3000,
      imageQuality: 92,
    );
    if (picked == null) return null;

    final processed = await ReceiptImageProcessor.processReceiptFile(
      sourcePath: picked.path,
      isFromGallery: source == ReceiptImageSource.gallery,
    );
    try {
      final result = await scanProcessedImage(processed);
      return result.receipt;
    } finally {
      await ReceiptImageProcessor.cleanup(processed);
    }
  }
}
