import 'package:flutter/material.dart';

/// Splash screen pembuka aplikasi ultra-tajam berbasis vektor GPU (`CustomPainter`)
/// + logotype `fimo by daysheet` HD 1400px tanpa downscale buram.
/// Durasi default 3.5 detik (3-4 detik) dengan animasi halus 60/120Hz lalu
/// otomatis melepas diri dari widget tree saat selesai.
class FimoSplashOverlay extends StatefulWidget {
  const FimoSplashOverlay({
    super.key,
    required this.onFinished,
    this.duration = const Duration(milliseconds: 3500),
  });

  final VoidCallback onFinished;
  final Duration duration;

  @override
  State<FimoSplashOverlay> createState() => _FimoSplashOverlayState();
}

class _FimoSplashOverlayState extends State<FimoSplashOverlay>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  late final Animation<double> _logoScale;
  late final Animation<double> _exitOpacity;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: widget.duration,
    );

    // Napas halus pada logotype selama 3.5 detik agar opening terasa hidup & modern
    _logoScale = TweenSequence<double>([
      TweenSequenceItem(
        tween: Tween<double>(begin: 0.96, end: 1.0)
            .chain(CurveTween(curve: Curves.easeOutCubic)),
        weight: 20,
      ),
      TweenSequenceItem(
        tween: Tween<double>(begin: 1.0, end: 1.035)
            .chain(CurveTween(curve: Curves.easeInOutSine)),
        weight: 34,
      ),
      TweenSequenceItem(
        tween: Tween<double>(begin: 1.035, end: 1.0)
            .chain(CurveTween(curve: Curves.easeInOutSine)),
        weight: 32,
      ),
      TweenSequenceItem(
        tween: Tween<double>(begin: 1.0, end: 1.04)
            .chain(CurveTween(curve: Curves.easeInCubic)),
        weight: 14,
      ),
    ]).animate(_ctrl);

    _exitOpacity = Tween<double>(begin: 1.0, end: 0.0).animate(
      CurvedAnimation(
        parent: _ctrl,
        curve: const Interval(0.86, 1.0, curve: Curves.easeInOut),
      ),
    );

    _ctrl.addStatusListener((status) {
      if (status == AnimationStatus.completed && mounted) {
        widget.onFinished();
      }
    });
    _ctrl.forward();
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final screenWidth = MediaQuery.sizeOf(context).width;
    // Batasi lebar logotype agar proporsional di HP maupun tablet
    final logoWidth = (screenWidth * 0.659).clamp(180.0, 340.0);

    return RepaintBoundary(
      child: AnimatedBuilder(
        animation: _ctrl,
        builder: (context, child) {
          return IgnorePointer(
            ignoring: _ctrl.value > 0.86,
            child: Opacity(
              opacity: _exitOpacity.value.clamp(0.0, 1.0),
              child: child,
            ),
          );
        },
        child: Semantics(
          label: 'Splash fimo by daysheet',
          child: SizedBox.expand(
            child: Stack(
              fit: StackFit.expand,
              children: [
                // Background gelombang 100% vektor GPU (tajam di layar FHD+/QHD+/4K)
                const CustomPaint(
                  painter: _FimoSplashWavePainter(),
                  isComplex: true,
                  willChange: false,
                ),
                // Logotype fimo by daysheet HD 1400px tanpa cacheWidth pemangkas resolusi
                Center(
                  child: ScaleTransition(
                    scale: _logoScale,
                    child: Image.asset(
                      'assets/images/fimo_logotype.png',
                      width: logoWidth,
                      fit: BoxFit.contain,
                      filterQuality: FilterQuality.high,
                      isAntiAlias: true,
                      gaplessPlayback: true,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Painter vektor murni untuk background opening screen `fimo by daysheet`.
/// Koordinat lingkaran disinkronkan persis dengan `splash_portrait_native.png` (1080x2400)
/// agar transisi dari native launch screen ke Flutter 100% mulus tanpa loncatan & bebas burik.
class _FimoSplashWavePainter extends CustomPainter {
  const _FimoSplashWavePainter();

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    // Gunakan pemetaan BoxFit.cover berbasis kanvas referensi 9:20 (1.0 x 2.2222)
    // agar proporsi gelombang identik di segala rasio layar HP/tablet.
    const refH = 2000.0 / 900.0;
    final scale = (w / 1.0) > (h / refH) ? w : (h / refH);
    final ox = (w - scale * 1.0) / 2.0;
    final oy = (h - scale * refH) / 2.0;

    // 1. Lapisan langit biru muda penuh
    canvas.drawRect(
      Offset.zero & size,
      Paint()..color = const Color(0xFF86D3EF),
    );

    // 2. Gelombang tosca tengah
    canvas.drawCircle(
      Offset(ox + 1.4109 * scale, oy + 2.1876 * scale),
      1.5169 * scale,
      Paint()
        ..color = const Color(0xFF4BC1D3)
        ..isAntiAlias = true,
    );

    // 3. Gelombang hijau mint bawah
    final mintCenter = Offset(ox + 1.2445 * scale, oy + 2.5082 * scale);
    final mintRadius = 1.5183 * scale;
    final mintPath = Path()
      ..addOval(Rect.fromCircle(center: mintCenter, radius: mintRadius));

    canvas.drawPath(
      mintPath,
      Paint()
        ..color = const Color(0xFF88DBC8)
        ..isAntiAlias = true,
    );

    // 4. Lengkung mint cerah kanan bawah (terklip presisi di dalam area gelombang mint)
    canvas.save();
    canvas.clipPath(mintPath);
    canvas.drawCircle(
      Offset(ox + 1.1277 * scale, oy + 1.6576 * scale),
      0.6581 * scale,
      Paint()
        ..color = const Color(0xFF73D9BC)
        ..isAntiAlias = true,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
