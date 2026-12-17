import 'dart:io';
import 'dart:math' as math;

import 'package:image/image.dart' as img;

/// Evaluasi warna wave background identik dengan ic_launcher_background.xml.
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

/// Render wave background mulus dengan 4x4 MSAA anti-aliasing.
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

/// Downscale presisi tinggi memakai integrasi area (box/area averaging) murni pada kanal alpha
/// + sedikit gamma lift pada stroke tipis agar teks putih `by daysheet` tetap tajam, solid,
/// dan bebas piksel bolong di semua ukuran DPI Android (mdpi..xxxhdpi).
img.Image _resizePureWhiteAreaSharp(
  img.Image src,
  int targetW,
  int targetH, {
  double alphaGamma = 0.86,
}) {
  final out = img.Image(width: targetW, height: targetH, numChannels: 4);
  final scaleX = src.width / targetW;
  final scaleY = src.height / targetH;

  for (var dy = 0; dy < targetH; dy++) {
    final sy0 = dy * scaleY;
    final sy1 = (dy + 1) * scaleY;
    final iy0 = sy0.floor().clamp(0, src.height - 1);
    final iy1 = (sy1.ceil() - 1).clamp(0, src.height - 1);

    for (var dx = 0; dx < targetW; dx++) {
      final sx0 = dx * scaleX;
      final sx1 = (dx + 1) * scaleX;
      final ix0 = sx0.floor().clamp(0, src.width - 1);
      final ix1 = (sx1.ceil() - 1).clamp(0, src.width - 1);

      var alphaWeightedSum = 0.0;
      var totalWeight = 0.0;

      for (var sy = iy0; sy <= iy1; sy++) {
        final yOverlap =
            math.min(sy1, (sy + 1).toDouble()) - math.max(sy0, sy.toDouble());
        if (yOverlap <= 0) continue;
        for (var sx = ix0; sx <= ix1; sx++) {
          final xOverlap =
              math.min(sx1, (sx + 1).toDouble()) - math.max(sx0, sx.toDouble());
          if (xOverlap <= 0) continue;
          final w = xOverlap * yOverlap;
          final a = src.getPixel(sx, sy).a.toDouble() / 255.0;
          alphaWeightedSum += a * w;
          totalWeight += w;
        }
      }

      var normAlpha =
          totalWeight > 0 ? (alphaWeightedSum / totalWeight).clamp(0.0, 1.0) : 0.0;
      if (normAlpha > 0.0) {
        // Sedikit perkuat stroke tipis putih agar teks kecil tetap cerah & terbaca tajam
        normAlpha = math.pow(normAlpha, alphaGamma).toDouble().clamp(0.0, 1.0);
      }
      final finalAlpha = (normAlpha * 255.0).round().clamp(0, 255);
      out.setPixelRgba(dx, dy, 255, 255, 255, finalAlpha);
    }
  }
  return out;
}

