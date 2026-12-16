import 'receipt_image_processor.dart';
import 'receipt_parser.dart';

enum ReceiptImageSource { camera, gallery }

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

/// Stub aman untuk Web Live Preview (Google ML Kit hanya berjalan di Android/iOS).
/// Di Web preview user tetap bisa mencoba alur penuh via "Contoh Struk" atau tempel teks.
class ReceiptOcrService {
  ReceiptOcrService._();

  static bool get isNativeOcrSupported => false;

  static Future<String?> pickGalleryImagePath() async => null;

  static Future<OcrScanResult> scanProcessedImage(
    ProcessedReceiptImages processed,
  ) async {
    return OcrScanResult(
      receipt: ParsedReceipt(
        merchantName: '',
        date: DateTime.now(),
        totalAmount: 0,
        items: const [],
        rawText: '',
      ),
      ocrLines: const [],
      imageWidth: 1000,
      imageHeight: 1400,
    );
  }

  static Future<ParsedReceipt?> pickAndScan(ReceiptImageSource source) async {
    return null;
  }
}
