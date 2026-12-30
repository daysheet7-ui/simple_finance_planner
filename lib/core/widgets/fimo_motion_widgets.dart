import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import '../utils/formatters.dart';

/// InheritedWidget penanda apakah Splash Screen sudah selesai dan konten utama
/// siap memutar animasi masuk (Skeleton -> Staggered Entrance & Number Counter Saldo).
/// Di luar shell utama (mis. widget test terisolasi), default bernilai `true`.
class FimoAppEntryScope extends InheritedWidget {
  const FimoAppEntryScope({
    super.key,
    required this.isReady,
    required super.child,
  });

  final bool isReady;

  static bool isEntryReady(BuildContext context) {
    final scope =
        context.dependOnInheritedWidgetOfExactType<FimoAppEntryScope>();
    return scope?.isReady ?? true;
  }

  @override
  bool updateShouldNotify(covariant FimoAppEntryScope oldWidget) =>
      oldWidget.isReady != isReady;
}

/// Animasi angka bergulir (Number Counter Animation) untuk saldo & nominal Rupiah.
/// - Menggulir halus dari 0 -> nominal saat layar pertama tampil (setelah Splash selesai)
///   dan dari nilai lama -> nilai baru saat saldo berubah atau saat ikon mata dibuka.
/// - Memakai `FontFeature.tabularFigures()` agar lebar digit stabil tanpa bergeser.
/// - Zero rebuild parent: hanya `Text` daun yang diperbarui tiap frame.
class AnimatedCurrencyText extends StatefulWidget {
  const AnimatedCurrencyText({
    super.key,
    required this.amount,
    this.style,
    this.showSign = false,
    this.masked = false,
    this.maskedText = 'Rp •••••••',
    this.prefix = '',
    this.suffix = '',
    this.maxLines = 1,
    this.overflow = TextOverflow.ellipsis,
    this.textAlign,
    this.duration = const Duration(milliseconds: 460),
    this.animateFromZero = true,
  });

  final int amount;
  final TextStyle? style;
  final bool showSign;
  final bool masked;
  final String maskedText;
  final String prefix;
  final String suffix;
  final int maxLines;
  final TextOverflow overflow;
  final TextAlign? textAlign;
  final Duration duration;
  final bool animateFromZero;

  @override
  State<AnimatedCurrencyText> createState() => _AnimatedCurrencyTextState();
}

class _AnimatedCurrencyTextState extends State<AnimatedCurrencyText>
    with SingleTickerProviderStateMixin {
  static const Cubic _luxuryCounterCurve = Cubic(0.16, 1.0, 0.3, 1.0);

  late final AnimationController _ctrl;
  late Animation<double> _curved;
  int _fromAmount = 0;
  int _toAmount = 0;
  bool _hasStartedEntry = false;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(vsync: this, duration: widget.duration);
    _curved = CurvedAnimation(parent: _ctrl, curve: _luxuryCounterCurve);
    _toAmount = widget.amount;
    _fromAmount = widget.animateFromZero ? 0 : widget.amount;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final ready = FimoAppEntryScope.isEntryReady(context);
    if (ready && !_hasStartedEntry) {
      _hasStartedEntry = true;
      if (widget.masked || !widget.animateFromZero || widget.amount == 0) {
        _fromAmount = widget.amount;
        _toAmount = widget.amount;
        _ctrl.value = 1.0;
      } else {
        _fromAmount = 0;
        _toAmount = widget.amount;
        _ctrl.forward(from: 0.0);
      }
    }
  }

  @override
  void didUpdateWidget(covariant AnimatedCurrencyText oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.duration != widget.duration) {
      _ctrl.duration = widget.duration;
    }

    // Jika baru membuka mata (masked: true -> false), gulir halus dari 0 ke saldo asli
    if (oldWidget.masked && !widget.masked) {
      _toAmount = widget.amount;
      if (_hasStartedEntry && widget.amount != 0) {
        _fromAmount = 0;
        _ctrl.forward(from: 0.0);
      } else {
        _fromAmount = widget.amount;
        _ctrl.value = 1.0;
      }
      return;
    }

    if (widget.masked) {
      _fromAmount = widget.amount;
      _toAmount = widget.amount;
      _ctrl.value = 1.0;
      return;
    }

    if (oldWidget.amount != widget.amount) {
      if (!_hasStartedEntry) {
        _fromAmount = widget.animateFromZero ? 0 : widget.amount;
        _toAmount = widget.amount;
      } else {
        final currentVal = _currentAnimatedValue();
        _fromAmount = currentVal;
        _toAmount = widget.amount;
        _ctrl.forward(from: 0.0);
      }
    }
  }

  int _currentAnimatedValue() {
    final t = _curved.value;
    if (t >= 1.0) return _toAmount;
    return (_fromAmount + (_toAmount - _fromAmount) * t).round();
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  TextStyle _mergedStyle() {
    final base = widget.style;
    final features = base?.fontFeatures ?? const [FontFeature.tabularFigures()];
    return (base ?? const TextStyle()).copyWith(fontFeatures: features);
  }

  @override
  Widget build(BuildContext context) {
    if (widget.masked) {
      return Text(
        '${widget.prefix}${widget.maskedText}${widget.suffix}',
        maxLines: widget.maxLines,
        overflow: widget.overflow,
        textAlign: widget.textAlign,
        style: _mergedStyle(),
      );
    }

    return AnimatedBuilder(
      animation: _curved,
      builder: (context, _) {
        final val = _currentAnimatedValue();
        final formatted = Formatters.rupiah(val, showSign: widget.showSign);
        return Text(
          '${widget.prefix}$formatted${widget.suffix}',
          maxLines: widget.maxLines,
          overflow: widget.overflow,
          textAlign: widget.textAlign,
          style: _mergedStyle(),
        );
      },
    );
  }
}

