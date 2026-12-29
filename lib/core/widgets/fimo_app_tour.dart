import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../providers/app_providers.dart';
import '../l10n/app_strings.dart';
import '../theme/app_theme.dart';

/// Navigator key root agar Tour Interaktif selalu tampil di atas halaman push & bottom sheet.
final GlobalKey<NavigatorState> fimoRootNavigatorKey =
    GlobalKey<NavigatorState>(debugLabel: 'fimo_root_navigator');

/// Gate ringan untuk popup berbasis OverlayEntry (seperti FimoDropdownField)
/// agar Tour otomatis jeda/sembunyi sementara saat dropdown sedang terbuka.
class FimoTourPopupGate {
  FimoTourPopupGate._();

  static final ValueNotifier<int> blockingPopupCount = ValueNotifier<int>(0);

  static void pushBlockingPopup() {
    blockingPopupCount.value = blockingPopupCount.value + 1;
  }

  static void popBlockingPopup() {
    if (blockingPopupCount.value > 0) {
      blockingPopupCount.value = blockingPopupCount.value - 1;
    }
  }
}

/// Observer Navigator root untuk:
/// 1) Menjeda/menyembunyikan Tour otomatis ketika Dialog (DatePicker, AlertDialog,
///    konfirmasi simpan/buang) atau BottomSheet ad-hoc terbuka di atas langkah Tour.
/// 2) Mendeteksi penutupan sheet/halaman secara manual oleh user (tombol Back / X)
///    agar langkah Tour otomatis mundur selaras dan tidak pernah menggantung.
class FimoTourNavigatorObserver extends NavigatorObserver {
  final ValueNotifier<int> dialogDepth = ValueNotifier<int>(0);
  final ValueNotifier<int> bottomSheetDepth = ValueNotifier<int>(0);

  final Set<Route<dynamic>> _activeDialogs = <Route<dynamic>>{};
  final Set<Route<dynamic>> _activeBottomSheets = <Route<dynamic>>{};

  void Function(Route<dynamic> route)? onRoutePopped;

  bool _isDialogRoute(Route<dynamic> route) {
    return route is DialogRoute || route is RawDialogRoute;
  }

  bool _isBottomSheetRoute(Route<dynamic> route) {
    return route is ModalBottomSheetRoute;
  }

  void _syncCounts() {
    _activeDialogs.removeWhere(
      (r) => r.navigator == null || (navigator != null && r.navigator != navigator),
    );
    _activeBottomSheets.removeWhere(
      (r) => r.navigator == null || (navigator != null && r.navigator != navigator),
    );
    if (dialogDepth.value != _activeDialogs.length) {
      dialogDepth.value = _activeDialogs.length;
    }
    if (bottomSheetDepth.value != _activeBottomSheets.length) {
      bottomSheetDepth.value = _activeBottomSheets.length;
    }
  }

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    super.didPush(route, previousRoute);
    if (_isDialogRoute(route)) {
      _activeDialogs.add(route);
    } else if (_isBottomSheetRoute(route)) {
      _activeBottomSheets.add(route);
    }
    _syncCounts();
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    super.didPop(route, previousRoute);
    _activeDialogs.remove(route);
    _activeBottomSheets.remove(route);
    _syncCounts();
    onRoutePopped?.call(route);
  }

  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) {
    super.didRemove(route, previousRoute);
    _activeDialogs.remove(route);
    _activeBottomSheets.remove(route);
    _syncCounts();
  }

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) {
    super.didReplace(newRoute: newRoute, oldRoute: oldRoute);
    if (oldRoute != null) {
      _activeDialogs.remove(oldRoute);
      _activeBottomSheets.remove(oldRoute);
    }
    if (newRoute != null) {
      if (_isDialogRoute(newRoute)) {
        _activeDialogs.add(newRoute);
      } else if (_isBottomSheetRoute(newRoute)) {
        _activeBottomSheets.add(newRoute);
      }
    }
    _syncCounts();
  }
}

final FimoTourNavigatorObserver fimoTourNavigatorObserver =
    FimoTourNavigatorObserver();

/// Registry GlobalKey untuk setiap tombol & kolom input yang disorot terang oleh Tour Aplikasi.
class FimoTourKeys {
  FimoTourKeys._();

  static final GlobalKey navHome = GlobalKey(debugLabel: 'tour_nav_home');
  static final GlobalKey navActivity =
      GlobalKey(debugLabel: 'tour_nav_activity');
  static final GlobalKey navBudget = GlobalKey(debugLabel: 'tour_nav_budget');
  static final GlobalKey navProfile = GlobalKey(debugLabel: 'tour_nav_profile');

  static GlobalKey navKeyForIndex(int index) {
    return switch (index) {
      0 => navHome,
      1 => navActivity,
      2 => navBudget,
      3 => navProfile,
      _ => navHome,
    };
  }

  static final GlobalKey walletDeck = GlobalKey(debugLabel: 'tour_wallet_deck');
  static final GlobalKey manageWalletsTile =
      GlobalKey(debugLabel: 'tour_manage_wallets_tile');
  static final GlobalKey addWalletBtn =
      GlobalKey(debugLabel: 'tour_add_wallet_btn');

  // Kolom Form Dompet
  static final GlobalKey walletDesignSection =
      GlobalKey(debugLabel: 'tour_wallet_design_section');
  static final GlobalKey walletNameField =
      GlobalKey(debugLabel: 'tour_wallet_name_field');
  static final GlobalKey walletBalanceField =
      GlobalKey(debugLabel: 'tour_wallet_balance_field');
  static final GlobalKey walletDateField =
      GlobalKey(debugLabel: 'tour_wallet_date_field');
  static final GlobalKey walletSaveBtn =
      GlobalKey(debugLabel: 'tour_wallet_save_btn');

  // Aktivitas & Form Transaksi
  static final GlobalKey activityFab =
      GlobalKey(debugLabel: 'tour_activity_fab');
  static final GlobalKey activityIncomePill =
      GlobalKey(debugLabel: 'tour_activity_income_pill');
  static final GlobalKey activityExpensePill =
      GlobalKey(debugLabel: 'tour_activity_expense_pill');
  static final GlobalKey txAmountField =
      GlobalKey(debugLabel: 'tour_tx_amount_field');
  static final GlobalKey txCategoryField =
      GlobalKey(debugLabel: 'tour_tx_category_field');
  static final GlobalKey txDescField =
      GlobalKey(debugLabel: 'tour_tx_desc_field');
  static final GlobalKey txWalletField =
      GlobalKey(debugLabel: 'tour_tx_wallet_field');
  static final GlobalKey txSaveBtn = GlobalKey(debugLabel: 'tour_tx_save_btn');

  // Anggaran (Budget)
  static final GlobalKey budgetAddNeedsBtn =
      GlobalKey(debugLabel: 'tour_budget_add_needs_btn');
  static final GlobalKey budgetSummaryCard =
      GlobalKey(debugLabel: 'tour_budget_summary_card');

  // Tabungan (Saving)
  static final GlobalKey quickSavingBtn =
      GlobalKey(debugLabel: 'tour_quick_saving_btn');
  static final GlobalKey savingNewGoalBtn =
      GlobalKey(debugLabel: 'tour_saving_new_goal_btn');
  static final GlobalKey savingAddFab =
      GlobalKey(debugLabel: 'tour_saving_add_fab');

  // Fitur sekunder (Contextual First-Time Mini-Tours)
  static final GlobalKey quickStatementBtn =
      GlobalKey(debugLabel: 'tour_quick_statement_btn');
  static final GlobalKey statementExportRow =
      GlobalKey(debugLabel: 'tour_statement_export_row');
  static final GlobalKey transferInfoBox =
      GlobalKey(debugLabel: 'tour_transfer_info_box');
}

/// Callback aksi opsional agar saat user tekan "Lanjut", tour bisa langsung membuka halaman/form berikutnya.
class FimoTourActions {
  FimoTourActions._();

  static VoidCallback? openManageWallets;
  static VoidCallback? openAddWalletForm;
  static VoidCallback? expandActivityFab;
  static ValueChanged<bool>? setActivityFabExpanded;
  static VoidCallback? openIncomeForm;
  static VoidCallback? openExpenseForm;
  static VoidCallback? openAddNeedsBudget;
  static VoidCallback? openSavingScreen;
  static VoidCallback? openStatementScreen;
}

/// Event aksi nyata yang memicu tour otomatis maju saat user benar-benar menekan/menyimpan.
class FimoTourEvents {
  FimoTourEvents._();

  static const String openedProfileTab = 'opened_profile_tab';
  static const String openedManageWallets = 'opened_manage_wallets';
  static const String openedWalletForm = 'opened_wallet_form';
  static const String savedWallet = 'saved_wallet';
  static const String openedActivityTab = 'opened_activity_tab';
  static const String expandedActivityFab = 'expanded_activity_fab';
  static const String openedIncomeForm = 'opened_income_form';
  static const String openedExpenseForm = 'opened_expense_form';
  static const String savedTransaction = 'saved_transaction';
  static const String openedBudgetTab = 'opened_budget_tab';
  static const String openedAddBudgetForm = 'opened_add_budget_form';
  static const String savedBudget = 'saved_budget';
  static const String openedSavingScreen = 'opened_saving_screen';
  static const String openedSavingGoalForm = 'opened_saving_goal_form';
  static const String savedSavingGoal = 'saved_saving_goal';
  static const String savedSavingDeposit = 'saved_saving_deposit';
  static const String openedStatementScreen = 'opened_statement_screen';
  static const String exportedStatement = 'exported_statement';
}

/// ID fitur sekunder yang otomatis memunculkan Mini-Tour 1x saat pertama kali dibuka
/// (jika user belum pernah membuka fitur tersebut sebelumnya).
class FimoMiniTourIds {
  FimoMiniTourIds._();

  static const String transfer = 'transfer';
  static const String statement = 'statement';
  static const String categories = 'categories';

  static const List<String> all = [transfer, statement, categories];
}

enum AppTourPhase {
  idle,
  prompt,
  active,
  contextual,
  welcome,
}

class AppTourState {
  const AppTourState({
    this.phase = AppTourPhase.idle,
    this.stepIndex = 0,
    this.contextualSteps = const [],
    this.contextualFeatureId,
  });

  final AppTourPhase phase;
  final int stepIndex;
  final List<AppTourStep> contextualSteps;
  final String? contextualFeatureId;

