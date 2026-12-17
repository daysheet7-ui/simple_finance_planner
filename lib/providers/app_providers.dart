import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/l10n/app_strings.dart';
import '../core/performance/device_performance.dart';
import '../data/database/app_database.dart';
import '../data/models/finance_models.dart';
import '../data/repositories/finance_repository.dart';
import '../services/receipt_ai_service.dart';
import '../services/update_service.dart';

/// Instance SQLite database Drift. Bisa di-invalidate saat Restore DB.
final databaseProvider = Provider<AppDatabase>((ref) {
  final db = AppDatabase();
  ref.onDispose(() {
    db.close();
  });
  return db;
});

final financeRepositoryProvider = Provider<FinanceRepository>((ref) {
  final db = ref.watch(databaseProvider);
  return FinanceRepository(db);
});

/// Counter revisi data lokal: naik setiap kali ada create/update/delete/restore
/// agar seluruh provider reaktif otomatis memperbarui saldo, chart, & budget.
final dataRevisionProvider = StateProvider<int>((ref) => 0);

/// Pesan loading global (tampil dengan animasi logo `fimo` gede-kecil saat proses berat berlangsung)
final globalLoadingMessageProvider = StateProvider<String?>((ref) => null);

/// Menjalankan operasi async dengan overlay loading logo `fimo` yang membesar-mengecil.
Future<T> runWithGlobalLoading<T>(
  WidgetRef ref,
  Future<T> Function() action, {
  String message = 'Memproses data...',
}) async {
  ref.read(globalLoadingMessageProvider.notifier).state = message;
  try {
    return await action();
  } finally {
    ref.read(globalLoadingMessageProvider.notifier).state = null;
  }
}

/// Mode privasi untuk menyembunyikan/menampilkan angka saldo pada kartu rekening
final hideBalancesProvider = StateProvider<bool>((ref) => false);

/// Tab aktif utama di navigation shell (0: Beranda, 1: Aktivitas, 2: Saving, 3: Budget, 4: Pengaturan)
final selectedNavIndexProvider = StateProvider<int>((ref) => 0);

/// Daftar ID rekening yang dipilih user untuk tampil di kartu "Rekening" Beranda (ala Livin' Atur Produk).
/// null = belum dikustomisasi (tampilkan semua rekening aktif).
class HomePinnedAccountsNotifier extends StateNotifier<Set<int>?> {
  HomePinnedAccountsNotifier() : super(null) {
    _load();
  }

  static const _prefKey = 'sfp_home_pinned_accounts_v1';

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getStringList(_prefKey);
    if (raw == null) return;
    state = raw.map(int.tryParse).whereType<int>().toSet();
  }

  Future<void> setPinnedIds(Set<int>? ids) async {
    state = ids;
    final prefs = await SharedPreferences.getInstance();
    if (ids == null) {
      await prefs.remove(_prefKey);
    } else {
      await prefs.setStringList(_prefKey, ids.map((e) => e.toString()).toList());
    }
  }
}

final pinnedHomeAccountIdsProvider =
    StateNotifierProvider<HomePinnedAccountsNotifier, Set<int>?>((ref) {
  return HomePinnedAccountsNotifier();
});

void notifyDataChanged(WidgetRef ref) {
  ref.read(dataRevisionProvider.notifier).state++;
}

/// Theme Mode (Terang / Gelap) tersimpan di SharedPreferences
class ThemeModeNotifier extends StateNotifier<ThemeMode> {
  ThemeModeNotifier() : super(ThemeMode.light) {
    _load();
  }

  static const _prefKey = 'sfp_theme_mode';

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    final value = prefs.getString(_prefKey);
    if (value == 'dark') {
      state = ThemeMode.dark;
    } else {
      state = ThemeMode.light;
    }
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    final normalized =
        mode == ThemeMode.dark ? ThemeMode.dark : ThemeMode.light;
    state = normalized;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_prefKey, normalized.name);
  }
}

