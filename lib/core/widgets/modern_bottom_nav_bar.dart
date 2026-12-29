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
    this.extraBottomOffset = NavBarBottomOffsetNotifier.defaultOffset,
    this.isRepositionMode = false,
    this.onRepositionDragUpdate,
    this.onRepositionDragEnd,
    this.onRepositionReset,
    this.onRepositionDone,
    this.repositionHintLabel = 'Tarik atas / bawah',
    this.resetLabel = 'Reset',
    this.doneLabel = 'Simpan',
  });

  final List<ModernNavItem> items;
  final int selectedIndex;
  final UserProfile userProfile;
  final ValueChanged<int> onSelected;
  final double extraBottomOffset;
  final bool isRepositionMode;
  final ValueChanged<double>? onRepositionDragUpdate;
  final ValueChanged<double>? onRepositionDragEnd;
  final VoidCallback? onRepositionReset;
  final VoidCallback? onRepositionDone;
  final String repositionHintLabel;
  final String resetLabel;
  final String doneLabel;

  @override
  State<ModernBottomNavBar> createState() => _ModernBottomNavBarState();
}

class _ModernBottomNavBarState extends State<ModernBottomNavBar> {
  int? _dragPreviewIndex;
  double? _dragStartGlobalY;
  bool _dragAborted = false;

  // State khusus saat Mode Geser Posisi Atas-Bawah aktif (terkunci penuh di mode normal)
  bool _isVerticalDragging = false;
  double? _verticalDragStartGlobalY;
  double? _verticalDragStartOffset;
  double _lastVerticalDragOffset = NavBarBottomOffsetNotifier.defaultOffset;

