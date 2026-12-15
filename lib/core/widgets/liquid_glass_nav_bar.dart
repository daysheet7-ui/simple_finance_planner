import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

import '../theme/app_theme.dart';

class LiquidGlassNavItem {
  const LiquidGlassNavItem({
    required this.label,
    required this.icon,
    required this.activeIcon,
  });

  final String label;
  final IconData icon;
  final IconData activeIcon;
}

/// Floating Pill-Shaped Liquid Glass Navigation Bar (terinspirasi langsung dari
/// arsitektur `FloatingTabBar` + `GlassSelectionPill` pada BitChord v1.10.1):
///
/// 1. Saat diam (rest): kapsul indikator datar (`FlatSelectionPill`) berada di bawah ikon.
/// 2. Saat tap atau geser horizontal:
///    - Lensa kaca cair mengembang melewati tepi kapsul bar (`PILL_GROW_HEIGHT`)
///      dengan rasio proporsional seperti kaca pembesar timbul.
///    - Fisika pegas semi-implicit Euler 240Hz (travel + liftX/liftY anisotropik +
///      material stiffness) + deformasi jelly squash & stretch berbasis percepatan
///      (`_PillSquashModel`, ±12%).
///    - Saat digeser melewati ujung kiri/kanan ada resistensi rubber-band halus.
///    - Saat mendarat di tab tujuan, pinggiran kaca & bayangan menyatu mulus kembali
///      menjadi pill datar di bawah ikon.
class LiquidGlassNavBar extends StatefulWidget {
  const LiquidGlassNavBar({
    super.key,
    required this.items,
    required this.selectedIndex,
    required this.onSelected,
    this.lowEndMode = false,
  });

  final List<LiquidGlassNavItem> items;
  final int selectedIndex;
  final ValueChanged<int> onSelected;
  final bool lowEndMode;

  @override
  State<LiquidGlassNavBar> createState() => _LiquidGlassNavBarState();
}

