import 'package:flutter/material.dart';

/// Splash screen pembuka aplikasi berkinerja tinggi berbasis artwork resmi `fimo by daysheet`.
/// Memakai 1 AnimationController + RepaintBoundary tanpa blur/shadow berat agar
/// mulus 60/120Hz lalu otomatis melepas diri dari widget tree saat selesai.
class FimoSplashOverlay extends StatefulWidget {
  const FimoSplashOverlay({
    super.key,
    required this.onFinished,
  });

  final VoidCallback onFinished;

  @override
  State<FimoSplashOverlay> createState() => _FimoSplashOverlayState();
}

class _FimoSplashOverlayState extends State<FimoSplashOverlay>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  late final Animation<double> _enterScale;
  late final Animation<double> _exitOpacity;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 980),
    );
    _enterScale = Tween<double>(begin: 1.05, end: 1.0).animate(
      CurvedAnimation(
        parent: _ctrl,
        curve: const Interval(0.0, 0.55, curve: Curves.easeOutCubic),
      ),
    );
    _exitOpacity = Tween<double>(begin: 1.0, end: 0.0).animate(
      CurvedAnimation(
        parent: _ctrl,
        curve: const Interval(0.70, 1.0, curve: Curves.easeInOut),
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
    return RepaintBoundary(
      child: AnimatedBuilder(
        animation: _ctrl,
        builder: (context, child) {
          return IgnorePointer(
            ignoring: _ctrl.value > 0.70,
            child: Opacity(
              opacity: _exitOpacity.value.clamp(0.0, 1.0),
              child: child,
            ),
          );
        },
        child: Semantics(
          label: 'Splash fimo by daysheet',
          child: ColoredBox(
            color: const Color(0xFF45BFCC),
            child: ScaleTransition(
              scale: _enterScale,
              child: Image.asset(
                'assets/images/fimo_splash_portrait.png',
                fit: BoxFit.cover,
                width: double.infinity,
                height: double.infinity,
                cacheWidth: 720,
                filterQuality: FilterQuality.medium,
                gaplessPlayback: true,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