  @override
  void didUpdateWidget(covariant ModernBottomNavBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.isRepositionMode && !widget.isRepositionMode) {
      _isVerticalDragging = false;
      _verticalDragStartGlobalY = null;
      _verticalDragStartOffset = null;
    }
  }

  void _onVerticalDragStart(DragStartDetails details) {
    if (!widget.isRepositionMode) return;
    HapticFeedback.selectionClick();
    setState(() {
      _isVerticalDragging = true;
      _verticalDragStartGlobalY = details.globalPosition.dy;
      _verticalDragStartOffset = widget.extraBottomOffset;
      _lastVerticalDragOffset = widget.extraBottomOffset;
    });
  }

  void _onVerticalDragUpdate(DragUpdateDetails details) {
    if (!widget.isRepositionMode || !_isVerticalDragging) return;
    final startY = _verticalDragStartGlobalY;
    final startOffset = _verticalDragStartOffset;
    if (startY == null || startOffset == null) return;
    // Pakai koordinat layar absolut (globalPosition.dy) agar menubar mengikuti jari 1:1 tanpa getar
    final draggedUpPx = startY - details.globalPosition.dy;
    final next = (startOffset + draggedUpPx).clamp(
      NavBarBottomOffsetNotifier.minOffset,
      NavBarBottomOffsetNotifier.maxOffset,
    );
    _lastVerticalDragOffset = next;
    widget.onRepositionDragUpdate?.call(next);
  }

  void _onVerticalDragEnd(DragEndDetails details) {
    if (!_isVerticalDragging) return;
    final finalOffset = _lastVerticalDragOffset;
    setState(() {
      _isVerticalDragging = false;
      _verticalDragStartGlobalY = null;
      _verticalDragStartOffset = null;
    });
    HapticFeedback.lightImpact();
    widget.onRepositionDragEnd?.call(finalOffset);
  }

  void _onVerticalDragCancel() {
    if (!_isVerticalDragging) return;
    final finalOffset = _lastVerticalDragOffset;
    setState(() {
      _isVerticalDragging = false;
      _verticalDragStartGlobalY = null;
      _verticalDragStartOffset = null;
    });
    widget.onRepositionDragEnd?.call(finalOffset);
  }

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

    // Pakai accessor MediaQuery granular agar menubar TIDAK pernah ikut ter-rebuild
    // 60-120x/detik saat keyboard Android/iOS naik-turun di dalam modal/form!
    final screenW = MediaQuery.sizeOf(context).width;
    // Hanya tambahkan offset sistem otomatis jika perangkat memakai bilah 3-tombol navigasi
    // solid di atas kanvas edge-to-edge (Android 15+ API 35, biasanya >= 42dp).
    // Pada mode gestur layar penuh & preview, offset 0 dp benar-benar mentok bawah layar (4dp).
    final viewBottom = math.max(
      MediaQuery.paddingOf(context).bottom,
      MediaQuery.viewPaddingOf(context).bottom,
    );
    final gestureBottom = MediaQuery.systemGestureInsetsOf(context).bottom;
    final isOpaqueThreeButtonOverlay =
        viewBottom >= 42.0 && gestureBottom <= viewBottom + 2.0;
    final opaqueNavBase = isOpaqueThreeButtonOverlay ? viewBottom : 0.0;
    final clampedOffset = widget.extraBottomOffset.clamp(
      NavBarBottomOffsetNotifier.minOffset,
      NavBarBottomOffsetNotifier.maxOffset,
    );
    final bottomInset = opaqueNavBase + 4.0 + clampedOffset;
    final sidePadding = screenW < 350 ? 10.0 : (screenW > 430 ? 18.0 : 14.0);
    final barHeight = screenW < 350 ? 54.0 : 58.0;
    final repositionMode = widget.isRepositionMode;

    return RepaintBoundary(
      child: AnimatedPadding(
        duration: _isVerticalDragging
            ? Duration.zero
            : const Duration(milliseconds: 160),
        curve: Curves.easeOutCubic,
        padding: EdgeInsets.fromLTRB(sidePadding, 0, sidePadding, bottomInset),
        child: Center(
          heightFactor: 1,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final barWidth = constraints.maxWidth;
                final capsule = Container(
                  key: const Key('modern_bottom_nav_capsule'),
                  height: barHeight,
                  padding: const EdgeInsets.all(3),
                  decoration: BoxDecoration(
                    color: isDark
                        ? AppColors.darkSurface.withValues(alpha: 0.96)
                        : Colors.white.withValues(alpha: 0.98),
                    borderRadius: BorderRadius.circular(29),
                    border: Border.all(
                      color: repositionMode
                          ? activeColor
                          : (isDark
                              ? Colors.white.withValues(alpha: 0.11)
                              : AppColors.lightBorder),
                      width: repositionMode ? 2.0 : 1.0,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: repositionMode
                            ? activeColor.withValues(alpha: 0.28)
                            : (isDark
                                ? Colors.black.withValues(alpha: 0.36)
                                : AppColors.primaryDeep
                                    .withValues(alpha: 0.14)),
                        blurRadius: repositionMode ? 18 : 14,
                        spreadRadius: repositionMode ? 0 : -2,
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
                      IgnorePointer(
                        ignoring: repositionMode,
                        child: Row(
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
                      ),
                    ],
                  ),
                );

                // Mode normal: HANYA gesture horizontal ganti tab.
                // Serap drag vertikal sebagai no-op agar sentuhan swipe-up pada kapsul
                // tidak pernah menggeser menubar, tidak salah tap tab, dan tidak tembus
                // men-scroll halaman di belakangnya (aman total untuk gestur layar penuh).
                if (!repositionMode) {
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
                    child: capsule,
                  );
                }

                // Mode Geser Posisi Atas-Bawah: user menarik kapsul langsung naik/turun 1:1
                return Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Material(
                      key: const Key('navbar_reposition_toolbar'),
                      color: isDark
                          ? AppColors.darkSurface.withValues(alpha: 0.98)
                          : Colors.white.withValues(alpha: 0.98),
                      elevation: 6,
                      shadowColor: Colors.black.withValues(
                        alpha: isDark ? 0.45 : 0.16,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(20),
                        side: BorderSide(
                          color: activeColor.withValues(alpha: 0.55),
                          width: 1.2,
                        ),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 6,
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: GestureDetector(
                                behavior: HitTestBehavior.opaque,
                                onVerticalDragStart: _onVerticalDragStart,
                                onVerticalDragUpdate: _onVerticalDragUpdate,
                                onVerticalDragEnd: _onVerticalDragEnd,
                                onVerticalDragCancel: _onVerticalDragCancel,
                                child: Row(
                                  children: [
                                    Icon(
                                      Icons.swap_vert_rounded,
                                      size: 18,
                                      color: activeColor,
                                    ),
                                    const SizedBox(width: 5),
                                    Expanded(
                                      child: Text(
                                        '${widget.repositionHintLabel} (${clampedOffset.round()} dp)',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontSize: 11.5,
                                          fontWeight: FontWeight.w700,
                                          color: isDark
                                              ? Colors.white
                                              : AppColors.primaryDeep,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            const SizedBox(width: 6),
                            GestureDetector(
                              key: const Key('navbar_reposition_reset_btn'),
                              behavior: HitTestBehavior.opaque,
                              onTap: widget.onRepositionReset,
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 5,
                                ),
                                child: Text(
                                  widget.resetLabel,
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w700,
                                    color: inactiveColor,
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 4),
                            GestureDetector(
                              key: const Key('navbar_reposition_save_btn'),
                              behavior: HitTestBehavior.opaque,
                              onTap: widget.onRepositionDone,
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 11,
                                  vertical: 5,
                                ),
                                decoration: BoxDecoration(
                                  color: activeColor,
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: Text(
                                  widget.doneLabel,
                                  style: const TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w800,
                                    color: Colors.white,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    GestureDetector(
                      key: const Key('navbar_reposition_drag_surface'),
                      behavior: HitTestBehavior.opaque,
                      onVerticalDragStart: _onVerticalDragStart,
                      onVerticalDragUpdate: _onVerticalDragUpdate,
                      onVerticalDragEnd: _onVerticalDragEnd,
                      onVerticalDragCancel: _onVerticalDragCancel,
                      child: capsule,
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}
