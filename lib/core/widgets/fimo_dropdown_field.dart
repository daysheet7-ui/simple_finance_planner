import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import 'fimo_app_tour.dart';

/// Dropdown modern yang selalu terbuka rapi tepat di bawah (atau atas bila mentok)
/// field aslinya dengan lebar identik — tidak pernah meluber/menutupi seluruh layar.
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
  final LayerLink _layerLink = LayerLink();
  final GlobalKey _fieldKey = GlobalKey();
  final ScrollController _menuScrollCtrl = ScrollController();
  OverlayEntry? _overlayEntry;
  bool _isOpen = false;
  bool _reportedPopup = false;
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
    _removeOverlay(notify: false);
    _menuScrollCtrl.dispose();
    super.dispose();
  }

  void _removeOverlay({bool notify = true}) {
    _overlayEntry?.remove();
    _overlayEntry = null;
    if (_reportedPopup) {
      _reportedPopup = false;
      FimoTourPopupGate.popBlockingPopup();
    }
    if (notify && mounted && _isOpen) {
      setState(() => _isOpen = false);
    } else {
      _isOpen = false;
    }
  }

  void _toggleMenu(FormFieldState<T> fieldState) {
    if (widget.onChanged == null || widget.items.isEmpty) return;
    if (_isOpen) {
      _removeOverlay();
      return;
    }
    FocusScope.of(context).unfocus();

    final renderBox =
        _fieldKey.currentContext?.findRenderObject() as RenderBox?;
    if (renderBox == null || !renderBox.hasSize) return;

    final overlay = Overlay.of(context, rootOverlay: true);
    final overlayBox = overlay.context.findRenderObject() as RenderBox?;
    final fieldSize = renderBox.size;
    final fieldOffset = overlayBox != null && overlayBox.hasSize
        ? renderBox.localToGlobal(Offset.zero, ancestor: overlayBox)
        : renderBox.localToGlobal(Offset.zero);
    final media = MediaQuery.of(context);
    final screenHeight = overlayBox != null && overlayBox.hasSize
        ? overlayBox.size.height
        : media.size.height;
    final bottomSafe = media.viewInsets.bottom + media.padding.bottom + 18;
    final topSafe = media.padding.top + 14;

    const gap = 6.0;
    // Batasi tinggi maksimal (~3.5 - 4 baris) agar selalu rapi & bisa di-scroll
    const maxMenuHeight = 178.0;
    final spaceBelow =
        screenHeight - bottomSafe - (fieldOffset.dy + fieldSize.height + gap);
    final spaceAbove = fieldOffset.dy - topSafe - gap;
    final openUpwards = spaceBelow < 130 && spaceAbove > spaceBelow;
    final allowedHeight = (openUpwards ? spaceAbove : spaceBelow)
        .clamp(96.0, maxMenuHeight)
        .toDouble();

    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final selectedVal = fieldState.value;

    _overlayEntry = OverlayEntry(
      builder: (overlayCtx) {
        return Stack(
          children: [
            // Backdrop transparan penuh hanya untuk menutup menu saat tap luar
            Positioned.fill(
              child: GestureDetector(
                behavior: HitTestBehavior.translucent,
                onTap: _removeOverlay,
              ),
            ),
            CompositedTransformFollower(
              link: _layerLink,
              showWhenUnlinked: false,
              targetAnchor:
                  openUpwards ? Alignment.topLeft : Alignment.bottomLeft,
              followerAnchor:
                  openUpwards ? Alignment.bottomLeft : Alignment.topLeft,
              offset: Offset(0, openUpwards ? -gap : gap),
              child: SizedBox(
                width: fieldSize.width,
                child: Material(
                  color: Colors.transparent,
                  child: Container(
                    constraints: BoxConstraints(maxHeight: allowedHeight),
                    decoration: BoxDecoration(
                      color: isDark ? AppColors.darkSurfaceElevated : Colors.white,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: isDark
                            ? AppColors.darkBorder
                            : theme.colorScheme.primary.withValues(alpha: 0.22),
                        width: 1.1,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black
                              .withValues(alpha: isDark ? 0.42 : 0.12),
                          blurRadius: 18,
                          offset: const Offset(0, 6),
                        ),
                      ],
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: Scrollbar(
                      controller: _menuScrollCtrl,
                      thumbVisibility: widget.items.length > 4,
                      radius: const Radius.circular(8),
                      thickness: 3.5,
                      child: ListView.separated(
                        controller: _menuScrollCtrl,
                        primary: false,
                        physics: const ClampingScrollPhysics(),
                        padding: const EdgeInsets.symmetric(vertical: 6),
                        shrinkWrap: true,
                        itemCount: widget.items.length,
                      separatorBuilder: (_, _) => Divider(
                        height: 1,
                        thickness: 0.6,
                        indent: 12,
                        endIndent: 12,
                        color: theme.dividerColor.withValues(alpha: 0.45),
                      ),
                      itemBuilder: (itemCtx, index) {
                        final item = widget.items[index];
                        final isSelected = item.value == selectedVal;
                        final enabled = item.enabled;
                        return InkWell(
                          splashColor: Colors.transparent,
                          highlightColor: theme.colorScheme.primary
                              .withValues(alpha: 0.08),
                          onTap: !enabled
                              ? null
                              : () {
                                  _removeOverlay();
                                  setState(() => _currentValue = item.value);
                                  fieldState.didChange(item.value);
                                  item.onTap?.call();
                                  widget.onChanged?.call(item.value);
                                },
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 11,
                            ),
                            color: isSelected
                                ? theme.colorScheme.primary
                                    .withValues(alpha: isDark ? 0.2 : 0.1)
                                : Colors.transparent,
                            child: Row(
                              children: [
                                Expanded(
                                  child: DefaultTextStyle.merge(
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: theme.textTheme.bodyMedium?.copyWith(
                                      fontSize: 13.5,
                                      fontWeight: isSelected
                                          ? FontWeight.w700
                                          : FontWeight.w500,
                                      color: !enabled
                                          ? theme.disabledColor
                                          : (isSelected
                                              ? theme.colorScheme.primary
                                              : theme.colorScheme.onSurface),
                                    ),
                                    child: item.child,
                                  ),
                                ),
                                if (isSelected) ...[
                                  const SizedBox(width: 8),
                                  Icon(
                                    Icons.check_rounded,
                                    size: 17,
                                    color: theme.colorScheme.primary,
                                  ),
                                ],
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );

    overlay.insert(_overlayEntry!);
    if (!_reportedPopup) {
      _reportedPopup = true;
      FimoTourPopupGate.pushBlockingPopup();
    }
    setState(() => _isOpen = true);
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

        return CompositedTransformTarget(
          link: _layerLink,
          child: GestureDetector(
            key: _fieldKey,
            behavior: HitTestBehavior.opaque,
            onTap: () => _toggleMenu(fieldState),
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
                child: selectedItem?.child ??
                    widget.hint ??
                    const SizedBox.shrink(),
              ),
            ),
          ),
        );
      },
    );
  }
}
