import 'dart:io';
import 'dart:math' as math;

import 'package:image/image.dart' as img;

/// Evaluasi warna wave background pada koordinat ternormalisasi [0..1].
img.ColorRgba8 _sampleWaveColor(double nx, double ny) {
  final distMint = math.sqrt(math.pow(nx - 1.18, 2) + math.pow(ny - 0.85, 2));
  final waveMid = 0.86 - 0.70 * math.pow(nx.clamp(0.0, 1.0), 0.75);
  final waveTop = 0.86 - 0.70 * math.pow(nx.clamp(0.0, 1.0), 0.45);
  if (distMint < 0.56) {
    return img.ColorRgba8(0x62, 0xD7, 0xAC, 255);
  } else if (ny > waveMid) {
    return img.ColorRgba8(0x89, 0xDC, 0xC6, 255);
  } else if (ny > waveTop) {
    return img.ColorRgba8(0x45, 0xBF, 0xCC, 255);
  } else {
    return img.ColorRgba8(0x82, 0xD5, 0xEE, 255);
  }
}

/// Render background gelombang dengan 4x4 MSAA anti-aliasing (bebas gerigi/burik).
img.Image _renderAntiAliasedWave(int size) {
  final out = img.Image(width: size, height: size, numChannels: 4);
  const sub = 4;
  for (var y = 0; y < size; y++) {
    for (var x = 0; x < size; x++) {
      var rSum = 0;
      var gSum = 0;
      var bSum = 0;
      for (var sy = 0; sy < sub; sy++) {
        for (var sx = 0; sx < sub; sx++) {
          final nx = (x + (sx + 0.5) / sub) / size;
          final ny = (y + (sy + 0.5) / sub) / size;
          final c = _sampleWaveColor(nx, ny);
          rSum += c.r.toInt();
          gSum += c.g.toInt();
          bSum += c.b.toInt();
        }
      }
      out.setPixelRgba(
        x,
        y,
        (rSum / (sub * sub)).round(),
        (gSum / (sub * sub)).round(),
        (bSum / (sub * sub)).round(),
        255,
      );
    }
  }
  return out;
}

/// Resize logo putih transparan dengan mempertahankan RGB putih murni (255,255,255)
/// agar bebas halo abu-abu dan tetap tajam di semua resolusi.
img.Image _resizePureWhiteLogo(img.Image src, int targetW, int targetH) {
  final normalized = img.Image(width: src.width, height: src.height, numChannels: 4);
  for (var y = 0; y < src.height; y++) {
    for (var x = 0; x < src.width; x++) {
      final a = src.getPixel(x, y).a.toInt();
      normalized.setPixelRgba(x, y, 255, 255, 255, a);
    }
  }
  final resized = img.copyResize(
    normalized,
    width: targetW,
    height: targetH,
    interpolation: img.Interpolation.linear,
  );
  for (var y = 0; y < resized.height; y++) {
    for (var x = 0; x < resized.width; x++) {
      final a = resized.getPixel(x, y).a.toInt();
      resized.setPixelRgba(x, y, 255, 255, 255, a);
    }
  }
  return resized;
}

