import 'dart:io';
import 'dart:math' as math;

import 'package:image/image.dart' as img;

void main() async {
  const iconSrcPath =
      r'C:/Users/dandi120502/.gemini/antigravity/brain/ad047552-e527-49d6-bf36-08c47c490ad1/.user_uploaded/media_1797500013399_109d1252.png';
  const splashSrcPath =
      r'C:/Users/dandi120502\.gemini\antigravity\brain\ad047552-e527-49d6-bf36-08c47c490ad1\.user_uploaded\media_1797502003974_ea5e5cb8.png';
  const logotypeSrcPath =
      r'C:/Users/dandi120502\.gemini\antigravity\brain\ad047552-e527-49d6-bf36-08c47c490ad1\.user_uploaded\media_1797502003976_403f2d76.png';

  final iconRaw = img.decodeImage(await File(iconSrcPath).readAsBytes())!;
  final splashRaw = img.decodeImage(
    await File(splashSrcPath.replaceAll(r'\', '/')).readAsBytes(),
  )!;
  final logoRaw = img.decodeImage(
    await File(logotypeSrcPath.replaceAll(r'\', '/')).readAsBytes(),
  )!;

  stdout.writeln(
    'Icon: ${iconRaw.width}x${iconRaw.height} | '
    'Splash: ${splashRaw.width}x${splashRaw.height} | '
    'Logotype: ${logoRaw.width}x${logoRaw.height}',
  );

  // 1. Master Icon 512x512 (trimmed edge)
  final trim =
      math.max(2, (math.min(iconRaw.width, iconRaw.height) * 0.015).round());
  final cleanSquare = img.copyCrop(
    iconRaw,
    x: trim,
    y: trim,
    width: iconRaw.width - trim * 2,
    height: iconRaw.height - trim * 2,
  );

  await Directory('assets/images').create(recursive: true);
  final master512 = img.copyResize(
    cleanSquare,
    width: 512,
    height: 512,
    interpolation: img.Interpolation.cubic,
  );
  await File('assets/images/fimo_app_icon.png')
      .writeAsBytes(img.encodePng(master512));

  // 2. Official Crisp White Logotype PNG (max width 512px)
  final logoResized = img.copyResize(
    logoRaw,
    width: 512,
    height: (512 * logoRaw.height / logoRaw.width).round(),
    interpolation: img.Interpolation.cubic,
  );
  await File('assets/images/fimo_logotype.png')
      .writeAsBytes(img.encodePng(logoResized));

  // 3. Native Android Splash Logo (512x512 square canvas, logotype centered at ~64% width)
  final splashLogoW = (512 * 0.64).round();
  final splashLogoH = (splashLogoW * logoRaw.height / logoRaw.width).round();
  final splashLogoFit = img.copyResize(
    logoRaw,
    width: splashLogoW,
    height: splashLogoH,
    interpolation: img.Interpolation.cubic,
  );
  final splashCanvas = img.Image(width: 512, height: 512, numChannels: 4);
  img.compositeImage(
    splashCanvas,
    splashLogoFit,
    dstX: ((512 - splashLogoW) / 2).round(),
    dstY: ((512 - splashLogoH) / 2).round(),
  );
  await Directory('android/app/src/main/res/drawable-nodpi')
      .create(recursive: true);
  await File('android/app/src/main/res/drawable-nodpi/splash_logo.png')
      .writeAsBytes(img.encodePng(splashCanvas));

  // 4. Adaptive Icon Foreground using exact crisp logotype centered inside 432x432 safe zone
  final fgW = (432 * 0.64).round();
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
    dstY: ((432 - fgH) / 2).round(),
  );
  await File('android/app/src/main/res/drawable-nodpi/ic_launcher_foreground.png')
      .writeAsBytes(img.encodePng(fgCanvas));

  // 5. Portrait Splash background (resized 720w for lightweight fast GPU upload if needed)
  final splashOpt = img.copyResize(
    splashRaw,
    width: 720,
    height: (720 * splashRaw.height / splashRaw.width).round(),
    interpolation: img.Interpolation.cubic,
  );
  await File('assets/images/fimo_splash_portrait.png')
      .writeAsBytes(img.encodePng(splashOpt));

  stdout.writeln(
    'Generated fimo_logotype.png (${logoResized.width}x${logoResized.height}), '
    'splash_logo.png (512x512), ic_launcher_foreground.png (432x432), '
    'and fimo_splash_portrait.png (${splashOpt.width}x${splashOpt.height})',
  );
}
