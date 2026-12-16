import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../providers/app_providers.dart';
import '../theme/app_theme.dart';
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

/// Floating Capsule Navigation Bar bergaya Telegram modern (sesuai video referensi):
/// - Bentuk kapsul melayang elegan dekat bawah layar (`BorderRadius.circular(32)`)
/// - Pil sorotan aktif meluncur halus antar tab (mendukung tap & geser horizontal!)
/// - 0 BackdropFilter blur -> super ringan & mulus 120Hz bahkan di HP RAM kecil
/// - Mendukung ikon Scan Struk di tengah & Avatar/PP pengguna di kanan
class ModernBottomNavBar extends StatelessWidget {
  const ModernBottomNavBar({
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

  void _selectByHorizontalOffset(double localDx, double totalWidth) {
    if (totalWidth <= 0 || items.isEmpty) return;
    final clamped = localDx.clamp(0.0, totalWidth - 1);
    final idx =
        ((clamped / totalWidth) * items.length).floor().clamp(0, items.length - 1);
    if (idx != selectedIndex) {
      HapticFeedback.selectionClick();
      onSelected(idx);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final activeColor = isDark ? AppColors.primaryLight : AppColors.primary;
    final inactiveColor = isDark
        ? const Color(0xFFB4C8DB)
        : const Color(0xFF47627A);
    final count = items.length;
    final alignX = count > 1 ? -1.0 + (2.0 * selectedIndex / (count - 1)) : 0.0;

    final sysBottom = MediaQuery.paddingOf(context).bottom;
    // Duduk rapat & proporsional di bawah layar seperti aplikasi harian modern
    // (tidak mengambang terlalu tinggi di atas gesture bar)
    final bottomInset = sysBottom > 0 ? (sysBottom * 0.25).clamp(4.0, 10.0) : 6.0;

    return RepaintBoundary(
      child: Padding(
        padding: EdgeInsets.fromLTRB(14, 0, 14, bottomInset),
        child: Center(
          heightFactor: 1,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final barWidth = constraints.maxWidth;
                return GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onHorizontalDragUpdate: (d) =>
                      _selectByHorizontalOffset(d.localPosition.dx, barWidth),
                  child: Container(
                    height: 58,
                    padding: const EdgeInsets.all(3),
                    decoration: BoxDecoration(
                      color: isDark
                          ? const Color(0xFF0F262D).withValues(alpha: 0.96)
                          : Colors.white.withValues(alpha: 0.98),
                      borderRadius: BorderRadius.circular(29),
                      border: Border.all(
                        color: isDark
                            ? Colors.white.withValues(alpha: 0.11)
                            : const Color(0xFFBFE6D8),
                        width: 1,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: isDark
                              ? Colors.black.withValues(alpha: 0.36)
                              : const Color(0xFF0A6E51).withValues(alpha: 0.14),
                          blurRadius: 14,
                          spreadRadius: -2,
                          offset: const Offset(0, 4),
                        ),
                      ],
                    ),
                    child: Stack(
                      children: [
                        // Pil indikator aktif yang meluncur mulus (Telegram capsule pill)
                        AnimatedAlign(
                          duration: const Duration(milliseconds: 220),
                          curve: Curves.easeOutCubic,
                          alignment: Alignment(alignX, 0),
                          child: FractionallySizedBox(
                            widthFactor: 1 / count,
                            heightFactor: 1,
                            child: Container(
                              decoration: BoxDecoration(
                                color: isDark
                                    ? AppColors.primaryLight
                                        .withValues(alpha: 0.18)
                                    : AppColors.primary.withValues(alpha: 0.13),
                                borderRadius: BorderRadius.circular(26),
                              ),
                            ),
                          ),
                        ),
                        // Daftar item tab di dalam kapsul
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: List.generate(count, (i) {
                            final item = items[i];
                            final selected = i == selectedIndex;

                            return Expanded(
                              child: GestureDetector(
                                behavior: HitTestBehavior.opaque,
                                onTap: () {
                                  if (i != selectedIndex) {
                                    HapticFeedback.selectionClick();
                                  }
                                  onSelected(i);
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
                                            profile: userProfile,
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
