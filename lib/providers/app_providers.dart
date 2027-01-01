import 'package:flutter/foundation.dart' show listEquals, setEquals;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/config/app_plan.dart';
import '../core/l10n/app_strings.dart';
import '../core/performance/device_performance.dart';
import '../core/theme/app_theme.dart';
import '../core/utils/formatters.dart';
import '../data/database/app_database.dart';
import '../data/models/finance_models.dart';
import '../data/repositories/finance_repository.dart';
import '../services/pro_license_service.dart';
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

/// Jenis notifikasi informasi aksi (simpan, ubah, hapus, info, gagal)
enum ActionFeedbackType { success, deleted, info, error }

/// Payload informasi aksi yang tampil ringkas & jelas setelah simpan/ubah/hapus data.
class ActionFeedback {
  const ActionFeedback({
    required this.id,
    required this.message,
    this.type = ActionFeedbackType.success,
  });

  final int id;
  final String message;
  final ActionFeedbackType type;
}

int _feedbackSeq = 0;

/// State notifikasi aksi global (dipantau oleh `MainNavigationShell` -> `FimoActionPulseToast`).
final actionFeedbackProvider = StateProvider<ActionFeedback?>((ref) => null);

/// Tampilkan notifikasi informasi aksi yang jelas di bagian atas layar tanpa memblokir interaksi.
void showActionFeedback(
  WidgetRef ref,
  String message, {
  ActionFeedbackType type = ActionFeedbackType.success,
}) {
  final clean = message.trim();
  if (clean.isEmpty) return;
  _feedbackSeq++;
  ref.read(actionFeedbackProvider.notifier).state = ActionFeedback(
    id: _feedbackSeq,
    message: clean,
    type: type,
  );
}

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

/// Tab aktif utama di navigation shell (0: Beranda, 1: Aktivitas, 2: Anggaran, 3: Profil)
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
    if (!mounted || raw == null) return;
    final parsed = raw.map(int.tryParse).whereType<int>().toSet();
    if (state != null && setEquals(state, parsed)) return;
    state = parsed;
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

/// Mengurutkan item dompet sesuai urutan kustom user (`orderIds`).
/// Dompet baru yang belum masuk `orderIds` tetap ditaruh di belakang sesuai urutan aslinya.
List<T> applyWalletOrder<T>(
  List<T> items,
  List<int> orderIds,
  int Function(T item) idOf,
) {
  if (orderIds.isEmpty || items.length <= 1) return items;
  final rankById = <int, int>{};
  for (var i = 0; i < orderIds.length; i++) {
    rankById.putIfAbsent(orderIds[i], () => i);
  }
  final indexed = items.asMap().entries.toList();
  indexed.sort((a, b) {
    final rankA = rankById[idOf(a.value)];
    final rankB = rankById[idOf(b.value)];
    if (rankA != null && rankB != null) {
      return rankA.compareTo(rankB);
    }
    if (rankA != null) return -1;
    if (rankB != null) return 1;
    return a.key.compareTo(b.key);
  });
  return indexed.map((e) => e.value).toList(growable: false);
}

/// Menentukan ID dompet default aktif:
/// - Jika user menandai bank/dompet tertentu secara eksplisit & dompetnya masih aktif, pakai itu.
/// - Jika belum ditandai (atau dompet lama dihapus), otomatis pakai dompet urutan #1.
int? resolveDefaultWalletId(List<int> orderedIds, int? explicitDefaultId) {
  if (orderedIds.isEmpty) return null;
  if (explicitDefaultId != null && orderedIds.contains(explicitDefaultId)) {
    return explicitDefaultId;
  }
  return orderedIds.first;
}

/// Menyimpan urutan dompet kustom user (hasil drag naik/turun di Kelola Dompet Keuangan).
class WalletOrderNotifier extends StateNotifier<List<int>> {
  WalletOrderNotifier() : super(const <int>[]) {
    _load();
  }

