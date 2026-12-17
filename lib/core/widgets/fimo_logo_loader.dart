import 'package:flutter/material.dart';

import '../../providers/app_providers.dart';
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
/// logotype `fimo` putih membesar-mengecil beserta keterangan proses di atas tabir halus.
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
                  color: Colors.white.withValues(alpha: 0.94),
                  fontSize: 13,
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

/// Toast notifikasi informasi modern yang muncul halus di bagian atas layar setiap kali
/// pengguna menyimpan, mengubah, menghapus, atau memulihkan data — memberikan pesan status
/// yang jelas (bukan sekadar loading screen gelap kosong) tanpa menghalangi sentuhan.
class FimoActionPulseToast extends StatelessWidget {
  const FimoActionPulseToast({
    super.key,
    required this.controller,
    this.message = 'Data berhasil diperbarui',
    this.type = ActionFeedbackType.success,
  });

  final AnimationController controller;
  final String message;
  final ActionFeedbackType type;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final scaleAnim = TweenSequence<double>([
      TweenSequenceItem(
        tween: Tween(begin: 0.88, end: 1.02)
            .chain(CurveTween(curve: Curves.easeOutBack)),
        weight: 14,
      ),
      TweenSequenceItem(
        tween: Tween(begin: 1.02, end: 1.0)
            .chain(CurveTween(curve: Curves.easeOut)),
        weight: 8,
      ),
      TweenSequenceItem(tween: ConstantTween(1.0), weight: 64),
      TweenSequenceItem(
        tween: Tween(begin: 1.0, end: 0.95)
            .chain(CurveTween(curve: Curves.easeIn)),
        weight: 14,
      ),
    ]).animate(controller);

    final slideAnim = TweenSequence<Offset>([
      TweenSequenceItem(
        tween: Tween(begin: const Offset(0, -0.35), end: Offset.zero)
            .chain(CurveTween(curve: Curves.easeOutCubic)),
        weight: 16,
      ),
      TweenSequenceItem(tween: ConstantTween(Offset.zero), weight: 70),
      TweenSequenceItem(
        tween: Tween(begin: Offset.zero, end: const Offset(0, -0.25))
            .chain(CurveTween(curve: Curves.easeIn)),
        weight: 14,
      ),
    ]).animate(controller);

    final opacityAnim = TweenSequence<double>([
      TweenSequenceItem(
        tween: Tween(begin: 0.0, end: 1.0)
            .chain(CurveTween(curve: Curves.easeOut)),
        weight: 12,
      ),
      TweenSequenceItem(tween: ConstantTween(1.0), weight: 72),
      TweenSequenceItem(
        tween: Tween(begin: 1.0, end: 0.0)
            .chain(CurveTween(curve: Curves.easeIn)),
        weight: 16,
      ),
    ]).animate(controller);

    final (IconData icon, Color accentColor) = switch (type) {
      ActionFeedbackType.success => (Icons.check_rounded, AppColors.income),
      ActionFeedbackType.deleted => (
          Icons.delete_outline_rounded,
          AppColors.expense
        ),
      ActionFeedbackType.info => (Icons.info_outline_rounded, AppColors.cyan),
      ActionFeedbackType.error => (Icons.error_outline_rounded, AppColors.expense),
    };

    final pillBg = isDark
        ? const Color(0xFF0E2930)
        : Colors.white;
    final textColor = isDark
        ? Colors.white
        : const Color(0xFF0E2A24);
    final borderColor = accentColor.withValues(alpha: isDark ? 0.45 : 0.30);

    return IgnorePointer(
      child: AnimatedBuilder(
        animation: controller,
        builder: (context, child) {
          if (controller.isDismissed) return const SizedBox.shrink();
          return SafeArea(
            child: Align(
              alignment: Alignment.topCenter,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(18, 12, 18, 0),
                child: FadeTransition(
                  opacity: opacityAnim,
                  child: SlideTransition(
                    position: slideAnim,
                    child: child,
                  ),
                ),
              ),
            ),
          );
        },
        child: RepaintBoundary(
          child: ScaleTransition(
            scale: scaleAnim,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Material(
                color: Colors.transparent,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 11,
                  ),
                  decoration: BoxDecoration(
                    color: pillBg,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: borderColor, width: 1.2),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(
                          alpha: isDark ? 0.36 : 0.14,
                        ),
                        blurRadius: 18,
                        offset: const Offset(0, 6),
                      ),
                    ],
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 28,
                        height: 28,
                        decoration: BoxDecoration(
                          color: accentColor.withValues(alpha: 0.16),
                          shape: BoxShape.circle,
                        ),
                        child: Icon(icon, color: accentColor, size: 17),
                      ),
                      const SizedBox(width: 10),
                      Flexible(
                        child: Text(
                          message,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: textColor,
                            fontSize: 13.2,
                            fontWeight: FontWeight.w700,
                            height: 1.25,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
