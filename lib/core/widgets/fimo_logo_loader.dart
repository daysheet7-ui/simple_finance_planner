import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// Indikator loading resmi bertema logo `fimo by daysheet` dengan animasi
/// membesar-mengecil ("gede-kecil") yang halus pada 60/120Hz.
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
      duration: const Duration(milliseconds: 620),
    );
    _scale = Tween<double>(begin: 0.84, end: 1.12).animate(
      CurvedAnimation(parent: _ctrl, curve: Curves.easeInOutCubic),
    );
    _opacity = Tween<double>(begin: 0.78, end: 1.0).animate(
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

/// Overlay loading penuh yang tampil saat operasi asinkron berlangsung
/// (misal ekspor PDF/Excel, restore database, scan struk, atau cek pembaruan).
class FimoLoadingOverlay extends StatelessWidget {
  const FimoLoadingOverlay({
    super.key,
    required this.message,
  });

  final String message;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Material(
      color: Colors.black.withValues(alpha: 0.36),
      child: Center(
        child: Container(
          constraints: const BoxConstraints(minWidth: 168, maxWidth: 240),
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
          decoration: BoxDecoration(
            color: isDark ? AppColors.darkSurface : Colors.white,
            borderRadius: BorderRadius.circular(24),
            border: Border.all(
              color: isDark
                  ? AppColors.darkBorder
                  : AppColors.primary.withValues(alpha: 0.16),
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.16),
                blurRadius: 20,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          child: FimoLogoLoader(
            width: 96,
            message: message,
          ),
        ),
      ),
    );
  }
}

/// Efek denyut loading satu siklus (gede-kecil lalu hilang halus) yang otomatis
/// muncul sesaat setelah user menyimpan/mengubah/menghapus data.
class FimoActionPulseToast extends StatelessWidget {
  const FimoActionPulseToast({
    super.key,
    required this.controller,
    this.message = 'Menyimpan data...',
  });

  final AnimationController controller;
  final String message;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final tintColor = isDark ? const Color(0xFF4ADE80) : AppColors.primary;

    final scaleAnim = TweenSequence<double>([
      TweenSequenceItem(
        tween: Tween(begin: 0.80, end: 1.14)
            .chain(CurveTween(curve: Curves.easeOutCubic)),
        weight: 38,
      ),
      TweenSequenceItem(
        tween: Tween(begin: 1.14, end: 0.90)
            .chain(CurveTween(curve: Curves.easeInOut)),
        weight: 32,
      ),
      TweenSequenceItem(
        tween: Tween(begin: 0.90, end: 1.02)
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
            color: Colors.black.withValues(alpha: 0.14 * opacityAnim.value),
            child: Center(
              child: Opacity(
                opacity: opacityAnim.value,
                child: child,
              ),
            ),
          );
        },
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 16),
          decoration: BoxDecoration(
            color: isDark ? AppColors.darkSurface : Colors.white,
            borderRadius: BorderRadius.circular(22),
            border: Border.all(
              color: isDark
                  ? AppColors.darkBorder
                  : AppColors.primary.withValues(alpha: 0.2),
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.14),
                blurRadius: 18,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ScaleTransition(
                scale: scaleAnim,
                child: Image.asset(
                  'assets/images/fimo_logotype.png',
                  width: 88,
                  fit: BoxFit.contain,
                  color: tintColor,
                  colorBlendMode: BlendMode.srcIn,
                  filterQuality: FilterQuality.medium,
                  gaplessPlayback: true,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                message,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