  static const String prefKey = 'fimo_wallet_order_ids_v1';
  bool _mutated = false;

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getStringList(prefKey);
    if (!mounted || _mutated || raw == null) return;
    final parsed = <int>[];
    for (final s in raw) {
      final id = int.tryParse(s);
      if (id != null && !parsed.contains(id)) parsed.add(id);
    }
    if (listEquals(state, parsed)) return;
    state = List<int>.unmodifiable(parsed);
  }

  Future<void> setOrder(List<int> ids) async {
    _mutated = true;
    final dedup = <int>[];
    for (final id in ids) {
      if (!dedup.contains(id)) dedup.add(id);
    }
    if (!listEquals(state, dedup)) {
      state = List<int>.unmodifiable(dedup);
    }
    final prefs = await SharedPreferences.getInstance();
    if (dedup.isEmpty) {
      await prefs.remove(prefKey);
    } else {
      await prefs.setStringList(
        prefKey,
        dedup.map((e) => e.toString()).toList(growable: false),
      );
    }
  }

  Future<void> reorder(
    List<int> currentVisibleIds,
    int oldIndex,
    int newIndex,
  ) async {
    if (currentVisibleIds.length < 2) return;
    if (oldIndex < 0 || oldIndex >= currentVisibleIds.length) return;
    var targetIndex = newIndex;
    if (targetIndex > oldIndex) targetIndex -= 1;
    targetIndex = targetIndex.clamp(0, currentVisibleIds.length - 1);
    if (targetIndex == oldIndex) return;
    final next = List<int>.from(currentVisibleIds);
    final moved = next.removeAt(oldIndex);
    next.insert(targetIndex, moved);
    await setOrder(next);
  }

  Future<void> moveBy(
    List<int> currentVisibleIds,
    int index,
    int delta,
  ) async {
    final target = index + delta;
    if (index < 0 ||
        index >= currentVisibleIds.length ||
        target < 0 ||
        target >= currentVisibleIds.length ||
        delta == 0) {
      return;
    }
    final next = List<int>.from(currentVisibleIds);
    final moved = next.removeAt(index);
    next.insert(target, moved);
    await setOrder(next);
  }

  Future<void> removeId(int id) async {
    if (!state.contains(id)) return;
    await setOrder(state.where((e) => e != id).toList(growable: false));
  }

  Future<void> reset() async {
    await setOrder(const <int>[]);
  }
}

final walletOrderIdsProvider =
    StateNotifierProvider<WalletOrderNotifier, List<int>>((ref) {
  return WalletOrderNotifier();
});

/// Menyimpan ID dompet/bank yang ditandai user sebagai Default Input.
/// Jika `null`, otomatis mengikuti dompet urutan #1.
class DefaultWalletNotifier extends StateNotifier<int?> {
  DefaultWalletNotifier() : super(null) {
    _load();
  }

  static const String prefKey = 'fimo_default_wallet_id_v1';
  bool _mutated = false;

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getInt(prefKey);
    if (!mounted || _mutated || saved == null || state == saved) return;
    state = saved;
  }

  Future<void> setDefaultWalletId(int? id) async {
    _mutated = true;
    if (state != id) {
      state = id;
    }
    final prefs = await SharedPreferences.getInstance();
    if (id == null) {
      await prefs.remove(prefKey);
    } else {
      await prefs.setInt(prefKey, id);
    }
  }

  Future<void> clearIfMatches(int id) async {
    if (state == id) {
      await setDefaultWalletId(null);
    }
  }

  Future<void> reset() async {
    await setDefaultWalletId(null);
  }
}

final defaultWalletIdProvider =
    StateNotifierProvider<DefaultWalletNotifier, int?>((ref) {
  return DefaultWalletNotifier();
});

