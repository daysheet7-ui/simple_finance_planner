import 'dart:io';
import 'dart:isolate';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:image/image.dart' as img;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// Area crop ternormalisasi (0.0 .. 1.0) relatif terhadap gambar yang sudah tegak (bakeOrientation).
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

/// Hasil pra-pemrosesan gambar struk:
/// - [croppedColorPath]: foto berwarna yang sudah dipotong rapi (untuk pratinjau animasi & AI Vision)
/// - [enhancedOcrPath]: foto grayscale kontras tinggi + tajam (khusus Google ML Kit OCR)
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

/// Pemroses gambar struk 100% lokal di Isolate terpisah (tidak pernah membuat UI lag/patah):
/// 1. Bake EXIF orientation (kritis agar crop kamera potret Android tidak miring)
/// 2. Auto-Crop sesuai bingkai kotak tengah viewfinder (+ margin keamanan 3%)
/// 3. Contrast Boost + Histogram Stretch + Mild Sharpen agar teks thermal pudar terbaca tajam
class ReceiptImageProcessor {
  ReceiptImageProcessor._();

  static Future<ProcessedReceiptImages> processReceiptFile({
    required String sourcePath,
    ReceiptCropRect? cropRect,
    bool isFromGallery = false,
  }) async {
    final tempDir = await getTemporaryDirectory();
    final stamp = DateTime.now().microsecondsSinceEpoch;
    final colorOutPath = p.join(tempDir.path, 'sfp_rcpt_color_$stamp.jpg');
    final ocrOutPath = p.join(tempDir.path, 'sfp_rcpt_ocr_$stamp.jpg');

    final sourceBytes = await File(sourcePath).readAsBytes();

    final result = await Isolate.run(
      () => _processInIsolate(
        sourceBytes: sourceBytes,
        cropLeft: cropRect?.left,
        cropTop: cropRect?.top,
        cropWidth: cropRect?.width,
        cropHeight: cropRect?.height,
        isFromGallery: isFromGallery,
      ),
    );

    if (result == null) {
      // Fallback aman bila format gambar tidak dikenali oleh decoder pure-Dart
      return ProcessedReceiptImages(
        croppedColorPath: sourcePath,
        enhancedOcrPath: sourcePath,
        colorWidth: 1000,
        colorHeight: 1400,
        ocrWidth: 1000,
        ocrHeight: 1400,
      );
    }

    await Future.wait([
      File(colorOutPath).writeAsBytes(result.colorJpg, flush: true),
      File(ocrOutPath).writeAsBytes(result.ocrJpg, flush: true),
    ]);

    return ProcessedReceiptImages(
      croppedColorPath: colorOutPath,
      enhancedOcrPath: ocrOutPath,
      colorWidth: result.colorWidth,
      colorHeight: result.colorHeight,
      ocrWidth: result.ocrWidth,
      ocrHeight: result.ocrHeight,
    );
  }

  /// Hapus file sementara hasil crop/enhance agar cache aplikasi selalu bersih.
  static Future<void> cleanup(
    ProcessedReceiptImages? images, {
    String? extraSourcePath,
  }) async {
    final paths = <String>{
      if (images != null) images.croppedColorPath,
      if (images != null) images.enhancedOcrPath,
      ?extraSourcePath,
    };
    for (final path in paths) {
      try {
        final f = File(path);
        if (await f.exists()) {
          await f.delete();
        }
      } catch (_) {}
    }
  }

  static Future<Uint8List> readBytes(String filePath) {
    return File(filePath).readAsBytes();
  }
}

class _IsolateProcessResult {
  const _IsolateProcessResult({
    required this.colorJpg,
    required this.ocrJpg,
    required this.colorWidth,
    required this.colorHeight,
    required this.ocrWidth,
    required this.ocrHeight,
  });

  final Uint8List colorJpg;
  final Uint8List ocrJpg;
  final int colorWidth;
  final int colorHeight;
  final int ocrWidth;
  final int ocrHeight;
}