final themeModeProvider =
    StateNotifierProvider<ThemeModeNotifier, ThemeMode>((ref) {
  return ThemeModeNotifier();
});

/// Pilihan Bahasa Aplikasi (Indonesia / English) tersimpan di SharedPreferences
class AppLanguageNotifier extends StateNotifier<AppLanguage> {
  AppLanguageNotifier() : super(AppLanguage.id) {
    _load();
  }

  static const _prefKey = 'fimo_app_language_v1';

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    final value = prefs.getString(_prefKey);
    if (value == AppLanguage.en.name) {
      state = AppLanguage.en;
    } else {
      state = AppLanguage.id;
    }
  }

  Future<void> setLanguage(AppLanguage lang) async {
    state = lang;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_prefKey, lang.name);
  }
}

final appLanguageProvider =
    StateNotifierProvider<AppLanguageNotifier, AppLanguage>((ref) {
  return AppLanguageNotifier();
});

final appStringsProvider = Provider<AppStrings>((ref) {
  return AppStrings(ref.watch(appLanguageProvider));
});

/// Mode performa & render adaptif (Auto / Hemat / Tinggi) tersimpan di SharedPreferences
class PerformanceModeNotifier extends StateNotifier<AppPerformanceMode> {
  PerformanceModeNotifier() : super(AppPerformanceMode.auto) {
    _load();
  }

  static const _prefKey = 'sfp_performance_mode_v1';

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    final value = prefs.getString(_prefKey);
    if (value == AppPerformanceMode.low.name) {
      state = AppPerformanceMode.low;
    } else if (value == AppPerformanceMode.high.name) {
      state = AppPerformanceMode.high;
    } else {
      state = AppPerformanceMode.auto;
    }
  }

  Future<void> setMode(AppPerformanceMode mode) async {
    state = mode;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_prefKey, mode.name);
  }
}

final performanceModeProvider =
    StateNotifierProvider<PerformanceModeNotifier, AppPerformanceMode>((ref) {
  return PerformanceModeNotifier();
});

final autoDetectedLowEndProvider = FutureProvider<bool>((ref) async {
  return DevicePerformanceDetector.detectIsLowEndDevice();
});

/// Menghasilkan true jika perangkat harus memakai jalur rendering ringan (anti-lag).
final effectiveLowEndModeProvider = Provider<bool>((ref) {
  final mode = ref.watch(performanceModeProvider);
  switch (mode) {
    case AppPerformanceMode.low:
      return true;
    case AppPerformanceMode.high:
      return false;
    case AppPerformanceMode.auto:
      return ref.watch(autoDetectedLowEndProvider).valueOrNull ?? false;
  }
});

/// Pilihan mesin Scan Struk (Bawaan Offline vs AI Vision Gemini) tersimpan di SharedPreferences
class ReceiptScanEngineNotifier extends StateNotifier<ReceiptScanEngine> {
  ReceiptScanEngineNotifier() : super(ReceiptScanEngine.offline) {
    _load();
  }

  static const _prefKey = 'sfp_receipt_scan_engine_v1';

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_prefKey);
    if (raw == ReceiptScanEngine.aiVision.name) {
      state = ReceiptScanEngine.aiVision;
    } else {
      state = ReceiptScanEngine.offline;
    }
  }

  Future<void> setEngine(ReceiptScanEngine engine) async {
    state = engine;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_prefKey, engine.name);
  }
}

final receiptScanEngineProvider =
    StateNotifierProvider<ReceiptScanEngineNotifier, ReceiptScanEngine>((ref) {
  return ReceiptScanEngineNotifier();
});

/// API Key Gemini opsional milik user (Google AI Studio gratis) tersimpan lokal di SharedPreferences
class GeminiApiKeyNotifier extends StateNotifier<String> {
  GeminiApiKeyNotifier() : super('') {
    _load();
  }

