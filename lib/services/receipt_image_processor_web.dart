import 'dart:typed_data';

class ReceiptCropRect {
  const ReceiptCropRect({
    required this.left,
    required this.top,
    required this.width,
    required this.height,
  });

  final double left;
  final double top;
  final double width;
  final double height;
}

class ProcessedReceiptImages {
  const ProcessedReceiptImages({
    required this.croppedColorPath,
    required this.enhancedOcrPath,
    required this.colorWidth,
    required this.colorHeight,
    required this.ocrWidth,
    required this.ocrHeight,
  });

  final String croppedColorPath;
  final String enhancedOcrPath;
  final int colorWidth;
  final int colorHeight;
  final int ocrWidth;
  final int ocrHeight;
}

/// Stub aman untuk Web Preview.
class ReceiptImageProcessor {
  ReceiptImageProcessor._();

  static Future<ProcessedReceiptImages> processReceiptFile({
    required String sourcePath,
    ReceiptCropRect? cropRect,
    bool isFromGallery = false,
  }) async {
    return ProcessedReceiptImages(
      croppedColorPath: sourcePath,
      enhancedOcrPath: sourcePath,
      colorWidth: 1000,
      colorHeight: 1400,
      ocrWidth: 1000,
      ocrHeight: 1400,
    );
  }

  static Future<void> cleanup(
    ProcessedReceiptImages? images, {
    String? extraSourcePath,
  }) async {}

  static Future<Uint8List> readBytes(String filePath) async => Uint8List(0);
}