  bool get isVisible => phase != AppTourPhase.idle;
  bool get isActive =>
      phase == AppTourPhase.active || phase == AppTourPhase.contextual;

  List<AppTourStep> get currentSteps =>
      phase == AppTourPhase.contextual ? contextualSteps : kFimoAppTourSteps;

  AppTourState copyWith({
    AppTourPhase? phase,
    int? stepIndex,
    List<AppTourStep>? contextualSteps,
    String? contextualFeatureId,
  }) {
    return AppTourState(
      phase: phase ?? this.phase,
      stepIndex: stepIndex ?? this.stepIndex,
      contextualSteps: contextualSteps ?? this.contextualSteps,
      contextualFeatureId: contextualFeatureId ?? this.contextualFeatureId,
    );
  }
}

class AppTourStep {
  const AppTourStep({
    required this.id,
    required this.titleId,
    required this.titleEn,
    required this.descId,
    required this.descEn,
    this.targetKey,
    this.expectedEvent,
    this.rootTabIndex,
    this.popToRootOnEnter = false,
    this.expectsBottomSheet = false,
    this.highlightRadius = 14,
    this.cutoutPadding = const EdgeInsets.all(8),
  });

  final String id;
  final String titleId;
  final String titleEn;
  final String descId;
  final String descEn;
  final GlobalKey? targetKey;
  final String? expectedEvent;
  final int? rootTabIndex;
  final bool popToRootOnEnter;
  final bool expectsBottomSheet;
  final double highlightRadius;
  final EdgeInsets cutoutPadding;
}