  static const _prefKey = 'sfp_gemini_api_key_v1';

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    state = prefs.getString(_prefKey) ?? '';
  }

  Future<void> setApiKey(String key) async {
    final cleaned = key.trim();
    state = cleaned;
    final prefs = await SharedPreferences.getInstance();
    if (cleaned.isEmpty) {
      await prefs.remove(_prefKey);
    } else {
      await prefs.setString(_prefKey, cleaned);
    }
  }
}

final geminiApiKeyProvider =
    StateNotifierProvider<GeminiApiKeyNotifier, String>((ref) {
  return GeminiApiKeyNotifier();
});

/// Profil pengguna lokal (Nama tampilan + path foto profil PP custom) tersimpan di SharedPreferences
class UserProfile {
  const UserProfile({
    required this.displayName,
    this.avatarPath,
  });

  final String displayName;
  final String? avatarPath;
}

class UserProfileNotifier extends StateNotifier<UserProfile> {
  UserProfileNotifier()
      : super(const UserProfile(displayName: 'fimo by daysheet')) {
    _load();
  }

  static const _namePrefKey = 'sfp_user_display_name_v1';
  static const _avatarPrefKey = 'sfp_user_avatar_path_v1';

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    final savedName = prefs.getString(_namePrefKey);
    final savedAvatar = prefs.getString(_avatarPrefKey);
    state = UserProfile(
      displayName: (savedName != null && savedName.trim().isNotEmpty)
          ? savedName.trim()
          : 'fimo by daysheet',
      avatarPath: (savedAvatar != null && savedAvatar.trim().isNotEmpty)
          ? savedAvatar.trim()
          : null,
    );
  }

  Future<void> updateProfile({
    required String displayName,
    String? avatarPath,
    bool clearAvatar = false,
  }) async {
    final cleanName = displayName.trim().isEmpty
        ? 'fimo by daysheet'
        : displayName.trim();
    final nextAvatar = clearAvatar
        ? null
        : (avatarPath != null && avatarPath.trim().isNotEmpty
            ? avatarPath.trim()
            : state.avatarPath);

    state = UserProfile(displayName: cleanName, avatarPath: nextAvatar);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_namePrefKey, cleanName);
    if (nextAvatar == null) {
      await prefs.remove(_avatarPrefKey);
    } else {
      await prefs.setString(_avatarPrefKey, nextAvatar);
    }
  }
}

final userProfileProvider =
    StateNotifierProvider<UserProfileNotifier, UserProfile>((ref) {
  return UserProfileNotifier();
});

/// Status apakah user sudah menyelesaikan onboarding awal pasca-install pertama kali.
/// Tersimpan permanen di SharedPreferences agar hanya tampil 1x saat baru install.
class OnboardingCompletedNotifier extends StateNotifier<bool> {
  OnboardingCompletedNotifier({bool initialCompleted = false})
      : super(initialCompleted);

  static const prefKey = 'fimo_onboarding_completed_v1';

  Future<void> markCompleted() async {
    state = true;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(prefKey, true);
  }
}

final onboardingCompletedProvider =
    StateNotifierProvider<OnboardingCompletedNotifier, bool>((ref) {
  return OnboardingCompletedNotifier();
});

// =============================================================================
// DASHBOARD & BUDGET FILTER STATE
// =============================================================================

final dashboardFilterProvider = StateProvider<DashboardFilter>((ref) {
  return DashboardFilter.initial();
});

class BudgetPeriodSelection {
  const BudgetPeriodSelection({
    required this.periodType,
    required this.year,
    required this.month,
  });

  factory BudgetPeriodSelection.initial() {
    final now = DateTime.now();
    return BudgetPeriodSelection(
      periodType: 'monthly',
      year: now.year,
      month: now.month,
    );
  }

  final String periodType; // 'monthly' | 'yearly'
  final int year;
  final int month;

  BudgetPeriodSelection copyWith({
    String? periodType,
    int? year,
    int? month,
  }) {
    return BudgetPeriodSelection(
      periodType: periodType ?? this.periodType,
      year: year ?? this.year,
      month: month ?? this.month,
    );
  }
}