/// Koreografi Staggered / Cascading Entrance bergaya Apple Spring / Fintech Flagship:
/// - Memakai 2 kurva terpisah:
///   1) Opacity mencapai 100% tajam di paruh awal gerak (`0.0 -> 0.50`) sehingga kartu
///      terlihat padat & jernih saat mendarat (tidak pucat/berbayang).
///   2) Translasi vertikal + micro-scale memakai kurva ekspresif `Cubic(0.16, 1.0, 0.3, 1.0)`
///      (meluncur tegas lalu mendarat sangat lembut tanpa pantulan kaku).
/// - Mendukung `subOffset` (0.0..0.25) untuk efek ripple 1-2-3-4 di dalam grid (mis. Bento 2x2).
/// - Begitu controller selesai (`>= 1.0`), mengembalikan `child` murni (0 overhead saat scroll!).
class FimoStaggeredEntranceItem extends StatelessWidget {
  const FimoStaggeredEntranceItem({
    super.key,
    required this.controller,
    required this.index,
    required this.child,
    this.subOffset = 0.0,
    this.slideY = 20.0,
    this.beginScale = 0.976,
    this.enabled = true,
  });

  static const Cubic _springOutCurve = Cubic(0.16, 1.0, 0.3, 1.0);

  final Animation<double> controller;
  final int index;
  final double subOffset;
  final Widget child;
  final double slideY;
  final double beginScale;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    if (!enabled || controller.value >= 1.0) {
      return child;
    }
    final clampedIdx = index.clamp(0, 6);
    final start = (clampedIdx * 0.068 + subOffset).clamp(0.0, 0.48);
    final end = (start + 0.50).clamp(0.50, 1.0);

    return AnimatedBuilder(
      animation: controller,
      child: child,
      builder: (context, builtChild) {
        final raw = controller.value;
        if (raw >= end) return builtChild!;
        if (raw <= start) {
          return Opacity(
            opacity: 0.0,
            child: builtChild,
          );
        }
        final localT = ((raw - start) / (end - start)).clamp(0.0, 1.0);
        final motionT = _springOutCurve.transform(localT);
        final opacityT =
            Curves.easeOutCubic.transform((localT / 0.52).clamp(0.0, 1.0));
        final scale = beginScale + (1.0 - beginScale) * motionT;

        return Opacity(
          opacity: opacityT,
          child: Transform.translate(
            offset: Offset(0, (1.0 - motionT) * slideY),
            child: Transform.scale(
              scale: scale,
              alignment: Alignment.center,
              child: builtChild,
            ),
          ),
        );
      },
    );
  }
}

/// Tingkat kontras tulang (bone) pada Skeleton mewah agar memiliki hierarki visual.
enum FimoShimmerTone { strong, medium, soft, onDarkCard }

/// Scope Shimmer terpusat: menjalankan 1 gelombang kilau sutra diagonal (Silk-Sheen)
/// yang menyapu seluruh tulang Skeleton secara SINKRON dalam ruang koordinat kartu/layar.
class FimoShimmerScope extends StatefulWidget {
  const FimoShimmerScope({
    super.key,
    required this.child,
    this.animate = true,
  });

  final Widget child;
  final bool animate;

  static Animation<double>? maybeOf(BuildContext context) {
    return context
        .dependOnInheritedWidgetOfExactType<_ShimmerInherited>()
        ?.animation;
  }

  @override
  State<FimoShimmerScope> createState() => _FimoShimmerScopeState();
}