/// Menandai bahwa data lokal berubah agar seluruh layar & saldo otomatis segar.
/// Bila [message] diberikan (dan [silent] = false), otomatis menampilkan notifikasi
/// informasi yang jelas (misal "Transaksi berhasil disimpan" / "Data berhasil dihapus").
void notifyDataChanged(
  WidgetRef ref, {
  String? message,
  ActionFeedbackType type = ActionFeedbackType.success,
  bool silent = false,
}) {
  ref.read(dataRevisionProvider.notifier).state++;
  if (!silent && message != null && message.trim().isNotEmpty) {
    showActionFeedback(ref, message, type: type);
  }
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
    final next = value == 'dark' ? ThemeMode.dark : ThemeMode.light;
    if (!mounted || state == next) return;
    state = next;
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

/// Palet Tema Warna Aplikasi (Ocean Mint / Neon Wave) tersimpan di SharedPreferences
class AppThemePaletteNotifier extends StateNotifier<AppThemePalette> {
  AppThemePaletteNotifier() : super(AppThemePalette.oceanMint) {
    _load();
  }

  static const _prefKey = 'fimo_theme_palette_v1';

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    final value = prefs.getString(_prefKey);
    final next = value == AppThemePalette.neonWave.name
        ? AppThemePalette.neonWave
        : AppThemePalette.oceanMint;
    AppColors.setPalette(next);
    if (!mounted || state == next) return;
    state = next;
  }

  Future<void> setPalette(AppThemePalette palette) async {
    AppColors.setPalette(palette);
    state = palette;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_prefKey, palette.name);
  }
}

final appThemePaletteProvider =
    StateNotifierProvider<AppThemePaletteNotifier, AppThemePalette>((ref) {
  return AppThemePaletteNotifier();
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
    final next =
        value == AppLanguage.en.name ? AppLanguage.en : AppLanguage.id;
    Formatters.setEnglish(next == AppLanguage.en);
    if (!mounted || state == next) return;
    state = next;
  }

  Future<void> setLanguage(AppLanguage lang) async {
    Formatters.setEnglish(lang == AppLanguage.en);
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
  final lang = ref.watch(appLanguageProvider);
  Formatters.setEnglish(lang == AppLanguage.en);
  return AppStrings(lang);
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
    final next = value == AppPerformanceMode.low.name
        ? AppPerformanceMode.low
        : (value == AppPerformanceMode.high.name
            ? AppPerformanceMode.high
            : AppPerformanceMode.auto);
    if (!mounted || state == next) return;
    state = next;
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

/// Posisi ketinggian menubar bawah dalam satuan dp (0 = mentok bawah layar, maks 72 dp).
/// Default 16 dp (rapi di atas gestur layar penuh) dan bisa ditarik bebas oleh user.
class NavBarBottomOffsetNotifier extends StateNotifier<double> {
  NavBarBottomOffsetNotifier() : super(defaultOffset) {
    _load();
  }

  static const double minOffset = 0.0;
  static const double defaultOffset = 16.0;
  static const double maxOffset = 72.0;

  static const _prefKeyV2 = 'sfp_nav_bar_offset_v2';
  static const _legacyPrefKeyV1 = 'sfp_nav_bar_position_v1';

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    final savedV2 = prefs.getDouble(_prefKeyV2);
    if (savedV2 != null) {
      state = savedV2.clamp(minOffset, maxOffset);
      return;
    }
    final legacyV1 = prefs.getString(_legacyPrefKeyV1);
    if (legacyV1 == 'low') {
      state = 0.0;
    } else if (legacyV1 == 'high') {
      state = 24.0;
    } else {
      state = defaultOffset;
    }
  }

  /// Update posisi real-time 120Hz saat user sedang menarik menubar atas-bawah (tanpa tulis disk tiap frame).
  void setPreviewOffset(double offset) {
    final clamped = offset.clamp(minOffset, maxOffset).toDouble();
    if ((state - clamped).abs() >= 0.25) {
      state = clamped;
    }
  }

  /// Simpan permanen posisi menubar ke SharedPreferences setelah user selesai menarik / menekan Simpan.
  Future<void> commitOffset(double offset) async {
    final normalized = offset.clamp(minOffset, maxOffset).roundToDouble();
    state = normalized;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setDouble(_prefKeyV2, normalized);
  }

  Future<void> resetDefault() => commitOffset(defaultOffset);
}

final navBarBottomOffsetProvider =
    StateNotifierProvider<NavBarBottomOffsetNotifier, double>((ref) {
  return NavBarBottomOffsetNotifier();
});

/// Mode khusus "Atur & Geser Posisi Menubar Atas-Bawah".
/// Saat false (mode normal), drag vertikal menubar DIKUNCI sepenuhnya agar tidak pernah
/// bentrok dengan gestur layar penuh Android atau pindah aplikasi.
final navBarRepositionModeProvider = StateProvider<bool>((ref) => false);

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

  /// Mengembalikan status onboarding ke awal agar Welcome & Onboarding tampil lagi
  /// setelah user menghapus data aplikasi tanpa harus uninstall APK.
  Future<void> resetForFreshStart() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(prefKey);
    state = false;
  }
}

