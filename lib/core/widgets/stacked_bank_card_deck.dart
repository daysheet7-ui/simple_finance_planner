import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../data/models/finance_models.dart';
import '../theme/app_theme.dart';
import 'payment_bank_card.dart';

/// Stacked Bank Card Deck bergaya HyperOS / iOS Smart Stack:
/// - Animasi fisik bertumpuk ke belakang (TANPA fading/transparan):
///   * Swipe KE ATAS: kartu depan naik ke atas lalu menyelip masuk ke lapisan paling belakang tumpukan,
///     sementara kartu di belakangnya langsung maju ke depan.
///   * Swipe KE BAWAH: kartu dari tumpukan belakang naik keluar dari atas lalu mendarat ke depan,
///     mendorong kartu depan mundur 1 lapis ke belakang.
/// - Titik indikator vertikal (vertical dots) di sisi kanan yang bisa juga di-tap langsung.
class StackedBankCardDeck extends StatefulWidget {
  const StackedBankCardDeck({
    super.key,
    required this.balances,
    required this.hideBalances,
    required this.onCardTap,
    required this.onTogglePrivacy,
  });

  final List<PaymentMethodBalanceSummary> balances;
  final bool hideBalances;
  final ValueChanged<PaymentMethodBalanceSummary> onCardTap;
  final VoidCallback onTogglePrivacy;

  @override
  State<StackedBankCardDeck> createState() => _StackedBankCardDeckState();
}