class _FimoShimmerScopeState extends State<FimoShimmerScope>
    with SingleTickerProviderStateMixin {
  AnimationController? _ctrl;

  @override
  void initState() {
    super.initState();
    if (widget.animate) {
      _ctrl = AnimationController(
        vsync: this,
        duration: const Duration(milliseconds: 1150),
      )..repeat();
    }
  }

  @override
  void didUpdateWidget(covariant FimoShimmerScope oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.animate && _ctrl == null) {
      _ctrl = AnimationController(
        vsync: this,
        duration: const Duration(milliseconds: 1150),
      )..repeat();
    } else if (!widget.animate && _ctrl != null) {
      _ctrl!.dispose();
      _ctrl = null;
    }
  }

  @override
  void dispose() {
    _ctrl?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return _ShimmerInherited(
      animation: _ctrl,
      child: widget.child,
    );
  }
}

class _ShimmerInherited extends InheritedWidget {
  const _ShimmerInherited({
    required this.animation,
    required super.child,
  });

  final Animation<double>? animation;

  @override
  bool updateShouldNotify(covariant _ShimmerInherited oldWidget) =>
      oldWidget.animation != animation;
}

/// Pembungkus ShaderMask 1-pass per kartu: menyapukan kilau mutiara diagonal secara sinkron
/// HANYA pada piksel tulang (`BlendMode.srcATop`) sementara permukaan kartu putih/gelap di belakangnya tetap bersih!
class FimoShimmerMask extends StatelessWidget {
  const FimoShimmerMask({
    super.key,
    required this.child,
    this.onDarkSurface = false,
  });

  final Widget child;
  final bool onDarkSurface;

  @override
  Widget build(BuildContext context) {
    final anim = FimoShimmerScope.maybeOf(context);
    if (anim == null) return child;

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final List<Color> colors;
    if (onDarkSurface) {
      colors = [
        Colors.white.withValues(alpha: 0.14),
        Colors.white.withValues(alpha: 0.18),
        Colors.white.withValues(alpha: 0.42),
        Colors.white.withValues(alpha: 0.18),
        Colors.white.withValues(alpha: 0.14),
      ];
    } else if (isDark) {
      colors = const [
        Color(0xFF1A2D29),
        Color(0xFF213833),
        Color(0xFF355951),
        Color(0xFF213833),
        Color(0xFF1A2D29),
      ];
    } else {
      colors = const [
        Color(0xFFDCEBE5),
        Color(0xFFE6F2ED),
        Color(0xFFFDFEFE),
        Color(0xFFE6F2ED),
        Color(0xFFDCEBE5),
      ];
    }

    return AnimatedBuilder(
      animation: anim,
      child: child,
      builder: (context, builtChild) {
        final t = Curves.easeInOutSine.transform(anim.value);
        final slide = t * 3.2 - 1.6; // -1.6 .. +1.6 serentak satu bidang!
        return ShaderMask(
          blendMode: BlendMode.srcATop,
          shaderCallback: (bounds) {
            return LinearGradient(
              begin: Alignment(slide - 0.95, -0.35),
              end: Alignment(slide + 0.95, 0.35),
              colors: colors,
              stops: const [0.0, 0.34, 0.50, 0.66, 1.0],
            ).createShader(bounds);
          },
          child: builtChild,
        );
      },
    );
  }
}

/// Tulang (bone) placeholder dengan hierarki ketebalan/kontras (`strong`, `medium`, `soft`, `onDarkCard`).
class FimoShimmerBox extends StatelessWidget {
  const FimoShimmerBox({
    super.key,
    this.width = double.infinity,
    required this.height,
    this.borderRadius = 10,
    this.isCircle = false,
    this.tone = FimoShimmerTone.medium,
  });

  final double width;
  final double height;
  final double borderRadius;
  final bool isCircle;
  final FimoShimmerTone tone;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final double alpha = switch (tone) {
      FimoShimmerTone.strong => 0.96,
      FimoShimmerTone.medium => 0.72,
      FimoShimmerTone.soft => 0.44,
      FimoShimmerTone.onDarkCard => 0.85,
    };
    final baseColor = tone == FimoShimmerTone.onDarkCard
        ? Colors.white.withValues(alpha: 0.22)
        : (isDark
            ? const Color(0xFF213833).withValues(alpha: alpha)
            : const Color(0xFFDCEBE5).withValues(alpha: alpha));

    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: baseColor,
        shape: isCircle ? BoxShape.circle : BoxShape.rectangle,
        borderRadius: isCircle ? null : BorderRadius.circular(borderRadius),
      ),
    );
  }
}

