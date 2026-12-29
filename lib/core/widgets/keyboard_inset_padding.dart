import 'package:flutter/material.dart';

/// Membungkus konten bottom sheet / modal agar hanya widget `Padding` ini yang
/// ter-rebuild saat keyboard Android/iOS naik-turun (60–120fps), sementara seluruh
/// isi form (`child`) di dalamnya TIDAK ter-rebuild berulang-ulang di setiap frame!
class KeyboardInsetPadding extends StatelessWidget {
  const KeyboardInsetPadding({
    super.key,
    required this.child,
    this.horizontal = 0,
    this.top = 0,
    this.extraBottom = 0,
    this.useSafeAreaBottomWhenClosed = false,
  });

  final Widget child;
  final double horizontal;
  final double top;
  final double extraBottom;
  final bool useSafeAreaBottomWhenClosed;

  @override
  Widget build(BuildContext context) {
    final insetBottom = MediaQuery.viewInsetsOf(context).bottom;
    final bottom = insetBottom > 0
        ? insetBottom + extraBottom
        : (useSafeAreaBottomWhenClosed
            ? MediaQuery.paddingOf(context).bottom + extraBottom
            : extraBottom);
    return Padding(
      padding: EdgeInsets.fromLTRB(horizontal, top, horizontal, bottom),
      child: child,
    );
  }
}
