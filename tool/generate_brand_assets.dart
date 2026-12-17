import 'dart:io';
import 'dart:math' as math;

import 'package:image/image.dart' as img;

void main() async {
  const srcPath =
      r'C:/Users/dandi120502/.gemini/antigravity/brain/ad047552-e527-49d6-bf36-08c47c490ad1/.user_uploaded/media_1797500013399_109d1252.png';
  final bytes = await File(srcPath).readAsBytes();
  final raw = img.decodeImage(bytes);
  if (raw == null) {
    stderr.writeln('Failed to decode source image');
    exit(1);
  }
  stdout.writeln('Original size: ${raw.width}x${raw.height}');

  // 1. Trim thin outer border (~1.5% on each side) so zero white/gray hairline frame remains
  final trim = math.max(2, (math.min(raw.width, raw.height) * 0.015).round());
  final cleanSquare = img.copyCrop(
    raw,
    x: trim,
    y: trim,
    width: raw.width - trim * 2,
    height: raw.height - trim * 2,
  );

  // Save 512x512 master asset for Flutter UI & splash card
  await Directory('assets/images').create(recursive: true);
  final master512 = img.copyResize(
    cleanSquare,
    width: 512,
    height: 512,
    interpolation: img.Interpolation.cubic,
  );
  await File('assets/images/fimo_app_icon.png')
      .writeAsBytes(img.encodePng(master512));

  // 2. Legacy Android mipmap ic_launcher.png
  const mipmaps = {
    'mipmap-mdpi': 48,
    'mipmap-hdpi': 72,
    'mipmap-xhdpi': 96,
    'mipmap-xxhdpi': 144,
    'mipmap-xxxhdpi': 192,
  };
  for (final e in mipmaps.entries) {
    final resized = img.copyResize(
      cleanSquare,
      width: e.value,
      height: e.value,
      interpolation: img.Interpolation.cubic,
    );
    await Directory('android/app/src/main/res/${e.key}')
        .create(recursive: true);
    await File('android/app/src/main/res/${e.key}/ic_launcher.png')
        .writeAsBytes(img.encodePng(resized));
  }

  // 3. Adaptive Icon (Android 8+):
  //    - Foreground: pure white `fimo by daysheet` lettering extracted smoothly and centered inside 62% safe zone (on 432x432 canvas)
  //    - Background: full-bleed sky-blue -> teal -> mint wave background without text (432x432)
  final adaptiveSrc = img.copyResize(
    cleanSquare,
    width: 432,
    height: 432,
    interpolation: img.Interpolation.cubic,
  );

  // Extract pure white logo text into transparent layer
  final textOnly = img.Image(width: 432, height: 432, numChannels: 4);
  for (var y = 0; y < 432; y++) {
    for (var x = 0; x < 432; x++) {
      final p = adaptiveSrc.getPixel(x, y);
      final r = p.r.toDouble();
      final g = p.g.toDouble();
      final b = p.b.toDouble();
      // Background colors have high cyan/blue/green difference or lower brightness than white text
      final minCh = math.min(r, math.min(g, b));
      final maxCh = math.max(r, math.max(g, b));
      final sat = maxCh > 0 ? (maxCh - minCh) / maxCh : 0.0;
      // White text has low saturation and high minimum channel
      final whiteness = ((minCh - 205.0) / 45.0).clamp(0.0, 1.0) *
          ((0.22 - sat) / 0.16).clamp(0.0, 1.0);
      if (whiteness > 0.02) {
        final alpha = (whiteness * 255).round().clamp(0, 255);
        textOnly.setPixelRgba(x, y, 255, 255, 255, alpha);
      } else {
        textOnly.setPixelRgba(x, y, 255, 255, 255, 0);
      }
    }
  }

  // Scale textOnly to 70% inside 432x432 so it sits comfortably inside 66% adaptive safe zone
  final fgLogoSize = (432 * 0.72).round();
  final scaledText = img.copyResize(
    textOnly,
    width: fgLogoSize,
    height: fgLogoSize,
    interpolation: img.Interpolation.cubic,
  );
  final adaptiveFg = img.Image(width: 432, height: 432, numChannels: 4);
  final fgOffset = ((432 - fgLogoSize) / 2).round();
  img.compositeImage(adaptiveFg, scaledText, dstX: fgOffset, dstY: fgOffset);

  await Directory('android/app/src/main/res/drawable-nodpi')
      .create(recursive: true);
  await File('android/app/src/main/res/drawable-nodpi/ic_launcher_foreground.png')
      .writeAsBytes(img.encodePng(adaptiveFg));

  // Build crisp 432x432 wave background matching the logo's 3-tone diagonal cyan/teal/mint curves
  final adaptiveBg = img.Image(width: 432, height: 432, numChannels: 4);
  for (var y = 0; y < 432; y++) {
    for (var x = 0; x < 432; x++) {
      final nx = x / 432.0;
      final ny = y / 432.0;
      // Right-lower deep mint arc
      final distMint = math.sqrt(math.pow(nx - 1.18, 2) + math.pow(ny - 0.85, 2));
      // Middle wave threshold
      final waveMid = 0.86 - 0.70 * math.pow(nx, 0.75);
      final waveTop = 0.86 - 0.70 * math.pow(nx, 0.45);
      if (distMint < 0.56) {
        adaptiveBg.setPixelRgba(x, y, 0x62, 0xD7, 0xAC, 255);
      } else if (ny > waveMid) {
        adaptiveBg.setPixelRgba(x, y, 0x89, 0xDC, 0xC6, 255);
      } else if (ny > waveTop) {
        adaptiveBg.setPixelRgba(x, y, 0x45, 0xBF, 0xCC, 255);
      } else {
        adaptiveBg.setPixelRgba(x, y, 0x82, 0xD5, 0xEE, 255);
      }
    }
  }
  await File('android/app/src/main/res/drawable-nodpi/ic_launcher_background.png')
      .writeAsBytes(img.encodePng(adaptiveBg));

  // 4. Native Android Splash logo (white wordmark centered on transparent 512x512)
  final splashText = img.copyResize(
    textOnly,
    width: 380,
    height: 380,
    interpolation: img.Interpolation.cubic,
  );
  await File('android/app/src/main/res/drawable-nodpi/splash_logo.png')
      .writeAsBytes(img.encodePng(splashText));
  await File('assets/images/fimo_wordmark_white.png')
      .writeAsBytes(img.encodePng(splashText));

  // 5. Web favicon & PWA icons
  await Directory('web/icons').create(recursive: true);
  await File('web/favicon.png').writeAsBytes(
    img.encodePng(img.copyResize(cleanSquare, width: 64, height: 64)),
  );
  await File('web/icons/Icon-192.png').writeAsBytes(
    img.encodePng(img.copyResize(cleanSquare, width: 192, height: 192)),
  );
  await File('web/icons/Icon-512.png').writeAsBytes(img.encodePng(master512));
  await File('web/icons/Icon-maskable-192.png').writeAsBytes(
    img.encodePng(img.copyResize(cleanSquare, width: 192, height: 192)),
  );
  await File('web/icons/Icon-maskable-512.png')
      .writeAsBytes(img.encodePng(master512));

  stdout.writeln('All icons and splash assets generated cleanly!');
}
