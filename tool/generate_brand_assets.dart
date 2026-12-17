import 'dart:io';
import 'dart:math' as math;

import 'package:image/image.dart' as img;

void main() async {
  const splashSrcPath =
      r'C:/Users/dandi120502/.gemini/antigravity/brain/ad047552-e527-49d6-bf36-08c47c490ad1/.user_uploaded/media_1797505205217_6dda4255.png';
  const logotypeSrcPath =
      r'C:/Users/dandi120502/.gemini/antigravity/brain/ad047552-e527-49d6-bf36-08c47c490ad1/.user_uploaded/media_1797502003976_403f2d76.png';

  final splashRaw = img.decodeImage(await File(splashSrcPath).readAsBytes())!;
  final logoRaw = img.decodeImage(await File(logotypeSrcPath).readAsBytes())!;

  stdout.writeln(
    'Splash: ${splashRaw.width}x${splashRaw.height} | '
    'Logotype: ${logoRaw.width}x${logoRaw.height}',
  );

  await Directory('assets/images').create(recursive: true);

  // 1. Official Crisp White Logotype PNG (max width 512px)
  final logoResized = img.copyResize(
    logoRaw,
    width: 512,
    height: (512 * logoRaw.height / logoRaw.width).round(),
    interpolation: img.Interpolation.cubic,
  );
  await File('assets/images/fimo_logotype.png')
      .writeAsBytes(img.encodePng(logoResized));

  // 2. Portrait Splash image (untuk Flutter & Native Android background)
  final splashOpt = img.copyResize(
    splashRaw,
    width: 720,
    height: (720 * splashRaw.height / splashRaw.width).round(),
    interpolation: img.Interpolation.cubic,
  );
  final splashBytes = img.encodePng(splashOpt);
  await File('assets/images/fimo_splash_portrait.png').writeAsBytes(splashBytes);

  await Directory('android/app/src/main/res/drawable-nodpi')
      .create(recursive: true);
  await File('android/app/src/main/res/drawable-nodpi/splash_portrait_native.png')
      .writeAsBytes(splashBytes);

  final transparentIcon = img.Image(width: 16, height: 16, numChannels: 4);
  await File('android/app/src/main/res/drawable-nodpi/splash_transparent.png')
      .writeAsBytes(img.encodePng(transparentIcon));

  // 3. Adaptive Icon Background (432x432 wave sky-blue -> cyan -> mint)
  // Gunakan gambar background yang sudah ada atau render ulang mulus tanpa teks
  final adaptiveBg = img.Image(width: 432, height: 432, numChannels: 4);
  for (var y = 0; y < 432; y++) {
    for (var x = 0; x < 432; x++) {
      final nx = x / 432.0;
      final ny = y / 432.0;
      final distMint =
          math.sqrt(math.pow(nx - 1.18, 2) + math.pow(ny - 0.85, 2));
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
  await File(
          'android/app/src/main/res/drawable-nodpi/ic_launcher_background.png')
      .writeAsBytes(img.encodePng(adaptiveBg));

  // 4. Adaptive Icon Foreground (432x432 canvas):
  // Zona potong lingkaran launcher Android hanya mengambil ~66.7% area tengah (288px).
  // Agar huruf 'f' dan 't' pada "fimo by daysheet" tidak pernah mepet atau terpotong,
  // lebar logo diset ke 46% dari kanvas (199px) dengan posisi seimbang sedikit ke atas (-4px).
  final fgW = (432 * 0.46).round();
  final fgH = (fgW * logoRaw.height / logoRaw.width).round();
  final fgFit = img.copyResize(
    logoRaw,
    width: fgW,
    height: fgH,
    interpolation: img.Interpolation.cubic,
  );
  final fgCanvas = img.Image(width: 432, height: 432, numChannels: 4);
  img.compositeImage(
    fgCanvas,
    fgFit,
    dstX: ((432 - fgW) / 2).round(),
    dstY: ((432 - fgH) / 2).round() - 4,
  );
  await File(
          'android/app/src/main/res/drawable-nodpi/ic_launcher_foreground.png')
      .writeAsBytes(img.encodePng(fgCanvas));

  // 5. Legacy full-square icon (background + logo berpadding lega ~68% agar di launcher lama & Web juga lega)
  final squareIcon = img.Image.from(adaptiveBg);
  final legW = (432 * 0.68).round();
  final legH = (legW * logoRaw.height / logoRaw.width).round();
  final legFit = img.copyResize(
    logoRaw,
    width: legW,
    height: legH,
    interpolation: img.Interpolation.cubic,
  );
  img.compositeImage(
    squareIcon,
    legFit,
    dstX: ((432 - legW) / 2).round(),
    dstY: ((432 - legH) / 2).round() - 4,
  );

  final master512 = img.copyResize(
    squareIcon,
    width: 512,
    height: 512,
    interpolation: img.Interpolation.cubic,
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
      squareIcon,
      width: e.value,
      height: e.value,
      interpolation: img.Interpolation.cubic,
    );
    await File('android/app/src/main/res/${e.key}/ic_launcher.png')
        .writeAsBytes(img.encodePng(resized));
  }

  // Web PWA icons
  await File('web/favicon.png').writeAsBytes(
    img.encodePng(img.copyResize(squareIcon, width: 64, height: 64)),
  );
  await File('web/icons/Icon-192.png').writeAsBytes(
    img.encodePng(img.copyResize(squareIcon, width: 192, height: 192)),
  );
  await File('web/icons/Icon-512.png').writeAsBytes(img.encodePng(master512));
  await File('web/icons/Icon-maskable-192.png').writeAsBytes(
    img.encodePng(img.copyResize(squareIcon, width: 192, height: 192)),
  );
  await File('web/icons/Icon-maskable-512.png')
      .writeAsBytes(img.encodePng(master512));

  // 6. Simulasi crop lingkaran Android 12+ (radius = 66.7% dari 432 -> diameter 288px di kanvas hitam)
  final adaptiveFull = img.Image.from(adaptiveBg);
  img.compositeImage(adaptiveFull, fgCanvas, dstX: 0, dstY: 0);
  final circlePreview = img.Image(width: 340, height: 340, numChannels: 4);
  img.fill(circlePreview, color: img.ColorRgba8(0, 0, 0, 255));
  const cx = 170.0;
  const cy = 170.0;
  const r = 144.0; // exact 66.7% * 432 / 2
  for (var py = 0; py < 340; py++) {
    for (var px = 0; px < 340; px++) {
      final dx = px - cx;
      final dy = py - cy;
      if (dx * dx + dy * dy <= r * r) {
        final sx = (432 / 2 - cx + px).round().clamp(0, 431);
        final sy = (432 / 2 - cy + py).round().clamp(0, 431);
        circlePreview.setPixel(px, py, adaptiveFull.getPixel(sx, sy));
      }
    }
  }
  const scratchDir =
      r'C:/Users/dandi120502/.gemini/antigravity/brain/ad047552-e527-49d6-bf36-08c47c490ad1/scratch';
  await Directory(scratchDir).create(recursive: true);
  await File('$scratchDir/icon_circle_preview.png')
      .writeAsBytes(img.encodePng(circlePreview));

  stdout.writeln('Generated balanced adaptive icons (46% safe-zone) + preview!');
}