class _LiquidGlassNavBarState extends State<LiquidGlassNavBar>
    with SingleTickerProviderStateMixin {
  late final _GlassPillMotion _motion;
  late final Ticker _ticker;
  Duration _lastElapsed = Duration.zero;

  double _barWidth = 0;
  double _tabWidth = 0;
  double _lastDragRawIndex = 0;
  int _lastHapticIndex = 0;
  bool _holdingDrag = false;

  static const double _barHeight = 64.0;
  static const double _innerPadH = 5.0;
  static const double _innerPadV = 5.0;
  static const double _pillGrowHeight = 18.0;

  @override
  void initState() {
    super.initState();
    _motion = _GlassPillMotion(widget.selectedIndex);
    _lastHapticIndex = widget.selectedIndex;
    _ticker = createTicker(_onTick);
  }

  @override
  void didUpdateWidget(covariant LiquidGlassNavBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.selectedIndex != widget.selectedIndex && !_holdingDrag) {
      _motion.animateTo(widget.selectedIndex);
      _lastHapticIndex = widget.selectedIndex;
      _ensureRunning();
    }
  }

  @override
  void dispose() {
    _ticker.dispose();
    _motion.dispose();
    super.dispose();
  }

  void _ensureRunning() {
    if (!_ticker.isActive) {
      _lastElapsed = Duration.zero;
      _ticker.start();
    }
  }

  void _onTick(Duration elapsed) {
    final dt = _lastElapsed == Duration.zero
        ? 0.0
        : ((elapsed - _lastElapsed).inMicroseconds / 1e6).clamp(0.0, 0.05);
    _lastElapsed = elapsed;
    final nowSec = elapsed.inMicroseconds / 1e6;
    final stillActive = _motion.tick(dt, nowSec);
    if (!stillActive && _ticker.isActive) {
      _ticker.stop();
    }
  }

  /// Rubber-band resistance saat geser melewati ujung pertama / terakhir (ala iOS 26 / BitChord).
  double _applyEdgeResistance(double rawIndex, int maxIndex) {
    if (rawIndex < 0) {
      final over = -rawIndex;
      return -(over / (1.0 + over * 2.6)) * 0.28;
    }
    if (rawIndex > maxIndex) {
      final over = rawIndex - maxIndex;
      return maxIndex + (over / (1.0 + over * 2.6)) * 0.28;
    }
    return rawIndex;
  }

  void _onTapUp(TapUpDetails details) {
    if (_tabWidth <= 0) return;
    final localX = (details.localPosition.dx - _innerPadH).clamp(
      0.0,
      math.max(1.0, _barWidth - _innerPadH * 2),
    );
    final tappedIndex =
        (localX / _tabWidth).floor().clamp(0, widget.items.length - 1);
    HapticFeedback.selectionClick();
    if (tappedIndex != widget.selectedIndex) {
      _motion.animateTo(tappedIndex);
      _lastHapticIndex = tappedIndex;
      _ensureRunning();
      widget.onSelected(tappedIndex);
    } else {
      // Tap tab yang sudah aktif tetap memberi sedikit efek timbul kaca
      _motion.pulseInPlace();
      _ensureRunning();
    }
  }

  double _localDxToRawIndex(double dx) {
    if (_tabWidth <= 0) return 0;
    return (dx - _innerPadH - _tabWidth / 2) / _tabWidth;
  }

  void _onDragStart(DragStartDetails details) {
    if (_tabWidth <= 0) return;
    _holdingDrag = true;
    final maxIdx = widget.items.length - 1;
    _lastDragRawIndex = _localDxToRawIndex(details.localPosition.dx);
    _lastHapticIndex = _lastDragRawIndex.clamp(0.0, maxIdx.toDouble()).round();
    _motion.startDrag();
    _motion.dragTo(_applyEdgeResistance(_lastDragRawIndex, maxIdx));
    _ensureRunning();
    HapticFeedback.lightImpact();
  }

  void _onDragUpdate(DragUpdateDetails details) {
    if (!_holdingDrag || _tabWidth <= 0) return;
    final maxIdx = widget.items.length - 1;
    _lastDragRawIndex = _localDxToRawIndex(details.localPosition.dx);
    final resisted = _applyEdgeResistance(_lastDragRawIndex, maxIdx);
    _motion.dragTo(resisted);
    _ensureRunning();

    final nearest = _lastDragRawIndex.clamp(0.0, maxIdx.toDouble()).round();
    if (nearest != _lastHapticIndex) {
      _lastHapticIndex = nearest;
      HapticFeedback.selectionClick();
    }
  }

  void _onDragEnd() {
    if (!_holdingDrag) return;
    _holdingDrag = false;
    final maxIdx = widget.items.length - 1;
    final targetIndex = _lastDragRawIndex.clamp(0.0, maxIdx.toDouble()).round();
    _motion.release(targetIndex);
    _ensureRunning();
    if (targetIndex != widget.selectedIndex) {
      HapticFeedback.selectionClick();
      widget.onSelected(targetIndex);
    }
  }

  void _onDragCancel() {
    if (!_holdingDrag) return;
    _holdingDrag = false;
    _motion.release(widget.selectedIndex);
    _ensureRunning();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final count = widget.items.length;
    final useLightweightFrost =
        widget.lowEndMode || MediaQuery.disableAnimationsOf(context);

    return RepaintBoundary(
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 4, 14, 12),
          child: LayoutBuilder(
          builder: (context, constraints) {
            _barWidth = constraints.maxWidth.clamp(240.0, 560.0);
            final rowWidth = _barWidth - (_innerPadH * 2);
            final rowHeight = _barHeight - (_innerPadV * 2);
            _tabWidth = rowWidth / count;
            _motion.stepDp = _tabWidth;

            // Persis BitChord: restSize = ukuran 1 sel tab; liftedSize = lebih tinggi
            // PILL_GROW_HEIGHT di atas seluruh bar dengan rasio aspek tetap!
            final restSize = Size(_tabWidth, rowHeight);
            final liftedHeight = _barHeight + _pillGrowHeight;
            final liftedSize = Size(
              liftedHeight * (_tabWidth / rowHeight),
              liftedHeight,
            );
            final centerY = _barHeight / 2;
            final restPillTop = centerY - restSize.height / 2;
            final baseFillColor = isDark
                ? Colors.white.withValues(alpha: 0.16)
                : AppColors.primary.withValues(alpha: 0.14);

            return Center(
              heightFactor: 1,
              child: SizedBox(
                width: _barWidth,
                height: _barHeight,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTapUp: _onTapUp,
                  onHorizontalDragStart: _onDragStart,
                  onHorizontalDragUpdate: _onDragUpdate,
                  onHorizontalDragEnd: (_) => _onDragEnd(),
                  onHorizontalDragCancel: _onDragCancel,
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      // LAYER 1: Kapsul Dasar Crystal Frosted Glass (100% bebas BackdropFilter
                      // offscreen saveLayer agar scroll & swipe 120Hz mulus di semua HP!)
                      Positioned.fill(
                        child: RepaintBoundary(
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(34),
                              boxShadow: [
                                BoxShadow(
                                  color: isDark
                                      ? Colors.black.withValues(
                                          alpha: useLightweightFrost ? 0.30 : 0.40,
                                        )
                                      : const Color(0xFF0055B3).withValues(
                                          alpha: useLightweightFrost ? 0.09 : 0.12,
                                        ),
                                  blurRadius: useLightweightFrost ? 10 : 14,
                                  spreadRadius: -2,
                                  offset: const Offset(0, 6),
                                ),
                              ],
                            ),
                            child: CustomPaint(
                              painter: _LiquidCapsuleGlassPainter(
                                isDark: isDark,
                                opaqueFrost: true,
                              ),
                              child: const SizedBox.expand(),
                            ),
                          ),
                        ),
                      ),

                      // LAYER 2..4: Hanya bagian indikator & ikon yang bergerak via ListenableBuilder
                      // tanpa me-repaint kapsul dasar di Layer 1!
                      Positioned.fill(
                        child: ListenableBuilder(
                          listenable: _motion,
                          builder: (context, _) {
                            final liveSize =
                                _motion.liveSize(restSize, liftedSize);
                            final centerX =
                                _innerPadH + (_motion.position + 0.5) * _tabWidth;
                            final restPillLeft = centerX - restSize.width / 2;
                            final liftedLeft = centerX - liveSize.width / 2;
                            final liftedTop = centerY - liveSize.height / 2;
                            final flatFillAlpha = baseFillColor.a *
                                (1.0 - _motion.material).clamp(0.0, 1.0);

                            return Stack(
                              clipBehavior: Clip.none,
                              children: [
                                // LAYER 2: FlatSelectionPill di BAWAH ikon
                                if (flatFillAlpha > 0.004)
                                  Positioned(
                                    left: restPillLeft,
                                    top: restPillTop,
                                    width: restSize.width,
                                    height: restSize.height,
                                    child: IgnorePointer(
                                      child: DecoratedBox(
                                        decoration: BoxDecoration(
                                          color: baseFillColor.withValues(
                                            alpha: flatFillAlpha,
                                          ),
                                          borderRadius:
                                              BorderRadius.circular(28),
                                          border: Border.all(
                                            color: (isDark
                                                    ? Colors.white
                                                    : AppColors.primary)
                                                .withValues(
                                              alpha: (isDark ? 0.18 : 0.16) *
                                                  (1.0 - _motion.material),
                                            ),
                                            width: 0.9,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),

                                // LAYER 3: Baris Ikon & Label Tab (scale HANYA pada Icon agar
                                // tidak memicu re-layout Paragraph / thrashing glyph cache saat drag!)
                                Positioned.fill(
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: _innerPadH,
                                      vertical: _innerPadV,
                                    ),
                                    child: Row(
                                      children: List.generate(count, (index) {
                                        final item = widget.items[index];
                                        final dist =
                                            (_motion.position - index).abs();
                                        final proximity =
                                            (1.0 - dist).clamp(0.0, 1.0);
                                        final isActive = proximity > 0.5;

                                        final activeColor = isDark
                                            ? Colors.white
                                            : AppColors.primary;
                                        final inactiveColor = isDark
                                            ? Colors.white
                                                .withValues(alpha: 0.68)
                                            : const Color(0xFF47607E);
                                        final color = Color.lerp(
                                          inactiveColor,
                                          activeColor,
                                          proximity,
                                        )!;

                                        final lensBoost =
                                            _motion.glassPresence * proximity;
                                        final iconScale = 1.0 +
                                            (0.08 * proximity) +
                                            (0.10 * lensBoost);

                                        return Expanded(
                                          child: Column(
                                            mainAxisAlignment:
                                                MainAxisAlignment.center,
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              Transform.scale(
                                                scale: iconScale,
                                                child: Icon(
                                                  isActive
                                                      ? item.activeIcon
                                                      : item.icon,
                                                  size: 21.5,
                                                  color: color,
                                                ),
                                              ),
                                              const SizedBox(height: 2),
                                              Text(
                                                item.label,
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: TextStyle(
                                                  fontSize: 10.2,
                                                  fontWeight: FontWeight.w700,
                                                  color: color,
                                                  letterSpacing: -0.1,
                                                ),
                                              ),
                                            ],
                                          ),
                                        );
                                      }),
                                    ),
                                  ),
                                ),

                                // LAYER 4: Lifted GlassSelectionPill (DI ATAS ikon, tidak ter-clip kapsul!)
                                if (!_motion.isFlat)
                                  Positioned(
                                    left: liftedLeft,
                                    top: liftedTop,
                                    width: liveSize.width,
                                    height: liveSize.height,
                                    child: IgnorePointer(
                                      child: _BitChordRefractiveLens(
                                        isDark: isDark,
                                        material: _motion.material,
                                        glassPresence: _motion.glassPresence,
                                      ),
                                    ),
                                  ),
                              ],
                            );
                          },
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ),
      ),
    );
  }
}

/// Mesin fisika `GlassPillMotion` diport langsung dari BitChord v1.10.1:
/// Semi-implicit Euler 240Hz untuk travel, anisotropic liftX/liftY, material,
/// acceleration squash & stretch, dan handoff mulus ke pill datar.
class _GlassPillMotion extends ChangeNotifier {
  _GlassPillMotion(int initialIndex)
      : _travelPos = initialIndex.toDouble(),
        _travelFrom = initialIndex.toDouble(),
        _travelTarget = initialIndex.toDouble(),
        _dragFollow = initialIndex.toDouble(),
        _dragTarget = initialIndex.toDouble(),
        position = initialIndex.toDouble();

  // Konstanta fisika presisi dari GlassSelectionPill.kt BitChord (disetel mengikuti video referensi)
  static const double _travelStiffness = 290.0;
  static const double _travelDamping = 26.8;
  static const double _liftStiffness = 260.0;
  static const double _liftDampingX = 18.5; // damping ratio ~0.57 -> lebar bouncy & elastis
  static const double _liftDampingY = 21.8; // damping ratio ~0.68 -> tinggi timbul halus
  static const double _materialStiffness = 1000.0;
  static const double _materialDamping = 63.3;

  static const double _handoverStart = 0.90;
  static const double _handoverTau = 0.09;
  static const double _glassReturnTau = 0.05;
  static const double _followTau = 0.05;
  static const double _signTau = 0.25;

  double stepDp = 64.0;

  double position;
  double liftX = 0.0;
  double liftY = 0.0;
  double material = 0.0;
  double deviation = 0.0;
  double glassPresence = 0.0;
  bool isFlat = true;

  bool _travelActive = false;
  bool _dragging = false;
  bool _lifted = false;
  bool _pulseOnly = false;

  double _travelPos;
  double _travelVel = 0.0;
  double _travelFrom;
  double _travelTarget;
  double _travelSign = 0.0;
  double _travelSignEased = 0.0;

  double _dragFollow;
  double _dragTarget;

  double _liftXPos = 0.0;
  double _liftXVel = 0.0;
  double _liftYPos = 0.0;
  double _liftYVel = 0.0;
  double _liftPos = 0.0;
  double _liftVel = 0.0;

  double _handover = 1.0;
  double _squash = 0.0;
  final _PillSquashModel _squashModel = _PillSquashModel();

  void animateTo(int next) {
    final from = _dragging ? _dragFollow : _travelPos;
    _dragging = false;
    _pulseOnly = false;
    _travelActive = true;
    _lifted = true;
    _travelPos = from;
    _travelFrom = from;
    _travelTarget = next.toDouble();
    _travelSign = _signOf(_travelTarget - _travelFrom);
    isFlat = false;
  }

  void pulseInPlace() {
    _pulseOnly = true;
    _lifted = true;
    isFlat = false;
  }

  void startDrag() {
    _dragging = true;
    _pulseOnly = false;
    _travelActive = false;
    _lifted = true;
    _travelSign = 0.0;
    _dragFollow = _travelPos;
    _dragTarget = _travelPos;
    _travelVel = 0.0;
    isFlat = false;
  }

  void dragTo(double targetFraction) {
    if (_dragging) {
      _dragTarget = targetFraction;
    }
  }

  void release(int next) {
    if (!_dragging) return;
    final from = _dragFollow;
    _dragging = false;
    _pulseOnly = false;
    _travelActive = true;
    _travelPos = from;
    _travelVel = 0.0;
    _travelFrom = from;
    _travelTarget = next.toDouble();
    _travelSign = _signOf(_travelTarget - _travelFrom);
  }

  bool tick(double dt, double nowSec) {
    // 1. Travel spring
    var travelSettled = true;
    if (_travelActive) {
      final (px, pv) = _springStep(
        _travelPos,
        _travelVel,
        _travelTarget,
        dt,
        _travelStiffness,
        _travelDamping,
      );
      _travelPos = px;
      _travelVel = pv;
      travelSettled =
          (_travelPos - _travelTarget).abs() < 0.003 && _travelVel.abs() < 0.05;
      if (travelSettled) {
        _travelPos = _travelTarget;
        _travelVel = 0.0;
      }
    }

    // 2. Smooth exponential finger chase saat drag
    if (_dragging && dt > 0) {
      _dragFollow += (_dragTarget - _dragFollow) * (1.0 - math.exp(-dt / _followTau));
    }

    // 3. Anisotropic lift & fast material springs
    if (_pulseOnly && _liftXPos > 0.72) {
      _lifted = false;
      _pulseOnly = false;
    } else if (!_dragging &&
        !_pulseOnly &&
        (travelSettled || _travelProgress() >= _handoverStart)) {
      _lifted = false;
    }

    final liftTarget = _lifted ? 1.0 : 0.0;
    final (lx, lvx) = _stepLift(
      _liftXPos,
      _liftXVel,
      liftTarget,
      dt,
      _liftStiffness,
      _liftDampingX,
    );
    _liftXPos = lx;
    _liftXVel = lvx;
    final (ly, lvy) = _stepLift(
      _liftYPos,
      _liftYVel,
      liftTarget,
      dt,
      _liftStiffness,
      _liftDampingY,
    );
    _liftYPos = ly;
    _liftYVel = lvy;
    final (lp, lvp) = _stepLift(
      _liftPos,
      _liftVel,
      liftTarget,
      dt,
      _materialStiffness,
      _materialDamping,
    );
    _liftPos = lp;
    _liftVel = lvp;
    final liftSettled =
        !_lifted && _liftXPos == 0.0 && _liftYPos == 0.0 && _liftPos == 0.0;

    if (_travelActive && travelSettled && liftSettled && !_dragging) {
      _travelActive = false;
    }

    // 4. Acceleration-driven liquid squash & stretch
    final frac = _dragging ? _dragFollow : _travelPos;
    if (stepDp > 0 && dt > 0) {
      if (!_squashModel.isTracking) _squashModel.start();
      _squash = _squashModel.track(frac * stepDp, nowSec, dt);
      if (_travelSignEased == 0.0) {
        _travelSignEased = _travelSign;
      } else if (_travelSignEased != _travelSign) {
        _travelSignEased +=
            (_travelSign - _travelSignEased) * (1.0 - math.exp(-dt / _signTau));
        if ((_travelSign - _travelSignEased).abs() < 0.01) {
          _travelSignEased = _travelSign;
        }
      }
      final key = _travelSignEased;
      if (key != 0.0) {
        _squash = _squash * (1.0 - key.abs()) - key * _squash.abs();
      }
    }

    // 5. Glass handover curve
    if (dt > 0) {
      final handoverTarget = _lifted ? 0.0 : 1.0;
      final tau =
          handoverTarget > _handover ? _handoverTau : _glassReturnTau;
      _handover += (handoverTarget - _handover) * (1.0 - math.exp(-dt / tau));
      if ((handoverTarget - _handover).abs() < 0.002) {
        _handover = handoverTarget;
      }
    }

    final settled = !_travelActive &&
        !_dragging &&
        !_pulseOnly &&
        liftSettled &&
        _squash.abs() < 0.0005 &&
        _handover >= 1.0;

    if (settled) {
      _squashModel.stop();
      _squash = 0.0;
      _travelSign = 0.0;
      _travelSignEased = 0.0;
    }

    position = _dragging ? _dragFollow : _travelPos;
    liftX = _liftXPos;
    liftY = _liftYPos;
    material = _liftPos.clamp(0.0, 1.0);
    deviation = _squash;
    glassPresence = (1.0 - _handover).clamp(0.0, 1.0);
    isFlat = settled;
    notifyListeners();
    return !settled;
  }

  Size liveSize(Size rest, Size lifted) {
    final w = rest.width + (lifted.width - rest.width) * liftX;
    final h = rest.height + (lifted.height - rest.height) * liftY;
    return Size(
      (w * (1.0 + deviation)).clamp(24.0, 260.0),
      (h * (1.0 - deviation)).clamp(24.0, 140.0),
    );
  }

  double _travelProgress() {
    final span = (_travelTarget - _travelFrom).abs();
    if (span < 1e-6) return 1.0;
    return (1.0 - (_travelTarget - _travelPos).abs() / span).clamp(0.0, 1.0);
  }

  static double _signOf(double v) => v.abs() < 1e-6 ? 0.0 : (v > 0 ? 1.0 : -1.0);

  static (double, double) _springStep(
    double x,
    double vel,
    double target,
    double dt,
    double stiffness,
    double damping,
  ) {
    var t = dt;
    var px = x;
    var pv = vel;
    while (t > 0) {
      final step = t > (1.0 / 240.0) ? (1.0 / 240.0) : t;
      final accel = -stiffness * (px - target) - damping * pv;
      pv += accel * step;
      px += pv * step;
      t -= step;
    }
    return (px, pv);
  }

  static (double, double) _stepLift(
    double x,
    double vel,
    double target,
    double dt,
    double stiffness,
    double damping,
  ) {
    final (px, pv) = _springStep(x, vel, target, dt, stiffness, damping);
    if ((px - target).abs() < 0.0008 && pv.abs() < 0.01) {
      return (target, 0.0);
    }
    return (px, pv);
  }
}

/// Model deformasi cair ±12% berbasis percepatan rata-rata (dari BitChord PillSquashModel).
class _PillSquashModel {
  final List<(double, double)> _history = [];
  bool isTracking = false;
  double _value = 0.0;

  static const double _sampleWindow = 0.3;
  static const double _sensitivity = 0.00007;
  static const double _maxDeformation = 0.12;
  static const double _responseTime = 0.18;

  void start() {
    _history.clear();
    _value = 0.0;
    isTracking = true;
  }

  void stop() {
    isTracking = false;
    _history.clear();
    _value = 0.0;
  }

  double track(double x, double nowSec, double dt) {
    if (!isTracking) return _value;
    _history.add((x, nowSec));
    final cutoff = nowSec - _sampleWindow;
    _history.removeWhere((e) => e.$2 < cutoff);
    final raw =
        (_averageAcceleration() * _sensitivity).clamp(-_maxDeformation, _maxDeformation);
    final ease = (dt / _responseTime).clamp(0.0, 1.0);
    _value += (raw - _value) * ease;
    return _value;
  }

  double _averageAcceleration() {
    if (_history.length < 3) return 0.0;
    final velocities = <(double, double)>[];
    for (var i = 1; i < _history.length; i++) {
      final dt = _history[i].$2 - _history[i - 1].$2;
      if (dt <= 0) continue;
      velocities.add((
        (_history[i].$1 - _history[i - 1].$1) / dt,
        (_history[i].$2 + _history[i - 1].$2) / 2,
      ));
    }
    if (velocities.length < 2) return 0.0;
    var total = 0.0;
    var count = 0;
    for (var i = 1; i < velocities.length; i++) {
      final dt = velocities[i].$2 - velocities[i - 1].$2;
      if (dt <= 0) continue;
      total += (velocities[i].$1 - velocities[i - 1].$1) / dt;
      count++;
    }
    return count == 0 ? 0.0 : total / count;
  }
}

/// Painter kapsul dasar Liquid Glass
class _LiquidCapsuleGlassPainter extends CustomPainter {
  const _LiquidCapsuleGlassPainter({
    required this.isDark,
    this.opaqueFrost = false,
  });

  final bool isDark;
  final bool opaqueFrost;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final rrect = RRect.fromRectAndRadius(rect, const Radius.circular(34));

    final fillPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: isDark
            ? [
                const Color(0xFF1D2442)
                    .withValues(alpha: opaqueFrost ? 0.94 : 0.70),
                const Color(0xFF0E1326)
                    .withValues(alpha: opaqueFrost ? 0.96 : 0.82),
              ]
            : [
                Colors.white.withValues(alpha: opaqueFrost ? 0.96 : 0.78),
                const Color(0xFFEEF1FF)
                    .withValues(alpha: opaqueFrost ? 0.94 : 0.70),
              ],
      ).createShader(rect);
    canvas.drawRRect(rrect, fillPaint);

    // Kilau specular halus di sisi atas kapsul
    final glossRect = Rect.fromLTWH(16, 1.5, size.width - 32, size.height * 0.40);
    final glossPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          Colors.white.withValues(alpha: isDark ? 0.16 : 0.66),
          Colors.white.withValues(alpha: 0.0),
        ],
      ).createShader(glossRect);
    canvas.drawRRect(
      RRect.fromRectAndRadius(glossRect, const Radius.circular(24)),
      glossPaint,
    );

    // Beveled glass border rim
    final borderPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2
      ..shader = LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: isDark
            ? [
                Colors.white.withValues(alpha: 0.42),
                Colors.white.withValues(alpha: 0.10),
                const Color(0xFF56B8FF).withValues(alpha: 0.28),
              ]
            : [
                Colors.white.withValues(alpha: 0.96),
                const Color(0xFF8EC9FF).withValues(alpha: 0.36),
                Colors.white.withValues(alpha: 0.88),
              ],
      ).createShader(rect);
    canvas.drawRRect(rrect.deflate(0.6), borderPaint);
  }

  @override
  bool shouldRepaint(covariant _LiquidCapsuleGlassPainter oldDelegate) =>
      oldDelegate.isDark != isDark || oldDelegate.opaqueFrost != opaqueFrost;
}