_IsolateProcessResult? _processInIsolate({
  required Uint8List sourceBytes,
  double? cropLeft,
  double? cropTop,
  double? cropWidth,
  double? cropHeight,
  required bool isFromGallery,
}) {
  final decoded = img.decodeImage(sourceBytes);
  if (decoded == null) return null;

  // 1. Wajib bake EXIF orientation sebelum cropping agar potret Android akurat
  var working = img.bakeOrientation(decoded);

  // 2. Auto-Crop sesuai bingkai kotak tengah (dengan safety margin 3% agar teks pinggir tidak terpotong)
  if (cropLeft != null &&
      cropTop != null &&
      cropWidth != null &&
      cropHeight != null &&
      cropWidth > 0.1 &&
      cropHeight > 0.1) {
    const padX = 0.03;
    const padY = 0.03;
    final normL = (cropLeft - padX).clamp(0.0, 0.92);
    final normT = (cropTop - padY).clamp(0.0, 0.92);
    final normR = (cropLeft + cropWidth + padX).clamp(normL + 0.08, 1.0);
    final normB = (cropTop + cropHeight + padY).clamp(normT + 0.08, 1.0);

    final x = (normL * working.width).round().clamp(0, working.width - 2);
    final y = (normT * working.height).round().clamp(0, working.height - 2);
    final w = ((normR - normL) * working.width)
        .round()
        .clamp(2, working.width - x);
    final h = ((normB - normT) * working.height)
        .round()
        .clamp(2, working.height - y);

    working = img.copyCrop(working, x: x, y: y, width: w, height: h);
  }

  // 3. Simpan versi warna rapi (maks lebar 1280px, kualitas 84 — ideal utk preview & AI Vision ~150KB)
  final colorImg = working.width > 1280
      ? img.copyResize(
          working,
          width: 1280,
          interpolation: img.Interpolation.linear,
        )
      : working;
  final colorJpg = Uint8List.fromList(img.encodeJpg(colorImg, quality: 84));

  // 4. Bangun versi khusus OCR (maks lebar 1400px -> grayscale -> percentile contrast stretch -> mild sharpen)
  var ocrImg = working.width > 1400
      ? img.copyResize(
          working,
          width: 1400,
          interpolation: img.Interpolation.linear,
        )
      : img.Image.from(working);

  ocrImg = img.grayscale(ocrImg);

  // Hitung histogram luminance (0..255) untuk auto-contrast adaptif
  final hist = List<int>.filled(256, 0);
  var totalPixels = 0;
  var lumaSum = 0;
  for (final pixel in ocrImg) {
    final v = pixel.r.toInt().clamp(0, 255);
    hist[v]++;
    lumaSum += v;
    totalPixels++;
  }

  if (totalPixels > 0) {
    final avgLuma = lumaSum / totalPixels;
    final isDarkScreenshot = isFromGallery && avgLuma < 105;

    // Cari persentil bawah (tinta gelap) & atas (kertas latar)
    final lowTarget = (totalPixels * (isDarkScreenshot ? 0.04 : 0.02)).round();
    final highTarget =
        (totalPixels * (isDarkScreenshot ? 0.98 : 0.84)).round();

    var pLow = 0;
    var acc = 0;
    for (var i = 0; i < 256; i++) {
      acc += hist[i];
      if (acc >= lowTarget) {
        pLow = i;
        break;
      }
    }

    var pHigh = 255;
    acc = 0;
    for (var i = 0; i < 256; i++) {
      acc += hist[i];
      if (acc >= highTarget) {
        pHigh = i;
        break;
      }
    }

    final span = pHigh - pLow;
    if (span >= 18) {
      // Lookup table 256 nilai agar pemetaan piksel super cepat
      final lut = Uint8List(256);
      for (var i = 0; i < 256; i++) {
        final norm = ((i - pLow) / span).clamp(0.0, 1.0);
        // Pada kertas thermal terang, gelapkan sedikit mid-tone tinta (gamma 1.18) agar huruf tipis tegas
        final curved = isDarkScreenshot ? norm : math.pow(norm, 1.18).toDouble();
        lut[i] = (curved * 255).round().clamp(0, 255);
      }

      for (final pixel in ocrImg) {
        final mapped = lut[pixel.r.toInt().clamp(0, 255)];
        pixel
          ..r = mapped
          ..g = mapped
          ..b = mapped;
      }
    }

    // Mild unsharp/sharpen 3x3 (total bobot 7 - 4 = 3, div = 3 -> menjaga kecerahan rata-rata tetap)
    // Hanya jalankan pada resolusi wajar agar super cepat di HP low-end
    if (!isDarkScreenshot && ocrImg.width * ocrImg.height <= 2600000) {
      ocrImg = img.convolution(
        ocrImg,
        filter: const [0, -1, 0, -1, 7, -1, 0, -1, 0],
        div: 3,
        offset: 0,
      );
    }
  }

  final ocrJpg = Uint8List.fromList(img.encodeJpg(ocrImg, quality: 90));

  return _IsolateProcessResult(
    colorJpg: colorJpg,
    ocrJpg: ocrJpg,
    colorWidth: colorImg.width,
    colorHeight: colorImg.height,
    ocrWidth: ocrImg.width,
    ocrHeight: ocrImg.height,
  );
}
