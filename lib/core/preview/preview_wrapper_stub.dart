import 'package:flutter/widgets.dart';

/// Pada Android/iOS/Desktop/Test, `device_preview` TIDAK diimpor sama sekali
/// sehingga Dart AOT tree-shaker memangkas seluruh kode & aset DevicePreview dari APK.
Widget wrapWithWebPreview(Widget child) => child;

Widget applyWebPreviewAppBuilder(BuildContext context, Widget child) => child;
