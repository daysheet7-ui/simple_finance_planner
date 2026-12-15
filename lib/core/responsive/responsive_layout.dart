import 'package:flutter/material.dart';

enum DeviceScreenSize { compact, medium, expanded }

class ResponsiveLayout {
  ResponsiveLayout._();

  static DeviceScreenSize of(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    if (width >= 1024) return DeviceScreenSize.expanded;
    if (width >= 600) return DeviceScreenSize.medium;
    return DeviceScreenSize.compact;
  }

  static bool isTabletOrLarger(BuildContext context) =>
      MediaQuery.sizeOf(context).width >= 600;

  static bool isSmallPhone(BuildContext context) =>
      MediaQuery.sizeOf(context).width < 350;

  static double horizontalPadding(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    if (width >= 1024) return 28;
    if (width >= 600) return 20;
    if (width < 350) return 12;
    return 16;
  }

  static int gridColumns(BuildContext context, {int compact = 1, int medium = 2, int expanded = 3}) {
    switch (of(context)) {
      case DeviceScreenSize.expanded:
        return expanded;
      case DeviceScreenSize.medium:
        return medium;
      case DeviceScreenSize.compact:
        return compact;
    }
  }
}

/// Membatasi lebar maksimum konten di layar sangat lebar (tablet/desktop)
/// agar tetap nyaman dibaca dan proporsional.
class ResponsiveContentContainer extends StatelessWidget {
  const ResponsiveContentContainer({
    super.key,
    required this.child,
    this.maxWidth = 1200,
    this.padding,
  });

  final Widget child;
  final double maxWidth;
  final EdgeInsetsGeometry? padding;

  @override
  Widget build(BuildContext context) {
    final pad = padding ??
        EdgeInsets.symmetric(
          horizontal: ResponsiveLayout.horizontalPadding(context),
          vertical: 12,
        );
    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: Padding(padding: pad, child: child),
      ),
    );
  }
}

/// Pembungkus ringan per-item untuk ListView.builder / SliverList:
/// - Di layar HP (<= maxWidth), mengembalikan child langsung tanpa node ekstra.
/// - Di layar lebar (tablet/desktop), membatasi maxWidth di tengah tanpa mematikan
///   viewport culling atau RepaintBoundary per-item milik ListView.builder!
class ResponsiveSliverItem extends StatelessWidget {
  const ResponsiveSliverItem({
    super.key,
    required this.child,
    this.maxWidth = 1200,
  });

  final Widget child;
  final double maxWidth;

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.sizeOf(context).width <= maxWidth) {
      return child;
    }
    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: child,
      ),
    );
  }
}