/// Kartu pembungkus Skeleton standar dengan permukaan bersih, border halus, & floating shadow.
class _LuxurySkeletonCard extends StatelessWidget {
  const _LuxurySkeletonCard({
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.borderRadius = 24,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final double borderRadius;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: isDark ? AppColors.darkSurface : Colors.white,
        borderRadius: BorderRadius.circular(borderRadius),
        border: Border.all(
          color: isDark ? AppColors.darkBorder : AppColors.lightBorder,
        ),
        boxShadow: AppColors.floatingCardShadow(context),
      ),
      child: FimoShimmerMask(child: child),
    );
  }
}

/// Skeleton anatomis mewah Kartu Dompet Bertumpuk (Stacked Bank Card Deck + EMV Chip + Mastercard Circles).
class DashboardWalletSkeleton extends StatelessWidget {
  const DashboardWalletSkeleton({
    super.key,
    this.animate = true,
    this.embedInScope = false,
  });

  final bool animate;
  final bool embedInScope;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cardContent = Container(
      key: const Key('dashboard_wallet_skeleton'),
      decoration: BoxDecoration(
        color: isDark ? AppColors.darkSurface : Colors.white,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(
          color: isDark ? AppColors.darkBorder : AppColors.lightBorder,
        ),
        boxShadow: AppColors.floatingCardShadow(context),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 15, 16, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Header Dompet + aksi Saldo / Atur
                FimoShimmerMask(
                  child: Row(
                    children: const [
                      FimoShimmerBox(
                        width: 82,
                        height: 19,
                        borderRadius: 8,
                        tone: FimoShimmerTone.strong,
                      ),
                      Spacer(),
                      FimoShimmerBox(
                        width: 56,
                        height: 18,
                        borderRadius: 9,
                        tone: FimoShimmerTone.soft,
                      ),
                      SizedBox(width: 8),
                      FimoShimmerBox(
                        width: 50,
                        height: 18,
                        borderRadius: 9,
                        tone: FimoShimmerTone.soft,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                // Baris pil kategori kartu
                FimoShimmerMask(
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    physics: const NeverScrollableScrollPhysics(),
                    child: Row(
                      children: const [
                        FimoShimmerBox(
                          width: 62,
                          height: 27,
                          borderRadius: 16,
                          tone: FimoShimmerTone.strong,
                        ),
                        SizedBox(width: 6),
                        FimoShimmerBox(
                          width: 54,
                          height: 27,
                          borderRadius: 16,
                          tone: FimoShimmerTone.soft,
                        ),
                        SizedBox(width: 6),
                        FimoShimmerBox(
                          width: 74,
                          height: 27,
                          borderRadius: 16,
                          tone: FimoShimmerTone.soft,
                        ),
                        SizedBox(width: 6),
                        FimoShimmerBox(
                          width: 86,
                          height: 27,
                          borderRadius: 16,
                          tone: FimoShimmerTone.soft,
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                // Rim kartu belakang bertumpuk (Stacked Deck Peek)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  child: Container(
                    height: 9,
                    decoration: BoxDecoration(
                      color: isDark
                          ? const Color(0xFF1A3A33)
                          : const Color(0xFFC8E6DC),
                      borderRadius: const BorderRadius.vertical(
                        top: Radius.circular(14),
                      ),
                    ),
                  ),
                ),
                // Kartu ATM utama dengan detail anatomis EMV Chip, Saldo Pill, & Lingkaran Jaringan
                Container(
                  height: 176,
                  padding: const EdgeInsets.all(18),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(22),
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: isDark
                          ? const [Color(0xFF132D27), Color(0xFF0C1E1A)]
                          : const [Color(0xFF196B58), Color(0xFF10493C)],
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: AppColors.primaryDeep.withValues(alpha: 0.16),
                        blurRadius: 14,
                        offset: const Offset(0, 6),
                      ),
                    ],
                  ),
                  child: FimoShimmerMask(
                    onDarkSurface: true,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: const [
                            FimoShimmerBox(
                              width: 74,
                              height: 24,
                              borderRadius: 14,
                              tone: FimoShimmerTone.onDarkCard,
                            ),
                            FimoShimmerBox(
                              width: 112,
                              height: 28,
                              borderRadius: 16,
                              tone: FimoShimmerTone.onDarkCard,
                            ),
                          ],
                        ),
                        const Spacer(),
                        Row(
                          children: const [
                            FimoShimmerBox(
                              width: 40,
                              height: 29,
                              borderRadius: 7,
                              tone: FimoShimmerTone.onDarkCard,
                            ),
                            SizedBox(width: 10),
                            FimoShimmerBox(
                              width: 18,
                              height: 18,
                              isCircle: true,
                              tone: FimoShimmerTone.onDarkCard,
                            ),
                          ],
                        ),
                        const SizedBox(height: 14),
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            const Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  FimoShimmerBox(
                                    width: 136,
                                    height: 17,
                                    borderRadius: 6,
                                    tone: FimoShimmerTone.onDarkCard,
                                  ),
                                  SizedBox(height: 6),
                                  FimoShimmerBox(
                                    width: 96,
                                    height: 11,
                                    borderRadius: 5,
                                    tone: FimoShimmerTone.onDarkCard,
                                  ),
                                ],
                              ),
                            ),
                            SizedBox(
                              width: 38,
                              height: 24,
                              child: Stack(
                                children: const [
                                  Positioned(
                                    left: 0,
                                    child: FimoShimmerBox(
                                      width: 24,
                                      height: 24,
                                      isCircle: true,
                                      tone: FimoShimmerTone.onDarkCard,
                                    ),
                                  ),
                                  Positioned(
                                    right: 0,
                                    child: FimoShimmerBox(
                                      width: 24,
                                      height: 24,
                                      isCircle: true,
                                      tone: FimoShimmerTone.onDarkCard,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
          // Footer strip "Lihat semua dompet"
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: BoxDecoration(
              color: isDark ? AppColors.darkSurfaceElevated : AppColors.skyTint,
              borderRadius: const BorderRadius.vertical(
                bottom: Radius.circular(23),
              ),
            ),
            child: FimoShimmerMask(
              child: Row(
                children: const [
                  FimoShimmerBox(
                    width: 28,
                    height: 28,
                    borderRadius: 9,
                    tone: FimoShimmerTone.strong,
                  ),
                  SizedBox(width: 10),
                  FimoShimmerBox(
                    width: 124,
                    height: 14,
                    borderRadius: 6,
                    tone: FimoShimmerTone.medium,
                  ),
                  Spacer(),
                  FimoShimmerBox(
                    width: 18,
                    height: 18,
                    isCircle: true,
                    tone: FimoShimmerTone.soft,
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );

    if (embedInScope) return cardContent;
    return FimoShimmerScope(animate: animate, child: cardContent);
  }
}

/// Skeleton Menu Cepat (5 lingkaran aksi + label) & Bar Filter Periode Beranda.
class DashboardQuickMenuSkeleton extends StatelessWidget {
  const DashboardQuickMenuSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _LuxurySkeletonCard(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
          child: Column(
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: const [
                  FimoShimmerBox(
                    width: 92,
                    height: 16,
                    borderRadius: 7,
                    tone: FimoShimmerTone.strong,
                  ),
                  FimoShimmerBox(
                    width: 68,
                    height: 14,
                    borderRadius: 7,
                    tone: FimoShimmerTone.soft,
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Row(
                children: List.generate(
                  5,
                  (_) => const Expanded(
                    child: Column(
                      children: [
                        FimoShimmerBox(
                          width: 44,
                          height: 44,
                          isCircle: true,
                          tone: FimoShimmerTone.medium,
                        ),
                        SizedBox(height: 7),
                        FimoShimmerBox(
                          width: 42,
                          height: 10,
                          borderRadius: 5,
                          tone: FimoShimmerTone.soft,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        _LuxurySkeletonCard(
          padding: const EdgeInsets.all(14),
          borderRadius: 22,
          child: Column(
            children: [
              Row(
                children: const [
                  FimoShimmerBox(
                    width: 30,
                    height: 30,
                    borderRadius: 10,
                    tone: FimoShimmerTone.strong,
                  ),
                  SizedBox(width: 9),
                  Expanded(
                    child: FimoShimmerBox(
                      height: 15,
                      borderRadius: 7,
                      tone: FimoShimmerTone.strong,
                    ),
                  ),
                  SizedBox(width: 16),
                  FimoShimmerBox(
                    width: 28,
                    height: 28,
                    isCircle: true,
                    tone: FimoShimmerTone.soft,
                  ),
                ],
              ),
              const SizedBox(height: 12),
              const FimoShimmerBox(
                height: 40,
                borderRadius: 20,
                tone: FimoShimmerTone.soft,
              ),
              const SizedBox(height: 10),
              const FimoShimmerBox(
                height: 40,
                borderRadius: 14,
                tone: FimoShimmerTone.medium,
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Skeleton Ringkasan Bento KPI 2x2 bernuansa pastel + Grafik Batang Bertingkat.
class DashboardSummarySkeleton extends StatelessWidget {
  const DashboardSummarySkeleton({
    super.key,
    this.animate = true,
    this.embedInScope = false,
  });

  final bool animate;
  final bool embedInScope;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    Widget kpiCard(Color lightTint, Color accent) => Container(
          padding: const EdgeInsets.all(15),
          decoration: BoxDecoration(
            color: AppColors.bentoBg(context, lightTint),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: accent.withValues(alpha: isDark ? 0.26 : 0.15),
            ),
          ),
          child: FimoShimmerMask(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: const [
                    FimoShimmerBox(
                      width: 28,
                      height: 28,
                      isCircle: true,
                      tone: FimoShimmerTone.strong,
                    ),
                    SizedBox(width: 8),
                    Expanded(
                      child: FimoShimmerBox(
                        height: 13,
                        borderRadius: 6,
                        tone: FimoShimmerTone.medium,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                const FimoShimmerBox(
                  width: 104,
                  height: 20,
                  borderRadius: 7,
                  tone: FimoShimmerTone.strong,
                ),
                const SizedBox(height: 8),
                const FimoShimmerBox(
                  width: 78,
                  height: 10,
                  borderRadius: 5,
                  tone: FimoShimmerTone.soft,
                ),
              ],
            ),
          ),
        );

    final content = Column(
      key: const Key('dashboard_summary_skeleton'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(child: kpiCard(AppColors.bentoSage, AppColors.income)),
            const SizedBox(width: 10),
            Expanded(child: kpiCard(AppColors.bentoBlush, AppColors.expense)),
          ],
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(child: kpiCard(AppColors.bentoIce, AppColors.primary)),
            const SizedBox(width: 10),
            Expanded(child: kpiCard(AppColors.bentoLavender, AppColors.saving)),
          ],
        ),
        const SizedBox(height: 16),
        // Grafik Batang Bertingkat (Rising Bar Columns Silhouette)
        _LuxurySkeletonCard(
          borderRadius: 22,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: const [
                  FimoShimmerBox(
                    width: 148,
                    height: 16,
                    borderRadius: 7,
                    tone: FimoShimmerTone.strong,
                  ),
                  FimoShimmerBox(
                    width: 64,
                    height: 22,
                    borderRadius: 11,
                    tone: FimoShimmerTone.soft,
                  ),
                ],
              ),
              const SizedBox(height: 8),
              const FimoShimmerBox(
                width: 112,
                height: 11,
                borderRadius: 5,
                tone: FimoShimmerTone.soft,
              ),
              const SizedBox(height: 18),
              SizedBox(
                height: 102,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: const [
                    FimoShimmerBox(
                      width: 24,
                      height: 84,
                      borderRadius: 8,
                      tone: FimoShimmerTone.soft,
                    ),
                    FimoShimmerBox(
                      width: 24,
                      height: 62,
                      borderRadius: 8,
                      tone: FimoShimmerTone.strong,
                    ),
                    SizedBox(width: 8),
                    FimoShimmerBox(
                      width: 24,
                      height: 98,
                      borderRadius: 8,
                      tone: FimoShimmerTone.soft,
                    ),
                    FimoShimmerBox(
                      width: 24,
                      height: 48,
                      borderRadius: 8,
                      tone: FimoShimmerTone.strong,
                    ),
                    SizedBox(width: 8),
                    FimoShimmerBox(
                      width: 24,
                      height: 74,
                      borderRadius: 8,
                      tone: FimoShimmerTone.soft,
                    ),
                    FimoShimmerBox(
                      width: 24,
                      height: 88,
                      borderRadius: 8,
                      tone: FimoShimmerTone.strong,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );

    if (embedInScope) return content;
    return FimoShimmerScope(animate: animate, child: content);
  }
}

/// Skeleton Beranda Terpadu (1 halaman utuh tanpa mencampur kartu asli & skeleton).
class DashboardFullSkeleton extends StatelessWidget {
  const DashboardFullSkeleton({
    super.key,
    this.animate = true,
    this.horizontalPadding = 16,
  });

  final bool animate;
  final double horizontalPadding;

  @override
  Widget build(BuildContext context) {
    return FimoShimmerScope(
      key: const Key('dashboard_full_skeleton'),
      animate: animate,
      child: ListView(
        physics: const NeverScrollableScrollPhysics(),
        padding: EdgeInsets.fromLTRB(
          horizontalPadding,
          8,
          horizontalPadding,
          MediaQuery.paddingOf(context).bottom + 24,
        ),
        children: const [
          DashboardWalletSkeleton(embedInScope: true),
          SizedBox(height: 18),
          DashboardQuickMenuSkeleton(),
          SizedBox(height: 14),
          DashboardSummarySkeleton(embedInScope: true),
        ],
      ),
    );
  }
}

/// Skeleton mewah halaman Aktivitas (Grid Kalender 7x4 Tanggal Bulat + Totals + Baris Transaksi).
class ActivitySkeleton extends StatelessWidget {
  const ActivitySkeleton({super.key, this.animate = true});
  final bool animate;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    Widget txRow(double titleW, double subW) => _LuxurySkeletonCard(
          padding: const EdgeInsets.all(14),
          borderRadius: 22,
          child: Row(
            children: [
              const FimoShimmerBox(
                width: 44,
                height: 44,
                borderRadius: 13,
                tone: FimoShimmerTone.strong,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    FimoShimmerBox(
                      width: titleW,
                      height: 14,
                      borderRadius: 6,
                      tone: FimoShimmerTone.strong,
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Flexible(
                          child: FimoShimmerBox(
                            width: subW,
                            height: 11,
                            borderRadius: 5,
                            tone: FimoShimmerTone.soft,
                          ),
                        ),
                        const SizedBox(width: 6),
                        const FimoShimmerBox(
                          width: 46,
                          height: 13,
                          borderRadius: 6,
                          tone: FimoShimmerTone.medium,
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              const Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  FimoShimmerBox(
                    width: 76,
                    height: 15,
                    borderRadius: 6,
                    tone: FimoShimmerTone.strong,
                  ),
                  SizedBox(height: 6),
                  FimoShimmerBox(
                    width: 52,
                    height: 10,
                    borderRadius: 5,
                    tone: FimoShimmerTone.soft,
                  ),
                ],
              ),
            ],
          ),
        );

    return FimoShimmerScope(
      key: const Key('activity_skeleton'),
      animate: animate,
      child: ListView(
        physics: const NeverScrollableScrollPhysics(),
        padding: EdgeInsets.fromLTRB(
          16,
          6,
          16,
          MediaQuery.paddingOf(context).bottom + 76,
        ),
        children: [
          // Kartu Kalender dengan 7 kolom hari & 4 baris bulatan tanggal
          _LuxurySkeletonCard(
            padding: const EdgeInsets.all(14),
            borderRadius: 22,
            child: Column(
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: const [
                    FimoShimmerBox(
                      width: 28,
                      height: 28,
                      isCircle: true,
                      tone: FimoShimmerTone.soft,
                    ),
                    FimoShimmerBox(
                      width: 128,
                      height: 16,
                      borderRadius: 8,
                      tone: FimoShimmerTone.strong,
                    ),
                    FimoShimmerBox(
                      width: 28,
                      height: 28,
                      isCircle: true,
                      tone: FimoShimmerTone.soft,
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: List.generate(
                    7,
                    (_) => const Expanded(
                      child: Center(
                        child: FimoShimmerBox(
                          width: 22,
                          height: 9,
                          borderRadius: 4,
                          tone: FimoShimmerTone.soft,
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                ...List.generate(
                  4,
                  (r) => Padding(
                    padding: const EdgeInsets.only(bottom: 7),
                    child: Row(
                      children: List.generate(
                        7,
                        (c) => Expanded(
                          child: Center(
                            child: FimoShimmerBox(
                              width: 32,
                              height: 32,
                              isCircle: true,
                              tone: (r == 2 && c == 3)
                                  ? FimoShimmerTone.strong
                                  : FimoShimmerTone.soft,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 6),
                Container(
                  height: 36,
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  decoration: BoxDecoration(
                    color: isDark
                        ? AppColors.darkSurfaceElevated
                        : AppColors.skyTint,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: const [
                      FimoShimmerBox(
                        width: 124,
                        height: 12,
                        borderRadius: 6,
                        tone: FimoShimmerTone.medium,
                      ),
                      FimoShimmerBox(
                        width: 72,
                        height: 12,
                        borderRadius: 6,
                        tone: FimoShimmerTone.soft,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          // 2 Kartu Total Pengeluaran & Pemasukan
          Row(
            children: [
              Expanded(
                child: _LuxurySkeletonCard(
                  padding: const EdgeInsets.all(14),
                  borderRadius: 20,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: const [
                          FimoShimmerBox(
                            width: 26,
                            height: 26,
                            isCircle: true,
                            tone: FimoShimmerTone.strong,
                          ),
                          SizedBox(width: 8),
                          Expanded(
                            child: FimoShimmerBox(
                              height: 12,
                              borderRadius: 6,
                              tone: FimoShimmerTone.medium,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      const FimoShimmerBox(
                        width: 98,
                        height: 18,
                        borderRadius: 7,
                        tone: FimoShimmerTone.strong,
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _LuxurySkeletonCard(
                  padding: const EdgeInsets.all(14),
                  borderRadius: 20,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: const [
                          FimoShimmerBox(
                            width: 26,
                            height: 26,
                            isCircle: true,
                            tone: FimoShimmerTone.strong,
                          ),
                          SizedBox(width: 8),
                          Expanded(
                            child: FimoShimmerBox(
                              height: 12,
                              borderRadius: 6,
                              tone: FimoShimmerTone.medium,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      const FimoShimmerBox(
                        width: 98,
                        height: 18,
                        borderRadius: 7,
                        tone: FimoShimmerTone.strong,
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          txRow(134, 86),
          const SizedBox(height: 8),
          txRow(108, 74),
          const SizedBox(height: 8),
          txRow(148, 92),
        ],
      ),
    );
  }
}

/// Skeleton mewah halaman Anggaran terpadu (Pemilih Bulan + Plafon Penghasilan + Needs/Wants + Baris Budget).
class BudgetSkeleton extends StatelessWidget {
  const BudgetSkeleton({
    super.key,
    this.animate = true,
    this.includeMonthBar = false,
  });

  final bool animate;
  final bool includeMonthBar;

  @override
  Widget build(BuildContext context) {
    Widget subCard() => _LuxurySkeletonCard(
          padding: const EdgeInsets.all(14),
          borderRadius: 20,
          child: const Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              FimoShimmerBox(
                width: 72,
                height: 14,
                borderRadius: 6,
                tone: FimoShimmerTone.strong,
              ),
              SizedBox(height: 10),
              FimoShimmerBox(
                width: 102,
                height: 19,
                borderRadius: 7,
                tone: FimoShimmerTone.strong,
              ),
              SizedBox(height: 6),
              FimoShimmerBox(
                width: 78,
                height: 10,
                borderRadius: 5,
                tone: FimoShimmerTone.soft,
              ),
              SizedBox(height: 10),
              FimoShimmerBox(
                height: 6,
                borderRadius: 4,
                tone: FimoShimmerTone.medium,
              ),
              SizedBox(height: 8),
              FimoShimmerBox(
                width: 84,
                height: 11,
                borderRadius: 5,
                tone: FimoShimmerTone.soft,
              ),
            ],
          ),
        );

    return FimoShimmerScope(
      key: const Key('budget_skeleton'),
      animate: animate,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (includeMonthBar) ...[
            _LuxurySkeletonCard(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              borderRadius: 20,
              child: Row(
                children: const [
                  FimoShimmerBox(
                    width: 30,
                    height: 30,
                    isCircle: true,
                    tone: FimoShimmerTone.soft,
                  ),
                  SizedBox(width: 10),
                  Expanded(
                    child: FimoShimmerBox(
                      height: 38,
                      borderRadius: 10,
                      tone: FimoShimmerTone.medium,
                    ),
                  ),
                  SizedBox(width: 10),
                  FimoShimmerBox(
                    width: 30,
                    height: 30,
                    isCircle: true,
                    tone: FimoShimmerTone.soft,
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 14),
          // Kartu Master Plafon Penghasilan
          _LuxurySkeletonCard(
            borderRadius: 22,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: const [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          FimoShimmerBox(
                            width: 132,
                            height: 13,
                            borderRadius: 6,
                            tone: FimoShimmerTone.medium,
                          ),
                          SizedBox(height: 8),
                          FimoShimmerBox(
                            width: 168,
                            height: 24,
                            borderRadius: 8,
                            tone: FimoShimmerTone.strong,
                          ),
                        ],
                      ),
                    ),
                    SizedBox(width: 10),
                    FimoShimmerBox(
                      width: 96,
                      height: 32,
                      borderRadius: 16,
                      tone: FimoShimmerTone.soft,
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                const FimoShimmerBox(
                  width: 174,
                  height: 11,
                  borderRadius: 5,
                  tone: FimoShimmerTone.soft,
                ),
                const SizedBox(height: 14),
                const FimoShimmerBox(
                  height: 8,
                  borderRadius: 6,
                  tone: FimoShimmerTone.medium,
                ),
                const SizedBox(height: 12),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: const [
                    FimoShimmerBox(
                      width: 94,
                      height: 14,
                      borderRadius: 6,
                      tone: FimoShimmerTone.medium,
                    ),
                    FimoShimmerBox(
                      width: 94,
                      height: 14,
                      borderRadius: 6,
                      tone: FimoShimmerTone.medium,
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                const FimoShimmerBox(
                  height: 44,
                  borderRadius: 16,
                  tone: FimoShimmerTone.strong,
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(child: subCard()),
              const SizedBox(width: 10),
              Expanded(child: subCard()),
            ],
          ),
          const SizedBox(height: 16),
          _LuxurySkeletonCard(
            borderRadius: 22,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: const [
                    FimoShimmerBox(
                      width: 10,
                      height: 10,
                      isCircle: true,
                      tone: FimoShimmerTone.strong,
                    ),
                    SizedBox(width: 8),
                    FimoShimmerBox(
                      width: 136,
                      height: 16,
                      borderRadius: 7,
                      tone: FimoShimmerTone.strong,
                    ),
                    Spacer(),
                    FimoShimmerBox(
                      width: 74,
                      height: 28,
                      borderRadius: 16,
                      tone: FimoShimmerTone.medium,
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                const FimoShimmerBox(
                  height: 56,
                  borderRadius: 14,
                  tone: FimoShimmerTone.soft,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
