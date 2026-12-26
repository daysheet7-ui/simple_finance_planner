import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import '../utils/formatters.dart';

/// Helper adaptif lintas platform agar tampilan iOS tampil benar-benar native
/// bergaya Apple Finance Clean + Liquid Glass (Cupertino), sementara Android
/// tetap mempertahankan gaya Material/Emerald khas fimo tanpa perubahan.
class AppPlatform {
  AppPlatform._();

  /// True saat berjalan di iPhone/iPad asli MAUPUN saat memilih frame iPhone di DevicePreview Web.
  static bool isIosUi(BuildContext context) {
    return Theme.of(context).platform == TargetPlatform.iOS;
  }

  /// Fisika scroll memantul elastis khas iOS vs clamping halus khas Android.
  static ScrollPhysics scrollPhysics(
    BuildContext context, {
    bool alwaysScrollable = false,
  }) {
    if (isIosUi(context)) {
      return alwaysScrollable
          ? const BouncingScrollPhysics(
              parent: AlwaysScrollableScrollPhysics(),
            )
          : const BouncingScrollPhysics();
    }
    return alwaysScrollable
        ? const ClampingScrollPhysics(
            parent: AlwaysScrollableScrollPhysics(),
          )
        : const ClampingScrollPhysics();
  }

  /// Route halaman adaptif: CupertinoPageRoute (swipe-back dari tepi kiri) di iOS.
  static Route<T> pageRoute<T>(
    BuildContext context,
    WidgetBuilder builder,
  ) {
    if (isIosUi(context)) {
      return CupertinoPageRoute<T>(builder: builder);
    }
    return MaterialPageRoute<T>(builder: builder);
  }

  /// Switch adaptif: CupertinoSwitch di iOS, Switch Material di Android.
  static Widget adaptiveSwitch({
    required BuildContext context,
    required bool value,
    required ValueChanged<bool>? onChanged,
  }) {
    if (isIosUi(context)) {
      return CupertinoSwitch(
        value: value,
        activeTrackColor: AppColors.primary,
        onChanged: onChanged,
      );
    }
    return Switch(
      value: value,
      onChanged: onChanged,
    );
  }

