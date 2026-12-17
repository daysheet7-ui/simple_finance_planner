import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// Indikator loading minimalis & bersih memakai logotype `fimo by daysheet`
/// dengan animasi membesar-mengecil ("gede-kecil") yang halus di 60/120Hz.
class FimoLogoLoader extends StatefulWidget {
  const FimoLogoLoader({
    super.key,
    this.width = 96,
    this.color,
    this.message,
    this.animate = true,
  });

  final double width;
  final Color? color;
  final String? message;
  final bool animate;

  @override
  State<FimoLogoLoader> createState() => _FimoLogoLoaderState();
}

class _FimoLogoLoaderState extends State<FimoLogoLoader>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  late final Animation<double> _scale;
  late final Animation<double> _opacity;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 580),
    );
    _scale = Tween<double>(begin: 0.84, end: 1.13).animate(
      CurvedAnimation(parent: _ctrl, curve: Curves.easeInOutCubic),
    );
    _opacity = Tween<double>(begin: 0.80, end: 1.0).animate(
      CurvedAnimation(parent: _ctrl, curve: Curves.easeInOut),
    );
    if (widget.animate) {
      _ctrl.repeat(reverse: true);
    }
  }

  @override
  void didUpdateWidget(covariant FimoLogoLoader oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.animate && !_ctrl.isAnimating) {
      _ctrl.repeat(reverse: true);
    } else if (!widget.animate && _ctrl.isAnimating) {
      _ctrl.stop();
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final tintColor = widget.color ??
        (isDark ? const Color(0xFF4ADE80) : AppColors.primary);

    final logo = Image.asset(
      'assets/images/fimo_logotype.png',
      width: widget.width,
      fit: BoxFit.contain,
      color: tintColor,
      colorBlendMode: BlendMode.srcIn,
      filterQuality: FilterQuality.medium,
      gaplessPlayback: true,
    );

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        RepaintBoundary(
          child: widget.animate
              ? FadeTransition(
                  opacity: _opacity,
                  child: ScaleTransition(
                    scale: _scale,
                    child: logo,
                  ),
                )
              : logo,
        ),
        if (widget.message != null && widget.message!.trim().isNotEmpty) ...[
          const SizedBox(height: 12),
          Text(
            widget.message!,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ],
    );
  }
}

/// Overlay loading bersih untuk proses asinkron (ekspor, restore, cek update):
/// cukup logotype `fimo` putih membesar-mengecil di atas tabir gelap halus tanpa kotak berat.
class FimoLoadingOverlay extends StatelessWidget {
  const FimoLoadingOverlay({
    super.key,
    this.message,
  });

  final String? message;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.black.withValues(alpha: 0.34),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const FimoLogoLoader(
              width: 112,
              color: Colors.white,
            ),
            if (message != null && message!.trim().isNotEmpty) ...[
              const SizedBox(height: 14),
              Text(
                message!,
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.92),
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  shadows: const [
                    Shadow(color: Color(0x45000000), blurRadius: 8),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Efek loading satu siklus super bersih (hanya logotype `fimo` membesar-mengecil
/// tanpa kotak/border/teks) setiap kali selesai input, ubah, atau hapus data.
class FimoActionPulseToast extends StatelessWidget {
  const FimoActionPulseToast({
    super.key,
    required this.controller,
  });

  final AnimationController controller;

  @override
  Widget build(BuildContext context) {
    final scaleAnim = TweenSequence<double>([
      TweenSequenceItem(
        tween: Tween(begin: 0.80, end: 1.15)
            .chain(CurveTween(curve: Curves.easeOutCubic)),
        weight: 38,
      ),
      TweenSequenceItem(
        tween: Tween(begin: 1.15, end: 0.88)
            .chain(CurveTween(curve: Curves.easeInOut)),
        weight: 32,
      ),
      TweenSequenceItem(
        tween: Tween(begin: 0.88, end: 1.0)
            .chain(CurveTween(curve: Curves.easeOut)),
        weight: 30,
      ),
    ]).animate(controller);

    final opacityAnim = TweenSequence<double>([
      TweenSequenceItem(
        tween: Tween(begin: 0.0, end: 1.0)
            .chain(CurveTween(curve: Curves.easeOut)),
        weight: 18,
      ),
      TweenSequenceItem(tween: ConstantTween(1.0), weight: 56),
      TweenSequenceItem(
        tween: Tween(begin: 1.0, end: 0.0)
            .chain(CurveTween(curve: Curves.easeIn)),
        weight: 26,
      ),
    ]).animate(controller);

    return IgnorePointer(
      child: AnimatedBuilder(
        animation: controller,
        builder: (context, child) {
          if (controller.isDismissed) return const SizedBox.shrink();
          return ColoredBox(
            color: Colors.black.withValues(alpha: 0.22 * opacityAnim.value),
            child: Center(
              child: Opacity(
                opacity: opacityAnim.value,
                child: child,
              ),
            ),
          );
        },
        child: RepaintBoundary(
          child: ScaleTransition(
            scale: scaleAnim,
            child: Image.asset(
              'assets/images/fimo_logotype.png',
              width: 108,
              fit: BoxFit.contain,
              color: Colors.white,
              colorBlendMode: BlendMode.srcIn,
              filterQuality: FilterQuality.medium,
              gaplessPlayback: true,
            ),
          ),
        ),
      ),
    );
  }
}
