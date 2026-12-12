import 'receipt_parser.dart';

enum ReceiptImageSource { camera, gallery }

/// Stub aman untuk Web Live Preview (Google ML Kit hanya berjalan di Android/iOS).
/// Di Web preview user tetap bisa mencoba alur penuh via "Contoh Struk" atau tempel teks.
class ReceiptOcrService {
  ReceiptOcrService._();

  static bool get isNativeOcrSupported => false;

  static Future<ParsedReceipt?> pickAndScan(ReceiptImageSource source) async {
    return null;
  }
}
