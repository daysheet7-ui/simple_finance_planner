import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme/app_theme.dart';
import 'fimo_app_tour.dart';

/// Dropdown modern berbasis Modal mengambang dengan latar belakang blur halus (`BackdropFilter`).
/// Konsisten di semua form (Transaksi, Dompet, Anggaran, Tabungan, Rekening Koran, Tema)
/// dan terintegrasi otomatis dengan `FimoTourPopupGate` saat App Tour berjalan.
class FimoDropdownField<T> extends StatefulWidget {
  const FimoDropdownField({
    super.key,
    required this.items,
    required this.onChanged,
    this.value,
    this.initialValue,
    this.decoration = const InputDecoration(),
    this.validator,
    this.hint,
    this.isExpanded = true,
  });

  final List<DropdownMenuItem<T>> items;
  final ValueChanged<T?>? onChanged;
  final T? value;
  final T? initialValue;
  final InputDecoration decoration;
  final FormFieldValidator<T>? validator;
  final Widget? hint;
  final bool isExpanded;

  @override
  State<FimoDropdownField<T>> createState() => _FimoDropdownFieldState<T>();
}

class _FimoDropdownFieldState<T> extends State<FimoDropdownField<T>> {
  static final ImageFilter _modalBlurFilter = ImageFilter.blur(
    sigmaX: 3.5,
    sigmaY: 3.5,
  );
  static final Animatable<double> _fadeTween = CurveTween(
    curve: Curves.easeOutCubic,
  );
  static final Animatable<double> _scaleTween = Tween<double>(
    begin: 0.95,
    end: 1.0,
  ).chain(CurveTween(curve: Curves.easeOutCubic));
  final ScrollController _menuScrollCtrl = ScrollController();
  bool _isOpen = false;
  late T? _currentValue;

  @override
  void initState() {
    super.initState();
    _currentValue = widget.value ?? widget.initialValue;
  }

  @override
  void didUpdateWidget(covariant FimoDropdownField<T> oldWidget) {
    super.didUpdateWidget(oldWidget);
    final incoming = widget.value ?? widget.initialValue;
    if (incoming != (oldWidget.value ?? oldWidget.initialValue)) {
      _currentValue = incoming;
    } else if (_currentValue != null &&
        !widget.items.any((it) => it.value == _currentValue)) {
      _currentValue = incoming;
    }
  }

  @override
  void dispose() {
    _menuScrollCtrl.dispose();
    super.dispose();
  }

  String _resolveModalTitle() {
    final label = widget.decoration.labelText?.trim();
    if (label != null && label.isNotEmpty) return label;
    final hint = widget.decoration.hintText?.trim();
    if (hint != null && hint.isNotEmpty) return hint;
    return 'Pilih Opsi';
  }

