import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../providers/app_providers.dart';
import '../theme/app_theme.dart';
import 'fimo_app_tour.dart';
import 'modern_bottom_nav_bar.dart';
import 'user_avatar_widget.dart';

/// Floating Liquid Glass Tab Bar khusus iOS (iOS 26 / Apple Finance aesthetic):
/// - Menggunakan BackdropFilter frosted glass mulus di GPU Metal Apple
/// - Border specular highlight menyerupai kaca melengkung + pil aktif bercahaya halus
/// - Mendukung tap & geser horizontal dengan haptic feedback khas iPhone
/// - Otomatis menyesuaikan tinggi Home Indicator iPhone tanpa perlu pengaturan manual
class IosLiquidGlassNavBar extends StatefulWidget {
  const IosLiquidGlassNavBar({
    super.key,
    required this.items,
    required this.selectedIndex,
    required this.userProfile,
    required this.onSelected,
  });

  final List<ModernNavItem> items;
  final int selectedIndex;
  final UserProfile userProfile;
  final ValueChanged<int> onSelected;

  @override
  State<IosLiquidGlassNavBar> createState() => _IosLiquidGlassNavBarState();
}

class _IosLiquidGlassNavBarState extends State<IosLiquidGlassNavBar> {
  int? _dragPreviewIndex;
  double? _dragStartGlobalY;
  bool _dragAborted = false;

  int _indexForOffset(double localDx, double totalWidth) {
    if (totalWidth <= 0 || widget.items.isEmpty) return widget.selectedIndex;
    final clamped = localDx.clamp(0.0, totalWidth - 1);
    return ((clamped / totalWidth) * widget.items.length)
        .floor()
        .clamp(0, widget.items.length - 1);
  }

  void _onHorizontalDragStart(DragStartDetails details, double barWidth) {
    _dragStartGlobalY = details.globalPosition.dy;
    _dragAborted = false;
    final idx = _indexForOffset(details.localPosition.dx, barWidth);
    if (_dragPreviewIndex != idx) {
      HapticFeedback.selectionClick();
      setState(() => _dragPreviewIndex = idx);
    }
  }

  void _onHorizontalDragUpdate(DragUpdateDetails details, double barWidth) {
    if (_dragAborted) return;
    final startY = _dragStartGlobalY;
    final verticalDrift =
        startY != null ? (details.globalPosition.dy - startY).abs() : 0.0;
    if (verticalDrift > 28.0) {
      _dragAborted = true;
      if (_dragPreviewIndex != null) {
        setState(() => _dragPreviewIndex = null);
      }
      return;
    }
    final idx = _indexForOffset(details.localPosition.dx, barWidth);
    if (_dragPreviewIndex != idx) {
      HapticFeedback.selectionClick();
      setState(() => _dragPreviewIndex = idx);
    }
  }

  void _onHorizontalDragEnd(DragEndDetails details) {
    final target = _dragPreviewIndex;
    final aborted = _dragAborted;
    _dragStartGlobalY = null;
    _dragAborted = false;
    if (_dragPreviewIndex != null) {
      setState(() => _dragPreviewIndex = null);
    }
    if (!aborted && target != null && target != widget.selectedIndex) {
      HapticFeedback.lightImpact();
      widget.onSelected(target);
    }
  }