void main() async {
  const splashSrcPath =
      r'C:/Users/dandi120502/.gemini/antigravity/brain/ad047552-e527-49d6-bf36-08c47c490ad1/.user_uploaded/media_1797505205217_6dda4255.png';
  const privacySrcPath =
      r'C:/Users/dandi120502/.gemini/antigravity/brain/ad047552-e527-49d6-bf36-08c47c490ad1/.user_uploaded/media_1797509880982_e2e64b59.jpg';
  const logotypeSrcPath =
      r'C:/Users/dandi120502/.gemini/antigravity/brain/ad047552-e527-49d6-bf36-08c47c490ad1/.user_uploaded/media_1797502003976_403f2d76.png';

  final splashRaw = img.decodeImage(await File(splashSrcPath).readAsBytes())!;
  final privacyRaw = img.decodeImage(await File(privacySrcPath).readAsBytes())!;
  final logoRaw = img.decodeImage(await File(logotypeSrcPath).readAsBytes())!;

  await Directory('assets/images').create(recursive: true);

  // Privacy shield image (solid emerald screen + centered white fimo by daysheet)
  final privacyOpt = img.copyResize(
    privacyRaw,
    width: 720,
    height: (720 * privacyRaw.height / privacyRaw.width).round(),
    interpolation: img.Interpolation.linear,
  );
  final privacyBytes = img.encodePng(privacyOpt);
  await File('assets/images/fimo_privacy_shield.png')
      .writeAsBytes(privacyBytes);
  await Directory('android/app/src/main/res/drawable-nodpi')
      .create(recursive: true);
  await File(
          'android/app/src/main/res/drawable-nodpi/privacy_shield_native.png')
      .writeAsBytes(privacyBytes);

  // 1. Official Crisp Pure-White Logotype PNG (512px wide)
  final logoResized = _resizePureWhiteLogo(
    logoRaw,
    512,
    (512 * logoRaw.height / logoRaw.width).round(),
  );
  await File('assets/images/fimo_logotype.png')
      .writeAsBytes(img.encodePng(logoResized));

  // 2. Portrait Splash image (untuk Flutter & Native Android background)
  final splashOpt = img.copyResize(
    splashRaw,
    width: 720,
    height: (720 * splashRaw.height / splashRaw.width).round(),
    interpolation: img.Interpolation.linear,
  );
  final splashBytes = img.encodePng(splashOpt);
  await File('assets/images/fimo_splash_portrait.png').writeAsBytes(splashBytes);

  await Directory('android/app/src/main/res/drawable-nodpi')
      .create(recursive: true);
  await File(
          'android/app/src/main/res/drawable-nodpi/splash_portrait_native.png')
      .writeAsBytes(splashBytes);

  final transparentIcon = img.Image(width: 16, height: 16, numChannels: 4);
  await File('android/app/src/main/res/drawable-nodpi/splash_transparent.png')
      .writeAsBytes(img.encodePng(transparentIcon));

  // 3. Adaptive Icon 1024x1024 HD (super tajam di layar QHD+/xxxhdpi, bebas burik!)
  const hdSize = 1024;
  final adaptiveBg = _renderAntiAliasedWave(hdSize);
  await File(
          'android/app/src/main/res/drawable-nodpi/ic_launcher_background.png')
      .writeAsBytes(img.encodePng(adaptiveBg));

  // Proporsi seperti Bank Jago: logo berada rapi di tengah lingkaran dengan ruang napas
  // kiri-kanan lega (~45% dari kanvas 1024px = ~67% diameter lingkaran Android).
  final fgW = (hdSize * 0.45).round();
  final fgH = (fgW * logoRaw.height / logoRaw.width).round();
  final crispFgLogo = _resizePureWhiteLogo(logoRaw, fgW, fgH);

  final fgCanvas = img.Image(width: hdSize, height: hdSize, numChannels: 4);
  final dstX = ((hdSize - fgW) / 2).round();
  final dstY = ((hdSize - fgH) / 2).round() - 8;
  img.compositeImage(fgCanvas, crispFgLogo, dstX: dstX, dstY: dstY);
  await File(
          'android/app/src/main/res/drawable-nodpi/ic_launcher_foreground.png')
      .writeAsBytes(img.encodePng(fgCanvas));

  // 4. Legacy full-square icon (proporsional lega ~66% pada 1024x1024 lalu di-scale bersih)
  final squareHd = img.Image.from(adaptiveBg);
  final legW = (hdSize * 0.66).round();
  final legH = (legW * logoRaw.height / logoRaw.width).round();
  final crispLegLogo = _resizePureWhiteLogo(logoRaw, legW, legH);
  img.compositeImage(
    squareHd,
    crispLegLogo,
    dstX: ((hdSize - legW) / 2).round(),
    dstY: ((hdSize - legH) / 2).round() - 8,
  );

  final master512 = img.copyResize(
    squareHd,
    width: 512,
    height: 512,
    interpolation: img.Interpolation.linear,
  );
  await File('assets/images/fimo_app_icon.png')
      .writeAsBytes(img.encodePng(master512));

  const mipmaps = {
    'mipmap-mdpi': 48,
    'mipmap-hdpi': 72,
    'mipmap-xhdpi': 96,
    'mipmap-xxhdpi': 144,
    'mipmap-xxxhdpi': 192,
  };
  for (final e in mipmaps.entries) {
    final resized = img.copyResize(
      squareHd,
      width: e.value,
      height: e.value,
      interpolation: img.Interpolation.linear,
    );
    await File('android/app/src/main/res/${e.key}/ic_launcher.png')
        .writeAsBytes(img.encodePng(resized));
  }

  // Web PWA icons
  await File('web/favicon.png').writeAsBytes(
    img.encodePng(img.copyResize(squareHd, width: 64, height: 64)),
  );
  await File('web/icons/Icon-192.png').writeAsBytes(
    img.encodePng(img.copyResize(squareHd, width: 192, height: 192)),
  );
  await File('web/icons/Icon-512.png').writeAsBytes(img.encodePng(master512));
  await File('web/icons/Icon-maskable-192.png').writeAsBytes(
    img.encodePng(img.copyResize(squareHd, width: 192, height: 192)),
  );
  await File('web/icons/Icon-maskable-512.png')
      .writeAsBytes(img.encodePng(master512));

  // 5. Preview simulasi ikon bulat ala Bank Jago untuk diverifikasi
  final adaptiveFull = img.Image.from(adaptiveBg);
  img.compositeImage(adaptiveFull, crispFgLogo, dstX: dstX, dstY: dstY);
  final circlePreview = img.Image(width: 760, height: 760, numChannels: 4);
  img.fill(circlePreview, color: img.ColorRgba8(243, 244, 246, 255));
  const cx = 380.0;
  const cy = 380.0;
  const r = 341.0; // exact 66.7% * 1024 / 2
  for (var py = 0; py < 760; py++) {
    for (var px = 0; px < 760; px++) {
      final dx = px - cx;
      final dy = py - cy;
      final d = math.sqrt(dx * dx + dy * dy);
      if (d <= r + 1.0) {
        final sx = (hdSize / 2 - cx + px).round().clamp(0, hdSize - 1);
        final sy = (hdSize / 2 - cy + py).round().clamp(0, hdSize - 1);
        final c = adaptiveFull.getPixel(sx, sy);
        if (d <= r - 1.0) {
          circlePreview.setPixel(px, py, c);
        } else {
          final alpha = ((r + 1.0 - d) / 2.0).clamp(0.0, 1.0);
          final nr = (243 * (1 - alpha) + c.r * alpha).round();
          final ng = (244 * (1 - alpha) + c.g * alpha).round();
          final nb = (246 * (1 - alpha) + c.b * alpha).round();
          circlePreview.setPixelRgba(px, py, nr, ng, nb, 255);
        }
      }
    }
  }
  const artifactDir =
      r'C:/Users/dandi120502/.gemini/antigravity/brain/ad047552-e527-49d6-bf36-08c47c490ad1';
  await File('$artifactDir/sample_icon_fimo_circle_preview.png')
      .writeAsBytes(img.encodePng(circlePreview));

  stdout.writeln('Generated 1024x1024 HD Jago-style app icons cleanly!');
}