/// Komposit logo putih transparan ke atas background secara premultiplied (anti-halo).
void _blendWhiteOnOpaque(img.Image bg, img.Image whiteLogo, int dstX, int dstY) {
  for (var y = 0; y < whiteLogo.height; y++) {
    final ty = dstY + y;
    if (ty < 0 || ty >= bg.height) continue;
    for (var x = 0; x < whiteLogo.width; x++) {
      final tx = dstX + x;
      if (tx < 0 || tx >= bg.width) continue;
      final a = whiteLogo.getPixel(x, y).a.toDouble() / 255.0;
      if (a <= 0.0) continue;
      final bp = bg.getPixel(tx, ty);
      final nr = (bp.r * (1.0 - a) + 255.0 * a).round().clamp(0, 255);
      final ng = (bp.g * (1.0 - a) + 255.0 * a).round().clamp(0, 255);
      final nb = (bp.b * (1.0 - a) + 255.0 * a).round().clamp(0, 255);
      bg.setPixelRgba(tx, ty, nr, ng, nb, 255);
    }
  }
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

  // 1. Official Crisp Pure-White Logotype PNG (512px wide)
  final logo512 = _resizePureWhiteAreaSharp(
    logoRaw,
    512,
    (512 * logoRaw.height / logoRaw.width).round(),
    alphaGamma: 0.94,
  );
  await File('assets/images/fimo_logotype.png')
      .writeAsBytes(img.encodePng(logo512));

  // 2. Portrait Splash & Privacy assets
  final splashOpt = img.copyResize(
    splashRaw,
    width: 720,
    height: (720 * splashRaw.height / splashRaw.width).round(),
    interpolation: img.Interpolation.average,
  );
  final splashBytes = img.encodePng(splashOpt);
  await File('assets/images/fimo_splash_portrait.png').writeAsBytes(splashBytes);
  await Directory('android/app/src/main/res/drawable-nodpi')
      .create(recursive: true);
  await File(
          'android/app/src/main/res/drawable-nodpi/splash_portrait_native.png')
      .writeAsBytes(splashBytes);

  final privacyOpt = img.copyResize(
    privacyRaw,
    width: 720,
    height: (720 * privacyRaw.height / privacyRaw.width).round(),
    interpolation: img.Interpolation.average,
  );
  await File('assets/images/fimo_privacy_shield.png')
      .writeAsBytes(img.encodePng(privacyOpt));

  final transparentIcon = img.Image(width: 16, height: 16, numChannels: 4);
  await File('android/app/src/main/res/drawable-nodpi/splash_transparent.png')
      .writeAsBytes(img.encodePng(transparentIcon));

  // 3. EXACT Per-DPI Adaptive Icon Foreground (108dp = mdpi 108 .. xxxhdpi 432)
  // Launcher Android langsung mengambil resolusi native 1:1 tanpa downscaling bilinear 7x!
  // Lebar logo = 50% kanvas (tepat di tengah zona aman 66.7%, teks `by daysheet` lega & tajam).
  const adaptiveBuckets = {
    'mipmap-mdpi': 108,
    'mipmap-hdpi': 162,
    'mipmap-xhdpi': 216,
    'mipmap-xxhdpi': 324,
    'mipmap-xxxhdpi': 432,
  };
  for (final e in adaptiveBuckets.entries) {
    final sz = e.value;
    final fgW = (sz * 0.50).round();
    final fgH = (fgW * logoRaw.height / logoRaw.width).round();
    final sharpLogo = _resizePureWhiteAreaSharp(
      logoRaw,
      fgW,
      fgH,
      alphaGamma: sz <= 216 ? 0.80 : 0.86,
    );
    final canvas = img.Image(width: sz, height: sz, numChannels: 4);
    final dstX = ((sz - fgW) / 2).round();
    final dstY = ((sz - fgH) / 2).round() - (sz * 0.008).round();
    img.compositeImage(canvas, sharpLogo, dstX: dstX, dstY: dstY);
    final dir = Directory('android/app/src/main/res/${e.key}');
    await dir.create(recursive: true);
    await File('${dir.path}/ic_launcher_foreground.png')
        .writeAsBytes(img.encodePng(canvas));
  }

  // 4. EXACT Per-DPI Legacy Square Icon (direct area-averaged render at EACH native DPI!)
  const legacyBuckets = {
    'mipmap-mdpi': 48,
    'mipmap-hdpi': 72,
    'mipmap-xhdpi': 96,
    'mipmap-xxhdpi': 144,
    'mipmap-xxxhdpi': 192,
  };
  for (final e in legacyBuckets.entries) {
    final sz = e.value;
    final bg = _renderAntiAliasedWave(sz);
    final logoW = (sz * 0.72).round();
    final logoH = (logoW * logoRaw.height / logoRaw.width).round();
    final sharpLogo = _resizePureWhiteAreaSharp(
      logoRaw,
      logoW,
      logoH,
      alphaGamma: sz <= 96 ? 0.78 : 0.84,
    );
    _blendWhiteOnOpaque(
      bg,
      sharpLogo,
      ((sz - logoW) / 2).round(),
      ((sz - logoH) / 2).round() - (sz * 0.01).round(),
    );
    await File('android/app/src/main/res/${e.key}/ic_launcher.png')
        .writeAsBytes(img.encodePng(bg));
  }

  // 5. Master 512x512 & Web PWA icons (direct area-averaged sharp render)
  final master512 = _renderAntiAliasedWave(512);
  final logo512W = (512 * 0.72).round();
  final logo512H = (logo512W * logoRaw.height / logoRaw.width).round();
  _blendWhiteOnOpaque(
    master512,
    _resizePureWhiteAreaSharp(logoRaw, logo512W, logo512H, alphaGamma: 0.90),
    ((512 - logo512W) / 2).round(),
    ((512 - logo512H) / 2).round() - 5,
  );
  await File('assets/images/fimo_app_icon.png')
      .writeAsBytes(img.encodePng(master512));

  final web192 = _renderAntiAliasedWave(192);
  final logo192W = (192 * 0.72).round();
  final logo192H = (logo192W * logoRaw.height / logoRaw.width).round();
  _blendWhiteOnOpaque(
    web192,
    _resizePureWhiteAreaSharp(logoRaw, logo192W, logo192H, alphaGamma: 0.84),
    ((192 - logo192W) / 2).round(),
    ((192 - logo192H) / 2).round() - 2,
  );
  final web64 = _renderAntiAliasedWave(64);
  final logo64W = (64 * 0.74).round();
  final logo64H = (logo64W * logoRaw.height / logoRaw.width).round();
  _blendWhiteOnOpaque(
    web64,
    _resizePureWhiteAreaSharp(logoRaw, logo64W, logo64H, alphaGamma: 0.78),
    ((64 - logo64W) / 2).round(),
    ((64 - logo64H) / 2).round(),
  );

  await File('web/favicon.png').writeAsBytes(img.encodePng(web64));
  await File('web/icons/Icon-192.png').writeAsBytes(img.encodePng(web192));
  await File('web/icons/Icon-512.png').writeAsBytes(img.encodePng(master512));
  await File('web/icons/Icon-maskable-192.png')
      .writeAsBytes(img.encodePng(web192));
  await File('web/icons/Icon-maskable-512.png')
      .writeAsBytes(img.encodePng(master512));

  stdout.writeln('Generated crisp per-DPI Adaptive & Legacy icons cleanly!');
}
