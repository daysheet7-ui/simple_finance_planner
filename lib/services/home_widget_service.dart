import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform, kIsWeb;
import 'package:flutter/services.dart';

import '../core/utils/formatters.dart';
import '../data/models/finance_models.dart';
import '../data/repositories/finance_repository.dart';

/// Sinkronisasi snapshot saldo & ringkasan bulan berjalan ke Android Home Screen Widgets
/// (`2×2 Saldo & Catat Cepat` dan `4×2 Ringkasan Keuangan`) serta penerima aksi cepat
/// ketika pengguna mengetuk tombol `+ Masuk`, `- Keluar`, atau `Tabungan` dari layar utama HP.
class HomeWidgetService {
  HomeWidgetService._();

  static const MethodChannel _channel =
      MethodChannel('com.simplefinancialplanner.app/home_widget');

  static bool get _isAndroidNative =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  /// Daftarkan listener untuk aksi widget yang masuk saat aplikasi sudah berjalan.
  static void setActionHandler(void Function(String action)? onAction) {
    if (!_isAndroidNative) return;
    if (onAction == null) {
      _channel.setMethodCallHandler(null);
      return;
    }
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'onWidgetAction') {
        final action = call.arguments?.toString().trim();
        if (action != null && action.isNotEmpty) {
          onAction(action);
        }
      }
    });
  }

  /// Ambil aksi widget yang tertunda saat aplikasi dibuka dari cold-start.
  static Future<String?> consumePendingAction() async {
    if (!_isAndroidNative) return null;
    try {
      final res =
          await _channel.invokeMethod<String>('consumePendingWidgetAction');
      final trimmed = res?.trim();
      return (trimmed == null || trimmed.isEmpty) ? null : trimmed;
    } catch (_) {
      return null;
    }
  }

  /// Hitung ringkasan terbaru dari SQLite & perbarui seluruh widget Android secara instan.
  static Future<void> syncFromRepository(
    FinanceRepository repo, {
    required bool hideBalances,
    required bool isEn,
  }) async {
    if (!_isAndroidNative) return;
    try {
      final now = DateTime.now();
      final balances = await repo.getPaymentMethodBalances();
      final totalBalance =
          balances.fold<int>(0, (sum, b) => sum + b.realBalance);
      final totalSavings =
          balances.fold<int>(0, (sum, b) => sum + b.totalSavingAllocated);

      final summary = await repo.getDashboardSummary(
        DashboardFilter(
          timeMode: DashboardTimeFilterMode.monthYear,
          selectedYear: now.year,
          selectedMonth: now.month,
          startDate: DateTime(now.year, now.month, 1),
          endDate: DateTime(now.year, now.month + 1, 0),
        ),
        recentLimit: 1,
      );

      final monthFull = Formatters.monthYear(now.year, now.month, isEn: isEn);
      final monthAbbr = Formatters.monthName(now.month, isEn: isEn);
      final periodShort =
          '${monthAbbr.length > 3 ? monthAbbr.substring(0, 3) : monthAbbr} ${now.year}';

      await _channel.invokeMethod<bool>('updateWidgetData', <String, dynamic>{
        'totalBalanceText': Formatters.rupiah(totalBalance),
        'monthIncomeText':
            '+${Formatters.compactRupiah(summary.totalIncome, isEn: isEn)}',
        'monthExpenseText':
            '-${Formatters.compactRupiah(summary.totalExpense, isEn: isEn)}',
        'totalSavingsText':
            Formatters.compactRupiah(totalSavings, isEn: isEn),
        'periodLabel': monthFull,
        'periodShort': periodShort,
        'hideBalances': hideBalances,
        'isEn': isEn,
      });
    } catch (_) {
      // Aman diabaikan pada lingkungan unit test / tanpa widget aktif
    }
  }
}