/// Lensa kaca JERNIH 100% (TANPA shadow & TANPA blur di atas ikon):
/// - Pusat kristal bening sehingga ikon & teks di bawahnya tajam sempurna
/// - Tepi melengkung menampilkan kilau refleksi kaca murni (top specular arc,
///   bottom caustic reflection, dan cincin kaca bening tajam)
/// - Saat mendarat di tab tujuan, kilau kaca menyusut mulus kembali ke pill datar
class _BitChordRefractiveLens extends StatelessWidget {
  const _BitChordRefractiveLens({
    required this.isDark,
    required this.material,
    required this.glassPresence,
  });

  final bool isDark;
  final double material;
  final double glassPresence;

  static double _rimOf(double presence) =>
      ((presence - 0.45) / 0.55).clamp(0.0, 1.0);

  @override
  Widget build(BuildContext context) {
    final rimAlpha = (material * _rimOf(glassPresence)).clamp(0.0, 1.0);
    if (rimAlpha <= 0.005 && glassPresence <= 0.005) {
      return const SizedBox.shrink();
    }

    return CustomPaint(
      painter: _RefractiveLensPainter(
        isDark: isDark,
        rimAlpha: rimAlpha,
        glassPresence: glassPresence,
      ),
      child: const SizedBox.expand(),
    );
  }
}