  Future<void> _openModalPicker(FormFieldState<T> fieldState) async {
    if (widget.onChanged == null || widget.items.isEmpty || _isOpen) return;
    FocusScope.of(context).unfocus();
    HapticFeedback.selectionClick();

    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final selectedVal = fieldState.value;
    final modalTitle = _resolveModalTitle();
    final prefixIcon = widget.decoration.prefixIcon;

    setState(() => _isOpen = true);
    FimoTourPopupGate.pushBlockingPopup();

    final scrimColor = Colors.black.withValues(alpha: isDark ? 0.50 : 0.28);

    DropdownMenuItem<T>? pickedItem;
    try {
      pickedItem = await showGeneralDialog<DropdownMenuItem<T>>(
        context: context,
        useRootNavigator: true,
        barrierDismissible: true,
        barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
        // Barrier transparan statis agar ModalBarrier TIDAK memudarkan alpha setiap frame
        // di belakang BackdropFilter -> GPU cukup melakukan blur 1x lalu di-cache!
        barrierColor: Colors.transparent,
        transitionDuration: const Duration(milliseconds: 145),
        pageBuilder: (dialogCtx, _, _) {
          final screenSize = MediaQuery.sizeOf(dialogCtx);
          final maxDialogHeight = (screenSize.height * 0.58).clamp(220.0, 460.0);
          final maxListHeight = (maxDialogHeight - 76.0).clamp(140.0, 384.0);
          final listHeight =
              (widget.items.length * 62.0 + 20.0).clamp(64.0, maxListHeight);

          return SafeArea(
            child: Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 20,
                  vertical: 24,
                ),
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    maxWidth: 390,
                    maxHeight: maxDialogHeight,
                  ),
                  child: RepaintBoundary(
                    child: Material(
                      key: const Key('fimo_dropdown_modal'),
                      color: isDark ? AppColors.darkSurface : Colors.white,
                      elevation: 8,
                      shadowColor: Colors.black.withValues(
                        alpha: isDark ? 0.48 : 0.18,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(24),
                        side: BorderSide(
                          color: isDark
                              ? AppColors.darkBorder
                              : theme.colorScheme.primary
                                  .withValues(alpha: 0.18),
                          width: 1.1,
                        ),
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          // Header Modal Pilihan
                          Padding(
                            padding: const EdgeInsets.fromLTRB(18, 15, 12, 13),
                            child: Row(
                              children: [
                                Container(
                                  width: 34,
                                  height: 34,
                                  decoration: BoxDecoration(
                                    color: theme.colorScheme.primary.withValues(
                                      alpha: isDark ? 0.20 : 0.11,
                                    ),
                                    borderRadius: BorderRadius.circular(11),
                                  ),
                                  alignment: Alignment.center,
                                  child: prefixIcon != null
                                      ? IconTheme(
                                          data: IconThemeData(
                                            size: 18,
                                            color: theme.colorScheme.primary,
                                          ),
                                          child: prefixIcon,
                                        )
                                      : Icon(
                                          Icons.tune_rounded,
                                          size: 18,
                                          color: theme.colorScheme.primary,
                                        ),
                                ),
                                const SizedBox(width: 11),
                                Expanded(
                                  child: Text(
                                    modalTitle,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: theme.textTheme.titleSmall?.copyWith(
                                      fontSize: 15,
                                      fontWeight: FontWeight.w800,
                                      letterSpacing: -0.2,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 6),
                                IconButton(
                                  key: const Key('fimo_dropdown_modal_close'),
                                  visualDensity: VisualDensity.compact,
                                  style: IconButton.styleFrom(
                                    backgroundColor: isDark
                                        ? Colors.white.withValues(alpha: 0.08)
                                        : Colors.black.withValues(alpha: 0.05),
                                  ),
                                  icon: Icon(
                                    Icons.close_rounded,
                                    size: 18,
                                    color: theme.colorScheme.onSurfaceVariant,
                                  ),
                                  onPressed: () => Navigator.of(dialogCtx).pop(),
                                ),
                              ],
                            ),
                          ),
                          Divider(
                            height: 1,
                            thickness: 0.8,
                            color: theme.dividerColor.withValues(alpha: 0.65),
                          ),
                          // Daftar Opsi Scrollable (Flexible agar aman walau header membesar di font scale tinggi)
                          Flexible(
                            child: SizedBox(
                              height: listHeight,
                              child: Scrollbar(
                              controller: _menuScrollCtrl,
                              thumbVisibility: widget.items.length > 5,
                              radius: const Radius.circular(8),
                              thickness: 3.5,
                              child: ListView.separated(
                                controller: _menuScrollCtrl,
                                primary: false,
                                padding:
                                    const EdgeInsets.fromLTRB(10, 8, 10, 10),
                                itemCount: widget.items.length,
                                separatorBuilder: (_, _) =>
                                    const SizedBox(height: 4),
                                itemBuilder: (itemCtx, index) {
                                  final item = widget.items[index];
                                  final isSelected = item.value == selectedVal;
                                  final enabled = item.enabled;
                                  return Material(
                                    color: isSelected
                                        ? theme.colorScheme.primary.withValues(
                                            alpha: isDark ? 0.22 : 0.11,
                                          )
                                        : Colors.transparent,
                                    borderRadius: BorderRadius.circular(14),
                                    clipBehavior: Clip.antiAlias,
                                    child: InkWell(
                                      onTap: !enabled
                                          ? null
                                          : () {
                                              HapticFeedback.selectionClick();
                                              Navigator.of(dialogCtx).pop(item);
                                            },
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 14,
                                          vertical: 12.5,
                                        ),
                                        decoration: BoxDecoration(
                                          borderRadius:
                                              BorderRadius.circular(14),
                                          border: isSelected
                                              ? Border.all(
                                                  color: theme
                                                      .colorScheme.primary
                                                      .withValues(
                                                    alpha:
                                                        isDark ? 0.45 : 0.28,
                                                  ),
                                                  width: 1,
                                                )
                                              : null,
                                        ),
                                        child: Row(
                                          children: [
                                            Expanded(
                                              child: DefaultTextStyle.merge(
                                                maxLines: 2,
                                                overflow: TextOverflow.ellipsis,
                                                style: theme
                                                    .textTheme.bodyMedium
                                                    ?.copyWith(
                                                  fontSize: 13.8,
                                                  fontWeight: isSelected
                                                      ? FontWeight.w700
                                                      : FontWeight.w500,
                                                  color: !enabled
                                                      ? theme.disabledColor
                                                      : (isSelected
                                                          ? theme.colorScheme
                                                              .primary
                                                          : theme.colorScheme
                                                              .onSurface),
                                                ),
                                                child: item.child,
                                              ),
                                            ),
                                            if (isSelected) ...[
                                              const SizedBox(width: 10),
                                              Icon(
                                                Icons.check_circle_rounded,
                                                size: 19,
                                                color:
                                                    theme.colorScheme.primary,
                                              ),
                                            ],
                                          ],
                                        ),
                                      ),
                                    ),
                                  );
                                },
                              ),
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
          );
        },
        transitionBuilder: (ctx, animation, secondaryAnimation, child) {
          // BackdropFilter dipasang sejak frame 0 dengan latar statis & tanpa Animatable di belakangnya,
          // sehingga GPU mem-blur 1x (tanpa spike tengah animasi & tanpa blur ulang saat scroll opsi!).
          return Stack(
            children: [
              Positioned.fill(
                child: IgnorePointer(
                  child: RepaintBoundary(
                    child: BackdropFilter(
                      key: const Key('fimo_dropdown_blur_backdrop'),
                      filter: _modalBlurFilter,
                      child: ColoredBox(color: scrimColor),
                    ),
                  ),
                ),
              ),
              FadeTransition(
                opacity: animation.drive(_fadeTween),
                child: ScaleTransition(
                  scale: animation.drive(_scaleTween),
                  child: child,
                ),
              ),
            ],
          );
        },
      );
    } finally {
      FimoTourPopupGate.popBlockingPopup();
      if (mounted) {
        setState(() => _isOpen = false);
      } else {
        _isOpen = false;
      }
    }

    if (pickedItem != null && mounted) {
      setState(() => _currentValue = pickedItem!.value);
      fieldState.didChange(pickedItem.value);
      pickedItem.onTap?.call();
      widget.onChanged?.call(pickedItem.value);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final effectiveValue = widget.value ?? _currentValue;

    return FormField<T>(
      initialValue: effectiveValue,
      validator: widget.validator,
      builder: (fieldState) {
        if (fieldState.value != effectiveValue) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted && fieldState.value != effectiveValue) {
              fieldState.didChange(effectiveValue);
            }
          });
        }

        DropdownMenuItem<T>? selectedItem;
        for (final item in widget.items) {
          if (item.value == effectiveValue) {
            selectedItem = item;
            break;
          }
        }

        final isEmpty = selectedItem == null;
        final effectiveDecoration = widget.decoration.copyWith(
          errorText: fieldState.errorText ?? widget.decoration.errorText,
          suffixIcon: widget.decoration.suffixIcon ??
              AnimatedRotation(
                turns: _isOpen ? 0.5 : 0.0,
                duration: const Duration(milliseconds: 160),
                child: Icon(
                  Icons.keyboard_arrow_down_rounded,
                  color: _isOpen
                      ? theme.colorScheme.primary
                      : theme.colorScheme.onSurfaceVariant,
                ),
              ),
        );

        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => _openModalPicker(fieldState),
          child: InputDecorator(
            decoration: effectiveDecoration,
            isFocused: _isOpen,
            isEmpty: isEmpty && widget.hint == null,
            child: DefaultTextStyle.merge(
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodyMedium?.copyWith(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: isEmpty
                    ? theme.colorScheme.onSurfaceVariant
                    : theme.colorScheme.onSurface,
              ),
              child: isEmpty
                  ? (widget.hint ?? const SizedBox.shrink())
                  : selectedItem.child,
            ),
          ),
        );
      },
    );
  }
}