final onboardingCompletedProvider =
    StateNotifierProvider<OnboardingCompletedNotifier, bool>((ref) {
  return OnboardingCompletedNotifier();
});

/// Status paket pengguna (`Free` secara default, atau `Pro`).
/// Tersimpan di SharedPreferences dan menjadi sumber kebenaran pembatasan fitur Free vs Pro.
class AppPlanNotifier extends StateNotifier<AppPlanTier> {
  AppPlanNotifier({AppPlanTier? initialTier})
      : super(initialTier ?? AppPlanTier.free) {
    if (initialTier == null) {
      _load();
    }
  }

  static const prefKey = 'fimo_app_plan_tier_v1';

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getString(prefKey);
    final next =
        saved == AppPlanTier.pro.name ? AppPlanTier.pro : AppPlanTier.free;
    if (!mounted || state == next) return;
    state = next;
  }

  Future<void> setPlanTier(AppPlanTier tier) async {
    state = tier;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(prefKey, tier.name);
  }
}

final appPlanProvider =
    StateNotifierProvider<AppPlanNotifier, AppPlanTier>((ref) {
  return AppPlanNotifier();
});

final isProPlanProvider = Provider<bool>((ref) {
  return ref.watch(appPlanProvider) == AppPlanTier.pro;
});

/// Menyimpan detail bukti lisensi Pro secara lokal (email / kode lisensi) agar tetap tampil offline.
class ProLicenseRecordNotifier extends StateNotifier<ProLicenseRecord?> {
  ProLicenseRecordNotifier({ProLicenseRecord? initialRecord})
      : super(initialRecord) {
    if (initialRecord == null) {
      _load();
    }
  }

  Future<void> _load() async {
    final loaded = await ProLicenseService.loadLocalLicense();
    if (mounted) {
      state = loaded;
    }
  }

  Future<void> setRecord(ProLicenseRecord? record) async {
    state = record;
    await ProLicenseService.saveLocalLicense(record);
  }
}

final proLicenseRecordProvider =
    StateNotifierProvider<ProLicenseRecordNotifier, ProLicenseRecord?>((ref) {
  return ProLicenseRecordNotifier();
});

/// Konfigurasi harga & link pembayaran fimo Pro dari panel admin `wms.daysheet.id`.
final proPricingConfigProvider = FutureProvider<ProPricingConfig>((ref) async {
  return ProLicenseService.fetchProConfig();
});

/// Daftar metode pembayaran aktif dari Lynk.id Open API via `wms.daysheet.id`.
final proPaymentMethodsProvider =
    FutureProvider<List<ProPaymentMethodOption>>((ref) async {
  final cfg = await ref.watch(proPricingConfigProvider.future);
  final amount = cfg.effectivePriceAt(DateTime.now());
  return ProLicenseService.fetchPaymentMethods(amountIdr: amount);
});

