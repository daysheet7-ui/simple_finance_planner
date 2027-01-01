import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/platform/ios_ui.dart';
import '../../core/responsive/responsive_layout.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../core/utils/icon_catalog.dart';
import '../../core/widgets/daysheet_copyright_footer.dart';
import '../../core/widgets/fimo_app_tour.dart';
import '../../core/widgets/fimo_motion_widgets.dart';
import '../../core/widgets/payment_bank_card.dart';
import '../../core/widgets/rooster_bank_icon.dart';
import '../../core/widgets/sliding_pill_control.dart';
import '../../core/widgets/stacked_bank_card_deck.dart';
import '../../core/widgets/user_avatar_widget.dart';
import '../../data/database/app_database.dart';
import '../../data/models/finance_models.dart';
import '../../providers/ads_providers.dart';
import '../../providers/app_providers.dart';
import '../ads/ads_notifications_screen.dart';
import '../saving/saving_screen.dart';
import '../statement/bank_statement_screen.dart';
import '../transactions/activity_detail_sheet.dart';
import '../transactions/transaction_form_sheet.dart';
import '../transactions/wallet_transfer_sheet.dart';
import 'home_accounts_config_screen.dart';
import 'widgets/category_bar_chart.dart';
import 'widgets/planned_actual_bar_chart.dart';

class DashboardScreen extends ConsumerStatefulWidget {
  const DashboardScreen({super.key});

