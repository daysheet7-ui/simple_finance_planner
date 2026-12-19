import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme/app_theme.dart';

class SlidingPillOption<T> {
  const SlidingPillOption({
    required this.value,
    required this.label,
    this.icon,
  });

  final T value;
  final String label;
  final IconData? icon;
}

/// Kontrol kapsul geser (ellipse sliding pill) bergaya toolbar kapsul modern:
/// - Mendukung tap maupun geser/drag horizontal secara langsung (1:1 mengikuti jari)
/// - `onCommitted` opsional untuk slider aksi (misal Kamera | Galeri, Tempel Teks | Coba Contoh)
///   yang memicu aksi saat di-tap (termasuk opsi aktif) atau saat jari dilepas setelah menggeser
/// - Animasi luncur halus 120Hz tanpa BackdropFilter (ringan di semua spek HP)
class SlidingPillControl<T> extends StatefulWidget {
  const SlidingPillControl({
    super.key,
    required this.options,
    required this.selectedValue,
    required this.onChanged,
    this.onCommitted,
    this.deferChangeUntilRelease = true,
    this.height = 44,
    this.fontSize = 12.8,
    this.enabled = true,
  });

  final List<SlidingPillOption<T>> options;
  final T selectedValue;
  final ValueChanged<T> onChanged;
  final ValueChanged<T>? onCommitted;

  /// Bila true, saat jari menggeser kapsul hanya meluncur mengikuti jari tanpa
  /// memicu `onChanged` berulang kali — perubahan baru diterapkan saat jari dilepas.
  final bool deferChangeUntilRelease;
  final double height;
  final double fontSize;
  final bool enabled;

  @override
  State<SlidingPillControl<T>> createState() => _SlidingPillControlState<T>();
}

class _SlidingPillControlState<T> extends State<SlidingPillControl<T>> {
  double? _dragAlignX;
  T? _dragValue;

  int get _selectedIndex {
    final activeVal = _dragValue ?? widget.selectedValue;
    final idx = widget.options.indexWhere((o) => o.value == activeVal);
    return idx < 0 ? 0 : idx;
  }

  double _slotAlignX(int index) {
    final count = widget.options.length;
    if (count <= 1) return 0.0;
    return -1.0 + (2.0 * index / (count - 1));
  }

  void _handleDrag(double localDx, double totalWidth) {
    if (!widget.enabled) return;
    final count = widget.options.length;
    if (count <= 1 || totalWidth <= 8) return;

    const pad = 4.0;
    final innerWidth = totalWidth - (pad * 2);
    final pillWidth = innerWidth / count;
    final travel = innerWidth - pillWidth;
    if (travel <= 0) return;

    final clampedCenter =
        (localDx - pad).clamp(pillWidth / 2, innerWidth - pillWidth / 2);
    final alignX = (((clampedCenter - pillWidth / 2) / travel) * 2.0 - 1.0)
        .clamp(-1.0, 1.0);

    final nearestIdx =
        (((alignX + 1.0) / 2.0) * (count - 1)).round().clamp(0, count - 1);
    final nextValue = widget.options[nearestIdx].value;

    final prevValue = _dragValue ?? widget.selectedValue;
    setState(() {
      _dragAlignX = alignX;
      _dragValue = nextValue;
    });

    if (nextValue != prevValue) {
      HapticFeedback.selectionClick();
      if (!widget.deferChangeUntilRelease) {
        widget.onChanged(nextValue);
      }
    }
  }

  void _endDrag({required bool cancelled}) {
    final committedVal = _dragValue ?? widget.selectedValue;
    final wasDragging = _dragAlignX != null;
    if (wasDragging) {
      setState(() {
        _dragAlignX = null;
        _dragValue = null;
      });
      if (!cancelled && widget.enabled) {
        if (widget.deferChangeUntilRelease &&
            committedVal != widget.selectedValue) {
          widget.onChanged(committedVal);
        }
        widget.onCommitted?.call(committedVal);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final count = widget.options.length;
    if (count == 0) return const SizedBox.shrink();

    final isDragging = _dragAlignX != null;
    final activeIndex = _selectedIndex;
    final currentAlignX = _dragAlignX ?? _slotAlignX(activeIndex);
    final inactiveTextColor = isDark
        ? Theme.of(context).colorScheme.onSurfaceVariant
        : AppColors.primaryDeep;

    return RepaintBoundary(
      child: Opacity(
        opacity: widget.enabled ? 1.0 : 0.55,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final totalWidth = constraints.maxWidth;
            return GestureDetector(
              behavior: HitTestBehavior.opaque,
              onHorizontalDragStart: (d) =>
                  _handleDrag(d.localPosition.dx, totalWidth),
              onHorizontalDragUpdate: (d) =>
                  _handleDrag(d.localPosition.dx, totalWidth),
              onHorizontalDragEnd: (_) => _endDrag(cancelled: false),
              onHorizontalDragCancel: () => _endDrag(cancelled: true),
              child: Container(
                height: widget.height,
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  color: isDark
                      ? AppColors.darkSurfaceElevated
                      : AppColors.skyTint,
                  borderRadius: BorderRadius.circular(widget.height / 2),
                  border: Border.all(
                    color:
                        isDark ? AppColors.darkBorder : AppColors.lightBorder,
                    width: 1,
                  ),
                ),
                child: Stack(
                  children: [
                    // Pil ellipse aktif yang meluncur mulus mengikuti tap maupun geseran jari
                    AnimatedAlign(
                      duration: isDragging
                          ? Duration.zero
                          : const Duration(milliseconds: 210),
                      curve: Curves.easeOutCubic,
                      alignment: Alignment(currentAlignX, 0),
                      child: FractionallySizedBox(
                        widthFactor: 1 / count,
                        heightFactor: 1,
                        child: Container(
                          decoration: BoxDecoration(
                            color: AppColors.primary,
                            borderRadius: BorderRadius.circular(
                              (widget.height - 8) / 2,
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: AppColors.primary
                                    .withValues(alpha: isDark ? 0.34 : 0.22),
                                blurRadius: 8,
                                offset: const Offset(0, 2),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    // Daftar label segmen
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: List.generate(count, (i) {
                        final option = widget.options[i];
                        final isSelected = i == activeIndex;
                        return Expanded(
                          child: GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: !widget.enabled
                                ? null
                                : () {
                                    if (!isSelected) {
                                      HapticFeedback.selectionClick();
                                      widget.onChanged(option.value);
                                    }
                                    widget.onCommitted?.call(option.value);
                                  },
                            child: Center(
                              child: Padding(
                                padding:
                                    const EdgeInsets.symmetric(horizontal: 8),
                                child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: Row(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      if (option.icon != null) ...[
                                        Icon(
                                          option.icon,
                                          size: 14.5,
                                          color: isSelected
                                              ? Colors.white
                                              : inactiveTextColor,
                                        ),
                                        const SizedBox(width: 5),
                                      ],
                                      Text(
                                        option.label,
                                        maxLines: 1,
                                        style: TextStyle(
                                          fontSize: widget.fontSize,
                                          fontWeight: isSelected
                                              ? FontWeight.w700
                                              : FontWeight.w600,
                                          color: isSelected
                                              ? Colors.white
                                              : inactiveTextColor,
                                          letterSpacing: -0.1,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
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
    );
  }
}
