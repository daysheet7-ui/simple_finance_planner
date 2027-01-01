import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme/app_theme.dart';

/// Tombol menu titik tiga (`⋮`) modern bergaya fimo yang membuka popover
/// mengambang melengkung (`borderRadius: 20`) tepat di dekat tombol dengan
/// ikon badge berwarna lembut untuk aksi Edit & Hapus — menggantikan
/// `PopupMenuButton` bawaan Material yang kaku & berkotak abu-abu.
class FimoActionMenuButton extends StatefulWidget {
  const FimoActionMenuButton({
    super.key,
    required this.editLabel,
    required this.deleteLabel,
    required this.onDelete,
    this.onEdit,
    this.tooltip,
    this.iconSize = 19,
  });

  final String editLabel;
  final String deleteLabel;
  final VoidCallback? onEdit;
  final VoidCallback onDelete;
  final String? tooltip;
  final double iconSize;

  @override
  State<FimoActionMenuButton> createState() => _FimoActionMenuButtonState();
}

class _FimoActionMenuButtonState extends State<FimoActionMenuButton> {
  static final Animatable<double> _fadeTween = CurveTween(
    curve: Curves.easeOutCubic,
  );
  static final Animatable<double> _scaleTween = Tween<double>(
    begin: 0.90,
    end: 1.0,
  ).chain(CurveTween(curve: Curves.easeOutCubic));

  bool _isOpen = false;

  Future<void> _openPopover() async {
    if (_isOpen) return;
    final box = context.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) return;

    HapticFeedback.selectionClick();
    final overlay = Navigator.of(context, rootNavigator: true).overlay;
    final overlayBox = overlay?.context.findRenderObject() as RenderBox?;
    final screenSize = overlayBox?.size ?? MediaQuery.sizeOf(context);
    final safePadding = MediaQuery.paddingOf(context);

    final anchorTopLeft = box.localToGlobal(Offset.zero, ancestor: overlayBox);
    final anchorRect = anchorTopLeft & box.size;

    const menuWidth = 164.0;
    final hasEdit = widget.onEdit != null;
    final estimatedHeight = hasEdit ? 106.0 : 58.0;

    final spaceBelow =
        screenSize.height - safePadding.bottom - 20 - anchorRect.bottom;
    final openUpward = spaceBelow < estimatedHeight &&
        anchorRect.top - safePadding.top > estimatedHeight;

    final left = (anchorRect.right - menuWidth)
        .clamp(12.0, (screenSize.width - menuWidth - 12.0).clamp(12.0, double.infinity));
    final top = openUpward
        ? (anchorRect.top - estimatedHeight - 6)
            .clamp(safePadding.top + 8.0, screenSize.height - estimatedHeight - 12.0)
        : (anchorRect.bottom + 4)
            .clamp(safePadding.top + 8.0, screenSize.height - estimatedHeight - 12.0);

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final originAlign =
        openUpward ? Alignment.bottomRight : Alignment.topRight;

    setState(() => _isOpen = true);
    String? picked;
    try {
      picked = await showGeneralDialog<String>(
        context: context,
        useRootNavigator: true,
        barrierDismissible: true,
        barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
        barrierColor: Colors.black.withValues(alpha: isDark ? 0.28 : 0.10),
        transitionDuration: const Duration(milliseconds: 135),
        pageBuilder: (dialogCtx, _, _) {
          final dTheme = Theme.of(dialogCtx);
          final dDark = dTheme.brightness == Brightness.dark;
          final cardBg = dDark ? AppColors.darkSurfaceElevated : Colors.white;
          final borderColor = dDark
              ? AppColors.darkBorder.withValues(alpha: 0.9)
              : AppColors.lightBorder.withValues(alpha: 0.95);
          final editAccent =
              dDark ? AppColors.primaryLight : AppColors.primary;

          return Stack(
            children: [
              Positioned(
                left: left,
                top: top,
                width: menuWidth,
                child: RepaintBoundary(
                  child: Material(
                    color: cardBg,
                  elevation: dDark ? 12 : 10,
                  shadowColor: Colors.black.withValues(
                    alpha: dDark ? 0.55 : 0.16,
                  ),
                  surfaceTintColor: Colors.transparent,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(18),
                    side: BorderSide(color: borderColor, width: 1),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: Padding(
                    padding: const EdgeInsets.all(6),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (hasEdit) ...[
                          _FimoActionMenuRow(
                            icon: Icons.edit_rounded,
                            label: widget.editLabel,
                            iconColor: editAccent,
                            iconBgColor: editAccent.withValues(
                              alpha: dDark ? 0.18 : 0.11,
                            ),
                            labelColor: dTheme.colorScheme.onSurface,
                            onTap: () => Navigator.of(dialogCtx).pop('edit'),
                          ),
                          Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            child: Divider(
                              height: 1,
                              thickness: 1,
                              color: borderColor.withValues(alpha: 0.65),
                            ),
                          ),
                        ],
                        _FimoActionMenuRow(
                          icon: Icons.delete_outline_rounded,
                          label: widget.deleteLabel,
                          iconColor: AppColors.expense,
                          iconBgColor: AppColors.expense.withValues(
                            alpha: dDark ? 0.20 : 0.11,
                          ),
                          labelColor: AppColors.expense,
                          onTap: () => Navigator.of(dialogCtx).pop('delete'),
                        ),
                      ],
                    ),
                  ),
                ),
                ),
              ),
            ],
          );
        },
        transitionBuilder: (_, animation, _, child) {
          return FadeTransition(
            opacity: animation.drive(_fadeTween),
            child: ScaleTransition(
              scale: animation.drive(_scaleTween),
              alignment: originAlign,
              child: child,
            ),
          );
        },
      );
    } finally {
      if (mounted) setState(() => _isOpen = false);
    }

    if (!mounted || picked == null) return;
    if (picked == 'edit') {
      widget.onEdit?.call();
    } else if (picked == 'delete') {
      widget.onDelete();
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final activeBg = _isOpen
        ? (isDark
            ? AppColors.primaryLight.withValues(alpha: 0.16)
            : AppColors.primary.withValues(alpha: 0.10))
        : Colors.transparent;

    return Tooltip(
      message: widget.tooltip ?? 'Opsi',
      child: Material(
        color: activeBg,
        shape: const CircleBorder(),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: _openPopover,
          customBorder: const CircleBorder(),
          child: SizedBox(
            width: 32,
            height: 32,
            child: Icon(
              Icons.more_vert_rounded,
              size: widget.iconSize,
              color: _isOpen
                  ? (isDark ? AppColors.primaryLight : AppColors.primary)
                  : theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.78),
            ),
          ),
        ),
      ),
    );
  }
}

class _FimoActionMenuRow extends StatelessWidget {
  const _FimoActionMenuRow({
    required this.icon,
    required this.label,
    required this.iconColor,
    required this.iconBgColor,
    required this.labelColor,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final Color iconColor;
  final Color iconBgColor;
  final Color labelColor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(12),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        splashColor: iconColor.withValues(alpha: 0.12),
        highlightColor: iconColor.withValues(alpha: 0.08),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
          child: Row(
            children: [
              Container(
                width: 28,
                height: 28,
                decoration: BoxDecoration(
                  color: iconBgColor,
                  borderRadius: BorderRadius.circular(9),
                ),
                child: Icon(icon, size: 15.5, color: iconColor),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    color: labelColor,
                    letterSpacing: -0.1,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