/// Tour Utama 15 langkah sesuai alur inti pakai fimo (dari video 11 & 22):
/// 1. Atur Dompet (Profil -> Kelola Dompet -> Tambah Kartu -> Desain/Nama/Saldo Awal/Tgl)
/// 2. Catat Pemasukan (Aktivitas -> (+) -> Pemasukan -> Isi & Simpan)
/// 3. Atur Anggaran (Anggaran -> + Tambah Needs -> Pilih Kategori & Nominal)
/// 4. Fitur Tabungan (Beranda -> Tabungan -> Target Baru & Setor Tabungan)
/// 5. Catat Pengeluaran & Cek Progres Anggaran Realtime!
final List<AppTourStep> kFimoAppTourSteps = <AppTourStep>[
  AppTourStep(
    id: 'open_profile',
    titleId: '1. Atur Dompet Dulu',
    titleEn: '1. Set Up Your Wallets',
    descId:
        'Tap tab Profil di pojok kanan bawah (atau tekan Lanjut) untuk mulai menambahkan rekening, e-wallet, atau tunai.',
    descEn:
        'Tap the Profile tab at bottom right (or press Next) to set up your bank accounts, e-wallets, or cash.',
    targetKey: FimoTourKeys.navProfile,
    expectedEvent: FimoTourEvents.openedProfileTab,
    rootTabIndex: 0,
    popToRootOnEnter: true,
    highlightRadius: 24,
  ),
  AppTourStep(
    id: 'open_manage_wallets',
    titleId: '2. Buka Kelola Dompet Keuangan',
    titleEn: '2. Open Manage Wallets',
    descId:
        'Tap Kelola Dompet Keuangan untuk mengatur kartu aktif, saldo awal, dan desain kartu kamu.',
    descEn:
        'Tap Manage Wallets to configure active cards, opening balances, and card designs.',
    targetKey: FimoTourKeys.manageWalletsTile,
    expectedEvent: FimoTourEvents.openedManageWallets,
    rootTabIndex: 3,
    highlightRadius: 16,
  ),
  AppTourStep(
    id: 'add_wallet',
    titleId: '3. Tambah Dompet Baru',
    titleEn: '3. Add a New Wallet',
    descId:
        'Tap tombol Tambah Kartu ini untuk membuka form pembuatan dompet (misal: BCA, GoPay, Dana).',
    descEn:
        'Tap Add Wallet to open the form and create your first wallet (e.g. BCA, GoPay, Cash).',
    targetKey: FimoTourKeys.addWalletBtn,
    expectedEvent: FimoTourEvents.openedWalletForm,
    highlightRadius: 20,
  ),
  AppTourStep(
    id: 'wallet_design',
    titleId: '4. Pilih Desain & Jenis Kartu',
    titleEn: '4. Choose Card Design & Type',
    descId:
        'Pilih desain kartu & jenisnya (Debit, Tabungan, E-Wallet, atau Tunai). Kamu bisa langsung pilih sekarang!',
    descEn:
        'Pick a card design and type (Debit, Savings, E-Wallet, or Cash). You can tap to select right now!',
    targetKey: FimoTourKeys.walletDesignSection,
    expectsBottomSheet: true,
    highlightRadius: 16,
    cutoutPadding: const EdgeInsets.fromLTRB(10, 8, 10, 10),
  ),
  AppTourStep(
    id: 'wallet_name',
    titleId: '5. Isi Nama Dompet',
    titleEn: '5. Enter Wallet Name',
    descId:
        'Ketik nama dompetmu langsung di kolom ini (misal: BCA). Preview kartu di atas otomatis berubah!',
    descEn:
        'Type your wallet name directly here (e.g. BCA). The live card preview updates instantly!',
    targetKey: FimoTourKeys.walletNameField,
    expectsBottomSheet: true,
    highlightRadius: 16,
    cutoutPadding: const EdgeInsets.fromLTRB(8, 12, 8, 8),
  ),
  AppTourStep(
    id: 'wallet_balance',
    titleId: '6. Isi Nominal Saldo Awal',
    titleEn: '6. Enter Opening Balance',
    descId:
        'Masukkan nominal saldo uang yang saat ini ada di dompet tersebut (isi 0 jika mulai dari nol).',
    descEn:
        'Enter the current balance in this wallet (leave 0 if starting from zero).',
    targetKey: FimoTourKeys.walletBalanceField,
    expectsBottomSheet: true,
    highlightRadius: 16,
    cutoutPadding: const EdgeInsets.fromLTRB(8, 12, 8, 8),
  ),
  AppTourStep(
    id: 'wallet_date',
    titleId: '7. Atur Tanggal Acuan Saldo',
    titleEn: '7. Set Reference Start Date',
    descId:
        'Pilih tanggal mulai pencatatan saldo awal dompet ini (default hari ini).',
    descEn:
        'Choose the start date for this wallet opening balance (defaults to today).',
    targetKey: FimoTourKeys.walletDateField,
    expectsBottomSheet: true,
    highlightRadius: 16,
    cutoutPadding: const EdgeInsets.fromLTRB(8, 12, 8, 8),
  ),
  AppTourStep(
    id: 'wallet_save',
    titleId: '8. Simpan Dompet Baru',
    titleEn: '8. Save New Wallet',
    descId:
        'Jika semua sudah diisi, tap tombol Simpan Kartu di bawah untuk menyimpan dompetmu (atau tekan Lanjut).',
    descEn:
        'Once filled, tap Save Wallet below to save your wallet (or press Next).',
    targetKey: FimoTourKeys.walletSaveBtn,
    expectedEvent: FimoTourEvents.savedWallet,
    expectsBottomSheet: true,
    highlightRadius: 24,
    cutoutPadding: const EdgeInsets.all(8),
  ),
  AppTourStep(
    id: 'open_activity_income',
    titleId: '9. Catat Pemasukan di Aktivitas',
    titleEn: '9. Record Income in Activity',
    descId:
        'Sekarang tap tab Aktivitas di bawah untuk mencatat pemasukan pertamamu (misalnya Gaji bulanan).',
    descEn:
        'Now tap the Activity tab below to record your first income (such as monthly salary).',
    targetKey: FimoTourKeys.navActivity,
    expectedEvent: FimoTourEvents.openedActivityTab,
    popToRootOnEnter: true,
    highlightRadius: 24,
  ),
  AppTourStep(
    id: 'tap_activity_fab',
    titleId: '10. Tekan Tombol Tambah (+)',
    titleEn: '10. Tap the Add (+) Button',
    descId:
        'Tap tombol (+) bulat di pojok kanan bawah untuk memunculkan Pemasukan, Pengeluaran & Pindah Saldo.',
    descEn:
        'Tap the circular (+) button at bottom right to reveal Income, Expense & Transfer options.',
    targetKey: FimoTourKeys.activityFab,
    expectedEvent: FimoTourEvents.expandedActivityFab,
    rootTabIndex: 1,
    highlightRadius: 30,
  ),
  AppTourStep(
    id: 'tap_income_pill',
    titleId: '11. Pilih Pemasukan',
    titleEn: '11. Select Income',
    descId:
        'Tap tombol hijau Pemasukan untuk membuka form catatan uang masuk.',
    descEn: 'Tap the green Income button to open the income form.',
    targetKey: FimoTourKeys.activityIncomePill,
    expectedEvent: FimoTourEvents.openedIncomeForm,
    rootTabIndex: 1,
    highlightRadius: 24,
  ),
  AppTourStep(
    id: 'fill_income_amount',
    titleId: '12. Isi Nominal Pemasukan',
    titleEn: '12. Enter Income Amount',
    descId:
        'Ketik nominal uang masuk di sini (misal 10.000.000), lalu tekan Lanjut untuk mengisi kategori.',
    descEn:
        'Type the income amount here (e.g. 10,000,000), then tap Next to choose a category.',
    targetKey: FimoTourKeys.txAmountField,
    expectsBottomSheet: true,
    highlightRadius: 16,
    cutoutPadding: const EdgeInsets.fromLTRB(8, 12, 8, 8),
  ),
  AppTourStep(
    id: 'fill_income_category',
    titleId: '13. Pilih Kategori Pemasukan',
    titleEn: '13. Pick Income Category',
    descId:
        'Tap kolom ini untuk membuka jendela pilihan kategori pemasukan (misal: Gaji, Bonus, Freelance), lalu pilih salah satu.',
    descEn:
        'Tap this field to open the income category picker modal (e.g. Salary, Bonus, Freelance), then select one.',
    targetKey: FimoTourKeys.txCategoryField,
    expectsBottomSheet: true,
    highlightRadius: 16,
    cutoutPadding: const EdgeInsets.fromLTRB(8, 12, 8, 8),
  ),
  AppTourStep(
    id: 'fill_income_desc',
    titleId: '14. Isi Deskripsi Transaksi',
    titleEn: '14. Add Description',
    descId:
        'Tuliskan keterangan singkat transaksi (misal: Gaji PT A) agar mudah dicari di riwayat nanti.',
    descEn:
        'Add a short note (e.g. Monthly Salary) so it is easy to find later.',
    targetKey: FimoTourKeys.txDescField,
    expectsBottomSheet: true,
    highlightRadius: 16,
    cutoutPadding: const EdgeInsets.fromLTRB(8, 12, 8, 8),
  ),
  AppTourStep(
    id: 'fill_income_wallet',
    titleId: '15. Pilih Dompet Tujuan',
    titleEn: '15. Choose Destination Wallet',
    descId:
        'Tap kolom ini untuk memilih dompet tujuan uang masuk dari jendela pilihan (misal: BCA atau Dompet Tunai).',
    descEn:
        'Tap this field to pick the destination wallet from the modal list (e.g. BCA or Cash Wallet).',
    targetKey: FimoTourKeys.txWalletField,
    expectsBottomSheet: true,
    highlightRadius: 16,
    cutoutPadding: const EdgeInsets.fromLTRB(8, 12, 8, 8),
  ),
  AppTourStep(
    id: 'fill_income_save',
    titleId: '16. Simpan Transaksi',
    titleEn: '16. Save Transaction',
    descId:
        'Tap Simpan Transaksi di bawah untuk menyimpan catatan pemasukanmu (atau pakai Tambah Data Lagi untuk input beberapa sekaligus!).',
    descEn:
        'Tap Save Transaction below to record your income (or use Add Another Entry for multi-input!).',
    targetKey: FimoTourKeys.txSaveBtn,
    expectedEvent: FimoTourEvents.savedTransaction,
    expectsBottomSheet: true,
    highlightRadius: 24,
    cutoutPadding: const EdgeInsets.all(8),
  ),
  AppTourStep(
    id: 'open_budget',
    titleId: '17. Atur Anggaran Belanja',
    titleEn: '17. Set Up Monthly Budget',
    descId:
        'Tap tab Anggaran di bawah untuk membagi batas pengeluaran Kebutuhan (Needs) & Keinginan (Wants).',
    descEn:
        'Tap the Budget tab below to set spending limits for Needs and Wants.',
    targetKey: FimoTourKeys.navBudget,
    expectedEvent: FimoTourEvents.openedBudgetTab,
    popToRootOnEnter: true,
    highlightRadius: 24,
  ),
  AppTourStep(
    id: 'add_budget_needs',
    titleId: '18. Tambah Alokasi Anggaran',
    titleEn: '18. Add Budget Allocation',
    descId:
        'Tap + Tambah di Anggaran Kebutuhan, pilih kategori dari modal pilihan cepat, isi nominal budget bulanan lalu Simpan Budget!',
    descEn:
        'Tap + Add under Needs Budget, pick a category from the picker modal, enter monthly budget & Save!',
    targetKey: FimoTourKeys.budgetAddNeedsBtn,
    expectedEvent: FimoTourEvents.savedBudget,
    rootTabIndex: 2,
    highlightRadius: 18,
  ),
  AppTourStep(
    id: 'open_saving',
    titleId: '19. Coba Fitur Tabungan (Saving)',
    titleEn: '19. Explore Savings Feature',
    descId:
        'Tap ikon Tabungan di Menu Cepat Beranda untuk membuat Target Saving (misal: Dana Darurat / Nikah) & setor tabungan terpisah.',
    descEn:
        'Tap Savings in Home Quick Menu to create Saving Goals and deposit savings separately.',
    targetKey: FimoTourKeys.quickSavingBtn,
    expectedEvent: FimoTourEvents.openedSavingScreen,
    rootTabIndex: 0,
    popToRootOnEnter: true,
    highlightRadius: 18,
  ),
  AppTourStep(
    id: 'create_saving_goal',
    titleId: '20. Buat Target Tabungan Baru',
    titleEn: '20. Create a Saving Goal',
    descId:
        'Tap + Target Baru di kanan atas untuk membuat target tabunganmu (misal: Dana Darurat atau Nikah). Setelah disimpan, tour otomatis lanjut!',
    descEn:
        'Tap + New Goal at top right to create a saving goal (e.g. Emergency Fund). Once saved, the tour automatically continues!',
    targetKey: FimoTourKeys.savingNewGoalBtn,
    expectedEvent: FimoTourEvents.savedSavingGoal,
    highlightRadius: 22,
  ),
  AppTourStep(
    id: 'deposit_saving',
    titleId: '21. Setor Tabungan ke Target',
    titleEn: '21. Deposit Savings to Goal',
    descId:
        'Targetmu siap! Tap tombol (+) di kanan bawah lalu pilih Setor Tabungan untuk menyisihkan dana dari dompet ke targetmu (atau tekan Lanjut).',
    descEn:
        'Your goal is ready! Tap (+) at bottom right and pick Deposit Savings to move funds from your wallet to this goal (or press Next).',
    targetKey: FimoTourKeys.savingAddFab,
    expectedEvent: FimoTourEvents.savedSavingDeposit,
    highlightRadius: 28,
  ),
  AppTourStep(
    id: 'tap_activity_fab_expense',
    titleId: '22. Catat Pengeluaran di Aktivitas',
    titleEn: '22. Record an Expense in Activity',
    descId:
        'Sekarang coba catat Pengeluaran agar kamu lihat anggaran terpotong otomatis! Tap tombol (+) bulat di kanan bawah.',
    descEn:
        'Now log an Expense to see your budget update automatically! Tap the circular (+) button at bottom right.',
    targetKey: FimoTourKeys.activityFab,
    expectedEvent: FimoTourEvents.expandedActivityFab,
    rootTabIndex: 1,
    popToRootOnEnter: true,
    highlightRadius: 30,
  ),
  AppTourStep(
    id: 'tap_expense_pill',
    titleId: '23. Pilih Pengeluaran',
    titleEn: '23. Select Expense',
    descId:
        'Tap tombol merah Pengeluaran ini untuk membuka form catatan uang keluar.',
    descEn: 'Tap this red Expense button to open the expense form.',
    targetKey: FimoTourKeys.activityExpensePill,
    expectedEvent: FimoTourEvents.openedExpenseForm,
    rootTabIndex: 1,
    highlightRadius: 24,
  ),
  AppTourStep(
    id: 'fill_expense_amount',
    titleId: '24. Isi Nominal Pengeluaran',
    titleEn: '24. Enter Expense Amount',
    descId:
        'Ketik nominal pengeluaranmu di sini (misal 10.000), lalu tekan Lanjut untuk memilih kategori.',
    descEn:
        'Type your expense amount here (e.g. 10,000), then press Next to pick a category.',
    targetKey: FimoTourKeys.txAmountField,
    expectsBottomSheet: true,
    highlightRadius: 16,
    cutoutPadding: const EdgeInsets.fromLTRB(8, 12, 8, 8),
  ),
  AppTourStep(
    id: 'fill_expense_category',
    titleId: '25. Pilih Kategori Pengeluaran',
    titleEn: '25. Pick Expense Category',
    descId:
        'Tap kolom ini untuk membuka modal kategori, lalu pilih kategori yang sama dengan anggaran tadi (misal Kuota & Listrik / Makan) agar progres budget terpotong!',
    descEn:
        'Tap this field to open the category picker modal, then select the same category you budgeted earlier so progress updates immediately!',
    targetKey: FimoTourKeys.txCategoryField,
    expectsBottomSheet: true,
    highlightRadius: 16,
    cutoutPadding: const EdgeInsets.fromLTRB(8, 12, 8, 8),
  ),
  AppTourStep(
    id: 'fill_expense_desc',
    titleId: '26. Isi Deskripsi Pengeluaran',
    titleEn: '26. Add Expense Note',
    descId:
        'Tuliskan keterangan singkat pengeluaranmu (misal: Beli Kuota) agar mudah dilacak nanti.',
    descEn:
        'Add a short note (e.g. Internet Data) so it is easy to track later.',
    targetKey: FimoTourKeys.txDescField,
    expectsBottomSheet: true,
    highlightRadius: 16,
    cutoutPadding: const EdgeInsets.fromLTRB(8, 12, 8, 8),
  ),
  AppTourStep(
    id: 'fill_expense_wallet',
    titleId: '27. Pilih Dompet Sumber',
    titleEn: '27. Choose Source Wallet',
    descId:
        'Tap kolom ini untuk memilih dompet sumber pembayaran dari modal pilihan, lalu tekan Lanjut.',
    descEn:
        'Tap this field to pick the payment wallet from the modal list, then press Next.',
    targetKey: FimoTourKeys.txWalletField,
    expectsBottomSheet: true,
    highlightRadius: 16,
    cutoutPadding: const EdgeInsets.fromLTRB(8, 12, 8, 8),
  ),
  AppTourStep(
    id: 'fill_expense_save',
    titleId: '28. Simpan Transaksi Pengeluaran',
    titleEn: '28. Save Expense Transaction',
    descId:
        'Tap Simpan Transaksi di bawah untuk menyimpan pengeluaranmu — setelah disimpan, kamu akan langsung melihat progres Anggaran terpotong!',
    descEn:
        'Tap Save Transaction below to save your expense — right after saving, you will see your Budget progress updated!',
    targetKey: FimoTourKeys.txSaveBtn,
    expectedEvent: FimoTourEvents.savedTransaction,
    expectsBottomSheet: true,
    highlightRadius: 24,
    cutoutPadding: const EdgeInsets.all(8),
  ),
  AppTourStep(
    id: 'check_budget_result',
    titleId: '29. Lihat Progres Anggaran Realtime!',
    titleEn: '29. Check Realtime Budget Progress!',
    descId:
        'Keren! Pengeluaran yang baru kamu catat otomatis memotong sisa anggaran sesuai kategorinya secara realtime. Tour utama selesai!',
    descEn:
        'Awesome! The expense you just logged automatically deducted the remaining budget for that category in realtime. Main tour complete!',
    targetKey: FimoTourKeys.budgetSummaryCard,
    rootTabIndex: 2,
    popToRootOnEnter: true,
    highlightRadius: 18,
    cutoutPadding: const EdgeInsets.all(8),
  ),
];