  @override
  ConsumerState<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends ConsumerState<DashboardScreen>
    with SingleTickerProviderStateMixin {
  // ValueNotifier lokal agar ganti tab kartu (Semua/Debit/Tabungan/E-Wallet/Tunai)
  // HANYA me-rebuild kartu Dompet (0 rebuild grafik, KPI, tabel & aktivitas Beranda!)
  final ValueNotifier<String> _selectedAccountTab =
      ValueNotifier<String>('Semua');
  final _recentActivitiesScrollCtrl = ScrollController();
  late final AnimationController _entryCtrl;
  bool _entryStarted = false;
  DashboardSummary? _cachedSummary;
  List<PaymentMethodBalanceSummary>? _cachedBalances;
  List<PaymentMethodSavingInfoRow>? _cachedSavingsRows;

  @override
  void initState() {
    super.initState();
    _entryCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 580),
    );
  }

  void _triggerCascadeOnceReady({required bool ready, required bool lowEnd}) {
    if (!ready || _entryStarted) return;
    _entryStarted = true;
    if (lowEnd) {
      _entryCtrl.value = 1.0;
    } else {
      _entryCtrl.forward(from: 0.0);
    }
  }

  @override
  void dispose() {
    _entryCtrl.dispose();
    _selectedAccountTab.dispose();
    _recentActivitiesScrollCtrl.dispose();
    super.dispose();
  }

  static const _accountTabs = [
    ('Semua', 'wallet'),
    ('Debit', 'card'),
    ('Tabungan', 'savings'),
    ('E-Wallet', 'ewallet'),
    ('Tunai', 'cash'),
  ];

  void _openSavingScreen(BuildContext context) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => const SavingScreen()),
    );
  }

  Future<void> _openQuickTransaction(BuildContext context, String type) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => TransactionFormSheet(initialType: type),
    );
  }

  Future<void> _openWalletTransfer(BuildContext context) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => const WalletTransferSheet(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isEntryReady = FimoAppEntryScope.isEntryReady(context);
    final userProfile = ref.watch(userProfileProvider);
    final lowEnd = ref.watch(effectiveLowEndModeProvider);
    final isWide = ResponsiveLayout.isTabletOrLarger(context);
    final hPad = ResponsiveLayout.horizontalPadding(context);

    // Selama Splash masih menutupi layar, tunda query berat SQLite agar Splash 100% ringan
    // dan begitu Splash selesai, transisi Skeleton -> Cascade Apple-Spring tampil utuh di depan mata user!
    if (!isEntryReady) {
      return Scaffold(
        backgroundColor: Colors.transparent,
        body: SafeArea(
          bottom: false,
          child: Column(
            children: [
              Padding(
                padding: EdgeInsets.fromLTRB(hPad, 8, hPad, 8),
                child: ResponsiveSliverItem(
                  child: _buildVeloraTopBar(context, userProfile: userProfile),
                ),
              ),
              Expanded(
                child: DashboardFullSkeleton(
                  animate: false,
                  horizontalPadding: hPad,
                ),
              ),
            ],
          ),
        ),
      );
    }

    final filter = ref.watch(dashboardFilterProvider);
    final summaryAsync = ref.watch(dashboardSummaryProvider);
    final balancesAsync = ref.watch(orderedPaymentMethodBalancesAsyncProvider);
    final savingsInfoAsync =
        ref.watch(orderedRealtimeSavingsByMethodAsyncProvider);
    final pinnedIds = ref.watch(pinnedHomeAccountIdsProvider);
    final isPro = ref.watch(isProPlanProvider);
    final s = ref.watch(appStringsProvider);

    final activeCatFilterCount = filter.selectedIncomeCategoryIds.length +
        filter.selectedExpenseCategoryIds.length +
        (filter.expenseSubTypeFilter != null ? 1 : 0);

    final latestBalances = balancesAsync.valueOrNull;
    if (latestBalances != null) _cachedBalances = latestBalances;
    final effectiveBalances = latestBalances ?? _cachedBalances;

    final latestSummary = summaryAsync.valueOrNull;
    if (latestSummary != null) _cachedSummary = latestSummary;
    final effectiveSummary = latestSummary ?? _cachedSummary;

    final latestSavingsRows = savingsInfoAsync.valueOrNull;
    if (latestSavingsRows != null) _cachedSavingsRows = latestSavingsRows;
    final effectiveSavingsRows = latestSavingsRows ?? _cachedSavingsRows;

    final hasInitialError = balancesAsync.hasError || summaryAsync.hasError;
    final isInitialLoading =
        !hasInitialError && (effectiveBalances == null || effectiveSummary == null);

    // Tampilkan 1 halaman Skeleton utuh yang seragam (tanpa mencampur kartu asli & skeleton)
    if (isInitialLoading) {
      return Scaffold(
        backgroundColor: Colors.transparent,
        body: SafeArea(
          bottom: false,
          child: Column(
            children: [
              Padding(
                padding: EdgeInsets.fromLTRB(hPad, 8, hPad, 8),
                child: ResponsiveSliverItem(
                  child: _buildVeloraTopBar(context, userProfile: userProfile),
                ),
              ),
              Expanded(
                child: DashboardFullSkeleton(
                  animate: !lowEnd,
                  horizontalPadding: hPad,
                ),
              ),
            ],
          ),
        ),
      );
    }

    _triggerCascadeOnceReady(ready: true, lowEnd: lowEnd);

    final balances = effectiveBalances ?? const <PaymentMethodBalanceSummary>[];

    final dashboardItems = <Widget Function(BuildContext)>[
      (ctx) => RepaintBoundary(
            child: Padding(
              padding: const EdgeInsets.only(top: 6),
              child: effectiveBalances != null
                  ? _buildRekeningDeckCard(
                      ctx,
                      balances: effectiveBalances,
                      pinnedIds: pinnedIds,
                    )
                  : _ErrorBox(message: '${balancesAsync.error}'),
            ),
          ),
      (ctx) => RepaintBoundary(
            child: Padding(
              padding: const EdgeInsets.only(top: 18),
              child: _buildVeloraQuickActions(
                ctx,
                balances: balances,
              ),
            ),
          ),
      (ctx) => RepaintBoundary(
            child: Padding(
              padding: const EdgeInsets.only(top: 18),
              child: _buildCompactPeriodBar(
                ctx,
                filter,
                activeCatFilterCount: activeCatFilterCount,
              ),
            ),
          ),
      if (effectiveSummary != null) ...[
        (ctx) => Padding(
              padding: const EdgeInsets.only(top: 14),
              child: _buildBentoKpis(
                ctx,
                summary: effectiveSummary,
                isWide: isWide,
              ),
            ),
        if (effectiveSavingsRows != null)
          (ctx) => Padding(
                padding: const EdgeInsets.only(top: 16),
                child: _buildSavingsInformationTable(
                  ctx,
                  rows: effectiveSavingsRows,
                ),
              ),
        (ctx) => Padding(
              padding: const EdgeInsets.only(top: 16),
              child: PlannedActualBarChart(
                plannedNeeds: effectiveSummary.plannedNeeds,
                actualNeeds: effectiveSummary.totalNeedsExpense,
                plannedWants: effectiveSummary.plannedWants,
                actualWants: effectiveSummary.totalWantsExpense,
                plannedSavings: effectiveSummary.plannedSavings,
                actualSavings: effectiveSummary.periodNetSaving > 0
                    ? effectiveSummary.periodNetSaving
                    : 0,
                hideBalances: false,
                onManageBudgetTap: () =>
                    ref.read(selectedNavIndexProvider.notifier).state = 2,
              ),
            ),
        if (isPro && isWide)
          (ctx) => Padding(
                padding: const EdgeInsets.only(top: 16),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: CategoryRankingBarChart(
                        title: s.tr('Pengeluaran Terboros', 'Top Expenses'),
                        subtitle: s.tr(
                          'Diurutkan dari terbesar hingga terkecil',
                          'Sorted from highest to lowest',
                        ),
                        items: effectiveSummary.expenseByCategoryDesc,
                        emptyMessage: s.tr(
                          'Belum ada pengeluaran di periode ini',
                          'No expenses in this period',
                        ),
                        defaultBarColor: AppColors.expense,
                        showExpenseSubBadge: true,
                      ),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: CategoryRankingBarChart(
                        title: s.tr('Pendapatan Terbesar', 'Top Income'),
                        subtitle: s.tr(
                          'Diurutkan dari terbesar hingga terkecil',
                          'Sorted from highest to lowest',
                        ),
                        items: effectiveSummary.incomeByCategoryDesc,
                        emptyMessage: s.tr(
                          'Belum ada pemasukan di periode ini',
                          'No income in this period',
                        ),
                        defaultBarColor: AppColors.income,
                      ),
                    ),
                  ],
                ),
              )
        else if (isPro) ...[
          (ctx) => Padding(
                padding: const EdgeInsets.only(top: 16),
                child: CategoryRankingBarChart(
                  title: s.tr('Pengeluaran Terboros', 'Top Expenses'),
                  subtitle: s.tr(
                    'Diurutkan dari terbesar hingga terkecil',
                    'Sorted from highest to lowest',
                  ),
                  items: effectiveSummary.expenseByCategoryDesc,
                  emptyMessage: s.tr(
                    'Belum ada pengeluaran di periode ini',
                    'No expenses in this period',
                  ),
                  defaultBarColor: AppColors.expense,
                  showExpenseSubBadge: true,
                ),
              ),
          (ctx) => Padding(
                padding: const EdgeInsets.only(top: 14),
                child: CategoryRankingBarChart(
                  title: s.tr('Pendapatan Terbesar', 'Top Income'),
                  subtitle: s.tr(
                    'Diurutkan dari terbesar hingga terkecil',
                    'Sorted from highest to lowest',
                  ),
                  items: effectiveSummary.incomeByCategoryDesc,
                  emptyMessage: s.tr(
                    'Belum ada pemasukan di periode ini',
                    'No income in this period',
                  ),
                  defaultBarColor: AppColors.income,
                ),
              ),
        ],
        (ctx) => RepaintBoundary(
              child: Padding(
                padding: const EdgeInsets.only(top: 14),
                child: _buildRecentActivitiesCard(
                  ctx,
                  effectiveSummary.recentActivities,
                ),
              ),
            ),
        (_) => const Padding(
              padding: EdgeInsets.only(top: 14),
              child: DaysheetCopyrightFooter(),
            ),
      ] else if (summaryAsync.hasError)
        (_) => Padding(
              padding: const EdgeInsets.only(top: 14),
              child: _ErrorBox(message: '${summaryAsync.error}'),
            )
      else
        (_) => Padding(
              padding: const EdgeInsets.only(top: 14),
              child: DashboardSummarySkeleton(animate: !lowEnd),
            ),
    ];

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            // Header atas Beranda FIXED (tetap di atas, tidak ikut ter-scroll)
            Padding(
              padding: EdgeInsets.fromLTRB(hPad, 8, hPad, 8),
              child: ResponsiveSliverItem(
                child: _buildVeloraTopBar(
                  context,
                  userProfile: userProfile,
                ),
              ),
            ),
            Expanded(
              child: RefreshIndicator(
                onRefresh: () async => notifyDataChanged(ref, silent: true),
                child: ListView.builder(
                  key: const PageStorageKey<String>('dashboard_list_scroll'),
                  physics:
                      AppPlatform.scrollPhysics(context, alwaysScrollable: true),
                  cacheExtent: 650,
                  padding: EdgeInsets.fromLTRB(
                    hPad,
                    2,
                    hPad,
                    isWide ? 24 : MediaQuery.paddingOf(context).bottom + 12,
                  ),
                  itemCount: dashboardItems.length,
                  itemBuilder: (itemCtx, idx) => ResponsiveSliverItem(
                    // idx == 3 adalah grid Bento 2x2 yang sudah memiliki ripple 1-2-3-4 internal per kartu
                    child: idx == 3
                        ? dashboardItems[idx](itemCtx)
                        : FimoStaggeredEntranceItem(
                            controller: _entryCtrl,
                            index: idx > 3 ? idx + 1 : idx,
                            enabled: !lowEnd,
                            child: dashboardItems[idx](itemCtx),
                          ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Header atas bersih seragam Android & iOS: Avatar + Nama putih + ikon Notifikasi & Pengaturan putih polos
  Widget _buildVeloraTopBar(
    BuildContext context, {
    required UserProfile userProfile,
  }) {
    final theme = Theme.of(context);
    return Row(
      children: [
        Expanded(
          child: InkWell(
            borderRadius: BorderRadius.circular(26),
            onTap: () => showEditProfileSheet(context, ref),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 2, horizontal: 2),
              child: Row(
                children: [
                  UserAvatarWidget(
                    profile: userProfile,
                    size: 44,
                    borderWidth: 2,
                    borderColor: Colors.white.withValues(alpha: 0.85),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          ref.watch(appStringsProvider).tr('Halo,', 'Hello,'),
                          style: theme.textTheme.labelMedium?.copyWith(
                            color: Colors.white.withValues(alpha: 0.86),
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        Text(
                          userProfile.displayName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleMedium?.copyWith(
                            color: Colors.white,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -0.3,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(width: 4),
        // Ikon Notifikasi Iklan / Info Promo (tepat di samping Pengaturan)
        Consumer(
          builder: (context, innerRef, _) {
            final unread = innerRef.watch(unreadAdsCountProvider);
            final s = innerRef.watch(appStringsProvider);
            return IconButton(
              key: const Key('dashboard_ads_notification_btn'),
              tooltip: s.tr('Notifikasi & Promo', 'Notifications & Promos'),
              onPressed: () {
                Navigator.of(context).push(
                  AppPlatform.pageRoute<void>(
                    context,
                    (_) => const AdsNotificationsScreen(),
                  ),
                );
              },
              icon: Stack(
                clipBehavior: Clip.none,
                children: [
                  const Icon(
                    Icons.notifications_outlined,
                    color: Colors.white,
                    size: 25,
                  ),
                  if (unread > 0)
                    Positioned(
                      right: -2,
                      top: -2,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 4,
                          vertical: 1,
                        ),
                        constraints: const BoxConstraints(
                          minWidth: 16,
                          minHeight: 16,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.expense,
                          borderRadius: BorderRadius.circular(99),
                          border: Border.all(color: Colors.white, width: 1.4),
                        ),
                        child: Text(
                          unread > 9 ? '9+' : '$unread',
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 9.5,
                            fontWeight: FontWeight.w800,
                            height: 1.1,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            );
          },
        ),
        IconButton(
          tooltip: ref.watch(appStringsProvider).tr('Pengaturan', 'Settings'),
          onPressed: () => ref.read(selectedNavIndexProvider.notifier).state = 3,
          icon: const Icon(
            Icons.settings_outlined,
            color: Colors.white,
            size: 25,
          ),
        ),
      ],
    );
  }

  /// 4 Tombol Menu Cepat di dalam kartu putih bersih ala Livin' ("Transaksi Favorit")
  Widget _buildVeloraQuickActions(
    BuildContext context, {
    required List<PaymentMethodBalanceSummary> balances,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final s = ref.watch(appStringsProvider);
    final actions = [
      (
        s.tr('Masuk', 'Income'),
        const Icon(Icons.south_west_rounded, color: AppColors.income, size: 21),
        AppColors.income,
        () => _openQuickTransaction(context, 'income'),
        const Key('dashboard_quick_income_btn'),
        null,
      ),
      (
        s.tr('Keluar', 'Expense'),
        const Icon(Icons.north_east_rounded, color: AppColors.expense, size: 21),
        AppColors.expense,
        () => _openQuickTransaction(context, 'expense'),
        const Key('dashboard_quick_expense_btn'),
        null,
      ),
      (
        s.tr('Pindah', 'Transfer'),
        Icon(Icons.swap_horiz_rounded, color: AppColors.transfer, size: 21),
        AppColors.transfer,
        () => _openWalletTransfer(context),
        const Key('dashboard_quick_transfer_btn'),
        null,
      ),
      (
        s.tr('Tabungan', 'Savings'),
        RoosterBankIcon(color: AppColors.saving, size: 21),
        AppColors.saving,
        () {
          ref
              .read(appTourProvider.notifier)
              .notifyAction(FimoTourEvents.openedSavingScreen);
          _openSavingScreen(context);
        },
        const Key('dashboard_quick_saving_btn'),
        FimoTourKeys.quickSavingBtn,
      ),
      (
        s.tr('Rek. Koran', 'Statement'),
        Icon(Icons.receipt_long_rounded, color: AppColors.cyan, size: 20),
        AppColors.cyan,
        () {
          ref
              .read(appTourProvider.notifier)
              .notifyAction(FimoTourEvents.openedStatementScreen);
          Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => const BankStatementScreen(),
            ),
          );
        },
        const Key('dashboard_quick_statement_btn'),
        FimoTourKeys.quickStatementBtn,
      ),
    ];

    FimoTourActions.openSavingScreen = () {
      if (!mounted) return;
      ref
          .read(appTourProvider.notifier)
          .notifyAction(FimoTourEvents.openedSavingScreen);
      _openSavingScreen(context);
    };
    FimoTourActions.openStatementScreen = () {
      if (!mounted) return;
      ref
          .read(appTourProvider.notifier)
          .notifyAction(FimoTourEvents.openedStatementScreen);
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => const BankStatementScreen(),
        ),
      );
    };

    return Container(
      padding: const EdgeInsets.fromLTRB(16, 14, 14, 14),
      decoration: BoxDecoration(
        color: isDark ? AppColors.darkSurface : Colors.white,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(
          color: isDark ? AppColors.darkBorder : AppColors.lightBorder,
        ),
        boxShadow: AppColors.floatingCardShadow(context),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    s.tr('Menu Cepat', 'Quick Menu'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w800,
                          fontSize: 15.5,
                        ),
                  ),
                ),
                const SizedBox(width: 8),
                InkWell(
                  onTap: () =>
                      ref.read(selectedNavIndexProvider.notifier).state = 2,
                  borderRadius: BorderRadius.circular(10),
                  child: Padding(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    child: Text(
                      s.tr('Anggaran →', 'Budgeting →'),
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: Theme.of(context).colorScheme.primary,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          Row(
            children: actions.map((item) {
              final tile = InkWell(
                key: item.$5,
                onTap: item.$4,
                borderRadius: BorderRadius.circular(14),
                child: Padding(
                  padding:
                      const EdgeInsets.symmetric(vertical: 4, horizontal: 2),
                  child: Column(
                    children: [
                      Container(
                        width: 44,
                        height: 44,
                        decoration: BoxDecoration(
                          color:
                              item.$3.withValues(alpha: isDark ? 0.18 : 0.11),
                          shape: BoxShape.circle,
                        ),
                        child: Center(child: item.$2),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        item.$1,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.labelSmall?.copyWith(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w700,
                              color: Theme.of(context).colorScheme.onSurface,
                            ),
                      ),
                    ],
                  ),
                ),
              );
              return Expanded(
                child: item.$6 != null
                    ? KeyedSubtree(key: item.$6, child: tile)
                    : tile,
              );
            }).toList(),
          ),
        ],
      ),
    );
  }

  /// Kartu Rekening dengan Stacked Bank Card Deck (swipe ke atas/bawah bertumpuk ke belakang + titik kanan)
  Widget _buildRekeningDeckCard(
    BuildContext context, {
    required List<PaymentMethodBalanceSummary> balances,
    required Set<int>? pinnedIds,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accentColor = isDark ? AppColors.primaryLight : AppColors.primary;
    final s = ref.watch(appStringsProvider);

    final pinnedList = pinnedIds == null
        ? balances
        : balances.where((b) => pinnedIds.contains(b.paymentMethod.id)).toList();

    return Consumer(
      builder: (context, deckRef, _) {
        final hideBalances = deckRef.watch(hideBalancesProvider);
        return ValueListenableBuilder<String>(
          valueListenable: _selectedAccountTab,
          builder: (context, selectedAccountTab, _) {
            final visibleList = selectedAccountTab == 'Semua'
                ? pinnedList
                : pinnedList
                    .where((b) =>
                        b.paymentMethod.cardType.toLowerCase() ==
                        selectedAccountTab.toLowerCase())
                    .toList();

            return Container(
              key: FimoTourKeys.walletDeck,
              decoration: BoxDecoration(
                color: isDark ? AppColors.darkSurface : Colors.white,
                borderRadius: BorderRadius.circular(24),
                border: Border.all(
                  color: isDark ? AppColors.darkBorder : AppColors.lightBorder,
                ),
                boxShadow: AppColors.floatingCardShadow(context),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 15, 14, 12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            Expanded(
                              child: Text(
                                s.tr('Dompet', 'Wallets'),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 17,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: -0.3,
                                ),
                              ),
                            ),
                            InkWell(
                              onTap: () => deckRef
                                  .read(hideBalancesProvider.notifier)
                                  .state = !hideBalances,
                              borderRadius: BorderRadius.circular(10),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 7,
                                  vertical: 4,
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      s.tr('Saldo', 'Balance'),
                                      style: TextStyle(
                                        color: accentColor,
                                        fontWeight: FontWeight.w700,
                                        fontSize: 12.5,
                                      ),
                                    ),
                                    const SizedBox(width: 4),
                                    Icon(
                                      hideBalances
                                          ? Icons.visibility_off_outlined
                                          : Icons.visibility_outlined,
                                      color: accentColor,
                                      size: 16,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            const SizedBox(width: 4),
                            InkWell(
                              onTap: () => Navigator.of(context).push(
                                MaterialPageRoute<void>(
                                  builder: (_) =>
                                      const HomeAccountsConfigScreen(),
                                ),
                              ),
                              borderRadius: BorderRadius.circular(10),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 7, vertical: 4),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      s.tr('Atur', 'Manage'),
                                      style: TextStyle(
                                        color: accentColor,
                                        fontWeight: FontWeight.w700,
                                        fontSize: 12.5,
                                      ),
                                    ),
                                    const SizedBox(width: 4),
                                    Icon(
                                      Icons.tune_rounded,
                                      color: accentColor,
                                      size: 16,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),

                        // Pill Filter Kategori Kartu (tenang tanpa kedip/splash saat ditekan)
                        SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: Row(
                            children: _accountTabs.map((tab) {
                              final active = selectedAccountTab == tab.$1;
                              return Padding(
                                padding: const EdgeInsets.only(right: 6),
                                child: GestureDetector(
                                  behavior: HitTestBehavior.opaque,
                                  onTap: () {
                                    if (_selectedAccountTab.value != tab.$1) {
                                      _selectedAccountTab.value = tab.$1;
                                    }
                                  },
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 13, vertical: 6),
                                    decoration: BoxDecoration(
                                      gradient: active
                                          ? AppColors.brandGradient(context)
                                          : null,
                                      color: active
                                          ? null
                                          : (isDark
                                              ? AppColors.darkSurfaceElevated
                                              : AppColors.skyTint),
                                      borderRadius: BorderRadius.circular(20),
                                    ),
                                    child: Text(
                                      tab.$1 == 'Semua'
                                          ? s.tr('Semua', 'All')
                                          : (tab.$1 == 'Debit'
                                              ? s.tr('Debit', 'Debit')
                                              : (tab.$1 == 'Tabungan'
                                                  ? s.tr('Tabungan', 'Savings')
                                                  : (tab.$1 == 'E-Wallet'
                                                      ? s.tr('Dompet Digital',
                                                          'E-Wallet')
                                                      : s.tr('Tunai', 'Cash')))),
                                      style: TextStyle(
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.w700,
                                        color: active
                                            ? Colors.white
                                            : Theme.of(context)
                                                .colorScheme
                                                .onSurfaceVariant,
                                      ),
                                    ),
                                  ),
                                ),
                              );
                            }).toList(),
                          ),
                        ),
                        const SizedBox(height: 14),

                        if (visibleList.isEmpty)
                          Container(
                            padding: const EdgeInsets.all(18),
                            decoration: BoxDecoration(
                              color: isDark
                                  ? AppColors.darkSurfaceElevated
                                  : AppColors.skySoftCard,
                              borderRadius: BorderRadius.circular(16),
                            ),
                            child: Center(
                              child: Text(
                                selectedAccountTab == 'Semua'
                                    ? s.tr(
                                        'Belum ada dompet keuangan aktif. Tambahkan di Pengaturan.',
                                        'No active wallets yet. Add one in Settings.',
                                      )
                                    : s.tr(
                                        'Tidak ada dompet bertipe $selectedAccountTab.',
                                        'No ${CardStyleCatalog.localizedCardType(selectedAccountTab, isEn: true)} wallets found.',
                                      ),
                                style: TextStyle(
                                  fontSize: 12.5,
                                  color: Theme.of(context)
                                      .colorScheme
                                      .onSurfaceVariant,
                                ),
                              ),
                            ),
                          )
                        else ...[
                          StackedBankCardDeck(
                            key: ValueKey('${selectedAccountTab}_${s.isEn}'),
                            balances: visibleList,
                            hideBalances: hideBalances,
                            onCardTap: (b) =>
                                _showPaymentBalanceDetail(context, b),
                          ),
                          if (visibleList.length > 1) ...[
                            const SizedBox(height: 8),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(
                                  Icons.swap_vert_rounded,
                                  size: 13,
                                  color: Theme.of(context)
                                      .colorScheme
                                      .onSurfaceVariant,
                                ),
                                const SizedBox(width: 4),
                                Flexible(
                                  child: Text(
                                    s.tr(
                                      'Geser kartu ke atas / bawah untuk ganti kartu',
                                      'Swipe card up / down to switch wallet',
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w600,
                                      color: Theme.of(context)
                                          .colorScheme
                                          .onSurfaceVariant,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ],
                      ],
                    ),
                  ),

                  // Footer Strip Soft Lavender -> Lihat Semua Kartu
                  Material(
                    color: isDark
                        ? AppColors.darkSurfaceElevated
                        : AppColors.skyTint,
                    borderRadius: const BorderRadius.vertical(
                      bottom: Radius.circular(23),
                    ),
                    child: InkWell(
                      borderRadius: const BorderRadius.vertical(
                        bottom: Radius.circular(23),
                      ),
                      onTap: () => _showAllCardsGallerySheet(
                        context,
                        balances,
                        hideBalances,
                      ),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 16, vertical: 12),
                        child: Row(
                          children: [
                            Container(
                              width: 28,
                              height: 28,
                              decoration: BoxDecoration(
                                gradient: AppColors.brandGradient(context),
                                borderRadius: BorderRadius.circular(9),
                              ),
                              child: const Icon(
                                Icons.style_rounded,
                                size: 15,
                                color: Colors.white,
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                s.tr(
                                  'Lihat semua dompet',
                                  'View all wallets',
                                ),
                                style: TextStyle(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 13,
                                  color: accentColor,
                                ),
                              ),
                            ),
                            Icon(
                              Icons.arrow_forward_rounded,
                              size: 18,
                              color: accentColor,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  /// Modal Galeri Semua Dompet Keuangan Realistis
  void _showAllCardsGallerySheet(
    BuildContext context,
    List<PaymentMethodBalanceSummary> balances,
    bool hideBalances,
  ) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final s = ref.read(appStringsProvider);
    final totalReal = balances.fold<int>(0, (sum, b) => sum + b.realBalance);

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor:
          isDark ? AppColors.darkBackground : AppColors.lightBackground,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
      ),
      builder: (ctx) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.82,
        maxChildSize: 0.94,
        builder: (ctx, scrollCtrl) => Column(
          children: [
            Container(
              padding: const EdgeInsets.fromLTRB(20, 14, 14, 14),
              decoration: BoxDecoration(
                gradient: AppColors.brandGradient(ctx),
                borderRadius:
                    const BorderRadius.vertical(top: Radius.circular(26)),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          s.tr('Semua Dompet Keuangan', 'All Wallets'),
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w800,
                            fontSize: 17,
                          ),
                        ),
                        const SizedBox(height: 2),
                        AnimatedCurrencyText(
                          amount: totalReal,
                          masked: hideBalances,
                          maskedText: 'Rp •••••••',
                          prefix: s.tr('Total Saldo: ', 'Total Balance: '),
                          suffix: s.tr(
                            ' (${balances.length} dompet)',
                            ' (${balances.length} wallets)',
                          ),
                          style: const TextStyle(
                            color: Colors.white70,
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close_rounded, color: Colors.white),
                    onPressed: () => Navigator.pop(ctx),
                  ),
                ],
              ),
            ),
            Expanded(
              child: ListView.separated(
                controller: scrollCtrl,
                padding: const EdgeInsets.all(16),
                itemCount: balances.length,
                separatorBuilder: (_, _) => const SizedBox(height: 14),
                itemBuilder: (_, i) {
                  final b = balances[i];
                  return PaymentBankCard(
                    name: b.paymentMethod.name,
                    cardStyleId: b.paymentMethod.cardStyle,
                    cardType: b.paymentMethod.cardType,
                    customImagePath: b.paymentMethod.customImagePath,
                    topLabel: b.paymentMethod.cardTopLabel,
                    badgeLabel: b.paymentMethod.cardBadgeLabel,
                    iconName: b.paymentMethod.iconName,
                    realBalance: b.realBalance,
                    savingAllocated: b.totalSavingAllocated,
                    hideBalance: hideBalances,
                    onTap: () {
                      Navigator.pop(ctx);
                      _showPaymentBalanceDetail(context, b);
                    },
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCompactPeriodBar(
    BuildContext context,
    DashboardFilter filter, {
    required int activeCatFilterCount,
  }) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: isDark ? AppColors.darkSurface : Colors.white,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(
          color: isDark ? AppColors.darkBorder : AppColors.lightBorder,
        ),
        boxShadow: AppColors.floatingCardShadow(context),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 30,
                height: 30,
                decoration: BoxDecoration(
                  color: AppColors.primary.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  Icons.bar_chart_rounded,
                  size: 17,
                  color: isDark ? AppColors.primaryLight : AppColors.primary,
                ),
              ),
              const SizedBox(width: 9),
              Expanded(
                child: Text(
                  ref.watch(appStringsProvider).tr(
                        'Analisis & Ringkasan Periode',
                        'Analytics & Period Summary',
                      ),
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 15,
                  ),
                ),
              ),
              Badge(
                isLabelVisible: activeCatFilterCount > 0,
                backgroundColor: AppColors.primary,
                label: Text('$activeCatFilterCount'),
                child: IconButton(
                  visualDensity: VisualDensity.compact,
                  tooltip: ref
                      .watch(appStringsProvider)
                      .tr('Filter Kategori', 'Category Filter'),
                  icon: Icon(
                    Icons.tune_rounded,
                    size: 19,
                    color: isDark ? AppColors.primaryLight : AppColors.primary,
                  ),
                  onPressed: () => _openCategoryFilterSheet(context),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          SlidingPillControl<DashboardTimeFilterMode>(
            height: 42,
            selectedValue: filter.timeMode,
            deferChangeUntilRelease: true,
            options: [
              SlidingPillOption(
                value: DashboardTimeFilterMode.dateRange,
                label: ref.watch(appStringsProvider).tr('Rentang', 'Range'),
              ),
              SlidingPillOption(
                value: DashboardTimeFilterMode.monthYear,
                label: ref.watch(appStringsProvider).tr('Bulan', 'Month'),
              ),
              SlidingPillOption(
                value: DashboardTimeFilterMode.yearOnly,
                label: ref.watch(appStringsProvider).tr('Tahun', 'Year'),
              ),
            ],
            onChanged: (mode) {
              ref.read(dashboardFilterProvider.notifier).state =
                  filter.copyWith(timeMode: mode);
            },
          ),
          const SizedBox(height: 10),
          SizedBox(
            height: 44,
            child: filter.timeMode == DashboardTimeFilterMode.dateRange
                ? OutlinedButton.icon(
                    onPressed: () async {
                      final picked = await showDateRangePicker(
                        context: context,
                        firstDate: DateTime(2000),
                        lastDate: DateTime(2100),
                        initialDateRange: DateTimeRange(
                          start: filter.startDate,
                          end: filter.endDate,
                        ),
                        locale: ref.read(appStringsProvider).locale,
                      );
                      if (picked != null) {
                        ref.read(dashboardFilterProvider.notifier).state =
                            filter.copyWith(
                          startDate: picked.start,
                          endDate: picked.end,
                        );
                      }
                    },
                    icon: const Icon(Icons.date_range_rounded, size: 17),
                    label: Text(
                      '${Formatters.dateShort(filter.startDate, isEn: ref.watch(appStringsProvider).isEn)} - ${Formatters.dateShort(filter.endDate, isEn: ref.watch(appStringsProvider).isEn)}',
                    ),
                  )
                : (filter.timeMode == DashboardTimeFilterMode.monthYear
                    ? Row(
                        children: [
                          IconButton(
                            key: const Key('dashboard_prev_month_btn'),
                            visualDensity: VisualDensity.compact,
                            icon: const Icon(Icons.chevron_left_rounded),
                            onPressed: () {
                              final prev = DateTime(
                                filter.selectedYear,
                                filter.selectedMonth - 1,
                              );
                              ref.read(dashboardFilterProvider.notifier).state =
                                  filter.copyWith(
                                selectedYear: prev.year,
                                selectedMonth: prev.month,
                              );
                            },
                          ),
                          Expanded(
                            child: InkWell(
                              borderRadius: BorderRadius.circular(14),
                              onTap: () => _pickMonthYear(context, filter),
                              child: Container(
                                height: 40,
                                alignment: Alignment.center,
                                decoration: BoxDecoration(
                                  color: isDark
                                      ? AppColors.darkSurfaceElevated
                                      : AppColors.skyTint,
                                  borderRadius: BorderRadius.circular(14),
                                ),
                                child: Text(
                                  Formatters.monthYear(
                                    filter.selectedYear,
                                    filter.selectedMonth,
                                    isEn: ref.watch(appStringsProvider).isEn,
                                  ),
                                  style: theme.textTheme.titleSmall?.copyWith(
                                    fontWeight: FontWeight.w800,
                                    color: isDark
                                        ? AppColors.primaryLight
                                        : AppColors.primary,
                                  ),
                                ),
                              ),
                            ),
                          ),
                          IconButton(
                            key: const Key('dashboard_next_month_btn'),
                            visualDensity: VisualDensity.compact,
                            icon: const Icon(Icons.chevron_right_rounded),
                            onPressed: () {
                              final next = DateTime(
                                filter.selectedYear,
                                filter.selectedMonth + 1,
                              );
                              ref.read(dashboardFilterProvider.notifier).state =
                                  filter.copyWith(
                                selectedYear: next.year,
                                selectedMonth: next.month,
                              );
                            },
                          ),
                        ],
                      )
                    : Row(
                        children: [
                          IconButton(
                            key: const Key('dashboard_prev_year_btn'),
                            visualDensity: VisualDensity.compact,
                            icon: const Icon(Icons.chevron_left_rounded),
                            onPressed: () {
                              ref.read(dashboardFilterProvider.notifier).state =
                                  filter.copyWith(
                                selectedYear: filter.selectedYear - 1,
                              );
                            },
                          ),
                          Expanded(
                            child: Container(
                              height: 40,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                color: isDark
                                    ? AppColors.darkSurfaceElevated
                                    : AppColors.skyTint,
                                borderRadius: BorderRadius.circular(14),
                              ),
                              child: Text(
                                ref.watch(appStringsProvider).tr(
                                      'Tahun ${filter.selectedYear}',
                                      'Year ${filter.selectedYear}',
                                    ),
                                style: theme.textTheme.titleSmall?.copyWith(
                                  fontWeight: FontWeight.w800,
                                  color: isDark
                                      ? AppColors.primaryLight
                                      : AppColors.primary,
                                ),
                              ),
                            ),
                          ),
                          IconButton(
                            key: const Key('dashboard_next_year_btn'),
                            visualDensity: VisualDensity.compact,
                            icon: const Icon(Icons.chevron_right_rounded),
                            onPressed: () {
                              ref.read(dashboardFilterProvider.notifier).state =
                                  filter.copyWith(
                                selectedYear: filter.selectedYear + 1,
                              );
                            },
                          ),
                        ],
                      )),
          ),
          if (filter.selectedIncomeCategoryIds.isNotEmpty ||
              filter.selectedExpenseCategoryIds.isNotEmpty ||
              filter.expenseSubTypeFilter != null) ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    if (filter.expenseSubTypeFilter != null)
                      InputChip(
                        label: Text(
                          filter.expenseSubTypeFilter == 'needs'
                              ? ref
                                  .watch(appStringsProvider)
                                  .tr('Jenis: Kebutuhan', 'Sub: Needs')
                              : ref
                                  .watch(appStringsProvider)
                                  .tr('Jenis: Keinginan', 'Sub: Wants'),
                        ),
                        onDeleted: () {
                          ref.read(dashboardFilterProvider.notifier).state =
                              filter.copyWith(expenseSubTypeFilter: () => null);
                        },
                      ),
                    if (filter.selectedIncomeCategoryIds.isNotEmpty)
                      InputChip(
                        label: Text(
                          ref.watch(appStringsProvider).tr(
                                'Pemasukan: ${filter.selectedIncomeCategoryIds.length} kat.',
                                'Income: ${filter.selectedIncomeCategoryIds.length} cat.',
                              ),
                        ),
                        onDeleted: () {
                          ref.read(dashboardFilterProvider.notifier).state =
                              filter.copyWith(selectedIncomeCategoryIds: {});
                        },
                      ),
                    if (filter.selectedExpenseCategoryIds.isNotEmpty)
                      InputChip(
                        label: Text(
                          ref.watch(appStringsProvider).tr(
                                'Pengeluaran: ${filter.selectedExpenseCategoryIds.length} kat.',
                                'Expenses: ${filter.selectedExpenseCategoryIds.length} cat.',
                              ),
                        ),
                        onDeleted: () {
                          ref.read(dashboardFilterProvider.notifier).state =
                              filter.copyWith(selectedExpenseCategoryIds: {});
                        },
                      ),
                    TextButton(
                      onPressed: () {
                        ref.read(dashboardFilterProvider.notifier).state =
                            filter.copyWith(
                          selectedIncomeCategoryIds: {},
                          selectedExpenseCategoryIds: {},
                          expenseSubTypeFilter: () => null,
                        );
                      },
                      child: Text(
                        ref.watch(appStringsProvider).tr('Atur Ulang', 'Reset'),
                      ),
                    ),
                  ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildBentoKpis(
    BuildContext context, {
    required DashboardSummary summary,
    required bool isWide,
  }) {
    final s = ref.watch(appStringsProvider);
    final needsLbl = s.tr('Kebutuhan', 'Needs');
    final wantsLbl = s.tr('Keinginan', 'Wants');
    final wdLbl = s.tr('Tarik', 'WD');
    final lowEnd = ref.watch(effectiveLowEndModeProvider);
    final rawCards = [
      _BentoKpiTile(
        title: s.tr('Uang Masuk', 'Income'),
        amount: summary.totalIncome,
        subtitle: s.tr(
          '${summary.incomeByCategoryDesc.length} sumber kategori',
          '${summary.incomeByCategoryDesc.length} categories',
        ),
        accentColor: AppColors.income,
        lightTint: AppColors.bentoSage,
        icon: Icons.south_west_rounded,
      ),
      _BentoKpiTile(
        title: s.tr('Uang Keluar', 'Expenses'),
        amount: summary.totalExpense,
        subtitle: summary.totalSavingWithdrawExpense > 0
            ? '$needsLbl ${Formatters.compactRupiah(summary.totalNeedsExpense)} • $wantsLbl ${Formatters.compactRupiah(summary.totalWantsExpense)} • $wdLbl ${Formatters.compactRupiah(summary.totalSavingWithdrawExpense)}'
            : '$needsLbl ${Formatters.compactRupiah(summary.totalNeedsExpense)} • $wantsLbl ${Formatters.compactRupiah(summary.totalWantsExpense)}',
        accentColor: AppColors.expense,
        lightTint: AppColors.bentoBlush,
        icon: Icons.north_east_rounded,
      ),
      _BentoKpiTile(
        title: s.tr('Selisih Arus Kas', 'Net Cashflow'),
        amount: summary.netCashflow,
        showSign: true,
        subtitle: summary.netCashflow >= 0
            ? s.tr('Surplus periode ini', 'Surplus this period')
            : s.tr('Defisit periode ini', 'Deficit this period'),
        accentColor:
            summary.netCashflow >= 0 ? AppColors.primary : AppColors.expense,
        lightTint: AppColors.bentoIce,
        icon: Icons.swap_vert_rounded,
      ),
      _BentoKpiTile(
        title: s.tr('Tabungan (Filter)', 'Savings (Filter)'),
        amount: summary.periodNetSaving,
        subtitle: summary.periodSavingOut > 0
            ? s.tr(
                'Setor ${Formatters.compactRupiah(summary.periodSavingDeposited)} • Tarik ${Formatters.compactRupiah(summary.periodSavingOut)}',
                'Deposit ${Formatters.compactRupiah(summary.periodSavingDeposited)} • WD ${Formatters.compactRupiah(summary.periodSavingOut)}',
              )
            : s.tr(
                'Setor ${Formatters.compactRupiah(summary.periodSavingDeposited)} di periode ini',
                'Deposited ${Formatters.compactRupiah(summary.periodSavingDeposited)} in period',
              ),
        accentColor: AppColors.saving,
        lightTint: AppColors.bentoLavender,
        icon: Icons.savings_rounded,
        iconWidget: RoosterBankIcon(size: 15, color: AppColors.saving),
      ),
    ];

    final cards = List<Widget>.generate(
      rawCards.length,
      (i) => FimoStaggeredEntranceItem(
        controller: _entryCtrl,
        index: 3,
        subOffset: i * 0.036,
        slideY: 18,
        enabled: !lowEnd,
        child: rawCards[i],
      ),
    );

    if (isWide) {
      return RepaintBoundary(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: cards[0]),
            const SizedBox(width: 10),
            Expanded(child: cards[1]),
            const SizedBox(width: 10),
            Expanded(child: cards[2]),
            const SizedBox(width: 10),
            Expanded(child: cards[3]),
          ],
        ),
      );
    }

    return RepaintBoundary(
      child: Column(
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: cards[0]),
              const SizedBox(width: 10),
              Expanded(child: cards[1]),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: cards[2]),
              const SizedBox(width: 10),
              Expanded(child: cards[3]),
            ],
          ),
        ],
      ),
    );
  }

  /// Tabel Realtime "Savings Information" per Payment Method
  Widget _buildSavingsInformationTable(
    BuildContext context, {
    required List<PaymentMethodSavingInfoRow> rows,
  }) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final s = ref.watch(appStringsProvider);

    final sumTotal = rows.fold<int>(0, (sum, r) => sum + r.totalSavings);
    final sumWithdraw = rows.fold<int>(0, (sum, r) => sum + r.totalWithdraw);
    final sumRemaining = rows.fold<int>(0, (sum, r) => sum + r.remainingSavings);

    String fmt(int v) => Formatters.rupiah(v);

    return RepaintBoundary(
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(22),
          boxShadow: AppColors.floatingCardShadow(context),
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(22),
          child: Container(
            color: isDark ? AppColors.darkSurface : Colors.white,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
                  decoration: BoxDecoration(
                    gradient: AppColors.emeraldHeaderGradient(context),
                  ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Row(
                    children: [
                      const RoosterBankIcon(color: Colors.white, size: 18),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          s.tr('Informasi Tabungan', 'Savings Information'),
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w800,
                            fontSize: 14.5,
                            letterSpacing: 0.1,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.24),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    s.tr('Langsung', 'Realtime'),
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 10.5,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
            color: isDark ? AppColors.darkSurfaceElevated : AppColors.skyTint,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(
                  flex: 26,
                  child: Text(
                    s.tr('Sumber', 'Source'),
                    softWrap: true,
                    maxLines: 2,
                    style: theme.textTheme.labelSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                      height: 1.2,
                      color: theme.colorScheme.onSurface,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  flex: 25,
                  child: Text(
                    s.tr('Total Nabung', 'Total Savings'),
                    textAlign: TextAlign.right,
                    softWrap: true,
                    maxLines: 2,
                    style: theme.textTheme.labelSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                      height: 1.2,
                      color: theme.colorScheme.onSurface,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  flex: 24,
                  child: Text(
                    s.tr('Tarik Dana', 'Withdraw'),
                    textAlign: TextAlign.right,
                    softWrap: true,
                    maxLines: 2,
                    style: theme.textTheme.labelSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                      height: 1.2,
                      color: theme.colorScheme.onSurface,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  flex: 25,
                  child: Text(
                    s.tr('Sisa Tabungan', 'Remaining'),
                    textAlign: TextAlign.right,
                    softWrap: true,
                    maxLines: 2,
                    style: theme.textTheme.labelSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                      height: 1.2,
                      color: theme.colorScheme.onSurface,
                    ),
                  ),
                ),
              ],
            ),
          ),
          if (rows.isEmpty)
            Padding(
              padding: const EdgeInsets.all(16),
              child: Text(
                s.tr('Belum ada dompet keuangan.', 'No wallets yet.'),
              ),
            )
          else ...[
            ...rows.asMap().entries.map((entry) {
              final i = entry.key;
              final r = entry.value;
              final rowBg = i.isEven
                  ? (isDark ? AppColors.darkSurface : Colors.white)
                  : (isDark
                      ? AppColors.darkSurfaceElevated
                      : AppColors.skySoftCard);
              return Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                decoration: BoxDecoration(
                  color: rowBg,
                  border: Border(
                    bottom: BorderSide(
                      color: theme.dividerColor.withValues(alpha: 0.5),
                      width: 0.7,
                    ),
                  ),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Expanded(
                      flex: 26,
                      child: Text(
                        r.paymentMethod.name,
                        softWrap: true,
                        maxLines: 3,
                        style: theme.textTheme.bodySmall?.copyWith(
                          fontWeight: FontWeight.w700,
                          fontSize: 11.5,
                          height: 1.25,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      flex: 25,
                      child: Text(
                        fmt(r.totalSavings),
                        textAlign: TextAlign.right,
                        softWrap: true,
                        maxLines: 2,
                        style: theme.textTheme.bodySmall?.copyWith(
                          fontSize: 11.2,
                          height: 1.25,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      flex: 24,
                      child: Text(
                        fmt(r.totalWithdraw),
                        textAlign: TextAlign.right,
                        softWrap: true,
                        maxLines: 2,
                        style: theme.textTheme.bodySmall?.copyWith(
                          fontSize: 11.2,
                          height: 1.25,
                          color: r.totalWithdraw > 0
                              ? AppColors.expense
                              : theme.colorScheme.onSurfaceVariant,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      flex: 25,
                      child: Text(
                        fmt(r.remainingSavings),
                        textAlign: TextAlign.right,
                        softWrap: true,
                        maxLines: 2,
                        style: theme.textTheme.bodySmall?.copyWith(
                          fontSize: 11.2,
                          height: 1.25,
                          fontWeight: FontWeight.w800,
                          color: r.remainingSavings > 0
                              ? (isDark
                                  ? const Color(0xFFC4B5FD)
                                  : AppColors.saving)
                              : theme.colorScheme.onSurface,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ),
                  ],
                ),
              );
            }),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
              color: isDark ? AppColors.darkSurfaceElevated : AppColors.skyTint,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Expanded(
                    flex: 26,
                    child: Text(
                      'Total',
                      softWrap: true,
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontWeight: FontWeight.w800,
                        fontSize: 11.8,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    flex: 25,
                    child: Text(
                      fmt(sumTotal),
                      textAlign: TextAlign.right,
                      softWrap: true,
                      maxLines: 2,
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontWeight: FontWeight.w800,
                        fontSize: 11.2,
                        height: 1.25,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    flex: 24,
                    child: Text(
                      fmt(sumWithdraw),
                      textAlign: TextAlign.right,
                      softWrap: true,
                      maxLines: 2,
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontWeight: FontWeight.w800,
                        fontSize: 11.2,
                        height: 1.25,
                        color: sumWithdraw > 0 ? AppColors.expense : null,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    flex: 25,
                    child: Text(
                      fmt(sumRemaining),
                      textAlign: TextAlign.right,
                      softWrap: true,
                      maxLines: 2,
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontWeight: FontWeight.w800,
                        fontSize: 11.2,
                        height: 1.25,
                        color: isDark
                            ? const Color(0xFFC4B5FD)
                            : AppColors.saving,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
            ),
          ),
        ),
      ),
    );
  }

  /// Recent Transactions (Aktivitas Terbaru: max 10, tampil 5 dengan scroll)
  Widget _buildRecentActivitiesCard(
    BuildContext context,
    List<ActivityFeedItem> activities,
  ) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final s = ref.watch(appStringsProvider);
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: isDark ? AppColors.darkSurface : Colors.white,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(
          color: isDark ? AppColors.darkBorder : AppColors.lightBorder,
        ),
        boxShadow: AppColors.floatingCardShadow(context),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      s.tr('Aktivitas Terbaru', 'Recent Activity'),
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    Text(
                      s.tr(
                        'Maks. 10 terbaru (tampil 5, geser untuk lainnya)',
                        'Max 10 latest (5 shown, scroll for more)',
                      ),
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: AppColors.primary.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  '${activities.length} / 10',
                  style: theme.textTheme.labelMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                    color: isDark ? AppColors.primaryLight : AppColors.primary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (activities.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 28),
              child: Center(
                child: Text(
                  s.tr(
                    'Belum ada aktivitas pada filter periode ini.',
                    'No activity for this period filter.',
                  ),
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            )
          else if (activities.length <= 5)
            Column(
              children: List.generate(activities.length, (index) {
                return Column(
                  children: [
                    if (index > 0) const Divider(height: 1),
                    _buildRecentActivityRow(context, theme, activities[index]),
                  ],
                );
              }),
            )
          else
            SizedBox(
              // Persis 5 baris (75px) + 4 divider (1px) = 379px tanpa ruang kosong bawah
              height: 5 * 75.0 + 4.0,
              child: MediaQuery.removePadding(
                context: context,
                removeTop: true,
                removeBottom: true,
                removeLeft: true,
                removeRight: true,
                child: RawScrollbar(
                  controller: _recentActivitiesScrollCtrl,
                  thumbVisibility: true,
                  thickness: 4.5,
                  radius: const Radius.circular(999),
                  padding: EdgeInsets.zero,
                  mainAxisMargin: 0,
                  crossAxisMargin: 0,
                  thumbColor: isDark
                      ? Colors.white.withValues(alpha: 0.28)
                      : AppColors.primary.withValues(alpha: 0.30),
                  child: ListView.separated(
                    controller: _recentActivitiesScrollCtrl,
                    padding: const EdgeInsets.only(right: 12),
                    physics: const ClampingScrollPhysics(),
                    itemCount: activities.length,
                    separatorBuilder: (_, _) => const Divider(height: 1),
                    itemBuilder: (itemCtx, index) => _buildRecentActivityRow(
                      itemCtx,
                      theme,
                      activities[index],
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildRecentActivityRow(
    BuildContext context,
    ThemeData theme,
    ActivityFeedItem item,
  ) {
    final isIncome = item.activityType == ActivityType.income;
    final isNonIncomeCashIn = isIncome && item.isNonIncomeCashIn;
    final isSaving = item.activityType == ActivityType.saving;
    final isSavingWithdraw = item.activityType == ActivityType.savingWithdraw;
    final isSavingTransfer = item.activityType == ActivityType.savingTransfer;
    final isWalletTransfer = item.activityType == ActivityType.walletTransfer;
    final isTransferIncome = isWalletTransfer && item.countsAsIncome;
    final amountColor = isNonIncomeCashIn
        ? const Color(0xFF0891B2)
        : ((isIncome || isTransferIncome)
            ? AppColors.income
            : (isSaving
                ? AppColors.saving
                : ((isSavingTransfer || isWalletTransfer)
                    ? const Color(0xFF0284C7)
                    : (isSavingWithdraw
                        ? Color(item.colorHex)
                        : AppColors.expense))));
    final prefix = (isIncome || isTransferIncome)
        ? '+'
        : ((isSaving || isSavingTransfer || isWalletTransfer) ? '' : '-');

    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => showActivityDetailByFeedItem(context, ref, item),
        child: SizedBox(
          height: 75,
          child: Row(
            children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: Color(item.colorHex).withValues(alpha: 0.14),
              shape: BoxShape.circle,
            ),
            child: Icon(
              IconCatalog.fromName(item.iconName),
              size: 20,
              color: Color(item.colorHex),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item.description,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '${item.categoryOrGoalName} • ${item.paymentMethodName}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                if (isNonIncomeCashIn ||
                    isIncome ||
                    isSaving ||
                    isSavingTransfer ||
                    isWalletTransfer ||
                    isSavingWithdraw ||
                    item.usedSavingGoalName != null ||
                    item.expenseSubType != null) ...[
                  const SizedBox(height: 3),
                  Builder(
                    builder: (_) {
                      final s = ref.watch(appStringsProvider);
                      if (isNonIncomeCashIn) {
                        return _MiniTag(
                          text: s.tr('PENDAPATAN', 'OTHER IN'),
                          color: const Color(0xFF0891B2),
                        );
                      } else if (isIncome) {
                        return _MiniTag(
                          text: s.tr('PENGHASILAN', 'EARNINGS'),
                          color: AppColors.income,
                        );
                      } else if (isTransferIncome) {
                        return _MiniTag(
                          text: s.tr(
                            'PINDAH SALDO • PENGHASILAN',
                            'TRANSFER • EARNINGS',
                          ),
                          color: AppColors.income,
                        );
                      } else if (isWalletTransfer) {
                        return _MiniTag(
                          text: s.tr('PINDAH SALDO', 'TRANSFER'),
                          color: const Color(0xFF0284C7),
                        );
                      } else if (isSaving) {
                        return _MiniTag(
                          text: s.tr('TABUNGAN', 'SAVING'),
                          color: AppColors.saving,
                        );
                      } else if (isSavingTransfer) {
                        return _MiniTag(
                          text: s.tr('PINDAH', 'TRANSFER'),
                          color: const Color(0xFF0EA5E9),
                        );
                      } else if (isSavingWithdraw) {
                        return _MiniTag(
                          text: s.tr('TARIK DANA', 'WITHDRAW'),
                          color: Color(item.colorHex),
                        );
                      } else if (item.usedSavingGoalName != null) {
                        return _MiniTag(
                          text: s.tr(
                            'Pakai: ${item.usedSavingGoalName}',
                            'From: ${item.usedSavingGoalName}',
                          ),
                          color: AppColors.saving,
                        );
                      } else {
                        return _MiniTag(
                          text: item.expenseSubType == 'needs'
                              ? s.tr('KEBUTUHAN', 'NEEDS')
                              : s.tr('KEINGINAN', 'WANTS'),
                          color: item.expenseSubType == 'needs'
                              ? AppColors.needs
                              : AppColors.wants,
                        );
                      }
                    },
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 8),
          Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                '$prefix${Formatters.rupiah(item.amount)}',
                style: theme.textTheme.bodyMedium?.copyWith(
                  fontWeight: FontWeight.w800,
                  color: amountColor,
                  fontFeatures: const [
                    FontFeature.tabularFigures(),
                  ],
                ),
              ),
              const SizedBox(height: 2),
              Text(
                Formatters.dateSlashFromIso(item.date),
                style: theme.textTheme.labelSmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ],
      ),
    ),
      ),
    );
  }

  Future<void> _pickMonthYear(
    BuildContext context,
    DashboardFilter filter,
  ) async {
    final s = ref.read(appStringsProvider);
    var tempYear = filter.selectedYear;
    var tempMonth = filter.selectedMonth;
    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => AlertDialog(
          title: Text(s.tr('Pilih Bulan & Tahun', 'Select Month & Year')),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  IconButton(
                    icon: const Icon(Icons.chevron_left_rounded),
                    onPressed: () => setModalState(() => tempYear--),
                  ),
                  Text(
                    '$tempYear',
                    style: Theme.of(ctx)
                        .textTheme
                        .titleLarge
                        ?.copyWith(fontWeight: FontWeight.w700),
                  ),
                  IconButton(
                    icon: const Icon(Icons.chevron_right_rounded),
                    onPressed: () => setModalState(() => tempYear++),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: List.generate(12, (idx) {
                  final m = idx + 1;
                  final selected = m == tempMonth;
                  return ChoiceChip(
                    label: Text(
                      Formatters.monthName(m, isEn: s.isEn).substring(0, 3),
                    ),
                    selected: selected,
                    onSelected: (_) => setModalState(() => tempMonth = m),
                  );
                }),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text(s.tr('Batal', 'Cancel')),
            ),
            FilledButton(
              onPressed: () {
                ref.read(dashboardFilterProvider.notifier).state =
                    filter.copyWith(
                  selectedYear: tempYear,
                  selectedMonth: tempMonth,
                );
                Navigator.pop(ctx);
              },
              child: Text(s.tr('Terapkan', 'Apply')),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _openCategoryFilterSheet(BuildContext context) async {
    final repo = ref.read(financeRepositoryProvider);
    final incomeCats = await repo.getCategories(type: 'income');
    final needsCats =
        await repo.getCategories(type: 'expense', expenseSubType: 'needs');
    final wantsCats =
        await repo.getCategories(type: 'expense', expenseSubType: 'wants');

    if (!context.mounted) return;
    final current = ref.read(dashboardFilterProvider);
    final tempIncome = Set<int>.from(current.selectedIncomeCategoryIds);
    final tempExpense = Set<int>.from(current.selectedExpenseCategoryIds);
    String? tempSub = current.expenseSubTypeFilter;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) {
          Widget buildCatChips(List<Category> cats, Set<int> selectedSet) {
            return Wrap(
              spacing: 8,
              runSpacing: 6,
              children: cats.map((c) {
                final isSelected = selectedSet.contains(c.id);
                return FilterChip(
                  label: Text(c.name),
                  selected: isSelected,
                  onSelected: (v) {
                    setSheetState(() {
                      if (v) {
                        selectedSet.add(c.id);
                      } else {
                        selectedSet.remove(c.id);
                      }
                    });
                  },
                );
              }).toList(),
            );
          }

          return DraggableScrollableSheet(
            expand: false,
            initialChildSize: 0.72,
            maxChildSize: 0.92,
            builder: (ctx, scrollCtrl) => Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        ref.read(appStringsProvider).tr(
                              'Filter Kategori Beranda',
                              'Dashboard Category Filter',
                            ),
                        style: Theme.of(ctx)
                            .textTheme
                            .titleMedium
                            ?.copyWith(fontWeight: FontWeight.w700),
                      ),
                      TextButton(
                        onPressed: () {
                          setSheetState(() {
                            tempIncome.clear();
                            tempExpense.clear();
                            tempSub = null;
                          });
                        },
                        child: Text(
                          ref.read(appStringsProvider).tr('Atur Ulang', 'Reset'),
                        ),
                      ),
                    ],
                  ),
                  const Divider(),
                  Expanded(
                    child: ListView(
                      controller: scrollCtrl,
                      children: [
                        const SizedBox(height: 8),
                        Text(
                          ref.read(appStringsProvider).tr(
                                'Jenis Pengeluaran',
                                'Expense Type',
                              ),
                          style: Theme.of(ctx)
                              .textTheme
                              .titleSmall
                              ?.copyWith(fontWeight: FontWeight.w700),
                        ),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 8,
                          children: [
                            ChoiceChip(
                              label: Text(
                                ref.read(appStringsProvider).tr('Semua', 'All'),
                              ),
                              selected: tempSub == null,
                              onSelected: (_) =>
                                  setSheetState(() => tempSub = null),
                            ),
                            ChoiceChip(
                              label: Text(
                                ref
                                    .read(appStringsProvider)
                                    .tr('Kebutuhan', 'Needs'),
                              ),
                              selected: tempSub == 'needs',
                              onSelected: (_) =>
                                  setSheetState(() => tempSub = 'needs'),
                            ),
                            ChoiceChip(
                              label: Text(
                                ref
                                    .read(appStringsProvider)
                                    .tr('Keinginan', 'Wants'),
                              ),
                              selected: tempSub == 'wants',
                              onSelected: (_) =>
                                  setSheetState(() => tempSub = 'wants'),
                            ),
                          ],
                        ),
                        const SizedBox(height: 16),
                        Text(
                          ref.read(appStringsProvider).tr(
                                'Kategori Pemasukan (Kosong = Semua)',
                                'Income Categories (Empty = All)',
                              ),
                          style: Theme.of(ctx)
                              .textTheme
                              .titleSmall
                              ?.copyWith(fontWeight: FontWeight.w700),
                        ),
                        const SizedBox(height: 8),
                        buildCatChips(incomeCats, tempIncome),
                        const SizedBox(height: 16),
                        Text(
                          ref.read(appStringsProvider).tr(
                                'Kategori Pengeluaran - Kebutuhan',
                                'Expense Categories - Needs',
                              ),
                          style: Theme.of(ctx)
                              .textTheme
                              .titleSmall
                              ?.copyWith(fontWeight: FontWeight.w700),
                        ),
                        const SizedBox(height: 8),
                        buildCatChips(needsCats, tempExpense),
                        const SizedBox(height: 16),
                        Text(
                          ref.read(appStringsProvider).tr(
                                'Kategori Pengeluaran - Keinginan',
                                'Expense Categories - Wants',
                              ),
                          style: Theme.of(ctx)
                              .textTheme
                              .titleSmall
                              ?.copyWith(fontWeight: FontWeight.w700),
                        ),
                        const SizedBox(height: 8),
                        buildCatChips(wantsCats, tempExpense),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  FilledButton(
                    onPressed: () {
                      ref.read(dashboardFilterProvider.notifier).state =
                          current.copyWith(
                        selectedIncomeCategoryIds: tempIncome,
                        selectedExpenseCategoryIds: tempExpense,
                        expenseSubTypeFilter: () => tempSub,
                      );
                      Navigator.pop(ctx);
                    },
                    child: Text(
                      ref
                          .read(appStringsProvider)
                          .tr('Terapkan Filter', 'Apply Filter'),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  void _showPaymentBalanceDetail(
    BuildContext context,
    PaymentMethodBalanceSummary b,
  ) {
    final theme = Theme.of(context);
    final s = ref.read(appStringsProvider);
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) => Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            PaymentBankCard(
              name: b.paymentMethod.name,
              cardStyleId: b.paymentMethod.cardStyle,
              cardType: b.paymentMethod.cardType,
              customImagePath: b.paymentMethod.customImagePath,
              topLabel: b.paymentMethod.cardTopLabel,
              badgeLabel: b.paymentMethod.cardBadgeLabel,
              iconName: b.paymentMethod.iconName,
              realBalance: b.realBalance,
              savingAllocated: b.totalSavingAllocated,
              compact: true,
            ),
            const SizedBox(height: 16),
            _DetailMoneyRow(
              label: s.tr(
                'Saldo Awal (${Formatters.dateSlashFromIso(b.paymentMethod.initialBalanceDate)})',
                'Opening Balance (${Formatters.dateSlashFromIso(b.paymentMethod.initialBalanceDate)})',
              ),
              value: Formatters.rupiah(b.paymentMethod.initialBalance),
            ),
            const SizedBox(height: 8),
            _DetailMoneyRow(
              label: s.tr('Saldo Berjalan (Real)', 'Current Balance (Actual)'),
              value: Formatters.rupiah(b.realBalance),
              isBold: true,
            ),
            const SizedBox(height: 6),
            _DetailMoneyRow(
              label: s.tr(
                'Di Dalamnya Ada Uang Tabungan',
                'Includes Savings Balance',
              ),
              value: Formatters.rupiah(b.totalSavingAllocated),
              valueColor: AppColors.saving,
            ),
            const SizedBox(height: 6),
            _DetailMoneyRow(
              label: s.tr(
                'Saldo Bebas (Di Luar Tabungan)',
                'Free Balance (Excl. Savings)',
              ),
              value: Formatters.rupiah(b.freeBalance),
              valueColor:
                  b.freeBalance >= 0 ? AppColors.income : AppColors.expense,
            ),
            if (b.savingBreakdowns.isNotEmpty) ...[
              const SizedBox(height: 14),
              const Divider(),
              const SizedBox(height: 10),
              Text(
                s.tr(
                  'Rincian Uang Tabungan di ${b.paymentMethod.name}:',
                  'Savings Breakdown in ${b.paymentMethod.name}:',
                ),
                style: theme.textTheme.labelLarge
                    ?.copyWith(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 8),
              ...b.savingBreakdowns.map(
                (sb) => Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Row(
                        children: [
                          RoosterBankIcon(
                            size: 16,
                            color: Color(sb.goal.colorHex),
                          ),
                          const SizedBox(width: 8),
                          Text(sb.goal.name),
                        ],
                      ),
                      Text(
                        Formatters.rupiah(sb.amount),
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ],
                  ),
                ),
              ),
            ],
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: () {
                Navigator.pop(ctx);
                Navigator.push(
                  context,
                  MaterialPageRoute<void>(
                    builder: (_) => BankStatementScreen(
                      initialPaymentMethodId: b.paymentMethod.id,
                    ),
                  ),
                );
              },
              icon: const Icon(Icons.receipt_long_rounded, size: 18),
              label: Text(
                s.tr(
                  'Lihat / Unduh Rekening Koran ${b.paymentMethod.name}',
                  'View / Download ${b.paymentMethod.name} Bank Statement',
                ),
              ),
            ),
            const SizedBox(height: 10),
          ],
        ),
      ),
    );
  }
}

class _BentoKpiTile extends StatelessWidget {
  const _BentoKpiTile({
    required this.title,
    required this.amount,
    required this.subtitle,
    required this.accentColor,
    required this.lightTint,
    required this.icon,
    this.showSign = false,
    this.iconWidget,
  });

  final String title;
  final int amount;
  final bool showSign;
  final String subtitle;
  final Color accentColor;
  final Color lightTint;
  final IconData icon;
  final Widget? iconWidget;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Container(
      constraints: const BoxConstraints(minHeight: 122),
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: AppColors.bentoBg(context, lightTint),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: accentColor.withValues(alpha: isDark ? 0.30 : 0.16),
          width: 1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 28,
                height: 28,
                decoration: BoxDecoration(
                  color: accentColor.withValues(alpha: 0.16),
                  shape: BoxShape.circle,
                ),
                child: Center(
                  child: iconWidget ?? Icon(icon, size: 15, color: accentColor),
                ),
              ),
              const SizedBox(width: 7),
              Expanded(
                child: Text(
                  title,
                  softWrap: true,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                    fontWeight: FontWeight.w800,
                    height: 1.15,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: AnimatedCurrencyText(
              amount: amount,
              showSign: showSign,
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w800,
                color: theme.colorScheme.onSurface,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            subtitle,
            softWrap: true,
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.labelSmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
              height: 1.3,
            ),
          ),
        ],
      ),
    );
  }
}

class _MiniTag extends StatelessWidget {
  const _MiniTag({required this.text, required this.color});
  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(5),
      ),
      child: Text(
        text,
        maxLines: 1,
        softWrap: false,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          fontSize: 9.5,
          fontWeight: FontWeight.w800,
          color: color,
        ),
      ),
    );
  }
}

class _DetailMoneyRow extends StatelessWidget {
  const _DetailMoneyRow({
    required this.label,
    required this.value,
    this.isBold = false,
    this.valueColor,
  });

  final String label;
  final String value;
  final bool isBold;
  final Color? valueColor;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Flexible(child: Text(label)),
        const SizedBox(width: 8),
        Text(
          value,
          style: TextStyle(
            fontWeight: isBold ? FontWeight.w800 : FontWeight.w700,
            color: valueColor,
            fontSize: isBold ? 16 : 14,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ],
    );
  }
}

class _ErrorBox extends StatelessWidget {
  const _ErrorBox({required this.message});
  final String message;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Text(
          'Terjadi kesalahan: $message',
          style: const TextStyle(color: AppColors.expense),
        ),
      ),
    );
  }
}