typedef ProCheckoutFn = Future<ProCheckoutResult> Function({
  required String installId,
  required ProPricingConfig config,
  String? email,
  int? amountIdr,
  String? displayName,
  String paymentMethod,
});

typedef ProVerifyFn = Future<ProVerifyResult> Function({
  required String installId,
  String? emailOrCode,
});

final proCheckoutActionProvider = Provider<ProCheckoutFn>((ref) {
  return ({
    required String installId,
    required ProPricingConfig config,
    String? email,
    int? amountIdr,
    String? displayName,
    String paymentMethod = 'SQ',
  }) =>
      ProLicenseService.createCheckoutSession(
        installId: installId,
        config: config,
        email: email,
        amountIdr: amountIdr,
        displayName: displayName,
        paymentMethod: paymentMethod,
      );
});

final proVerifyActionProvider = Provider<ProVerifyFn>((ref) {
  return ({
    required String installId,
    String? emailOrCode,
  }) =>
      ProLicenseService.verifyLicense(
        installId: installId,
        emailOrCode: emailOrCode,
      );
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

final _rawPaymentMethodsProvider =
    FutureProvider<List<PaymentMethod>>((ref) async {
  ref.watch(dataRevisionProvider);
  return ref.watch(financeRepositoryProvider).getPaymentMethods();
});

final _rawPaymentMethodBalancesProvider =
    FutureProvider<List<PaymentMethodBalanceSummary>>((ref) async {
  ref.watch(dataRevisionProvider);
  return ref.watch(financeRepositoryProvider).getPaymentMethodBalances();
});

final _rawRealtimeSavingsByMethodProvider =
    FutureProvider<List<PaymentMethodSavingInfoRow>>((ref) async {
  ref.watch(dataRevisionProvider);
  return ref
      .watch(financeRepositoryProvider)
      .getRealtimeSavingsByPaymentMethod();
});

/// Provider sinkron tanpa jeda async/SQLite saat urutan dompet digeser:
/// Begitu `walletOrderIdsProvider` berubah di `onReorder`, frame yang sama langsung
/// menerima daftar terurut tanpa `AsyncLoading` dan tanpa query ulang ke SQLite!
final orderedPaymentMethodsAsyncProvider =
    Provider<AsyncValue<List<PaymentMethod>>>((ref) {
  final rawAsync = ref.watch(_rawPaymentMethodsProvider);
  final orderIds = ref.watch(walletOrderIdsProvider);
  return rawAsync.whenData(
    (list) => applyWalletOrder(list, orderIds, (m) => m.id),
  );
});

final orderedPaymentMethodBalancesAsyncProvider =
    Provider<AsyncValue<List<PaymentMethodBalanceSummary>>>((ref) {
  final rawAsync = ref.watch(_rawPaymentMethodBalancesProvider);
  final orderIds = ref.watch(walletOrderIdsProvider);
  return rawAsync.whenData(
    (list) => applyWalletOrder(list, orderIds, (b) => b.paymentMethod.id),
  );
});

final orderedRealtimeSavingsByMethodAsyncProvider =
    Provider<AsyncValue<List<PaymentMethodSavingInfoRow>>>((ref) {
  final rawAsync = ref.watch(_rawRealtimeSavingsByMethodProvider);
  final orderIds = ref.watch(walletOrderIdsProvider);
  return rawAsync.whenData(
    (list) => applyWalletOrder(list, orderIds, (r) => r.paymentMethod.id),
  );
});

final paymentMethodsProvider = FutureProvider<List<PaymentMethod>>((ref) async {
  final orderIds = ref.watch(walletOrderIdsProvider);
  final list = await ref.watch(_rawPaymentMethodsProvider.future);
  return applyWalletOrder(list, orderIds, (m) => m.id);
});

final paymentMethodBalancesProvider =
    FutureProvider<List<PaymentMethodBalanceSummary>>((ref) async {
  final orderIds = ref.watch(walletOrderIdsProvider);
  final list = await ref.watch(_rawPaymentMethodBalancesProvider.future);
  return applyWalletOrder(list, orderIds, (b) => b.paymentMethod.id);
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
  final orderIds = ref.watch(walletOrderIdsProvider);
  final list = await ref.watch(_rawRealtimeSavingsByMethodProvider.future);
  return applyWalletOrder(list, orderIds, (r) => r.paymentMethod.id);
});

final _sharedAllMethodsMapProvider =
    FutureProvider<Map<int, PaymentMethod>>((ref) async {
  ref.watch(dataRevisionProvider);
  final list = await ref
      .watch(financeRepositoryProvider)
      .getPaymentMethods(includeInactive: true);
  return <int, PaymentMethod>{for (final m in list) m.id: m};
});

final _sharedAllCategoriesMapProvider =
    FutureProvider<Map<int, Category>>((ref) async {
  ref.watch(dataRevisionProvider);
  final list = await ref
      .watch(financeRepositoryProvider)
      .getCategories(includeInactive: true);
  return <int, Category>{for (final c in list) c.id: c};
});

final _sharedAllGoalsMapProvider =
    FutureProvider<Map<int, SavingGoal>>((ref) async {
  ref.watch(dataRevisionProvider);
  final list = await ref
      .watch(financeRepositoryProvider)
      .getSavingGoals(includeInactive: true);
  return <int, SavingGoal>{for (final g in list) g.id: g};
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
  final maps = await Future.wait<dynamic>([
    ref.watch(_sharedAllCategoriesMapProvider.future),
    ref.watch(_sharedAllMethodsMapProvider.future),
    ref.watch(_sharedAllGoalsMapProvider.future),
  ]);
  return ref.watch(financeRepositoryProvider).getTransactionViewItems(
        type: 'income',
        preloadedCategories: maps[0] as Map<int, Category>,
        preloadedMethods: maps[1] as Map<int, PaymentMethod>,
        preloadedGoals: maps[2] as Map<int, SavingGoal>,
      );
});

final allExpenseTransactionsProvider =
    FutureProvider<List<TransactionViewItem>>((ref) async {
  ref.watch(dataRevisionProvider);
  final maps = await Future.wait<dynamic>([
    ref.watch(_sharedAllCategoriesMapProvider.future),
    ref.watch(_sharedAllMethodsMapProvider.future),
    ref.watch(_sharedAllGoalsMapProvider.future),
  ]);
  return ref.watch(financeRepositoryProvider).getTransactionViewItems(
        type: 'expense',
        preloadedCategories: maps[0] as Map<int, Category>,
        preloadedMethods: maps[1] as Map<int, PaymentMethod>,
        preloadedGoals: maps[2] as Map<int, SavingGoal>,
      );
});

final allSavingEntriesProvider =
    FutureProvider<List<SavingEntryViewItem>>((ref) async {
  ref.watch(dataRevisionProvider);
  final maps = await Future.wait<dynamic>([
    ref.watch(_sharedAllGoalsMapProvider.future),
    ref.watch(_sharedAllMethodsMapProvider.future),
  ]);
  return ref.watch(financeRepositoryProvider).getSavingEntryViewItems(
        preloadedGoals: maps[0] as Map<int, SavingGoal>,
        preloadedMethods: maps[1] as Map<int, PaymentMethod>,
      );
});

final allWalletTransfersProvider =
    FutureProvider<List<WalletTransferViewItem>>((ref) async {
  ref.watch(dataRevisionProvider);
  final maps = await Future.wait<dynamic>([
    ref.watch(_sharedAllMethodsMapProvider.future),
    ref.watch(_sharedAllCategoriesMapProvider.future),
  ]);
  return ref.watch(financeRepositoryProvider).getWalletTransferViewItems(
        preloadedMethods: maps[0] as Map<int, PaymentMethod>,
        preloadedCategories: maps[1] as Map<int, Category>,
      );
});

final updateCheckProvider = FutureProvider<AppUpdateInfo?>((ref) async {
  return UpdateService.checkForUpdate();
});
