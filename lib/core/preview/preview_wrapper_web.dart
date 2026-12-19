import 'package:device_preview/device_preview.dart';
import 'package:flutter/widgets.dart';

Widget wrapWithWebPreview(Widget child) {
  return DevicePreview(
    enabled: true,
    defaultDevice: Devices.android.samsungGalaxyS20,
    builder: (_) => child,
  );
}

Widget applyWebPreviewAppBuilder(BuildContext context, Widget child) {
  return DevicePreview.appBuilder(context, child);
}