class _StackedBankCardDeckState extends State<StackedBankCardDeck>
    with SingleTickerProviderStateMixin {
  int _activeIndex = 0;

  /// Progress animasi:
  ///   0.0 = diam
  ///   0.0 .. +1.0 = swipe UP (kartu depan naik -> nyelip ke belakang tumpukan)
  ///   0.0 .. -1.0 = swipe DOWN (kartu belakang naik keluar -> mendarat ke depan)
  double _progress = 0.0;
  bool _isDragging = false;

  late final AnimationController _animCtrl;
  double _animFrom = 0.0;
  double _animTo = 0.0;
  int _pendingStep = 0;

  static const double _cardHeight = 186.0;
  static const double _peekSpaceTop = 18.0;
  static const double _peakLiftUp = 68.0;
  static const double _dragFullDistance = 150.0;
  static const double _commitThreshold = 0.22;

  @override
  void initState() {
    super.initState();
    _animCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 360),
    )
      ..addListener(() {
        final t = Curves.easeInOutCubic.transform(_animCtrl.value);
        setState(() {
          _progress = lerpDouble(_animFrom, _animTo, t) ?? _animTo;
        });
      })
      ..addStatusListener((status) {
        if (status == AnimationStatus.completed) {
          if (_pendingStep != 0 && widget.balances.isNotEmpty) {
            _activeIndex = _wrapIndex(_activeIndex + _pendingStep);
            _pendingStep = 0;
          }
          setState(() {
            _progress = 0.0;
          });
        }
      });
  }

  @override
  void didUpdateWidget(covariant StackedBankCardDeck oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.balances.isEmpty) {
      _activeIndex = 0;
    } else if (_activeIndex >= widget.balances.length) {
      _activeIndex = 0;
    }
  }

  @override
  void dispose() {
    _animCtrl.dispose();
    super.dispose();
  }

  int _wrapIndex(int index) {
    final len = widget.balances.length;
    if (len == 0) return 0;
    return ((index % len) + len) % len;
  }

  void _onVerticalDragStart(DragStartDetails details) {
    if (_animCtrl.isAnimating) {
      _animCtrl.stop();
      if (_pendingStep != 0 && widget.balances.isNotEmpty) {
        _activeIndex = _wrapIndex(_activeIndex + _pendingStep);
        _pendingStep = 0;
      }
      _progress = 0.0;
    }
    _isDragging = true;
  }

  void _onVerticalDragUpdate(DragUpdateDetails details) {
    if (!_isDragging) return;
    final len = widget.balances.length;
    // delta.dy < 0 (geser ke atas) => _progress naik ke +1.0
    // delta.dy > 0 (geser ke bawah) => _progress turun ke -1.0
    final deltaProgress = -details.delta.dy / _dragFullDistance;
    setState(() {
      if (len <= 1) {
        _progress = (_progress + deltaProgress * 0.22).clamp(-0.18, 0.18);
      } else {
        _progress = (_progress + deltaProgress).clamp(-0.92, 0.92);
      }
    });
  }

  void _onVerticalDragEnd(DragEndDetails details) {
    if (!_isDragging) return;
    _isDragging = false;
    final len = widget.balances.length;
    final velocityY = details.primaryVelocity ?? 0.0;

    if (len > 1 && (_progress >= _commitThreshold || velocityY < -260)) {
      // Selesaikan animasi kartu depan nyelip ke belakang (progress -> +1.0)
      HapticFeedback.selectionClick();
      _pendingStep = 1;
      _animFrom = _progress;
      _animTo = 1.0;
      _animCtrl.duration = Duration(
        milliseconds: (340 * (1.0 - _progress.clamp(0.0, 0.9))).round().clamp(160, 340),
      );
      _animCtrl.forward(from: 0);
    } else if (len > 1 &&
        (_progress <= -_commitThreshold || velocityY > 260)) {
      // Selesaikan animasi kartu belakang mendarat ke depan (progress -> -1.0)
      HapticFeedback.selectionClick();
      _pendingStep = -1;
      _animFrom = _progress;
      _animTo = -1.0;
      _animCtrl.duration = Duration(
        milliseconds:
            (340 * (1.0 - (-_progress).clamp(0.0, 0.9))).round().clamp(160, 340),
      );
      _animCtrl.forward(from: 0);
    } else {
      // Kembali memantul ke posisi semula
      _pendingStep = 0;
      _animFrom = _progress;
      _animTo = 0.0;
      _animCtrl.duration = const Duration(milliseconds: 220);
      _animCtrl.forward(from: 0);
    }
  }

  void _jumpToIndex(int targetIndex) {
    if (targetIndex == _activeIndex || widget.balances.length <= 1) return;
    HapticFeedback.selectionClick();
    setState(() {
      _activeIndex = _wrapIndex(targetIndex);
      _progress = 0.0;
    });
  }

  Widget _buildCardWidget(
    PaymentMethodBalanceSummary b, {
    bool interactive = false,
  }) {
    final pm = b.paymentMethod;
    return PaymentBankCard(
      name: pm.name,
      cardStyleId: pm.cardStyle,
      cardType: pm.cardType,
      customImagePath: pm.customImagePath,
      iconName: pm.iconName,
      realBalance: b.realBalance,
      savingAllocated: b.totalSavingAllocated,
      hideBalance: widget.hideBalances,
      compact: true,
      onTap: interactive ? () => widget.onCardTap(b) : null,
      onTogglePrivacy: interactive ? widget.onTogglePrivacy : null,
    );
  }

  Widget _positionedCard({
    required PaymentMethodBalanceSummary item,
    required double bottom,
    required double translateY,
    required double scale,
    bool interactive = false,
  }) {
    return Positioned(
      left: 0,
      right: 0,
      bottom: bottom,
      child: IgnorePointer(
        ignoring: !interactive,
        child: Transform.translate(
          offset: Offset(0, translateY),
          child: Transform.scale(
            scale: scale,
            alignment: Alignment.topCenter,
            child: SizedBox(
              height: _cardHeight,
              child: _buildCardWidget(item, interactive: interactive),
            ),
          ),
        ),
      ),
    );
  }

  /// Menyusun urutan z-layer fisik kartu (bawah ke atas) tanpa fading opacity:
  /// - Saat swipe UP: kartu depan naik sampai puncak (p = 0.52), lalu berpindah z-layer ke paling belakang
  ///   dan turun menyelip ke tumpukan paling belakang.
  /// - Saat swipe DOWN: kartu belakang naik keluar di belakang sampai puncak (q = 0.48), lalu berpindah
  ///   z-layer ke paling depan dan mendarat di depan tumpukan.
  List<Widget> _buildStackedLayers(
    List<PaymentMethodBalanceSummary> balances,
    int safeIdx,
  ) {
    final len = balances.length;
    final frontItem = balances[safeIdx];

    if (len == 1) {
      final bounceY = -_progress * 90.0;
      return [
        _positionedCard(
          item: frontItem,
          bottom: 0,
          translateY: bounceY,
          scale: 1.0,
          interactive: true,
        ),
      ];
    }

    final next1Item = balances[_wrapIndex(safeIdx + 1)];
    final next2Item = len > 2 ? balances[_wrapIndex(safeIdx + 2)] : null;
    final prevItem = balances[_wrapIndex(safeIdx - 1)];

    // =========================================================================
    // ARAH 1: SWIPE KE ATAS (_progress >= 0) -> KARTU DEPAN NYELIP KE BELAKANG
    // =========================================================================
    if (_progress >= 0) {
      final p = _progress.clamp(0.0, 1.0);
      const swapPoint = 0.52;
      final isTuckedBehind = p >= swapPoint;

      // Gerakan kartu depan:
      // 0 .. 0.52 : naik ke atas (-_peakLiftUp), mengecil halus 1.0 -> 0.91
      // 0.52 .. 1.0 : sudah berada di z-layer BELAKANG, turun masuk ke slot belakang (bottom 16 / 9)
      final targetBackBottom = len > 2 ? 16.0 : 9.0;
      final targetBackScale = len > 2 ? 0.88 : 0.94;

      final double frontTranslateY;
      final double frontBottom;
      final double frontScale;
      if (!isTuckedBehind) {
        final t1 = Curves.easeOut.transform(p / swapPoint);
        frontTranslateY = lerpDouble(0.0, -_peakLiftUp, t1)!;
        frontBottom = 0.0;
        frontScale = lerpDouble(1.0, 0.91, t1)!;
      } else {
        final t2 =
            Curves.easeInOut.transform((p - swapPoint) / (1.0 - swapPoint));
        frontTranslateY = lerpDouble(-_peakLiftUp, 0.0, t2)!;
        frontBottom = lerpDouble(0.0, targetBackBottom, t2)!;
        frontScale = lerpDouble(0.91, targetBackScale, t2)!;
      }

      // Kartu tepat di belakang (next1) maju mulus ke posisi depan (bottom 9->0, scale 0.94->1.0)
      final advanceT = Curves.easeInOutCubic.transform(p);
      final next1Bottom = lerpDouble(9.0, 0.0, advanceT)!;
      final next1Scale = lerpDouble(0.94, 1.0, advanceT)!;

      // Kartu lapis ke-3 (next2) maju ke posisi lapis ke-2 (bottom 16->9, scale 0.88->0.94)
      final next2Bottom = lerpDouble(16.0, 9.0, advanceT)!;
      final next2Scale = lerpDouble(0.88, 0.94, advanceT)!;

      final outgoingFrontWidget = _positionedCard(
        item: frontItem,
        bottom: frontBottom,
        translateY: frontTranslateY,
        scale: frontScale,
        interactive: p < 0.05,
      );

      final next1Widget = _positionedCard(
        item: next1Item,
        bottom: next1Bottom,
        translateY: 0,
        scale: next1Scale,
      );

      final next2Widget = next2Item != null
          ? _positionedCard(
              item: next2Item,
              bottom: next2Bottom,
              translateY: 0,
              scale: next2Scale,
            )
          : null;

      if (!isTuckedBehind) {
        // Sebelum puncak: [next2 (paling belakang), next1, outgoingFront (paling depan)]
        return [
          ?next2Widget,
          next1Widget,
          outgoingFrontWidget,
        ];
      } else {
        // Setelah puncak: outgoingFront SUDAH MENYELIP KE PALING BELAKANG!
        // [outgoingFront (paling belakang), next2 (tengah), next1 (paling depan)]
        return [
          outgoingFrontWidget,
          ?next2Widget,
          next1Widget,
        ];
      }
    }

    // =========================================================================
    // ARAH 2: SWIPE KE BAWAH (_progress < 0) -> KARTU BELAKANG NAIK KE DEPAN
    // =========================================================================
    final q = (-_progress).clamp(0.0, 1.0);
    const swapPoint = 0.48;
    final isInFront = q >= swapPoint;

    final startBackBottom = len > 2 ? 16.0 : 9.0;
    final startBackScale = len > 2 ? 0.88 : 0.94;

    final double prevTranslateY;
    final double prevBottom;
    final double prevScale;
    if (!isInFront) {
      final t1 = Curves.easeOut.transform(q / swapPoint);
      prevTranslateY = lerpDouble(0.0, -_peakLiftUp, t1)!;
      prevBottom = startBackBottom;
      prevScale = lerpDouble(startBackScale, 0.93, t1)!;
    } else {
      final t2 = Curves.easeInOut.transform((q - swapPoint) / (1.0 - swapPoint));
      prevTranslateY = lerpDouble(-_peakLiftUp, 0.0, t2)!;
      prevBottom = lerpDouble(startBackBottom, 0.0, t2)!;
      prevScale = lerpDouble(0.93, 1.0, t2)!;
    }

    // Kartu depan saat ini mundur 1 lapis ke belakang (bottom 0->9, scale 1.0->0.94)
    final recedeT = Curves.easeInOutCubic.transform(q);
    final frontRecedeBottom = lerpDouble(0.0, 9.0, recedeT)!;
    final frontRecedeScale = lerpDouble(1.0, 0.94, recedeT)!;

    // Kartu lapis ke-2 mundur ke lapis ke-3 (bottom 9->16, scale 0.94->0.88)
    final next1RecedeBottom = lerpDouble(9.0, 16.0, recedeT)!;
    final next1RecedeScale = lerpDouble(0.94, 0.88, recedeT)!;

    final incomingPrevWidget = _positionedCard(
      item: prevItem,
      bottom: prevBottom,
      translateY: prevTranslateY,
      scale: prevScale,
    );

    final currentFrontWidget = _positionedCard(
      item: frontItem,
      bottom: frontRecedeBottom,
      translateY: 0,
      scale: frontRecedeScale,
    );

    final recedingNext1Widget = len > 2
        ? _positionedCard(
            item: next1Item,
            bottom: next1RecedeBottom,
            translateY: 0,
            scale: next1RecedeScale,
          )
        : null;

    if (!isInFront) {
      // Sebelum puncak: prev masih naik dari belakang tumpukan
      return [
        incomingPrevWidget,
        ?recedingNext1Widget,
        currentFrontWidget,
      ];
    } else {
      // Setelah puncak: prev berpindah ke PALING DEPAN lalu mendarat!
      return [
        ?recedingNext1Widget,
        currentFrontWidget,
        incomingPrevWidget,
      ];
    }
  }

  @override
  Widget build(BuildContext context) {
    final balances = widget.balances;
    if (balances.isEmpty) return const SizedBox.shrink();

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final len = balances.length;
    final safeIdx = _wrapIndex(_activeIndex);

    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        // Deck Kartu Bertumpuk dengan Gesture Swipe Vertikal (tuck-behind, tanpa fading!)
        Expanded(
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onVerticalDragStart: _onVerticalDragStart,
            onVerticalDragUpdate: _onVerticalDragUpdate,
            onVerticalDragEnd: _onVerticalDragEnd,
            onVerticalDragCancel: () {
              _isDragging = false;
              _pendingStep = 0;
              _animFrom = _progress;
              _animTo = 0.0;
              _animCtrl.duration = const Duration(milliseconds: 220);
              _animCtrl.forward(from: 0);
            },
            child: SizedBox(
              height: _cardHeight + _peekSpaceTop,
              child: Stack(
                clipBehavior: Clip.none,
                alignment: Alignment.bottomCenter,
                children: _buildStackedLayers(balances, safeIdx),
              ),
            ),
          ),
        ),

        // Titik Indikator Vertikal di Sisi Kanan
        if (len > 1) ...[
          const SizedBox(width: 8),
          Padding(
            padding: const EdgeInsets.only(top: _peekSpaceTop),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                ...List.generate(len.clamp(0, 6), (i) {
                  final displayActive = len <= 6
                      ? safeIdx
                      : ((safeIdx / (len - 1)) * 5).round();
                  final isCurrent = i == displayActive;
                  return GestureDetector(
                    onTap: () => _jumpToIndex(
                      len <= 6 ? i : ((i / 5) * (len - 1)).round(),
                    ),
                    behavior: HitTestBehavior.opaque,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        vertical: 3.5,
                        horizontal: 3,
                      ),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 220),
                        curve: Curves.easeOutCubic,
                        width: 5.5,
                        height: isCurrent ? 18 : 5.5,
                        decoration: BoxDecoration(
                          color: isCurrent
                              ? (isDark ? AppColors.gold : AppColors.primary)
                              : (isDark
                                  ? Colors.white.withValues(alpha: 0.28)
                                  : AppColors.primary.withValues(alpha: 0.24)),
                          borderRadius: BorderRadius.circular(6),
                        ),
                      ),
                    ),
                  );
                }),
                const SizedBox(height: 6),
                Text(
                  '${safeIdx + 1}/$len',
                  style: TextStyle(
                    fontSize: 9,
                    fontWeight: FontWeight.w800,
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}
