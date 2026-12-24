import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../providers/app_providers.dart';
import '../theme/app_theme.dart';
import 'fimo_app_tour.dart';
import 'user_avatar_widget.dart';

class ModernNavItem {
  const ModernNavItem({
    required this.label,
    required this.icon,
    required this.activeIcon,
    this.isPrimaryCenter = false,
    this.isUserAvatar = false,
  });

  final String label;
  final IconData icon;
  final IconData activeIcon;
  final bool isPrimaryCenter;
  final bool isUserAvatar;
}

/// Floating Capsule Navigation Bar modern:
/// - Duduk rapi DI ATAS garis gesture bar sistem (+8dp) agar tidak mepet/ketimpa
///   garis navigasi Android dan aman saat pengguna swipe-up ke Recent Apps
/// - Mendukung tap & geser (slide) horizontal:
///   Saat jari sedang menggeser di atas kapsul, HANYA pil sorotan yang meluncur
///   mengikuti jari (halaman di belakang tidak ikut berganti agar tidak pusing).
///   Halaman baru berpindah ketika jari DIANGKAT dari layar di menu tujuan.
///   Jika gesture dibatalkan sistem (misal swipe-up ke Recent Apps), perpindahan dibatalkan.
/// - 0 BackdropFilter blur -> super ringan & mulus 120Hz bahkan di HP RAM kecil
class ModernBottomNavBar extends StatefulWidget {
  const ModernBottomNavBar({
    super.key,
    required this.items,
    required this.selectedIndex,
    required this.userProfile,
    required this.onSelected,
    this.extraBottomOffset = 10.0,
  });

  final List<ModernNavItem> items;
  final int selectedIndex;
  final UserProfile userProfile;
  final ValueChanged<int> onSelected;
  final double extraBottomOffset;

  @override
  State<ModernBottomNavBar> createState() => _ModernBottomNavBarState();
}

class _ModernBottomNavBarState extends State<ModernBottomNavBar> {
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

    // Jika jari bergerak vertikal menjauh (misal swipe-up ke Recent Apps / keluar dari kapsul),
    // batalkan preview geser agar tidak pernah salah pindah tab.
    final startY = _dragStartGlobalY;
    final verticalDrift =
        startY != null ? (details.globalPosition.dy - startY).abs() : 0.0;
    if (verticalDrift > 28.0 ||
        details.localPosition.dy < -18.0 ||
        details.localPosition.dy > 76.0) {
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

    // Halaman baru berpindah ketika jari DIANGKAT dari layar di tab yang di-hover
    if (!aborted && target != null && target != widget.selectedIndex) {
      HapticFeedback.lightImpact();
      widget.onSelected(target);
    }
  }

  void _onHorizontalDragCancel() {
    // Dibatalkan OS (misal swipe-up Recent Apps / Home) -> JANGAN pindah halaman!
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
        ? (AppColors.isNeonWave
            ? const Color(0xFF94A3C8)
            : const Color(0xFFB4C8DB))
        : (AppColors.isNeonWave
            ? const Color(0xFF525E7A)
            : const Color(0xFF47627A));
    final count = widget.items.length;
    final isDragging = _dragPreviewIndex != null;
    final displayIndex = _dragPreviewIndex ?? widget.selectedIndex;
    final alignX = count > 1 ? -1.0 + (2.0 * displayIndex / (count - 1)) : 0.0;

    final mq = MediaQuery.of(context);
    final screenW = mq.size.width;
    // Adaptif terhadap semua jenis layar HP (gesture bar transparan, bar hitam terpisah,
    // maupun 3 tombol navigasi Android) dengan mengambil nilai terbesar dari padding,
    // viewPadding, dan systemGestureInsets agar posisi selalu konsisten di setiap HP.
    final safeBottom = math.max(
      math.max(mq.padding.bottom, mq.viewPadding.bottom),
      mq.systemGestureInsets.bottom,
    );
    final baseClearance = safeBottom > 0 ? (safeBottom + 6.0) : 14.0;
    final bottomInset = baseClearance + widget.extraBottomOffset;
    final sidePadding = screenW < 350 ? 10.0 : (screenW > 430 ? 18.0 : 14.0);
    final barHeight = screenW < 350 ? 54.0 : 58.0;

    return RepaintBoundary(
      child: AnimatedPadding(
        duration: const Duration(milliseconds: 180),
        curve: Curves.easeOutCubic,
        padding: EdgeInsets.fromLTRB(sidePadding, 0, sidePadding, bottomInset),
        child: Center(
          heightFactor: 1,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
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
                  child: Container(
                    key: const Key('modern_bottom_nav_capsule'),
                    height: barHeight,
                    padding: const EdgeInsets.all(3),
                    decoration: BoxDecoration(
                      color: isDark
                          ? AppColors.darkSurface.withValues(alpha: 0.96)
                          : Colors.white.withValues(alpha: 0.98),
                      borderRadius: BorderRadius.circular(29),
                      border: Border.all(
                        color: isDark
                            ? Colors.white.withValues(alpha: 0.11)
                            : AppColors.lightBorder,
                        width: 1,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: isDark
                              ? Colors.black.withValues(alpha: 0.36)
                              : AppColors.primaryDeep.withValues(alpha: 0.14),
                          blurRadius: 14,
                          spreadRadius: -2,
                          offset: const Offset(0, 4),
                        ),
                      ],
                    ),
                    child: Stack(
                      children: [
                        // Pil indikator aktif / hover yang meluncur mulus saat di-tap atau digeser
                        AnimatedAlign(
                          duration: Duration(milliseconds: isDragging ? 95 : 220),
                          curve: Curves.easeOutCubic,
                          alignment: Alignment(alignX, 0),
                          child: FractionallySizedBox(
                            widthFactor: 1 / count,
                            heightFactor: 1,
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 140),
                              decoration: BoxDecoration(
                                color: isDark
                                    ? AppColors.primaryLight.withValues(
                                        alpha: isDragging ? 0.28 : 0.18,
                                      )
                                    : AppColors.primary.withValues(
                                        alpha: isDragging ? 0.22 : 0.13,
                                      ),
                                borderRadius: BorderRadius.circular(26),
                                border: isDragging
                                    ? Border.all(
                                        color: activeColor.withValues(
                                          alpha: isDark ? 0.45 : 0.32,
                                        ),
                                        width: 1,
                                      )
                                    : null,
                              ),
                            ),
                          ),
                        ),
                        // Daftar item tab di dalam kapsul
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
                                    vertical: 1.5,
                                  ),
                                  child: Column(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      if (item.isUserAvatar)
                                        Container(
                                          padding: const EdgeInsets.all(1.5),
                                          decoration: BoxDecoration(
                                            shape: BoxShape.circle,
                                            border: Border.all(
                                              color: selected
                                                  ? activeColor
                                                  : Colors.transparent,
                                              width: 1.5,
                                            ),
                                          ),
                                          child: UserAvatarWidget(
                                            profile: widget.userProfile,
                                            size: 20,
                                          ),
                                        )
                                      else
                                        Icon(
                                          selected
                                              ? item.activeIcon
                                              : item.icon,
                                          size: item.isPrimaryCenter ? 21 : 20,
                                          color: selected
                                              ? activeColor
                                              : inactiveColor,
                                        ),
                                      const SizedBox(height: 1.5),
                                      Text(
                                        item.label,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontSize: 9.8,
                                          fontWeight: selected
                                              ? FontWeight.w800
                                              : FontWeight.w600,
                                          color: selected
                                              ? activeColor
                                              : inactiveColor,
                                          letterSpacing: -0.1,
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
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}