  void _onHorizontalDragCancel() {
    _dragStartGlobalY = null;
    _dragAborted = false;
    if (_dragPreviewIndex != null) {
      setState(() => _dragPreviewIndex = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final activeColor = isDark ? AppColors.primaryLight : AppColors.primary;
    final inactiveColor = isDark
        ? Colors.white.withValues(alpha: 0.62)
        : const Color(0xFF475569);

    final count = widget.items.length;
    final isDragging = _dragPreviewIndex != null;
    final displayIndex = _dragPreviewIndex ?? widget.selectedIndex;
    final alignX = count > 1 ? -1.0 + (2.0 * displayIndex / (count - 1)) : 0.0;

    final mq = MediaQuery.of(context);
    final screenW = mq.size.width;
    final homeIndicator = math.max(mq.padding.bottom, mq.viewPadding.bottom);
    final bottomInset = homeIndicator > 0 ? (homeIndicator + 2.0) : 14.0;
    final sidePadding = screenW < 350 ? 14.0 : 20.0;
    final barHeight = screenW < 350 ? 58.0 : 62.0;

    return RepaintBoundary(
      child: Padding(
        padding: EdgeInsets.fromLTRB(sidePadding, 0, sidePadding, bottomInset),
        child: Center(
          heightFactor: 1,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 460),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final barWidth = constraints.maxWidth;
                return GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onHorizontalDragStart: (d) =>
                      _onHorizontalDragStart(d, barWidth),
                  onHorizontalDragUpdate: (d) =>
                      _onHorizontalDragUpdate(d, barWidth),
                  onHorizontalDragEnd: _onHorizontalDragEnd,
                  onHorizontalDragCancel: _onHorizontalDragCancel,
                  onVerticalDragStart: (_) {},
                  onVerticalDragUpdate: (_) {},
                  child: Container(
                    key: const Key('ios_liquid_glass_nav_bar'),
                    height: barHeight,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(32),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(
                            alpha: isDark ? 0.50 : 0.14,
                          ),
                          blurRadius: 24,
                          spreadRadius: -4,
                          offset: const Offset(0, 10),
                        ),
                        BoxShadow(
                          color: activeColor.withValues(
                            alpha: isDark ? 0.14 : 0.08,
                          ),
                          blurRadius: 16,
                          spreadRadius: -6,
                          offset: const Offset(0, 4),
                        ),
                      ],
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(32),
                      child: BackdropFilter(
                        filter: ImageFilter.blur(sigmaX: 24, sigmaY: 24),
                        child: Container(
                          padding: const EdgeInsets.all(4),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(32),
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: isDark
                                  ? [
                                      const Color(0xFF2C2C2E)
                                          .withValues(alpha: 0.78),
                                      const Color(0xFF1C1C1E)
                                          .withValues(alpha: 0.84),
                                    ]
                                  : [
                                      Colors.white.withValues(alpha: 0.82),
                                      const Color(0xFFF6FAF8)
                                          .withValues(alpha: 0.72),
                                    ],
                            ),
                            border: Border.all(
                              color: isDark
                                  ? Colors.white.withValues(alpha: 0.16)
                                  : Colors.white.withValues(alpha: 0.88),
                              width: 1.1,
                            ),
                          ),
                          child: Stack(
                            children: [
                              // Kilau specular kaca tipis di sisi atas kapsul
                              Positioned(
                                top: 0,
                                left: 22,
                                right: 22,
                                height: 1,
                                child: DecoratedBox(
                                  decoration: BoxDecoration(
                                    gradient: LinearGradient(
                                      colors: [
                                        Colors.white.withValues(alpha: 0.0),
                                        Colors.white.withValues(
                                          alpha: isDark ? 0.22 : 0.95,
                                        ),
                                        Colors.white.withValues(alpha: 0.0),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                              // Pil Liquid Glass aktif yang meluncur elastis (spring-like)
                              AnimatedAlign(
                                duration: Duration(
                                  milliseconds: isDragging ? 90 : 280,
                                ),
                                curve: isDragging
                                    ? Curves.easeOutCubic
                                    : Curves.easeOutBack,
                                alignment: Alignment(alignX, 0),
                                child: FractionallySizedBox(
                                  widthFactor: 1 / count,
                                  heightFactor: 1,
                                  child: AnimatedContainer(
                                    duration: const Duration(milliseconds: 160),
                                    decoration: BoxDecoration(
                                      borderRadius: BorderRadius.circular(28),
                                      gradient: LinearGradient(
                                        begin: Alignment.topLeft,
                                        end: Alignment.bottomRight,
                                        colors: isDark
                                            ? [
                                                activeColor.withValues(
                                                  alpha:
                                                      isDragging ? 0.34 : 0.24,
                                                ),
                                                Colors.white.withValues(
                                                  alpha:
                                                      isDragging ? 0.14 : 0.08,
                                                ),
                                              ]
                                            : [
                                                Colors.white.withValues(
                                                  alpha:
                                                      isDragging ? 0.96 : 0.88,
                                                ),
                                                activeColor.withValues(
                                                  alpha:
                                                      isDragging ? 0.20 : 0.13,
                                                ),
                                              ],
                                      ),
                                      border: Border.all(
                                        color: isDark
                                            ? activeColor.withValues(
                                                alpha: 0.35,
                                              )
                                            : Colors.white
                                                .withValues(alpha: 0.95),
                                        width: 0.9,
                                      ),
                                      boxShadow: [
                                        BoxShadow(
                                          color: activeColor.withValues(
                                            alpha: isDark ? 0.18 : 0.14,
                                          ),
                                          blurRadius: 10,
                                          offset: const Offset(0, 2),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                              // Ikon & label tab Cupertino
                              Row(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: List.generate(count, (i) {
                                  final item = widget.items[i];
                                  final selected = i == displayIndex;

                                  return Expanded(
                                    child: GestureDetector(
                                      key: FimoTourKeys.navKeyForIndex(i),
                                      behavior: HitTestBehavior.opaque,
                                      onTap: () {
                                        if (_dragPreviewIndex != null) return;
                                        if (i != widget.selectedIndex) {
                                          HapticFeedback.selectionClick();
                                          widget.onSelected(i);
                                        }
                                      },
                                      child: Padding(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 2,
                                          vertical: 2,
                                        ),
                                        child: Column(
                                          mainAxisAlignment:
                                              MainAxisAlignment.center,
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            if (item.isUserAvatar)
                                              Container(
                                                padding:
                                                    const EdgeInsets.all(1.5),
                                                decoration: BoxDecoration(
                                                  shape: BoxShape.circle,
                                                  border: Border.all(
                                                    color: selected
                                                        ? activeColor
                                                        : Colors.transparent,
                                                    width: 1.6,
                                                  ),
                                                ),
                                                child: UserAvatarWidget(
                                                  profile: widget.userProfile,
                                                  size: 21,
                                                ),
                                              )
                                            else
                                              AnimatedScale(
                                                duration: const Duration(
                                                  milliseconds: 180,
                                                ),
                                                scale: selected ? 1.08 : 1.0,
                                                child: Icon(
                                                  selected
                                                      ? item.activeIcon
                                                      : item.icon,
                                                  size: 21,
                                                  color: selected
                                                      ? activeColor
                                                      : inactiveColor,
                                                ),
                                              ),
                                            const SizedBox(height: 2),
                                            Text(
                                              item.label,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(
                                                fontSize: 10,
                                                fontWeight: selected
                                                    ? FontWeight.w700
                                                    : FontWeight.w500,
                                                color: selected
                                                    ? activeColor
                                                    : inactiveColor,
                                                letterSpacing: -0.15,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  );
                                }),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}