/// Mini-tour kontekstual untuk fitur lain yang otomatis muncul 1x saat pertama kali dibuka.
List<AppTourStep> _miniTourStepsFor(String featureId) {
  return switch (featureId) {
    FimoMiniTourIds.transfer => <AppTourStep>[
        AppTourStep(
          id: 'mini_transfer_guide',
          titleId: 'Panduan Pindah Saldo',
          titleEn: 'Wallet Transfer Guide',
          descId:
              'Pilih Dompet Asal, Dompet Tujuan, dan nominalnya. Pindah Saldo memindahkan dana antar dompet tanpa dihitung sebagai Pengeluaran maupun Pemasukan.',
          descEn:
              'Pick Source Wallet, Destination Wallet, and amount. Transfers move money between wallets without counting as Income or Expense.',
          targetKey: FimoTourKeys.transferInfoBox,
          expectsBottomSheet: true,
          highlightRadius: 14,
        ),
      ],
    FimoMiniTourIds.statement => <AppTourStep>[
        AppTourStep(
          id: 'mini_statement_guide',
          titleId: 'Panduan Rekening Koran',
          titleEn: 'Bank Statement Guide',
          descId:
              'Pilih bulan & dompet yang diinginkan untuk melihat mutasi lengkap, lalu tap Unduh PDF atau Unduh Excel untuk menyimpan langsung ke folder Download/fimo by daysheet.',
          descEn:
              'Choose month & wallet to inspect full mutations, then tap Download PDF or Download Excel to save directly to Download/fimo by daysheet.',
          targetKey: FimoTourKeys.statementExportRow,
          expectedEvent: FimoTourEvents.exportedStatement,
          highlightRadius: 16,
        ),
      ],
    FimoMiniTourIds.categories => const <AppTourStep>[
        AppTourStep(
          id: 'mini_categories_guide',
          titleId: 'Panduan Kelola Kategori',
          titleEn: 'Manage Categories Guide',
          descId:
              'Di sini kamu bisa menambah, mengubah, atau menyesuaikan ikon & warna untuk kategori Pemasukan, Kebutuhan (Needs), dan Keinginan (Wants).',
          descEn:
              'Here you can add, edit, or customize icons & colors for Income, Needs, and Wants categories.',
          highlightRadius: 16,
        ),
      ],
    _ => const <AppTourStep>[],
  };
}

class AppTourNotifier extends StateNotifier<AppTourState> {
  AppTourNotifier() : super(const AppTourState());

  static const String prefKey = 'fimo_app_tour_completed_v1';
  static String miniTourPrefKey(String featureId) =>
      'fimo_minitour_${featureId}_seen_v1';

  Future<void> offerAfterOnboarding() async {
    final prefs = await SharedPreferences.getInstance();
    final alreadyDone = prefs.getBool(prefKey) ?? false;
    if (alreadyDone) return;
    state = const AppTourState(phase: AppTourPhase.prompt, stepIndex: 0);
  }

  void startTour() {
    state = const AppTourState(phase: AppTourPhase.active, stepIndex: 0);
  }

  /// Tampilkan mini-tour kontekstual 1x saja ketika user pertama kali membuka fitur sekunder
  /// (Pindah Saldo, Rekening Koran, Kelola Kategori) setelah Tour Utama selesai/dilewati.
  Future<void> triggerContextualTourIfNeeded(String featureId) async {
    if (state.phase != AppTourPhase.idle) return;
    final prefs = await SharedPreferences.getInstance();
    final mainTourFinished = prefs.getBool(prefKey) ?? false;
    if (!mainTourFinished) return;
    final seenKey = miniTourPrefKey(featureId);
    if (prefs.getBool(seenKey) ?? false) return;

    final steps = _miniTourStepsFor(featureId);
    if (steps.isEmpty) return;
    state = AppTourState(
      phase: AppTourPhase.contextual,
      stepIndex: 0,
      contextualSteps: steps,
      contextualFeatureId: featureId,
    );
  }

  bool _expectingRoutePop = false;
  bool get isExpectingRoutePop => _expectingRoutePop;

  /// Panggil tepat sebelum `Navigator.pop(ctx)` pada handler Simpan agar:
  /// 1) Modal tertutup dulu dengan aman (tidak pernah double-pop root route / layar hitam),
  /// 2) Observer tidak salah mengira penutupan modal sebagai pembatalan manual,
  /// 3) Tour langsung lanjut ke langkah berikutnya pada frame tepat setelah modal tertutup.
  void notifyActionAfterPop(String eventId) {
    if (!state.isActive) return;
    final steps = state.currentSteps;
    if (state.stepIndex < 0 || state.stepIndex >= steps.length) return;
    if (steps[state.stepIndex].expectedEvent != eventId) return;
    _expectingRoutePop = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _expectingRoutePop = false;
      notifyAction(eventId);
    });
  }

  void notifyAction(String eventId) {
    if (!state.isActive) return;
    final steps = state.currentSteps;
    if (state.stepIndex < 0 || state.stepIndex >= steps.length) return;
    final step = steps[state.stepIndex];
    if (step.expectedEvent != eventId) return;
    nextStep();
  }

  void nextStep() {
    if (!state.isActive) return;
    final steps = state.currentSteps;
    if (state.stepIndex + 1 >= steps.length) {
      unawaited(finishTour());
      return;
    }
    state = state.copyWith(stepIndex: state.stepIndex + 1);
  }

  void prevStep() {
    if (!state.isActive || state.stepIndex <= 0) return;
    state = state.copyWith(stepIndex: state.stepIndex - 1);
  }

  void goToStep(String stepId) {
    if (!state.isActive) return;
    final idx = state.currentSteps.indexWhere((s) => s.id == stepId);
    if (idx < 0 || idx == state.stepIndex) return;
    state = state.copyWith(stepIndex: idx);
  }

  Future<void> skipTour() async {
    final wasContextual = state.phase == AppTourPhase.contextual;
    final ctxId = state.contextualFeatureId;
    state = const AppTourState(phase: AppTourPhase.idle, stepIndex: 0);
    final prefs = await SharedPreferences.getInstance();
    if (wasContextual && ctxId != null) {
      await prefs.setBool(miniTourPrefKey(ctxId), true);
    } else {
      await prefs.setBool(prefKey, true);
    }
  }

  Future<void> finishTour() async {
    final wasContextual = state.phase == AppTourPhase.contextual;
    final ctxId = state.contextualFeatureId;
    state = const AppTourState(phase: AppTourPhase.idle, stepIndex: 0);
    final prefs = await SharedPreferences.getInstance();
    if (wasContextual && ctxId != null) {
      await prefs.setBool(miniTourPrefKey(ctxId), true);
    } else {
      await prefs.setBool(prefKey, true);
    }
  }

  Future<void> showWelcomeThenFinish() async {
    state = const AppTourState(phase: AppTourPhase.welcome, stepIndex: 0);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(prefKey, true);
  }

  void dismissWelcome() {
    if (state.phase != AppTourPhase.welcome) return;
    state = const AppTourState(phase: AppTourPhase.idle, stepIndex: 0);
  }

  Future<void> resetForFreshStart() async {
    state = const AppTourState(phase: AppTourPhase.idle, stepIndex: 0);
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(prefKey);
    for (final id in FimoMiniTourIds.all) {
      await prefs.remove(miniTourPrefKey(id));
    }
  }
}

final appTourProvider =
    StateNotifierProvider<AppTourNotifier, AppTourState>((ref) {
  return AppTourNotifier();
});

/// Overlay Tour Aplikasi:
/// - Potongan sorotan CERAH 100% (`PathFillType.evenOdd`) tanpa menggelapkan elemen target!
/// - `IgnorePointer` pada scrim agar user bisa langsung klik tombol & mengetik di kolom target.
/// - Bubble penjelasan gelap dengan panah segitiga menunjuk tepat ke elemen target + tombol Kembali/Lanjut.
class FimoAppTourOverlay extends ConsumerStatefulWidget {
  const FimoAppTourOverlay({super.key});

  @override
  ConsumerState<FimoAppTourOverlay> createState() => _FimoAppTourOverlayState();
}

class _FimoAppTourOverlayState extends ConsumerState<FimoAppTourOverlay> {
  Timer? _trackTimer;
  Rect? _targetRect;
  int _stepSeq = 0;
  bool _isProgrammaticNav = false;