class _RefractiveLensPainter extends CustomPainter {
  const _RefractiveLensPainter({
    required this.isDark,
    required this.rimAlpha,
    required this.glassPresence,
  });

  final bool isDark;
  final double rimAlpha;
  final double glassPresence;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final rrect = RRect.fromRectAndRadius(
      rect,
      Radius.circular(size.height / 2),
    );

    // 1. Pusat 100% kristal bening, hanya sedikit kilau kaca tipis di tepi lengkung terluar
    final bodyPaint = Paint()
      ..shader = RadialGradient(
        center: Alignment.center,
        radius: 0.94,
        stops: const [0.0, 0.74, 0.92, 1.0],
        colors: [
          Colors.transparent,
          Colors.transparent,
          (isDark ? Colors.white : const Color(0xFF9ECBFF))
              .withValues(alpha: (isDark ? 0.09 : 0.14) * glassPresence),
          Colors.white.withValues(alpha: (isDark ? 0.22 : 0.46) * glassPresence),
        ],
      ).createShader(rect);
    canvas.drawRRect(rrect, bodyPaint);

    // 2. Kilau pantulan cahaya atas (specular glass highlight)
    final topArcRect = Rect.fromLTWH(
      size.width * 0.14,
      1.6,
      size.width * 0.72,
      size.height * 0.26,
    );
    final topArcPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          Colors.white.withValues(alpha: (isDark ? 0.44 : 0.82) * rimAlpha),
          Colors.white.withValues(alpha: 0.0),
        ],
      ).createShader(topArcRect);
    canvas.drawRRect(
      RRect.fromRectAndRadius(topArcRect, Radius.circular(size.height * 0.24)),
      topArcPaint,
    );

    // 3. Pantulan cahaya bawah lembut (caustic rebound khas lensa kaca jernih)
    final bottomArcRect = Rect.fromLTWH(
      size.width * 0.20,
      size.height * 0.76,
      size.width * 0.60,
      size.height * 0.20,
    );
    final bottomArcPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.bottomCenter,
        end: Alignment.topCenter,
        colors: [
          (isDark ? const Color(0xFFA5B4FC) : Colors.white)
              .withValues(alpha: (isDark ? 0.26 : 0.65) * rimAlpha),
          Colors.white.withValues(alpha: 0.0),
        ],
      ).createShader(bottomArcRect);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
          bottomArcRect, Radius.circular(size.height * 0.20)),
      bottomArcPaint,
    );

    if (rimAlpha > 0.01) {
      // 4. Lapisan refraksi tepi bening halus (tanpa bayangan hitam)
      final innerRefractPaint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            (isDark ? const Color(0xFF93C5FD) : AppColors.skyAccent)
                .withValues(alpha: 0.42 * rimAlpha),
            Colors.white.withValues(alpha: 0.14 * rimAlpha),
            (isDark ? const Color(0xFFC4B5FD) : AppColors.violetAccent)
                .withValues(alpha: 0.38 * rimAlpha),
          ],
        ).createShader(rect);
      canvas.drawRRect(rrect.deflate(1.7), innerRefractPaint);

      // 5. Cincin kaca bening tajam (pure luminous glass edge)
      final rimPaint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.35
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          stops: const [0.0, 0.42, 0.58, 1.0],
          colors: [
            Colors.white.withValues(alpha: (isDark ? 0.92 : 0.98) * rimAlpha),
            (isDark ? Colors.white : AppColors.primary)
                .withValues(alpha: (isDark ? 0.20 : 0.22) * rimAlpha),
            (isDark ? Colors.white : AppColors.primary)
                .withValues(alpha: (isDark ? 0.18 : 0.20) * rimAlpha),
            Colors.white.withValues(alpha: (isDark ? 0.80 : 0.94) * rimAlpha),
          ],
        ).createShader(rect);
      canvas.drawRRect(rrect.deflate(0.7), rimPaint);
    }
  }

  @override
  bool shouldRepaint(covariant _RefractiveLensPainter oldDelegate) =>
      oldDelegate.isDark != isDark ||
      oldDelegate.rimAlpha != rimAlpha ||
      oldDelegate.glassPresence != glassPresence;
}