  /// Dialog konfirmasi adaptif: CupertinoAlertDialog di iOS, AlertDialog di Android.
  static Future<bool?> showAdaptiveConfirmDialog({
    required BuildContext context,
    required String title,
    required String message,
    required String cancelLabel,
    required String confirmLabel,
    bool isDestructive = false,
  }) {
    if (isIosUi(context)) {
      return showCupertinoDialog<bool>(
        context: context,
        builder: (ctx) => CupertinoAlertDialog(
          title: Text(title),
          content: Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(message),
          ),
          actions: [
            CupertinoDialogAction(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: Text(cancelLabel),
            ),
            CupertinoDialogAction(
              isDestructiveAction: isDestructive,
              isDefaultAction: !isDestructive,
              onPressed: () => Navigator.of(ctx).pop(true),
              child: Text(confirmLabel),
            ),
          ],
        ),
      );
    }
    return showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(cancelLabel),
          ),
          FilledButton(
            style: isDestructive
                ? FilledButton.styleFrom(backgroundColor: AppColors.expense)
                : null,
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(confirmLabel),
          ),
        ],
      ),
    );
  }

  /// Pemilih tanggal adaptif: Cupertino Wheel Date Picker sheet di iOS, showDatePicker di Android.
  static Future<DateTime?> showAdaptiveDatePicker({
    required BuildContext context,
    required DateTime initialDate,
    required DateTime firstDate,
    required DateTime lastDate,
    String cancelLabel = 'Batal',
    String doneLabel = 'Selesai',
  }) async {
    if (!isIosUi(context)) {
      return showDatePicker(
        context: context,
        initialDate: initialDate,
        firstDate: firstDate,
        lastDate: lastDate,
      );
    }

    DateTime selected = initialDate;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return showCupertinoModalPopup<DateTime>(
      context: context,
      builder: (ctx) => Container(
        height: 300,
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFF1C1C1E) : Colors.white,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(22)),
        ),
        child: SafeArea(
          top: false,
          child: Column(
            children: [
              Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    CupertinoButton(
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      onPressed: () => Navigator.of(ctx).pop(),
                      child: Text(
                        cancelLabel,
                        style: TextStyle(
                          color: isDark ? Colors.white70 : Colors.black54,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    CupertinoButton(
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      onPressed: () => Navigator.of(ctx).pop(selected),
                      child: Text(
                        doneLabel,
                        style: TextStyle(
                          color: isDark
                              ? AppColors.primaryLight
                              : AppColors.primary,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const Divider(height: 1),
              Expanded(
                child: CupertinoDatePicker(
                  mode: CupertinoDatePickerMode.date,
                  initialDateTime: initialDate,
                  minimumDate: firstDate,
                  maximumDate: lastDate,
                  onDateTimeChanged: (d) => selected = d,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Pemilih Bulan & Tahun bergaya roda Cupertino (2 kolom) khusus iOS.
  static Future<({int year, int month})?> showIosMonthYearWheelPicker({
    required BuildContext context,
    required int initialYear,
    required int initialMonth,
    int minYear = 2020,
    int maxYear = 2035,
    String cancelLabel = 'Batal',
    String doneLabel = 'Pilih',
  }) async {
    int chosenMonth = initialMonth.clamp(1, 12);
    int chosenYear = initialYear.clamp(minYear, maxYear);
    final years = List<int>.generate(maxYear - minYear + 1, (i) => minYear + i);
    final monthCtrl = FixedExtentScrollController(initialItem: chosenMonth - 1);
    final yearCtrl = FixedExtentScrollController(
      initialItem: (chosenYear - minYear).clamp(0, years.length - 1),
    );
    final isDark = Theme.of(context).brightness == Brightness.dark;

    try {
      return await showCupertinoModalPopup<({int year, int month})>(
        context: context,
        builder: (ctx) => Container(
          key: const Key('ios_month_year_wheel_picker'),
          height: 300,
          decoration: BoxDecoration(
            color: isDark ? const Color(0xFF1C1C1E) : Colors.white,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(22)),
          ),
          child: SafeArea(
            top: false,
            child: Column(
              children: [
                Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      CupertinoButton(
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        onPressed: () => Navigator.of(ctx).pop(),
                        child: Text(
                          cancelLabel,
                          style: TextStyle(
                            color: isDark ? Colors.white70 : Colors.black54,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      CupertinoButton(
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        onPressed: () => Navigator.of(ctx).pop(
                          (year: chosenYear, month: chosenMonth),
                        ),
                        child: Text(
                          doneLabel,
                          style: TextStyle(
                            color: isDark
                                ? AppColors.primaryLight
                                : AppColors.primary,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const Divider(height: 1),
                Expanded(
                  child: Row(
                    children: [
                      Expanded(
                        flex: 3,
                        child: CupertinoPicker(
                          scrollController: monthCtrl,
                          itemExtent: 38,
                          onSelectedItemChanged: (idx) => chosenMonth = idx + 1,
                          children: List.generate(
                            12,
                            (i) => Center(
                              child: Text(
                                Formatters.monthName(i + 1),
                                style: TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w600,
                                  color: isDark ? Colors.white : Colors.black87,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                      Expanded(
                        flex: 2,
                        child: CupertinoPicker(
                          scrollController: yearCtrl,
                          itemExtent: 38,
                          onSelectedItemChanged: (idx) =>
                              chosenYear = years[idx],
                          children: years
                              .map(
                                (y) => Center(
                                  child: Text(
                                    '$y',
                                    style: TextStyle(
                                      fontSize: 16,
                                      fontWeight: FontWeight.w700,
                                      color: isDark
                                          ? Colors.white
                                          : Colors.black87,
                                    ),
                                  ),
                                ),
                              )
                              .toList(),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    } finally {
      monthCtrl.dispose();
      yearCtrl.dispose();
    }
  }
}
