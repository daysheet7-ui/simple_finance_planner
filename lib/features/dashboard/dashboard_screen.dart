import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/responsive/responsive_layout.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../core/utils/icon_catalog.dart';
import '../../core/widgets/daysheet_copyright_footer.dart';
import '../../core/widgets/payment_bank_card.dart';
import '../../core/widgets/stacked_bank_card_deck.dart';
import '../../data/database/app_database.dart';
import '../../data/models/finance_models.dart';
import '../../providers/app_providers.dart';
import '../scanner/scan_receipt_screen.dart';
import '../statement/bank_statement_screen.dart';
import '../transactions/transaction_form_sheet.dart';
import 'home_accounts_config_screen.dart';
import 'widgets/category_bar_chart.dart';
import 'widgets/planned_actual_bar_chart.dart';

class DashboardScreen extends ConsumerStatefulWidget {
  const DashboardScreen({super.key});

  @override
  ConsumerState<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends ConsumerState<DashboardScreen> {
  final TextEditingController _searchController = TextEditingController();
  bool _showSearchBar = false;
  String _selectedAccountTab = 'Semua';

  static const _accountTabs = [
    ('Semua', Icons.account_balance_wallet_rounded),
    ('Debit', Icons.credit_card_rounded),
    ('Tabungan', Icons.savings_rounded),
    ('E-Wallet', Icons.smartphone_rounded),
    ('Tunai', Icons.payments_rounded),
  ];

  @override
  void initState() {
    super.initState();
    final q = ref.read(dashboardFilterProvider).searchQuery;
    _searchController.text = q;
    _showSearchBar = q.isNotEmpty;
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _openScanReceipt(BuildContext context) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => const ScanReceiptScreen()),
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

  @override
  Widget build(BuildContext context) {
    final filter = ref.watch(dashboardFilterProvider);
    final summaryAsync = ref.watch(dashboardSummaryProvider);
    final balancesAsync = ref.watch(paymentMethodBalancesProvider);
    final savingsInfoAsync = ref.watch(realtimeSavingsByMethodProvider);
    final hideBalances = ref.watch(hideBalancesProvider);
    final pinnedIds = ref.watch(pinnedHomeAccountIdsProvider);
    final isWide = ResponsiveLayout.isTabletOrLarger(context);
    final hPad = ResponsiveLayout.horizontalPadding(context);

    final activeCatFilterCount = filter.selectedIncomeCategoryIds.length +
        filter.selectedExpenseCategoryIds.length +
        (filter.expenseSubTypeFilter != null ? 1 : 0);

    final balances =
        balancesAsync.valueOrNull ?? const <PaymentMethodBalanceSummary>[];
    final totalSaving =
        balances.fold<int>(0, (s, b) => s + b.totalSavingAllocated);

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: RefreshIndicator(
          onRefresh: () async => notifyDataChanged(ref),
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: EdgeInsets.fromLTRB(
              hPad,
              10,
              hPad,
              isWide ? 36 : MediaQuery.paddingOf(context).bottom + 116,
            ),
            children: [
              Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 1200),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // 1. Airy Velora Top Header (Avatar + Greeting + Crisp Circular Action Buttons)
                      _buildVeloraTopBar(
                        context,
                        activeCatFilterCount: activeCatFilterCount,
                        filter: filter,
                      ),

                      if (_showSearchBar) ...[
                        const SizedBox(height: 12),
                        TextField(
                          controller: _searchController,
                          decoration: InputDecoration(
                            hintText: 'Cari berdasarkan deskripsi transaksi...',
                            prefixIcon: const Icon(
                              Icons.search_rounded,
                              color: AppColors.primary,
                            ),
                            isDense: true,
                            suffixIcon: filter.searchQuery.isNotEmpty
                                ? IconButton(
                                    icon: const Icon(Icons.close_rounded),
                                    onPressed: () {
                                      _searchController.clear();
                                      ref
                                          .read(dashboardFilterProvider.notifier)
                                          .state = filter.copyWith(
                                        searchQuery: '',
                                      );
                                    },
                                  )
                                : null,
                          ),
                          onChanged: (val) {
                            ref.read(dashboardFilterProvider.notifier).state =
                                filter.copyWith(searchQuery: val);
                          },
                        ),
                      ],
                      const SizedBox(height: 16),

                      // 2. Hero Posisi Atas: Rekening & Kartu Bertumpuk (Swipe Vertikal + Titik Kanan + Total Saldo)
                      balancesAsync.when(
                        data: (list) => _buildRekeningDeckCard(
                          context,
                          balances: list,
                          pinnedIds: pinnedIds,
                          hideBalances: hideBalances,
                        ),
                        loading: () => Container(
                          height: 240,
                          decoration: BoxDecoration(
                            color: Theme.of(context).colorScheme.surface,
                            borderRadius: BorderRadius.circular(24),
                          ),
                          child: const Center(child: CircularProgressIndicator()),
                        ),
                        error: (e, _) => _ErrorBox(message: '$e'),
                      ),
                      const SizedBox(height: 18),

                      // 3. Menu Cepat (Tombol Bulat Lembut ala Velora)
                      _buildVeloraQuickActions(
                        context,
                        balances: balances,
                        hideBalances: hideBalances,
                      ),
                      const SizedBox(height: 16),

                      // 4. Save Smarter Banner Card (ala Velora bottom card)
                      _buildSaveSmarterBanner(
                        context,
                        totalSaving: totalSaving,
                        hideBalances: hideBalances,
                      ),
                      const SizedBox(height: 18),

                      // 6. Analytics: Period Filter + Bento KPI + Planned vs Actual + Savings Info + Charts + Recent
                      _buildCompactPeriodBar(context, filter),
                      const SizedBox(height: 14),
                      summaryAsync.when(
                        data: (summary) => Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            _buildBentoKpis(
                              context,
                              summary: summary,
                              hideBalances: hideBalances,
                              isWide: isWide,
                            ),
                            const SizedBox(height: 16),
                            PlannedActualBarChart(
                              plannedNeeds: summary.plannedNeeds,
                              actualNeeds: summary.totalNeedsExpense,
                              plannedWants: summary.plannedWants,
                              actualWants: summary.totalWantsExpense,
                              plannedSavings: summary.plannedSavings,
                              actualSavings: summary.periodNetSaving > 0
                                  ? summary.periodNetSaving
                                  : 0,
                              hideBalances: hideBalances,
                              onManageBudgetTap: () => ref
                                  .read(selectedNavIndexProvider.notifier)
                                  .state = 3,
                            ),
                            const SizedBox(height: 16),
                            savingsInfoAsync.when(
                              data: (rows) => _buildSavingsInformationTable(
                                context,
                                rows: rows,
                                hideBalances: hideBalances,
                              ),
                              loading: () => const SizedBox.shrink(),
                              error: (_, _) => const SizedBox.shrink(),
                            ),
                            const SizedBox(height: 16),
                            if (isWide)
                              Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Expanded(
                                    child: CategoryRankingBarChart(
                                      title: 'Pengeluaran Terboros',
                                      subtitle:
                                          'Diurutkan dari terbesar hingga terkecil',
                                      items: summary.expenseByCategoryDesc,
                                      emptyMessage:
                                          'Belum ada pengeluaran di periode ini',
                                      defaultBarColor: AppColors.expense,
                                      showExpenseSubBadge: true,
                                    ),
                                  ),
                                  const SizedBox(width: 16),
                                  Expanded(
                                    child: CategoryRankingBarChart(
                                      title: 'Pendapatan Terbesar',
                                      subtitle:
                                          'Diurutkan dari terbesar hingga terkecil',
                                      items: summary.incomeByCategoryDesc,
                                      emptyMessage:
                                          'Belum ada pemasukan di periode ini',
                                      defaultBarColor: AppColors.income,
                                    ),
                                  ),
                                ],
                              )
                            else ...[
                              CategoryRankingBarChart(
                                title: 'Pengeluaran Terboros',
                                subtitle:
                                    'Diurutkan dari terbesar hingga terkecil',
                                items: summary.expenseByCategoryDesc,
                                emptyMessage:
                                    'Belum ada pengeluaran di periode ini',
                                defaultBarColor: AppColors.expense,
                                showExpenseSubBadge: true,
                              ),
                              const SizedBox(height: 14),
                              CategoryRankingBarChart(
                                title: 'Pendapatan Terbesar',
                                subtitle:
                                    'Diurutkan dari terbesar hingga terkecil',
                                items: summary.incomeByCategoryDesc,
                                emptyMessage:
                                    'Belum ada pemasukan di periode ini',
                                defaultBarColor: AppColors.income,
                              ),
                            ],
                            const SizedBox(height: 14),
                            _buildRecentActivitiesCard(
                              context,
                              summary.recentActivities,
                            ),
                            const SizedBox(height: 20),
                            const DaysheetCopyrightFooter(),
                          ],
                        ),
                        loading: () => const Center(
                          child: Padding(
                            padding: EdgeInsets.all(24),
                            child: CircularProgressIndicator(),
                          ),
                        ),
                        error: (e, _) => _ErrorBox(message: '$e'),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Header atas bersih ala Velora: Avatar gradien + Greeting + tombol bulat Search/Filter/Rek.Koran
  Widget _buildVeloraTopBar(
    BuildContext context, {
    required int activeCatFilterCount,
    required DashboardFilter filter,
  }) {
    final theme = Theme.of(context);
    return Row(
      children: [
        Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: AppColors.brandGradient(context),
            boxShadow: AppColors.brandGlowShadow(context),
          ),
          child: const Icon(
            Icons.account_balance_wallet_rounded,
            color: Colors.white,
            size: 21,
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Halo,',
                style: theme.textTheme.labelMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                  fontWeight: FontWeight.w600,
                ),
              ),
              Text(
                'Simple Financial',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.3,
                ),
              ),
            ],
          ),
        ),
        _VeloraCircleIconBtn(
          tooltip: 'Cari deskripsi',
          icon: _showSearchBar ? Icons.close_rounded : Icons.search_rounded,
          onTap: () {
            setState(() {
              _showSearchBar = !_showSearchBar;
              if (!_showSearchBar) {
                _searchController.clear();
                ref.read(dashboardFilterProvider.notifier).state =
                    filter.copyWith(searchQuery: '');
              }
            });
          },
        ),
        const SizedBox(width: 8),
        Badge(
          isLabelVisible: activeCatFilterCount > 0,
          backgroundColor: AppColors.primary,
          label: Text('$activeCatFilterCount'),
          child: _VeloraCircleIconBtn(
            tooltip: 'Filter Kategori',
            icon: Icons.tune_rounded,
            onTap: () => _openCategoryFilterSheet(context),
          ),
        ),
        const SizedBox(width: 8),
        _VeloraCircleIconBtn(
          tooltip: 'Rekening Koran Bulanan',
          icon: Icons.receipt_long_outlined,
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => const BankStatementScreen(),
            ),
          ),
        ),
      ],
    );
  }

  /// 5 Tombol Aksi Cepat Bulat Lembut (ala Send / Receive / Top Up / More pada referensi Velora)
  Widget _buildVeloraQuickActions(
    BuildContext context, {
    required List<PaymentMethodBalanceSummary> balances,
    required bool hideBalances,
  }) {
    final actions = [
      (
        'Masuk',
        Icons.south_west_rounded,
        AppColors.income,
        () => _openQuickTransaction(context, 'income'),
      ),
      (
        'Keluar',
        Icons.north_east_rounded,
        AppColors.expense,
        () => _openQuickTransaction(context, 'expense'),
      ),
      (
        'Scan Struk',
        Icons.document_scanner_rounded,
        AppColors.primary,
        () => _openScanReceipt(context),
      ),
      (
        'Saving',
        Icons.savings_rounded,
        AppColors.saving,
        () => ref.read(selectedNavIndexProvider.notifier).state = 2,
      ),
      (
        'Rek. Koran',
        Icons.receipt_long_rounded,
        AppColors.cyan,
        () => Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => const BankStatementScreen(),
          ),
        ),
      ),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  'Menu Cepat',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                ),
              ),
              const SizedBox(width: 8),
              InkWell(
                onTap: () => ref.read(selectedNavIndexProvider.notifier).state = 3,
                borderRadius: BorderRadius.circular(10),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  child: Text(
                    'Budgeting →',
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
            final isDark = Theme.of(context).brightness == Brightness.dark;
            return Expanded(
              child: InkWell(
                onTap: item.$4,
                borderRadius: BorderRadius.circular(16),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Column(
                    children: [
                      Container(
                        width: 50,
                        height: 50,
                        decoration: BoxDecoration(
                          color: isDark
                              ? item.$3.withValues(alpha: 0.16)
                              : Colors.white,
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: isDark
                                ? item.$3.withValues(alpha: 0.30)
                                : AppColors.lightBorder,
                          ),
                          boxShadow: AppColors.floatingCardShadow(context),
                        ),
                        child: Icon(item.$2, color: item.$3, size: 22),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        item.$1,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.labelSmall?.copyWith(
                              fontWeight: FontWeight.w700,
                              color: Theme.of(context).colorScheme.onSurface,
                            ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          }).toList(),
        ),
      ],
    );
  }

  /// Kartu Rekening dengan Stacked Bank Card Deck (swipe ke atas/bawah bertumpuk ke belakang + titik kanan)
  Widget _buildRekeningDeckCard(
    BuildContext context, {
    required List<PaymentMethodBalanceSummary> balances,
    required Set<int>? pinnedIds,
    required bool hideBalances,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accentColor = isDark ? AppColors.primaryLight : AppColors.primary;

    final pinnedList = pinnedIds == null
        ? balances
        : balances.where((b) => pinnedIds.contains(b.paymentMethod.id)).toList();

    final visibleList = _selectedAccountTab == 'Semua'
        ? pinnedList
        : pinnedList
            .where((b) =>
                b.paymentMethod.cardType.toLowerCase() ==
                _selectedAccountTab.toLowerCase())
            .toList();

    return Container(
      decoration: BoxDecoration(
        color: isDark ? AppColors.darkSurface : Colors.white,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(
          color: isDark ? AppColors.darkBorder : AppColors.lightBorder,
        ),
        boxShadow: AppColors.floatingCardShadow(context),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 15, 14, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Rekening',
                            style: TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.w800,
                              letterSpacing: -0.3,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Builder(
                            builder: (ctx) {
                              final sumReal = balances.fold<int>(
                                  0, (s, b) => s + b.realBalance);
                              final sumSav = balances.fold<int>(
                                  0, (s, b) => s + b.totalSavingAllocated);
                              return Text(
                                hideBalances
                                    ? 'Total Rp •••••••'
                                    : 'Total ${Formatters.rupiah(sumReal)} • Saving ${Formatters.compactRupiah(sumSav)}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: Theme.of(ctx)
                                    .textTheme
                                    .labelSmall
                                    ?.copyWith(
                                      color: Theme.of(ctx)
                                          .colorScheme
                                          .onSurfaceVariant,
                                      fontWeight: FontWeight.w700,
                                      fontFeatures: const [
                                        FontFeature.tabularFigures(),
                                      ],
                                    ),
                              );
                            },
                          ),
                        ],
                      ),
                    ),
                    InkWell(
                      onTap: () => ref
                          .read(hideBalancesProvider.notifier)
                          .state = !hideBalances,
                      borderRadius: BorderRadius.circular(10),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 7, vertical: 4),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              'Saldo',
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
                          builder: (_) => const HomeAccountsConfigScreen(),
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
                              'Atur',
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

                // Pill Filter Kategori Kartu (ala Velora Week/Month/Year pills)
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: _accountTabs.map((tab) {
                      final active = _selectedAccountTab == tab.$1;
                      return Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: InkWell(
                          onTap: () =>
                              setState(() => _selectedAccountTab = tab.$1),
                          borderRadius: BorderRadius.circular(20),
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 200),
                            padding: const EdgeInsets.symmetric(
                                horizontal: 12, vertical: 6),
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
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  tab.$2,
                                  size: 14,
                                  color: active
                                      ? Colors.white
                                      : Theme.of(context)
                                          .colorScheme
                                          .onSurfaceVariant,
                                ),
                                const SizedBox(width: 5),
                                Text(
                                  tab.$1,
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
                              ],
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
                        _selectedAccountTab == 'Semua'
                            ? 'Belum ada rekening aktif. Tambahkan di Pengaturan.'
                            : 'Tidak ada rekening bertipe $_selectedAccountTab.',
                        style: TextStyle(
                          fontSize: 12.5,
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  )
                else ...[
                  StackedBankCardDeck(
                    key: ValueKey(_selectedAccountTab),
                    balances: visibleList,
                    hideBalances: hideBalances,
                    onCardTap: (b) => _showPaymentBalanceDetail(context, b),
                    onTogglePrivacy: () => ref
                        .read(hideBalancesProvider.notifier)
                        .state = !hideBalances,
                  ),
                  if (visibleList.length > 1) ...[
                    const SizedBox(height: 8),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          Icons.swap_vert_rounded,
                          size: 13,
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          'Geser kartu ke atas / bawah untuk ganti kartu',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color:
                                Theme.of(context).colorScheme.onSurfaceVariant,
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
            color: isDark ? AppColors.darkSurfaceElevated : AppColors.skyTint,
            child: InkWell(
              onTap: () =>
                  _showAllCardsGallerySheet(context, balances, hideBalances),
              child: Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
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
                        'Lihat Semua Kartu & Rincian (${balances.length})',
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
  }

  /// Banner "Tabung Lebih Cerdas" ala Velora ("Save Smarter — Set a goal, build your future ->")
  Widget _buildSaveSmarterBanner(
    BuildContext context, {
    required int totalSaving,
    required bool hideBalances,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(22),
      child: InkWell(
        onTap: () => ref.read(selectedNavIndexProvider.notifier).state = 2,
        borderRadius: BorderRadius.circular(22),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: isDark
                  ? const [Color(0xFF1A2246), Color(0xFF251E4E)]
                  : const [Color(0xFFEAF2FF), Color(0xFFF3ECFF)],
            ),
            borderRadius: BorderRadius.circular(22),
            border: Border.all(
              color: isDark
                  ? AppColors.darkBorder
                  : AppColors.primary.withValues(alpha: 0.14),
            ),
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Tabung Lebih Cerdas',
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w800,
                          ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      hideBalances
                          ? 'Total Saving terkumpul: Rp ••••••'
                          : 'Total Saving terkumpul: ${Formatters.rupiah(totalSaving)}',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color:
                                Theme.of(context).colorScheme.onSurfaceVariant,
                            fontWeight: FontWeight.w600,
                          ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  gradient: AppColors.brandGradient(context),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: const Icon(
                  Icons.savings_rounded,
                  color: Colors.white,
                  size: 21,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Modal Galeri Semua Kartu Realistis
  void _showAllCardsGallerySheet(
    BuildContext context,
    List<PaymentMethodBalanceSummary> balances,
    bool hideBalances,
  ) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final totalReal = balances.fold<int>(0, (s, b) => s + b.realBalance);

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
                        const Text(
                          'Semua Kartu & Rekening',
                          style: TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w800,
                            fontSize: 17,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          hideBalances
                              ? 'Total Saldo: Rp ••••••• (${balances.length} kartu)'
                              : 'Total Saldo: ${Formatters.rupiah(totalReal)} (${balances.length} kartu)',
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
                    iconName: b.paymentMethod.iconName,
                    realBalance: b.realBalance,
                    savingAllocated: b.totalSavingAllocated,
                    hideBalance: hideBalances,
                    onTap: () {
                      Navigator.pop(ctx);
                      _showPaymentBalanceDetail(context, b);
                    },
                    onTogglePrivacy: () => ref
                        .read(hideBalancesProvider.notifier)
                        .state = !hideBalances,
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCompactPeriodBar(BuildContext context, DashboardFilter filter) {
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
              const Expanded(
                child: Text(
                  'Analytics & Ringkasan Periode',
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 15,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          SegmentedButton<DashboardTimeFilterMode>(
            showSelectedIcon: false,
            segments: const [
              ButtonSegment(
                value: DashboardTimeFilterMode.dateRange,
                label: Text('Rentang'),
              ),
              ButtonSegment(
                value: DashboardTimeFilterMode.monthYear,
                label: Text('Bulan'),
              ),
              ButtonSegment(
                value: DashboardTimeFilterMode.yearOnly,
                label: Text('Tahun'),
              ),
            ],
            selected: {filter.timeMode},
            onSelectionChanged: (set) {
              ref.read(dashboardFilterProvider.notifier).state =
                  filter.copyWith(timeMode: set.first);
            },
          ),
          const SizedBox(height: 10),
          if (filter.timeMode == DashboardTimeFilterMode.dateRange)
            OutlinedButton.icon(
              onPressed: () async {
                final picked = await showDateRangePicker(
                  context: context,
                  firstDate: DateTime(2000),
                  lastDate: DateTime(2100),
                  initialDateRange: DateTimeRange(
                    start: filter.startDate,
                    end: filter.endDate,
                  ),
                  locale: const Locale('id', 'ID'),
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
                '${Formatters.dateShort(filter.startDate)}  —  ${Formatters.dateShort(filter.endDate)}',
              ),
            )
          else if (filter.timeMode == DashboardTimeFilterMode.monthYear)
            Row(
              children: [
                IconButton(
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
                      padding: const EdgeInsets.symmetric(vertical: 9),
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
          else
            Row(
              children: [
                IconButton(
                  visualDensity: VisualDensity.compact,
                  icon: const Icon(Icons.chevron_left_rounded),
                  onPressed: () {
                    ref.read(dashboardFilterProvider.notifier).state =
                        filter.copyWith(selectedYear: filter.selectedYear - 1);
                  },
                ),
                Expanded(
                  child: Container(
                    padding: const EdgeInsets.symmetric(vertical: 9),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: isDark
                          ? AppColors.darkSurfaceElevated
                          : AppColors.skyTint,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Text(
                      'Tahun ${filter.selectedYear}',
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w800,
                        color:
                            isDark ? AppColors.primaryLight : AppColors.primary,
                      ),
                    ),
                  ),
                ),
                IconButton(
                  visualDensity: VisualDensity.compact,
                  icon: const Icon(Icons.chevron_right_rounded),
                  onPressed: () {
                    ref.read(dashboardFilterProvider.notifier).state =
                        filter.copyWith(selectedYear: filter.selectedYear + 1);
                  },
                ),
              ],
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
                      'Sub: ${filter.expenseSubTypeFilter!.toUpperCase()}',
                    ),
                    onDeleted: () {
                      ref.read(dashboardFilterProvider.notifier).state =
                          filter.copyWith(expenseSubTypeFilter: () => null);
                    },
                  ),
                if (filter.selectedIncomeCategoryIds.isNotEmpty)
                  InputChip(
                    label: Text(
                      'Income: ${filter.selectedIncomeCategoryIds.length} kat.',
                    ),
                    onDeleted: () {
                      ref.read(dashboardFilterProvider.notifier).state =
                          filter.copyWith(selectedIncomeCategoryIds: {});
                    },
                  ),
                if (filter.selectedExpenseCategoryIds.isNotEmpty)
                  InputChip(
                    label: Text(
                      'Expenses: ${filter.selectedExpenseCategoryIds.length} kat.',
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
                  child: const Text('Reset'),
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
    required bool hideBalances,
    required bool isWide,
  }) {
    final cards = [
      _BentoKpiTile(
        title: 'Uang Masuk',
        value: hideBalances
            ? 'Rp ••••••'
            : Formatters.rupiah(summary.totalIncome),
        subtitle: '${summary.incomeByCategoryDesc.length} sumber kategori',
        accentColor: AppColors.income,
        lightTint: AppColors.bentoSage,
        icon: Icons.south_west_rounded,
      ),
      _BentoKpiTile(
        title: 'Uang Keluar',
        value: hideBalances
            ? 'Rp ••••••'
            : Formatters.rupiah(summary.totalExpense),
        subtitle: summary.totalSavingWithdrawExpense > 0
            ? 'Needs ${Formatters.compactRupiah(summary.totalNeedsExpense)} • Wants ${Formatters.compactRupiah(summary.totalWantsExpense)} • WD ${Formatters.compactRupiah(summary.totalSavingWithdrawExpense)}'
            : 'Needs ${Formatters.compactRupiah(summary.totalNeedsExpense)} • Wants ${Formatters.compactRupiah(summary.totalWantsExpense)}',
        accentColor: AppColors.expense,
        lightTint: AppColors.bentoBlush,
        icon: Icons.north_east_rounded,
      ),
      _BentoKpiTile(
        title: 'Selisih Arus Kas',
        value: hideBalances
            ? 'Rp ••••••'
            : Formatters.rupiah(summary.netCashflow, showSign: true),
        subtitle: summary.netCashflow >= 0
            ? 'Surplus periode ini'
            : 'Defisit periode ini',
        accentColor:
            summary.netCashflow >= 0 ? AppColors.primary : AppColors.expense,
        lightTint: AppColors.bentoIce,
        icon: Icons.swap_vert_rounded,
      ),
      _BentoKpiTile(
        title: 'Saving (Filter)',
        value: hideBalances
            ? 'Rp ••••••'
            : Formatters.rupiah(summary.periodNetSaving),
        subtitle: summary.periodSavingOut > 0
            ? 'Setor ${Formatters.compactRupiah(summary.periodSavingDeposited)} • WD ${Formatters.compactRupiah(summary.periodSavingOut)}'
            : 'Setor ${Formatters.compactRupiah(summary.periodSavingDeposited)} di periode ini',
        accentColor: AppColors.saving,
        lightTint: AppColors.bentoLavender,
        icon: Icons.savings_rounded,
      ),
    ];

    if (isWide) {
      return Row(
        children: [
          Expanded(child: cards[0]),
          const SizedBox(width: 10),
          Expanded(child: cards[1]),
          const SizedBox(width: 10),
          Expanded(child: cards[2]),
          const SizedBox(width: 10),
          Expanded(child: cards[3]),
        ],
      );
    }

    return Column(
      children: [
        Row(
          children: [
            Expanded(child: cards[0]),
            const SizedBox(width: 10),
            Expanded(child: cards[1]),
          ],
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(child: cards[2]),
            const SizedBox(width: 10),
            Expanded(child: cards[3]),
          ],
        ),
      ],
    );
  }

  /// Tabel Realtime "Savings Information" per Payment Method
  Widget _buildSavingsInformationTable(
    BuildContext context, {
    required List<PaymentMethodSavingInfoRow> rows,
    required bool hideBalances,
  }) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    final sumTotal = rows.fold<int>(0, (s, r) => s + r.totalSavings);
    final sumWithdraw = rows.fold<int>(0, (s, r) => s + r.totalWithdraw);
    final sumRemaining = rows.fold<int>(0, (s, r) => s + r.remainingSavings);

    String fmt(int v) => hideBalances ? 'Rp ••••' : Formatters.rupiah(v);

    return Container(
      decoration: BoxDecoration(
        color: isDark ? AppColors.darkSurface : Colors.white,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(
          color: isDark ? AppColors.darkBorder : AppColors.lightBorder,
        ),
        boxShadow: AppColors.floatingCardShadow(context),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
            decoration: BoxDecoration(
              gradient: AppColors.brandGradient(context),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Expanded(
                  child: Row(
                    children: [
                      Icon(Icons.savings_rounded, color: Colors.white, size: 18),
                      SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Savings Information',
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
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
                  child: const Text(
                    'Realtime',
                    style: TextStyle(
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
              children: [
                Expanded(
                  flex: 22,
                  child: Text(
                    'Source',
                    style: theme.textTheme.labelSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                      color: theme.colorScheme.onSurface,
                    ),
                  ),
                ),
                Expanded(
                  flex: 26,
                  child: Text(
                    'Total Savings',
                    textAlign: TextAlign.right,
                    style: theme.textTheme.labelSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                      color: theme.colorScheme.onSurface,
                    ),
                  ),
                ),
                Expanded(
                  flex: 24,
                  child: Text(
                    'Withdraw',
                    textAlign: TextAlign.right,
                    style: theme.textTheme.labelSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                      color: theme.colorScheme.onSurface,
                    ),
                  ),
                ),
                Expanded(
                  flex: 28,
                  child: Text(
                    'Sisa Savings',
                    textAlign: TextAlign.right,
                    style: theme.textTheme.labelSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                      color: theme.colorScheme.onSurface,
                    ),
                  ),
                ),
              ],
            ),
          ),
          if (rows.isEmpty)
            const Padding(
              padding: EdgeInsets.all(16),
              child: Text('Belum ada payment method.'),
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
                  children: [
                    Expanded(
                      flex: 22,
                      child: Text(
                        r.paymentMethod.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    Expanded(
                      flex: 26,
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerRight,
                        child: Text(
                          fmt(r.totalSavings),
                          style: theme.textTheme.bodySmall?.copyWith(
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ),
                    ),
                    Expanded(
                      flex: 24,
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerRight,
                        child: Text(
                          fmt(r.totalWithdraw),
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: r.totalWithdraw > 0
                                ? AppColors.expense
                                : theme.colorScheme.onSurfaceVariant,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ),
                    ),
                    Expanded(
                      flex: 28,
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerRight,
                        child: Text(
                          fmt(r.remainingSavings),
                          style: theme.textTheme.bodySmall?.copyWith(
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
                    ),
                  ],
                ),
              );
            }),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
              color: isDark ? AppColors.darkSurfaceElevated : AppColors.skyTint,
              child: Row(
                children: [
                  Expanded(
                    flex: 22,
                    child: Text(
                      'Total',
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  Expanded(
                    flex: 26,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerRight,
                      child: Text(
                        fmt(sumTotal),
                        style: theme.textTheme.bodySmall?.copyWith(
                          fontWeight: FontWeight.w800,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ),
                  ),
                  Expanded(
                    flex: 24,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerRight,
                      child: Text(
                        fmt(sumWithdraw),
                        style: theme.textTheme.bodySmall?.copyWith(
                          fontWeight: FontWeight.w800,
                          color: sumWithdraw > 0 ? AppColors.expense : null,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ),
                  ),
                  Expanded(
                    flex: 28,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerRight,
                      child: Text(
                        fmt(sumRemaining),
                        style: theme.textTheme.bodySmall?.copyWith(
                          fontWeight: FontWeight.w800,
                          color: isDark
                              ? const Color(0xFFC4B5FD)
                              : AppColors.saving,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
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
                      'Aktivitas Terbaru',
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    Text(
                      'Maks. 10 terbaru (tampil 5, scroll untuk lainnya)',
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
                  'Belum ada aktivitas pada filter periode ini.',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            )
          else
            SizedBox(
              height: activities.length <= 5
                  ? activities.length * 76.0
                  : 5 * 76.0,
              child: Scrollbar(
                thumbVisibility: activities.length > 5,
                child: ListView.separated(
                  itemCount: activities.length,
                  separatorBuilder: (_, _) => const Divider(height: 1),
                  itemBuilder: (context, index) {
                    final item = activities[index];
                    final isIncome = item.activityType == ActivityType.income;
                    final isSaving = item.activityType == ActivityType.saving;
                    final isSavingWithdraw =
                        item.activityType == ActivityType.savingWithdraw;
                    final isSavingTransfer =
                        item.activityType == ActivityType.savingTransfer;
                    final amountColor = isIncome
                        ? AppColors.income
                        : (isSaving
                            ? AppColors.saving
                            : (isSavingTransfer
                                ? const Color(0xFF0EA5E9)
                                : (isSavingWithdraw
                                    ? Color(item.colorHex)
                                    : AppColors.expense)));
                    final prefix = isIncome
                        ? '+'
                        : ((isSaving || isSavingTransfer) ? '' : '-');

                    return SizedBox(
                      height: 75,
                      child: Row(
                        children: [
                          Container(
                            width: 42,
                            height: 42,
                            decoration: BoxDecoration(
                              color:
                                  Color(item.colorHex).withValues(alpha: 0.14),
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
                                const SizedBox(height: 3),
                                Row(
                                  children: [
                                    Flexible(
                                      child: Text(
                                        '${item.categoryOrGoalName} • ${item.paymentMethodName}',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: theme.textTheme.bodySmall
                                            ?.copyWith(
                                          color: theme
                                              .colorScheme.onSurfaceVariant,
                                        ),
                                      ),
                                    ),
                                    if (isSaving) ...[
                                      const SizedBox(width: 6),
                                      const _MiniTag(
                                        text: 'SAVING',
                                        color: AppColors.saving,
                                      ),
                                    ] else if (isSavingTransfer) ...[
                                      const SizedBox(width: 6),
                                      const _MiniTag(
                                        text: 'PINDAH',
                                        color: Color(0xFF0EA5E9),
                                      ),
                                    ] else if (isSavingWithdraw) ...[
                                      const SizedBox(width: 6),
                                      _MiniTag(
                                        text: 'WD SAVING',
                                        color: Color(item.colorHex),
                                      ),
                                    ] else if (item.usedSavingGoalName !=
                                        null) ...[
                                      const SizedBox(width: 6),
                                      _MiniTag(
                                        text:
                                            'Pakai: ${item.usedSavingGoalName}',
                                        color: AppColors.saving,
                                      ),
                                    ] else if (item.expenseSubType != null) ...[
                                      const SizedBox(width: 6),
                                      _MiniTag(
                                        text:
                                            item.expenseSubType!.toUpperCase(),
                                        color: item.expenseSubType == 'needs'
                                            ? AppColors.needs
                                            : AppColors.wants,
                                      ),
                                    ],
                                  ],
                                ),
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
                                item.date,
                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ),
            ),
        ],
      ),
    );
  }

  Future<void> _pickMonthYear(
    BuildContext context,
    DashboardFilter filter,
  ) async {
    var tempYear = filter.selectedYear;
    var tempMonth = filter.selectedMonth;
    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => AlertDialog(
          title: const Text('Pilih Bulan & Tahun'),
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
                    label: Text(Formatters.monthName(m).substring(0, 3)),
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
              child: const Text('Batal'),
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
              child: const Text('Terapkan'),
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
                        'Filter Kategori Dashboard',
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
                        child: const Text('Reset'),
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
                          'Sub Pengeluaran',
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
                              label: const Text('Semua'),
                              selected: tempSub == null,
                              onSelected: (_) =>
                                  setSheetState(() => tempSub = null),
                            ),
                            ChoiceChip(
                              label: const Text('Needs'),
                              selected: tempSub == 'needs',
                              onSelected: (_) =>
                                  setSheetState(() => tempSub = 'needs'),
                            ),
                            ChoiceChip(
                              label: const Text('Wants'),
                              selected: tempSub == 'wants',
                              onSelected: (_) =>
                                  setSheetState(() => tempSub = 'wants'),
                            ),
                          ],
                        ),
                        const SizedBox(height: 16),
                        Text(
                          'Kategori Pemasukan (Kosong = Semua)',
                          style: Theme.of(ctx)
                              .textTheme
                              .titleSmall
                              ?.copyWith(fontWeight: FontWeight.w700),
                        ),
                        const SizedBox(height: 8),
                        buildCatChips(incomeCats, tempIncome),
                        const SizedBox(height: 16),
                        Text(
                          'Kategori Pengeluaran — Needs',
                          style: Theme.of(ctx)
                              .textTheme
                              .titleSmall
                              ?.copyWith(fontWeight: FontWeight.w700),
                        ),
                        const SizedBox(height: 8),
                        buildCatChips(needsCats, tempExpense),
                        const SizedBox(height: 16),
                        Text(
                          'Kategori Pengeluaran — Wants',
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
                    child: const Text('Terapkan Filter'),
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
              iconName: b.paymentMethod.iconName,
              realBalance: b.realBalance,
              savingAllocated: b.totalSavingAllocated,
              compact: true,
            ),
            const SizedBox(height: 16),
            _DetailMoneyRow(
              label: 'Saldo Awal (${b.paymentMethod.initialBalanceDate})',
              value: Formatters.rupiah(b.paymentMethod.initialBalance),
            ),
            const SizedBox(height: 8),
            _DetailMoneyRow(
              label: 'Saldo Berjalan (Real)',
              value: Formatters.rupiah(b.realBalance),
              isBold: true,
            ),
            const SizedBox(height: 6),
            _DetailMoneyRow(
              label: 'Di Dalamnya Ada Uang Saving',
              value: Formatters.rupiah(b.totalSavingAllocated),
              valueColor: AppColors.saving,
            ),
            const SizedBox(height: 6),
            _DetailMoneyRow(
              label: 'Saldo Bebas (Di Luar Saving)',
              value: Formatters.rupiah(b.freeBalance),
              valueColor:
                  b.freeBalance >= 0 ? AppColors.income : AppColors.expense,
            ),
            if (b.savingBreakdowns.isNotEmpty) ...[
              const SizedBox(height: 14),
              const Divider(),
              const SizedBox(height: 10),
              Text(
                'Rincian Uang Saving di ${b.paymentMethod.name}:',
                style: theme.textTheme.labelLarge
                    ?.copyWith(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 8),
              ...b.savingBreakdowns.map(
                (s) => Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Row(
                        children: [
                          Icon(
                            Icons.savings_rounded,
                            size: 16,
                            color: Color(s.goal.colorHex),
                          ),
                          const SizedBox(width: 8),
                          Text(s.goal.name),
                        ],
                      ),
                      Text(
                        Formatters.rupiah(s.amount),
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
              label: Text('Lihat / Unduh Rekening Koran ${b.paymentMethod.name}'),
            ),
            const SizedBox(height: 10),
          ],
        ),
      ),
    );
  }
}

class _VeloraCircleIconBtn extends StatelessWidget {
  const _VeloraCircleIconBtn({
    required this.icon,
    required this.tooltip,
    required this.onTap,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Tooltip(
      message: tooltip,
      child: Material(
        color: isDark ? AppColors.darkSurface : Colors.white,
        shape: const CircleBorder(),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(
                color: isDark ? AppColors.darkBorder : AppColors.lightBorder,
              ),
            ),
            child: Icon(
              icon,
              size: 19,
              color: Theme.of(context).colorScheme.onSurface,
            ),
          ),
        ),
      ),
    );
  }
}

class _BentoKpiTile extends StatelessWidget {
  const _BentoKpiTile({
    required this.title,
    required this.value,
    required this.subtitle,
    required this.accentColor,
    required this.lightTint,
    required this.icon,
  });

  final String title;
  final String value;
  final String subtitle;
  final Color accentColor;
  final Color lightTint;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Container(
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
                child: Icon(icon, size: 15, color: accentColor),
              ),
              const SizedBox(width: 7),
              Expanded(
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w800,
                color: theme.colorScheme.onSurface,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
          const SizedBox(height: 3),
          Text(
            subtitle,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.labelSmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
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