  @override
  void initState() {
    super.initState();
    fimoTourNavigatorObserver.dialogDepth.addListener(_onPopupGateChanged);
    fimoTourNavigatorObserver.bottomSheetDepth.addListener(_onPopupGateChanged);
    FimoTourPopupGate.blockingPopupCount.addListener(_onPopupGateChanged);
    fimoTourNavigatorObserver.onRoutePopped = _handleUserRoutePopped;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final tour = ref.read(appTourProvider);
      if (tour.isActive) {
        _enterStep(tour);
      }
    });
  }

  @override
  void dispose() {
    _trackTimer?.cancel();
    fimoTourNavigatorObserver.dialogDepth.removeListener(_onPopupGateChanged);
    fimoTourNavigatorObserver.bottomSheetDepth
        .removeListener(_onPopupGateChanged);
    FimoTourPopupGate.blockingPopupCount.removeListener(_onPopupGateChanged);
    if (fimoTourNavigatorObserver.onRoutePopped == _handleUserRoutePopped) {
      fimoTourNavigatorObserver.onRoutePopped = null;
    }
    super.dispose();
  }

  void _onPopupGateChanged() {
    // Saat Tour tidak aktif, abaikan langsung agar pembukaan/penutupan modal,
    // bottom sheet, & dropdown di seluruh aplikasi 0 overhead rebuild overlay Tour!
    if (!mounted || !ref.read(appTourProvider).isActive) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final tour = ref.read(appTourProvider);
      if (!tour.isActive) return;
      setState(() {});
      final steps = tour.currentSteps;
      if (tour.stepIndex >= 0 && tour.stepIndex < steps.length) {
        _measureNow(steps[tour.stepIndex]);
      }
    });
  }

  void _runProgrammaticNav(VoidCallback action) {
    _isProgrammaticNav = true;
    try {
      action();
    } finally {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _isProgrammaticNav = false;
      });
    }
  }

  void _safePopToRoot() {
    final nav = fimoRootNavigatorKey.currentState;
    if (nav == null || !nav.canPop()) return;
    _runProgrammaticNav(() {
      nav.popUntil((route) => route.isFirst);
    });
  }

  void _safePopTop() {
    final nav = fimoRootNavigatorKey.currentState;
    if (nav == null || !nav.canPop()) return;
    _runProgrammaticNav(() {
      nav.pop();
    });
  }

  void _handleUserRoutePopped(Route<dynamic> route) {
    if (!mounted || _isProgrammaticNav) return;
    final notifier = ref.read(appTourProvider.notifier);
    if (notifier.isExpectingRoutePop) return;
    final tour = ref.read(appTourProvider);
    if (!tour.isActive) return;
    final steps = tour.currentSteps;
    if (tour.stepIndex < 0 || tour.stepIndex >= steps.length) return;
    final step = steps[tour.stepIndex];

    // User menutup bottom sheet secara manual (tombol X / swipe / Back) saat berada di langkah form
    if (route is ModalBottomSheetRoute && step.expectsBottomSheet) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        if (fimoTourNavigatorObserver.bottomSheetDepth.value > 0) return;
        final current = ref.read(appTourProvider);
        if (!current.isActive) return;
        final currentStep = current.currentSteps[current.stepIndex];
        if (currentStep.id.startsWith('wallet_')) {
          ref.read(appTourProvider.notifier).goToStep('add_wallet');
        } else if (currentStep.id.startsWith('fill_income_')) {
          ref.read(appTourProvider.notifier).goToStep('tap_activity_fab');
        } else if (currentStep.id.startsWith('fill_expense_')) {
          ref
              .read(appTourProvider.notifier)
              .goToStep('tap_activity_fab_expense');
        } else if (currentStep.id == 'mini_transfer_guide') {
          unawaited(ref.read(appTourProvider.notifier).finishTour());
        }
      });
      return;
    }

    // User menekan Back keluar dari halaman yang dibuka selama tour
    if (route is PageRoute) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        final current = ref.read(appTourProvider);
        if (!current.isActive) return;
        final currentStep = current.currentSteps[current.stepIndex];
        if (currentStep.id == 'add_wallet' ||
            currentStep.id.startsWith('wallet_')) {
          ref.read(appTourProvider.notifier).goToStep('open_manage_wallets');
        } else if (currentStep.id == 'create_saving_goal' ||
            currentStep.id == 'deposit_saving') {
          ref.read(appTourProvider.notifier).goToStep('open_saving');
        } else if (currentStep.id == 'mini_statement_guide' ||
            currentStep.id == 'mini_categories_guide') {
          unawaited(ref.read(appTourProvider.notifier).finishTour());
        }
      });
    }
  }

  void _startTracking(AppTourStep step) {
    _trackTimer?.cancel();
    if (step.targetKey == null) {
      if (_targetRect != null && mounted) {
        setState(() => _targetRect = null);
      }
      return;
    }
    _measureNow(step);
    _trackTimer = Timer.periodic(
      const Duration(milliseconds: 90),
      (_) => _measureNow(step),
    );
  }

  void _measureNow(AppTourStep step) {
    if (!mounted) return;
    final key = step.targetKey;
    if (key == null) return;
    final targetCtx = key.currentContext;
    final overlayBox = context.findRenderObject();
    if (targetCtx == null || overlayBox is! RenderBox || !overlayBox.hasSize) {
      if (_targetRect != null) setState(() => _targetRect = null);
      return;
    }
    final targetBox = targetCtx.findRenderObject();
    if (targetBox is! RenderBox || !targetBox.hasSize || !targetBox.attached) {
      if (_targetRect != null) setState(() => _targetRect = null);
      return;
    }

    final rect = MatrixUtils.transformRect(
      targetBox.getTransformTo(overlayBox),
      Offset.zero & targetBox.size,
    );
    if (rect.width <= 0 || rect.height <= 0) return;

    final prev = _targetRect;
    if (prev == null ||
        (prev.left - rect.left).abs() > 1.0 ||
        (prev.top - rect.top).abs() > 1.0 ||
        (prev.width - rect.width).abs() > 1.0 ||
        (prev.height - rect.height).abs() > 1.0) {
      setState(() => _targetRect = rect);
    }
  }

  void _enterStep(AppTourState tour) {
    final steps = tour.currentSteps;
    if (tour.stepIndex < 0 || tour.stepIndex >= steps.length) return;
    final step = steps[tour.stepIndex];
    final seq = ++_stepSeq;

    if (step.popToRootOnEnter) {
      _safePopToRoot();
    }
    if (step.rootTabIndex != null &&
        ref.read(selectedNavIndexProvider) != step.rootTabIndex) {
      ref.read(selectedNavIndexProvider.notifier).state = step.rootTabIndex!;
    }

    setState(() => _targetRect = null);
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted || seq != _stepSeq) return;
      final targetCtx = step.targetKey?.currentContext;
      final overlayBox = context.findRenderObject();
      if (targetCtx != null && overlayBox is RenderBox && overlayBox.hasSize) {
        final targetBox = targetCtx.findRenderObject();
        if (targetBox is RenderBox && targetBox.hasSize && targetBox.attached) {
          final pos =
              targetBox.localToGlobal(Offset.zero, ancestor: overlayBox);
          final rect = pos & targetBox.size;
          final needsScroll =
              rect.top < 72 || rect.bottom > overlayBox.size.height - 230;
          if (needsScroll) {
            try {
              await Scrollable.ensureVisible(
                targetCtx,
                alignment: 0.18,
                duration: const Duration(milliseconds: 220),
                curve: Curves.easeOutCubic,
              );
            } catch (_) {}
          }
        }
      }
      if (!mounted || seq != _stepSeq) return;
      _startTracking(step);
    });
  }

  void _handleManualNext(AppTourState tour, AppTourStep step, bool isLast) {
    if (isLast) {
      if (tour.phase == AppTourPhase.contextual) {
        _finishContextualOnly();
      } else {
        _completeMainAndReturnHome();
      }
      return;
    }
    HapticFeedback.lightImpact();

    switch (step.id) {
      case 'open_profile':
        ref.read(selectedNavIndexProvider.notifier).state = 3;
        if (kFimoAppTourSteps[ref.read(appTourProvider).stepIndex].id ==
            'open_profile') {
          ref.read(appTourProvider.notifier).nextStep();
        }
        return;
      case 'open_manage_wallets':
        if (FimoTourActions.openManageWallets != null) {
          FimoTourActions.openManageWallets!.call();
          return;
        }
        break;
      case 'add_wallet':
        if (FimoTourActions.openAddWalletForm != null) {
          FimoTourActions.openAddWalletForm!.call();
          return;
        }
        break;
      case 'open_activity_income':
        ref.read(selectedNavIndexProvider.notifier).state = 1;
        if (kFimoAppTourSteps[ref.read(appTourProvider).stepIndex].id ==
            'open_activity_income') {
          ref.read(appTourProvider.notifier).nextStep();
        }
        return;
      case 'tap_activity_fab':
        if (FimoTourActions.expandActivityFab != null) {
          FimoTourActions.expandActivityFab!.call();
          return;
        }
        break;
      case 'tap_income_pill':
        if (FimoTourActions.openIncomeForm != null) {
          FimoTourActions.openIncomeForm!.call();
          return;
        }
        break;
      case 'open_budget':
        ref.read(selectedNavIndexProvider.notifier).state = 2;
        if (kFimoAppTourSteps[ref.read(appTourProvider).stepIndex].id ==
            'open_budget') {
          ref.read(appTourProvider.notifier).nextStep();
        }
        return;
      case 'open_saving':
        if (FimoTourActions.openSavingScreen != null) {
          FimoTourActions.openSavingScreen!.call();
          return;
        }
        break;
      case 'tap_activity_fab_expense':
        if (FimoTourActions.expandActivityFab != null) {
          FimoTourActions.expandActivityFab!.call();
          return;
        }
        break;
      case 'tap_expense_pill':
        if (FimoTourActions.openExpenseForm != null) {
          FimoTourActions.openExpenseForm!.call();
          return;
        }
        break;
    }

    ref.read(appTourProvider.notifier).nextStep();
  }

  void _handleManualPrev(AppTourState tour, AppTourStep step) {
    if (tour.stepIndex <= 0) return;
    HapticFeedback.selectionClick();
    FocusManager.instance.primaryFocus?.unfocus();

    // Tutup popup/halaman/bottom sheet yang dibuka oleh langkah saat ini agar Kembali selalu bersih
    switch (step.id) {
      case 'open_manage_wallets':
        ref.read(selectedNavIndexProvider.notifier).state = 0;
        ref.read(appTourProvider.notifier).prevStep();
        return;
      case 'add_wallet':
        _safePopTop();
        ref.read(appTourProvider.notifier).prevStep();
        return;
      case 'wallet_design':
        _safePopTop();
        ref.read(appTourProvider.notifier).prevStep();
        return;
      case 'open_activity_income':
        _safePopToRoot();
        ref.read(selectedNavIndexProvider.notifier).state = 3;
        ref.read(appTourProvider.notifier).goToStep('open_manage_wallets');
        return;
      case 'tap_activity_fab':
        FimoTourActions.setActivityFabExpanded?.call(false);
        ref.read(appTourProvider.notifier).prevStep();
        return;
      case 'tap_income_pill':
        FimoTourActions.setActivityFabExpanded?.call(false);
        ref.read(appTourProvider.notifier).prevStep();
        return;
      case 'fill_income_amount':
        _safePopTop();
        ref.read(appTourProvider.notifier).prevStep();
        WidgetsBinding.instance.addPostFrameCallback((_) {
          FimoTourActions.setActivityFabExpanded?.call(true);
        });
        return;
      case 'open_budget':
        _safePopToRoot();
        ref.read(selectedNavIndexProvider.notifier).state = 1;
        ref.read(appTourProvider.notifier).goToStep('tap_activity_fab');
        return;
      case 'add_budget_needs':
        _safePopToRoot();
        ref.read(appTourProvider.notifier).prevStep();
        return;
      case 'open_saving':
        _safePopToRoot();
        ref.read(selectedNavIndexProvider.notifier).state = 2;
        ref.read(appTourProvider.notifier).prevStep();
        return;
      case 'create_saving_goal':
        _safePopTop();
        ref.read(appTourProvider.notifier).prevStep();
        return;
      case 'tap_activity_fab_expense':
        FimoTourActions.setActivityFabExpanded?.call(false);
        _safePopToRoot();
        ref.read(selectedNavIndexProvider.notifier).state = 0;
        ref.read(appTourProvider.notifier).goToStep('open_saving');
        return;
      case 'tap_expense_pill':
        FimoTourActions.setActivityFabExpanded?.call(false);
        ref.read(appTourProvider.notifier).prevStep();
        return;
      case 'fill_expense_amount':
        _safePopTop();
        ref.read(appTourProvider.notifier).prevStep();
        WidgetsBinding.instance.addPostFrameCallback((_) {
          FimoTourActions.setActivityFabExpanded?.call(true);
        });
        return;
      case 'check_budget_result':
        _safePopToRoot();
        ref.read(selectedNavIndexProvider.notifier).state = 1;
        ref
            .read(appTourProvider.notifier)
            .goToStep('tap_activity_fab_expense');
        return;
    }

    ref.read(appTourProvider.notifier).prevStep();
  }

  Future<void> _finishContextualOnly() async {
    HapticFeedback.selectionClick();
    _trackTimer?.cancel();
    await ref.read(appTourProvider.notifier).finishTour();
  }

  Future<void> _completeMainAndReturnHome() async {
    HapticFeedback.mediumImpact();
    _trackTimer?.cancel();
    _safePopToRoot();
    ref.read(selectedNavIndexProvider.notifier).state = 0;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final homeCtx = FimoTourKeys.walletDeck.currentContext;
      if (homeCtx != null) {
        final scrollable = Scrollable.maybeOf(homeCtx);
        if (scrollable != null && scrollable.position.hasPixels) {
          scrollable.position.animateTo(
            0,
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
          );
        }
      }
    });
    await ref.read(appTourProvider.notifier).showWelcomeThenFinish();
  }

  Future<void> _skip() async {
    HapticFeedback.selectionClick();
    _trackTimer?.cancel();
    await ref.read(appTourProvider.notifier).skipTour();
  }

  @override
  Widget build(BuildContext context) {
    final tour = ref.watch(appTourProvider);
    final onboardingDone = ref.watch(onboardingCompletedProvider);

    ref.listen<AppTourState>(appTourProvider, (prev, next) {
      if (next.isActive &&
          (prev?.phase != next.phase ||
              prev?.stepIndex != next.stepIndex ||
              prev?.contextualFeatureId != next.contextualFeatureId)) {
        _enterStep(next);
      } else if (!next.isActive) {
        _trackTimer?.cancel();
        if (_targetRect != null) setState(() => _targetRect = null);
      }
    });

    ref.listen<int>(selectedNavIndexProvider, (prev, next) {
      if (ref.read(appTourProvider).phase != AppTourPhase.active) return;
      if (next == 3) {
        ref
            .read(appTourProvider.notifier)
            .notifyAction(FimoTourEvents.openedProfileTab);
      } else if (next == 1) {
        ref
            .read(appTourProvider.notifier)
            .notifyAction(FimoTourEvents.openedActivityTab);
      } else if (next == 2) {
        ref
            .read(appTourProvider.notifier)
            .notifyAction(FimoTourEvents.openedBudgetTab);
      }
    });

    if (!onboardingDone || tour.phase == AppTourPhase.idle) {
      return const SizedBox.shrink();
    }

    final s = ref.watch(appStringsProvider);
    if (tour.phase == AppTourPhase.prompt) {
      return _buildPromptCard(context, s);
    }
    if (tour.phase == AppTourPhase.welcome) {
      final profile = ref.watch(userProfileProvider);
      return _TourWelcomeCelebration(
        strings: s,
        displayName: profile.displayName,
        onComplete: () => ref.read(appTourProvider.notifier).dismissWelcome(),
      );
    }

    final steps = tour.currentSteps;
    if (steps.isEmpty) return const SizedBox.shrink();
    final stepIndex = tour.stepIndex.clamp(0, steps.length - 1);
    final step = steps[stepIndex];

    // Sembunyikan sementara overlay Tour ketika DatePicker / AlertDialog / Dropdown /
    // BottomSheet ad-hoc sedang terbuka di atas langkah Tour agar layar 100% bersih & bisa diklik.
    final hasBlockingDialog = fimoTourNavigatorObserver.dialogDepth.value > 0;
    final hasBlockingDropdown = FimoTourPopupGate.blockingPopupCount.value > 0;
    final hasBlockingSheet = !step.expectsBottomSheet &&
        fimoTourNavigatorObserver.bottomSheetDepth.value > 0;
    if (hasBlockingDialog || hasBlockingDropdown || hasBlockingSheet) {
      return const SizedBox.shrink();
    }

    return _buildCoachMarkOverlay(
      context,
      tour: tour,
      s: s,
      step: step,
      stepIndex: stepIndex,
      totalSteps: steps.length,
    );
  }

  Widget _buildPromptCard(BuildContext context, AppStrings s) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Material(
      color: Colors.black.withValues(alpha: 0.34),
      child: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 26),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 360),
              child: Container(
                key: const Key('app_tour_prompt_card'),
                padding: const EdgeInsets.fromLTRB(24, 26, 24, 22),
                decoration: BoxDecoration(
                  color: isDark ? AppColors.darkSurface : Colors.white,
                  borderRadius: BorderRadius.circular(18),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.22),
                      blurRadius: 24,
                      offset: const Offset(0, 10),
                    ),
                  ],
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.explore_outlined,
                      size: 46,
                      color: isDark
                          ? AppColors.primaryLight
                          : AppColors.primary,
                    ),
                    const SizedBox(height: 16),
                    Text(
                      s.tr('Yuk ikut tour singkat', "Let's take a quick tour"),
                      textAlign: TextAlign.center,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w800,
                        fontSize: 17.5,
                        letterSpacing: -0.2,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      s.tr(
                        'Pelajari alur utama: atur dompet, catat pemasukan, bikin anggaran, target tabungan & pantau pengeluaran dalam sekejap.',
                        'Learn the core flow: set up wallets, log income, create budgets, saving goals & track expenses quickly.',
                      ),
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontSize: 13,
                        height: 1.4,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 22),
                    SizedBox(
                      width: 210,
                      height: 44,
                      child: FilledButton(
                        key: const Key('tour_prompt_start_btn'),
                        style: FilledButton.styleFrom(
                          backgroundColor: AppColors.primary,
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                        onPressed: () {
                          HapticFeedback.lightImpact();
                          ref.read(appTourProvider.notifier).startTour();
                        },
                        child: Text(
                          s.tr('Mulai Tour', 'Take a tour'),
                          style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 13.5,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    GestureDetector(
                      key: const Key('tour_prompt_skip_btn'),
                      behavior: HitTestBehavior.opaque,
                      onTap: _skip,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        child: Text(
                          s.tr(
                            'Lewati tour singkat ini',
                            'Skip this short & sweet tour',
                          ),
                          style: TextStyle(
                            fontSize: 12.2,
                            fontWeight: FontWeight.w600,
                            color: theme.colorScheme.onSurfaceVariant,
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
  }

  Widget _buildCoachMarkOverlay(
    BuildContext context, {
    required AppTourState tour,
    required AppStrings s,
    required AppTourStep step,
    required int stepIndex,
    required int totalSteps,
  }) {
    final screen = MediaQuery.sizeOf(context);
    final padding = MediaQuery.paddingOf(context);
    final topSafe = padding.top + 10;
    final keyboardInset = MediaQuery.viewInsetsOf(context).bottom;
    final bottomSafe =
        keyboardInset > 0 ? (keyboardInset + 10) : (padding.bottom + 14);

    Rect? holeRect;
    if (_targetRect != null) {
      final p = step.cutoutPadding;
      final inflated = Rect.fromLTRB(
        _targetRect!.left - p.left,
        _targetRect!.top - p.top,
        _targetRect!.right + p.right,
        _targetRect!.bottom + p.bottom,
      );
      final left =
          inflated.left.clamp(4.0, math.max(4.0, screen.width - 24)).toDouble();
      final top =
          inflated.top.clamp(4.0, math.max(4.0, screen.height - 24)).toDouble();
      final right =
          inflated.right.clamp(left + 16, screen.width - 4.0).toDouble();
      final bottom =
          inflated.bottom.clamp(top + 16, screen.height - 4.0).toDouble();
      holeRect = Rect.fromLTRB(left, top, right, bottom);
    }

    final usableTop = topSafe;
    final usableBottom = screen.height - bottomSafe;
    final spaceBelow = holeRect != null ? (usableBottom - holeRect.bottom) : 0.0;
    final spaceAbove = holeRect != null ? (holeRect.top - usableTop) : 0.0;
    // Bubble gabungan (keterangan + tombol Kembali/Lanjut tepat di bawahnya) butuh ~195px
    final bool placeBelow =
        holeRect == null ? true : (spaceBelow >= 205 || spaceBelow >= spaceAbove);

    final double bubbleWidth = math.min(screen.width - 32, 344.0);
    double bubbleLeft = 16.0;
    double arrowOffsetFromBubbleLeft = bubbleWidth / 2;
    if (holeRect != null) {
      bubbleLeft = (holeRect.center.dx - (bubbleWidth / 2))
          .clamp(16.0, math.max(16.0, screen.width - bubbleWidth - 16.0))
          .toDouble();
      arrowOffsetFromBubbleLeft = (holeRect.center.dx - bubbleLeft)
          .clamp(22.0, bubbleWidth - 22.0)
          .toDouble();
    }

    final isFirst = stepIndex == 0;
    final isLast = stepIndex == totalSteps - 1;
    final isContextual = tour.phase == AppTourPhase.contextual;
    final progress = (stepIndex + 1) / totalSteps;

    const bubbleColor = Color(0xFF1E242B);

    final tooltipBody = Material(
      color: Colors.transparent,
      child: Container(
        key: Key('app_tour_step_card_${step.id}'),
        width: bubbleWidth,
        padding: const EdgeInsets.fromLTRB(16, 14, 14, 14),
        decoration: BoxDecoration(
          color: bubbleColor,
          borderRadius: BorderRadius.circular(14),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.28),
              blurRadius: 20,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Text(
                    s.tr(step.titleId, step.titleEn),
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 14,
                      fontWeight: FontWeight.w800,
                      height: 1.25,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                GestureDetector(
                  key: const Key('tour_step_skip_btn'),
                  behavior: HitTestBehavior.opaque,
                  onTap: _skip,
                  child: const Padding(
                    padding: EdgeInsets.all(2),
                    child: Icon(
                      Icons.close_rounded,
                      size: 18,
                      color: Color(0xFF9CA3AF),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              s.tr(step.descId, step.descEn),
              style: const TextStyle(
                color: Color(0xFFD1D5DB),
                fontSize: 12.2,
                height: 1.42,
                fontWeight: FontWeight.w400,
              ),
            ),
            const SizedBox(height: 11),
            ClipRRect(
              borderRadius: BorderRadius.circular(99),
              child: Container(
                height: 3.5,
                width: double.infinity,
                color: Colors.white.withValues(alpha: 0.16),
                alignment: Alignment.centerLeft,
                child: FractionallySizedBox(
                  widthFactor: progress.clamp(0.0, 1.0),
                  child: Container(
                    decoration: BoxDecoration(
                      color: AppColors.primaryLight,
                      borderRadius: BorderRadius.circular(99),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 12),
            // Tombol Kembali & Lanjut SELALU menempel rapi tepat di bawah keterangan
            // (tidak pernah loncat atas-bawah antar langkah!)
            Row(
              children: [
                if (!isFirst) ...[
                  Expanded(
                    child: SizedBox(
                      height: 38,
                      child: FilledButton(
                        key: const Key('tour_step_prev_btn'),
                        style: FilledButton.styleFrom(
                          backgroundColor: Colors.white,
                          foregroundColor: const Color(0xFF1E242B),
                          elevation: 0,
                          padding: const EdgeInsets.symmetric(horizontal: 10),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                        onPressed: () => _handleManualPrev(tour, step),
                        child: Text(
                          s.tr('Kembali', 'Back'),
                          style: const TextStyle(
                            fontSize: 12.8,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                ],
                Expanded(
                  child: SizedBox(
                    height: 38,
                    child: FilledButton(
                      key: const Key('tour_step_next_btn'),
                      style: FilledButton.styleFrom(
                        backgroundColor: AppColors.primary,
                        foregroundColor: Colors.white,
                        elevation: 0,
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                      onPressed: () => _handleManualNext(tour, step, isLast),
                      child: Text(
                        isLast
                            ? (isContextual
                                ? s.tr('Mengerti', 'Got it')
                                : s.tr('Selesai', 'Finish'))
                            : s.tr('Lanjut', 'Next'),
                        style: const TextStyle(
                          fontSize: 12.8,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );

    final tooltipWithArrow = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (holeRect != null && placeBelow)
          IgnorePointer(
            child: Padding(
              padding: EdgeInsets.only(left: arrowOffsetFromBubbleLeft - 8),
              child: const CustomPaint(
                size: Size(16, 8),
                painter: _BubbleArrowPainter(
                  color: bubbleColor,
                  pointUp: true,
                ),
              ),
            ),
          ),
        tooltipBody,
        if (holeRect != null && !placeBelow)
          IgnorePointer(
            child: Padding(
              padding: EdgeInsets.only(left: arrowOffsetFromBubbleLeft - 8),
              child: const CustomPaint(
                size: Size(16, 8),
                painter: _BubbleArrowPainter(
                  color: bubbleColor,
                  pointUp: false,
                ),
              ),
            ),
          ),
      ],
    );

    return Stack(
      fit: StackFit.expand,
      children: [
        // 1. Cutout PathFillType.evenOdd: area di dalam holeRect 100% BENING/TERANG & bisa diklik/diketik,
        //    sedangkan SELURUH area gelap di luar holeRect memblokir sentuhan agar user tidak salah pencet!
        _TourOutsideTapBlocker(
          key: const Key('tour_outside_tap_blocker'),
          holeRect: holeRect,
          targetKey: step.targetKey,
          cutoutPadding: step.cutoutPadding,
          child: CustomPaint(
            painter: _CrystalClearCutoutPainter(
              holeRect: holeRect,
              borderRadius: step.highlightRadius,
              scrimColor: Colors.black.withValues(alpha: 0.36),
              borderColor: AppColors.primary,
            ),
            child: const SizedBox.expand(),
          ),
        ),

        // 2. Bubble penjelasan + tombol Kembali/Lanjut terpadu tepat di bawah (atau atas) target
        if (holeRect == null)
          Positioned(
            left: 16,
            right: 16,
            top: usableTop + 24,
            child: Center(child: tooltipBody),
          )
        else if (placeBelow)
          Positioned(
            left: bubbleLeft,
            top: (holeRect.bottom + 8).clamp(
              usableTop,
              math.max(usableTop, usableBottom - 210),
            ),
            child: tooltipWithArrow,
          )
        else
          Positioned(
            left: bubbleLeft,
            bottom: (screen.height - holeRect.top + 8).clamp(
              bottomSafe,
              math.max(bottomSafe, screen.height - usableTop - 210),
            ),
            child: tooltipWithArrow,
          ),
      ],
    );
  }
}

/// Memblokir seluruh sentuhan/klik DI LUAR area target yang disorot saat Tour aktif,
/// namun meloloskan 100% sentuhan/ketikan DI DALAM sorotan langsung ke elemen target
/// (termasuk mengecek posisi live `targetKey` agar target beranimasi selalu langsung bisa diklik).
class _TourOutsideTapBlocker extends SingleChildRenderObjectWidget {
  const _TourOutsideTapBlocker({
    super.key,
    required this.holeRect,
    required this.targetKey,
    required this.cutoutPadding,
    required super.child,
  });

  final Rect? holeRect;
  final GlobalKey? targetKey;
  final EdgeInsets cutoutPadding;

  @override
  RenderObject createRenderObject(BuildContext context) {
    return _RenderTourOutsideTapBlocker(
      holeRect: holeRect,
      targetKey: targetKey,
      cutoutPadding: cutoutPadding,
    );
  }

  @override
  void updateRenderObject(
    BuildContext context,
    covariant _RenderTourOutsideTapBlocker renderObject,
  ) {
    renderObject
      ..holeRect = holeRect
      ..targetKey = targetKey
      ..cutoutPadding = cutoutPadding;
  }
}

class _RenderTourOutsideTapBlocker extends RenderProxyBox {
  _RenderTourOutsideTapBlocker({
    this.holeRect,
    this.targetKey,
    this.cutoutPadding = EdgeInsets.zero,
  });

  Rect? holeRect;
  GlobalKey? targetKey;
  EdgeInsets cutoutPadding;

  Rect? _computeLiveTargetRect() {
    final targetCtx = targetKey?.currentContext;
    if (targetCtx == null) return null;
    final targetObj = targetCtx.findRenderObject();
    if (targetObj is! RenderBox || !targetObj.hasSize || !targetObj.attached) {
      return null;
    }
    final raw = MatrixUtils.transformRect(
      targetObj.getTransformTo(this),
      Offset.zero & targetObj.size,
    );
    if (raw.width <= 0 || raw.height <= 0) return null;
    return Rect.fromLTRB(
      raw.left - cutoutPadding.left,
      raw.top - cutoutPadding.top,
      raw.right + cutoutPadding.right,
      raw.bottom + cutoutPadding.bottom,
    );
  }

  @override
  bool hitTest(BoxHitTestResult result, {required Offset position}) {
    if (!size.contains(position)) return false;
    // Cek lubang sorotan aktif maupun posisi live targetKey (0ms lag meski target sedang animasi)
    if (holeRect != null && holeRect!.contains(position)) {
      return false;
    }
    final liveRect = _computeLiveTargetRect();
    if (liveRect != null && liveRect.contains(position)) {
      return false;
    }
    // Titik berada di area gelap di luar sorotan -> serap agar tidak bisa salah klik
    result.add(BoxHitTestEntry(this, position));
    return true;
  }
}

/// Painter cutout dengan `PathFillType.evenOdd`: 100% stabil di Android Impeller/Skia & Flutter Web,
/// memastikan area tombol/kolom yang disorot BENAR-BENAR CERAH (0% gelap) tanpa tertutup scrim.
class _CrystalClearCutoutPainter extends CustomPainter {
  const _CrystalClearCutoutPainter({
    required this.holeRect,
    required this.borderRadius,
    required this.scrimColor,
    required this.borderColor,
  });

  final Rect? holeRect;
  final double borderRadius;
  final Color scrimColor;
  final Color borderColor;

  @override
  void paint(Canvas canvas, Size size) {
    final scrimPaint = Paint()..color = scrimColor;

    if (holeRect == null) {
      canvas.drawRect(Offset.zero & size, scrimPaint);
      return;
    }

    final rrect = RRect.fromRectAndRadius(
      holeRect!,
      Radius.circular(borderRadius),
    );
    final path = Path()
      ..fillType = PathFillType.evenOdd
      ..addRect(Offset.zero & size)
      ..addRRect(rrect);
    canvas.drawPath(path, scrimPaint);

    // Bingkai ganda: halo putih lembut + garis tegas warna tema agar area sorotan menonjol jelas
    final innerHaloPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.92)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.2;
    canvas.drawRRect(rrect, innerHaloPaint);

    final borderPaint = Paint()
      ..color = borderColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.2;
    canvas.drawRRect(rrect, borderPaint);
  }

  @override
  bool shouldRepaint(covariant _CrystalClearCutoutPainter oldDelegate) {
    return oldDelegate.holeRect != holeRect ||
        oldDelegate.borderRadius != borderRadius ||
        oldDelegate.scrimColor != scrimColor ||
        oldDelegate.borderColor != borderColor;
  }
}

class _BubbleArrowPainter extends CustomPainter {
  const _BubbleArrowPainter({
    required this.color,
    required this.pointUp,
  });

  final Color color;
  final bool pointUp;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.fill;
    final path = Path();
    if (pointUp) {
      path
        ..moveTo(0, size.height)
        ..lineTo(size.width / 2, 0)
        ..lineTo(size.width, size.height)
        ..close();
    } else {
      path
        ..moveTo(0, 0)
        ..lineTo(size.width / 2, size.height)
        ..lineTo(size.width, 0)
        ..close();
    }
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant _BubbleArrowPainter oldDelegate) {
    return oldDelegate.color != color || oldDelegate.pointUp != pointUp;
  }
}

/// Layar sambutan "Selamat Datang" beranimasi setelah user menyelesaikan Tour Aplikasi,
/// lalu otomatis masuk mulus ke Beranda (atau langsung masuk saat menekan tombol).
class _TourWelcomeCelebration extends StatefulWidget {
  const _TourWelcomeCelebration({
    required this.strings,
    required this.displayName,
    required this.onComplete,
  });

  final AppStrings strings;
  final String displayName;
  final VoidCallback onComplete;

  @override
  State<_TourWelcomeCelebration> createState() =>
      _TourWelcomeCelebrationState();
}

class _TourWelcomeCelebrationState extends State<_TourWelcomeCelebration>
    with TickerProviderStateMixin {
  late final AnimationController _enterCtrl;
  late final AnimationController _progressCtrl;
  late final AnimationController _exitCtrl;
  bool _exiting = false;

  @override
  void initState() {
    super.initState();
    _enterCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 950),
    )..forward();

    _progressCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2700),
    )..forward();

    _exitCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 300),
    );

    _progressCtrl.addStatusListener((status) {
      if (status == AnimationStatus.completed) {
        _triggerExit();
      }
    });
  }

  @override
  void dispose() {
    _enterCtrl.dispose();
    _progressCtrl.dispose();
    _exitCtrl.dispose();
    super.dispose();
  }

  Future<void> _triggerExit() async {
    if (_exiting || !mounted) return;
    _exiting = true;
    await _exitCtrl.forward();
    if (mounted) {
      widget.onComplete();
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final s = widget.strings;
    final rawName = widget.displayName.trim();
    final hasCustomName =
        rawName.isNotEmpty && rawName.toLowerCase() != 'fimo by daysheet';
    final headline = hasCustomName
        ? s.tr('Selamat Datang, $rawName!', 'Welcome, $rawName!')
        : s.tr('Selamat Datang di fimo!', 'Welcome to fimo!');

    final cardFade = CurvedAnimation(
      parent: _enterCtrl,
      curve: const Interval(0.0, 0.45, curve: Curves.easeOut),
    );
    final cardScale = Tween<double>(begin: 0.86, end: 1.0).animate(
      CurvedAnimation(
        parent: _enterCtrl,
        curve: const Interval(0.0, 0.65, curve: Curves.easeOutBack),
      ),
    );
    final badgeScale = Tween<double>(begin: 0.25, end: 1.0).animate(
      CurvedAnimation(
        parent: _enterCtrl,
        curve: const Interval(0.12, 0.78, curve: Curves.elasticOut),
      ),
    );
    final burstProgress = CurvedAnimation(
      parent: _enterCtrl,
      curve: const Interval(0.1, 1.0, curve: Curves.easeOutCubic),
    );
    final textSlide = Tween<Offset>(
      begin: const Offset(0, 0.16),
      end: Offset.zero,
    ).animate(
      CurvedAnimation(
        parent: _enterCtrl,
        curve: const Interval(0.28, 0.82, curve: Curves.easeOutCubic),
      ),
    );
    final textFade = CurvedAnimation(
      parent: _enterCtrl,
      curve: const Interval(0.28, 0.78, curve: Curves.easeOut),
    );

    return AnimatedBuilder(
      animation: Listenable.merge([_enterCtrl, _progressCtrl, _exitCtrl]),
      builder: (context, _) {
        final exitOpacity = (1.0 - _exitCtrl.value).clamp(0.0, 1.0);
        final exitScale = 1.0 + (_exitCtrl.value * 0.04);
        return Opacity(
          opacity: exitOpacity,
          child: Material(
            color: Colors.transparent,
            child: Container(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: isDark
                      ? [
                          AppColors.primaryDeep.withValues(alpha: 0.94),
                          AppColors.darkBackground.withValues(alpha: 0.97),
                        ]
                      : [
                          AppColors.primaryDeep.withValues(alpha: 0.88),
                          AppColors.primary.withValues(alpha: 0.92),
                        ],
                ),
              ),
              child: SafeArea(
                child: Center(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 26),
                    child: Transform.scale(
                      scale: cardScale.value * exitScale,
                      child: Opacity(
                        opacity: cardFade.value,
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 360),
                          child: Container(
                            key: const Key('app_tour_welcome_card'),
                            padding: const EdgeInsets.fromLTRB(24, 30, 24, 22),
                            decoration: BoxDecoration(
                              color:
                                  isDark ? AppColors.darkSurface : Colors.white,
                              borderRadius: BorderRadius.circular(26),
                              boxShadow: [
                                BoxShadow(
                                  color: Colors.black.withValues(alpha: 0.24),
                                  blurRadius: 30,
                                  offset: const Offset(0, 14),
                                ),
                              ],
                            ),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                SizedBox(
                                  width: 124,
                                  height: 124,
                                  child: Stack(
                                    alignment: Alignment.center,
                                    children: [
                                      Positioned.fill(
                                        child: CustomPaint(
                                          painter: _WelcomeBurstPainter(
                                            progress: burstProgress.value,
                                            primary: AppColors.primary,
                                            accent: AppColors.primaryLight,
                                            cyan: AppColors.cyan,
                                          ),
                                        ),
                                      ),
                                      Transform.scale(
                                        scale: badgeScale.value,
                                        child: Container(
                                          width: 78,
                                          height: 78,
                                          decoration: BoxDecoration(
                                            shape: BoxShape.circle,
                                            gradient: LinearGradient(
                                              begin: Alignment.topLeft,
                                              end: Alignment.bottomRight,
                                              colors: [
                                                AppColors.primary,
                                                AppColors.primaryLight,
                                              ],
                                            ),
                                            boxShadow: [
                                              BoxShadow(
                                                color: AppColors.primary
                                                    .withValues(alpha: 0.36),
                                                blurRadius: 18,
                                                offset: const Offset(0, 6),
                                              ),
                                            ],
                                          ),
                                          child: const Icon(
                                            Icons.check_rounded,
                                            color: Colors.white,
                                            size: 42,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(height: 12),
                                SlideTransition(
                                  position: textSlide,
                                  child: FadeTransition(
                                    opacity: textFade,
                                    child: Column(
                                      children: [
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 11,
                                            vertical: 4,
                                          ),
                                          decoration: BoxDecoration(
                                            color: AppColors.primary
                                                .withValues(alpha: 0.12),
                                            borderRadius:
                                                BorderRadius.circular(99),
                                          ),
                                          child: Text(
                                            s.tr(
                                              'TOUR SELESAI',
                                              'TOUR COMPLETE',
                                            ),
                                            style: TextStyle(
                                              color: isDark
                                                  ? AppColors.primaryLight
                                                  : AppColors.primaryDeep,
                                              fontSize: 10.5,
                                              fontWeight: FontWeight.w800,
                                              letterSpacing: 0.8,
                                            ),
                                          ),
                                        ),
                                        const SizedBox(height: 12),
                                        Text(
                                          headline,
                                          textAlign: TextAlign.center,
                                          style: theme.textTheme.titleLarge
                                              ?.copyWith(
                                            fontWeight: FontWeight.w800,
                                            fontSize: 20,
                                            letterSpacing: -0.3,
                                          ),
                                        ),
                                        const SizedBox(height: 8),
                                        Text(
                                          s.tr(
                                            'Kamu sudah siap mencatat keuangan, atur anggaran, dan capai target tabunganmu bersama fimo by daysheet.',
                                            'You are all set to track finances, manage budgets, and achieve your saving goals with fimo by daysheet.',
                                          ),
                                          textAlign: TextAlign.center,
                                          style: theme.textTheme.bodySmall
                                              ?.copyWith(
                                            fontSize: 13,
                                            height: 1.45,
                                            color: theme
                                                .colorScheme.onSurfaceVariant,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 20),
                                ClipRRect(
                                  borderRadius: BorderRadius.circular(99),
                                  child: Container(
                                    height: 4,
                                    width: double.infinity,
                                    color: theme.dividerColor
                                        .withValues(alpha: 0.25),
                                    alignment: Alignment.centerLeft,
                                    child: FractionallySizedBox(
                                      widthFactor:
                                          _progressCtrl.value.clamp(0.0, 1.0),
                                      child: Container(
                                        decoration: BoxDecoration(
                                          color: AppColors.primary,
                                          borderRadius:
                                              BorderRadius.circular(99),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 16),
                                SizedBox(
                                  width: double.infinity,
                                  height: 46,
                                  child: FilledButton(
                                    key: const Key('tour_welcome_home_btn'),
                                    style: FilledButton.styleFrom(
                                      backgroundColor: AppColors.primary,
                                      foregroundColor: Colors.white,
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(14),
                                      ),
                                    ),
                                    onPressed: () {
                                      HapticFeedback.lightImpact();
                                      _triggerExit();
                                    },
                                    child: Text(
                                      s.tr(
                                        'Masuk ke Beranda',
                                        'Go to Home',
                                      ),
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w800,
                                        fontSize: 14,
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
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _WelcomeBurstPainter extends CustomPainter {
  const _WelcomeBurstPainter({
    required this.progress,
    required this.primary,
    required this.accent,
    required this.cyan,
  });

  final double progress;
  final Color primary;
  final Color accent;
  final Color cyan;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final ringOpacity = (1.0 - progress).clamp(0.0, 1.0);

    if (ringOpacity > 0.01) {
      final ringPaint = Paint()
        ..color = primary.withValues(alpha: ringOpacity * 0.35)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.4;
      canvas.drawCircle(center, 34 + (progress * 26), ringPaint);
    }

    final colors = [
      primary,
      accent,
      cyan,
      const Color(0xFFF59E0B),
      primary,
      accent,
      cyan,
      const Color(0xFF10B981),
    ];

    final dotFade = progress < 0.7
        ? (progress / 0.7).clamp(0.0, 1.0)
        : ((1.0 - progress) / 0.3).clamp(0.0, 1.0);

    for (var i = 0; i < colors.length; i++) {
      final angle = (i * (math.pi * 2 / colors.length)) - (math.pi / 2);
      final distance = 36 + (progress * 24) + (i.isEven ? 3 : -2);
      final pos = Offset(
        center.dx + math.cos(angle) * distance,
        center.dy + math.sin(angle) * distance,
      );
      final radius = (i.isEven ? 4.2 : 3.0) * (1.0 - (progress * 0.25));
      final dotPaint = Paint()
        ..color = colors[i].withValues(alpha: dotFade * 0.9);
      canvas.drawCircle(pos, radius, dotPaint);
    }
  }

  @override
  bool shouldRepaint(covariant _WelcomeBurstPainter oldDelegate) {
    return oldDelegate.progress != progress ||
        oldDelegate.primary != primary ||
        oldDelegate.accent != accent ||
        oldDelegate.cyan != cyan;
  }
}
