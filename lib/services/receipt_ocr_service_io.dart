import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:image_picker/image_picker.dart';

import 'receipt_parser.dart';

enum ReceiptImageSource { camera, gallery }

/// Service Scan Struk 100% Offline berbasis Google ML Kit (Latin script).
/// Lazy-loaded: TextRecognizer baru dibuat saat tombol scan ditekan dan langsung
/// ditutup (`close()`) tepat setelah selesai sehingga 0 MB RAM saat tidak dipakai.
class ReceiptOcrService {
  ReceiptOcrService._();

  static bool get isNativeOcrSupported => true;

  static Future<ParsedReceipt?> pickAndScan(ReceiptImageSource source) async {
    final picker = ImagePicker();
    final picked = await picker.pickImage(
      source: source == ReceiptImageSource.camera
          ? ImageSource.camera
          : ImageSource.gallery,
      maxWidth: 1800,
      maxHeight: 2400,
      imageQuality: 85,
    );
    if (picked == null) return null;

    final recognizer = TextRecognizer(script: TextRecognitionScript.latin);
    try {
      final inputImage = InputImage.fromFilePath(picked.path);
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

      if (ocrLines.isEmpty && recognized.text.trim().isNotEmpty) {
        return ReceiptParser.parseFromRawText(recognized.text);
      }
      return ReceiptParser.parseFromOcrLines(ocrLines);
    } finally {
      await recognizer.close();
    }
  }
}