final budgetPeriodSelectionProvider =
    StateProvider<BudgetPeriodSelection>((ref) {
  return BudgetPeriodSelection.initial();
});

// =============================================================================
// REACTIVE DATA PROVIDERS
// =============================================================================

final paymentMethodsProvider = FutureProvider<List<PaymentMethod>>((ref) async {
  ref.watch(dataRevisionProvider);
  return ref.watch(financeRepositoryProvider).getPaymentMethods();
});

final paymentMethodBalancesProvider =
    FutureProvider<List<PaymentMethodBalanceSummary>>((ref) async {
  ref.watch(dataRevisionProvider);
  return ref.watch(financeRepositoryProvider).getPaymentMethodBalances();
});

final incomeCategoriesProvider = FutureProvider<List<Category>>((ref) async {
  ref.watch(dataRevisionProvider);
  return ref.watch(financeRepositoryProvider).getCategories(type: 'income');
});

final needsCategoriesProvider = FutureProvider<List<Category>>((ref) async {
  ref.watch(dataRevisionProvider);
  return ref
      .watch(financeRepositoryProvider)
      .getCategories(type: 'expense', expenseSubType: 'needs');
});

final wantsCategoriesProvider = FutureProvider<List<Category>>((ref) async {
  ref.watch(dataRevisionProvider);
  return ref
      .watch(financeRepositoryProvider)
      .getCategories(type: 'expense', expenseSubType: 'wants');
});

final allExpenseCategoriesProvider =
    FutureProvider<List<Category>>((ref) async {
  ref.watch(dataRevisionProvider);
  return ref.watch(financeRepositoryProvider).getCategories(type: 'expense');
});

final savingGoalsProvider = FutureProvider<List<SavingGoal>>((ref) async {
  ref.watch(dataRevisionProvider);
  return ref.watch(financeRepositoryProvider).getSavingGoals();
});

final savingGoalSummariesProvider =
    FutureProvider<List<SavingGoalSummary>>((ref) async {
  ref.watch(dataRevisionProvider);
  return ref.watch(financeRepositoryProvider).getSavingGoalSummaries();
});

final realtimeSavingsByMethodProvider =
    FutureProvider<List<PaymentMethodSavingInfoRow>>((ref) async {
  ref.watch(dataRevisionProvider);
  return ref
      .watch(financeRepositoryProvider)
      .getRealtimeSavingsByPaymentMethod();
});

final dashboardSummaryProvider = FutureProvider<DashboardSummary>((ref) async {
  ref.watch(dataRevisionProvider);
  final filter = ref.watch(dashboardFilterProvider);
  return ref
      .watch(financeRepositoryProvider)
      .getDashboardSummary(filter, recentLimit: 10);
});

final budgetSummaryProvider = FutureProvider<BudgetPeriodSummary>((ref) async {
  ref.watch(dataRevisionProvider);
  final period = ref.watch(budgetPeriodSelectionProvider);
  return ref.watch(financeRepositoryProvider).getBudgetPeriodSummary(
        periodType: 'monthly',
        year: period.year,
        month: period.month,
      );
});

final allIncomeTransactionsProvider =
    FutureProvider<List<TransactionViewItem>>((ref) async {
  ref.watch(dataRevisionProvider);
  return ref
      .watch(financeRepositoryProvider)
      .getTransactionViewItems(type: 'income');
});

final allExpenseTransactionsProvider =
    FutureProvider<List<TransactionViewItem>>((ref) async {
  ref.watch(dataRevisionProvider);
  return ref
      .watch(financeRepositoryProvider)
      .getTransactionViewItems(type: 'expense');
});

final allSavingEntriesProvider =
    FutureProvider<List<SavingEntryViewItem>>((ref) async {
  ref.watch(dataRevisionProvider);
  return ref.watch(financeRepositoryProvider).getSavingEntryViewItems();
});

final updateCheckProvider = FutureProvider<AppUpdateInfo?>((ref) async {
  return UpdateService.checkForUpdate();
});
