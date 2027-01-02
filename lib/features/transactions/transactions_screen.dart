import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/responsive/responsive_layout.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../core/utils/icon_catalog.dart';
import '../../core/widgets/fimo_action_menu_button.dart';
import '../../core/widgets/fimo_app_tour.dart';
import '../../core/widgets/fimo_motion_widgets.dart';
import '../../core/widgets/rooster_bank_icon.dart';
import '../../data/models/finance_models.dart';
import '../../data/repositories/finance_repository.dart';
import '../../providers/app_providers.dart';
import '../saving/saving_screen.dart';
import 'activity_detail_sheet.dart';
import 'transaction_form_sheet.dart';
import 'wallet_transfer_sheet.dart';

enum _TxKindFilter {
  all,
  earnings,
  otherIncome,
  needs,
  wants,
  saving,
  transfer,
}

class TransactionsScreen extends ConsumerStatefulWidget {
  const TransactionsScreen({super.key});

  @override
  ConsumerState<TransactionsScreen> createState() => _TransactionsScreenState();
}

class _TransactionsScreenState extends ConsumerState<TransactionsScreen>
    with SingleTickerProviderStateMixin {
  late int _viewYear;
  late int _viewMonth;
  DateTime? _selectedDate; // null = tampilkan seluruh transaksi di bulan ini
  bool _showSearch = false;
  final _searchCtrl = TextEditingController();
  late final AnimationController _entryCtrl;
  bool _entryStarted = false;
  String _searchQuery = '';
  _TxKindFilter _kindFilter = _TxKindFilter.all;
  int _expenseStackIdx = 0;
  int _incomeStackIdx = 0;
  bool _selectionMode = false;
  final Set<int> _selectedTxIds = {};
  final Set<int> _selectedSavingIds = {};
  final Set<int> _selectedTransferIds = {};
  bool _bulkDeleting = false;

  // Memoization cache data bulanan & indikator titik kalender agar tap tanggal,
  // ganti filter pil, ketik pencarian, & pilih item TIDAK scan/sort ulang seluruh histori!
  List<TransactionViewItem>? _cacheSrcIncomes;
  List<TransactionViewItem>? _cacheSrcExpenses;
  List<SavingEntryViewItem>? _cacheSrcSavings;
  List<WalletTransferViewItem>? _cacheSrcTransfers;
  int _cacheYear = -1;
  int _cacheMonth = -1;
  List<TransactionViewItem> _cachedMonthTx = const [];
  List<SavingEntryViewItem> _cachedMonthSavings = const [];
  List<WalletTransferViewItem> _cachedMonthTransfers = const [];
  Set<int> _cachedDayHasIncome = const {};
  Set<int> _cachedDayHasExpense = const {};
  Set<int> _cachedDayHasSaving = const {};
  Map<int, int> _cachedDayCounts = const {};

  // Memoization lapis kedua untuk hasil filter harian/pil/pencarian & total periode
  // agar setState UI (centang multi-select, toggle search bar, animasi) O(1) tanpa loop ulang!
  List<TransactionViewItem>? _filterSrcTx;
  List<SavingEntryViewItem>? _filterSrcSavings;
  List<WalletTransferViewItem>? _filterSrcTransfers;
  String? _filterSelectedIso;
  _TxKindFilter? _filterKind;
  String _filterNeedle = '';
  bool _filterReady = false;
  List<TransactionViewItem> _cachedVisibleTx = const [];
  List<SavingEntryViewItem> _cachedVisibleSavings = const [];
  List<WalletTransferViewItem> _cachedVisibleTransfers = const [];
  int _cachedPeriodIncome = 0;
  int _cachedPeriodOtherIncome = 0;
  int _cachedPeriodRawCashIn = 0;
  int _cachedPeriodExpense = 0;
  int _cachedPeriodNeeds = 0;
  int _cachedPeriodWants = 0;

  void _ensureFilteredCache({
    required List<TransactionViewItem> monthTx,
    required List<SavingEntryViewItem> monthSavings,
    required List<WalletTransferViewItem> monthTransfers,
    required String? selectedIso,
    required _TxKindFilter kindFilter,
    required String needle,
  }) {
    if (_filterReady &&
        identical(_filterSrcTx, monthTx) &&
        identical(_filterSrcSavings, monthSavings) &&
        identical(_filterSrcTransfers, monthTransfers) &&
        _filterSelectedIso == selectedIso &&
        _filterKind == kindFilter &&
        _filterNeedle == needle) {
      return;
    }
    _filterReady = true;
    _filterSrcTx = monthTx;
    _filterSrcSavings = monthSavings;
    _filterSrcTransfers = monthTransfers;
    _filterSelectedIso = selectedIso;
    _filterKind = kindFilter;
    _filterNeedle = needle;

    final visibleTx = <TransactionViewItem>[];

    for (final item in monthTx) {
      final tx = item.transaction;
      if (selectedIso != null && tx.date != selectedIso) continue;

      final matchesKind = switch (kindFilter) {
        _TxKindFilter.all => true,
        _TxKindFilter.earnings => tx.type == 'income' && tx.countAsIncome,
        _TxKindFilter.otherIncome => tx.type == 'income' && !tx.countAsIncome,
        _TxKindFilter.needs =>
          tx.type == 'expense' && item.category.expenseSubType == 'needs',
        _TxKindFilter.wants =>
          tx.type == 'expense' && item.category.expenseSubType == 'wants',
        _TxKindFilter.saving => false,
        _TxKindFilter.transfer => false,
      };
      if (!matchesKind) continue;
      if (needle.isNotEmpty &&
          !tx.description.toLowerCase().contains(needle) &&
          !item.category.name.toLowerCase().contains(needle)) {
        continue;
      }
      visibleTx.add(item);
    }

    final visibleSavings = <SavingEntryViewItem>[];
    final allowSavingKind = kindFilter == _TxKindFilter.all ||
        kindFilter == _TxKindFilter.saving;
    for (final s in monthSavings) {
      final entry = s.entry;
      if (selectedIso != null && entry.date != selectedIso) continue;
      if (!allowSavingKind) continue;
      if (needle.isNotEmpty &&
          !entry.description.toLowerCase().contains(needle) &&
          !s.goal.name.toLowerCase().contains(needle)) {
        continue;
      }
      visibleSavings.add(s);
    }

    final visibleTransfers = <WalletTransferViewItem>[];
    final allowTransferKind = kindFilter == _TxKindFilter.all ||
        kindFilter == _TxKindFilter.transfer ||
        kindFilter == _TxKindFilter.earnings;
    for (final tr in monthTransfers) {
      if (selectedIso != null && tr.transfer.date != selectedIso) continue;
      if (!allowTransferKind) continue;
      if (kindFilter == _TxKindFilter.earnings && !tr.countsAsIncome) {
        continue;
      }
      if (needle.isNotEmpty &&
          !tr.transfer.description.toLowerCase().contains(needle) &&
          !tr.fromMethod.name.toLowerCase().contains(needle) &&
          !tr.toMethod.name.toLowerCase().contains(needle) &&
          !(tr.incomeCategory?.name.toLowerCase().contains(needle) ??
              false)) {
        continue;
      }
      visibleTransfers.add(tr);
    }

    _cachedVisibleTx = visibleTx;
    _cachedVisibleSavings = visibleSavings;
    _cachedVisibleTransfers = visibleTransfers;
  }

  void _ensureMonthCache({
    required List<TransactionViewItem> allIncomes,
    required List<TransactionViewItem> allExpenses,
    required List<SavingEntryViewItem> allSavings,
    required List<WalletTransferViewItem> allTransfers,
  }) {
    if (identical(_cacheSrcIncomes, allIncomes) &&
        identical(_cacheSrcExpenses, allExpenses) &&
        identical(_cacheSrcSavings, allSavings) &&
        identical(_cacheSrcTransfers, allTransfers) &&
        _cacheYear == _viewYear &&
        _cacheMonth == _viewMonth) {
      return;
    }

    _cacheSrcIncomes = allIncomes;
    _cacheSrcExpenses = allExpenses;
    _cacheSrcSavings = allSavings;
    _cacheSrcTransfers = allTransfers;
    _cacheYear = _viewYear;
    _cacheMonth = _viewMonth;

    final monthPrefix =
        '${_viewYear.toString().padLeft(4, '0')}-${_viewMonth.toString().padLeft(2, '0')}-';

    final monthTx = <TransactionViewItem>[
      for (final e in allIncomes)
        if (e.transaction.date.startsWith(monthPrefix)) e,
      for (final e in allExpenses)
        if (e.transaction.date.startsWith(monthPrefix)) e,
    ]..sort((a, b) {
        final d = b.transaction.date.compareTo(a.transaction.date);
        if (d != 0) return d;
        return b.transaction.id.compareTo(a.transaction.id);
      });

    final monthSavings = <SavingEntryViewItem>[
      for (final s in allSavings)
        if (s.entry.date.startsWith(monthPrefix)) s,
    ];

    final monthTransfers = <WalletTransferViewItem>[
      for (final tr in allTransfers)
        if (tr.transfer.date.startsWith(monthPrefix)) tr,
    ];

    final dayHasIncome = <int>{};
    final dayHasExpense = <int>{};
    final dayHasSaving = <int>{};
    final dayCounts = <int, int>{};

    // Total ringkasan Smart Stack selalu menghitung 1 BULAN PENUH (tetap tampil saat geser tanggal di bulan yang sama)
    var monthIncome = 0;
    var monthOtherIncome = 0;
    var monthRawCashIn = 0;
    var monthExpense = 0;
    var monthNeeds = 0;
    var monthWants = 0;

    for (final item in monthTx) {
      final tx = item.transaction;
      if (tx.type == 'income') {
        monthRawCashIn += tx.amount;
        if (tx.countAsIncome) {
          monthIncome += tx.amount;
        } else {
          monthOtherIncome += tx.amount;
        }
      } else {
        monthExpense += tx.amount;
        if (item.category.expenseSubType == 'needs') {
          monthNeeds += tx.amount;
        } else if (item.category.expenseSubType == 'wants') {
          monthWants += tx.amount;
        }
      }
      final day = int.tryParse(tx.date.substring(8, 10));
      if (day == null) continue;
      if (tx.type == 'income') {
        dayHasIncome.add(day);
      } else {
        dayHasExpense.add(day);
      }
      dayCounts[day] = (dayCounts[day] ?? 0) + 1;
    }
    for (final s in monthSavings) {
      final entry = s.entry;
      if (entry.entryType == 'withdraw' && entry.deductsRealBalance) {
        monthExpense += entry.amount;
      }
      final day = int.tryParse(entry.date.substring(8, 10));
      if (day == null) continue;
      dayHasSaving.add(day);
      if (entry.entryType == 'withdraw' && entry.deductsRealBalance) {
        dayHasExpense.add(day);
      }
      dayCounts[day] = (dayCounts[day] ?? 0) + 1;
    }
    for (final tr in monthTransfers) {
      if (tr.countsAsIncome) {
        monthIncome += tr.transfer.amount;
      }
      final day = int.tryParse(tr.transfer.date.substring(8, 10));
      if (day == null) continue;
      dayHasSaving.add(day);
      if (tr.countsAsIncome) {
        dayHasIncome.add(day);
      }
      dayCounts[day] = (dayCounts[day] ?? 0) + 1;
    }

    _cachedMonthTx = monthTx;
    _cachedMonthSavings = monthSavings;
    _cachedMonthTransfers = monthTransfers;
    _cachedDayHasIncome = dayHasIncome;
    _cachedDayHasExpense = dayHasExpense;
    _cachedDayHasSaving = dayHasSaving;
    _cachedDayCounts = dayCounts;
    _cachedPeriodIncome = monthIncome;
    _cachedPeriodOtherIncome = monthOtherIncome;
    _cachedPeriodRawCashIn = monthRawCashIn;
    _cachedPeriodExpense = monthExpense;
    _cachedPeriodNeeds = monthNeeds;
    _cachedPeriodWants = monthWants;
  }

  void _exitSelectionMode() {
    setState(() {
      _selectionMode = false;
      _selectedTxIds.clear();
      _selectedSavingIds.clear();
      _selectedTransferIds.clear();
    });
  }

  void _toggleTxSelection(int id) {
    setState(() {
      _selectionMode = true;
      if (_selectedTxIds.contains(id)) {
        _selectedTxIds.remove(id);
      } else {
        _selectedTxIds.add(id);
      }
    });
  }

  void _toggleSavingSelection(int id) {
    setState(() {
      _selectionMode = true;
      if (_selectedSavingIds.contains(id)) {
        _selectedSavingIds.remove(id);
      } else {
        _selectedSavingIds.add(id);
      }
    });
  }

  void _toggleTransferSelection(int id) {
    setState(() {
      _selectionMode = true;
      if (_selectedTransferIds.contains(id)) {
        _selectedTransferIds.remove(id);
      } else {
        _selectedTransferIds.add(id);
      }
    });
  }

  void _toggleSelectAll(
    List<TransactionViewItem> visibleTx,
    List<SavingEntryViewItem> visibleSavings,
    List<WalletTransferViewItem> visibleTransfers,
  ) {
    final visibleTxIdSet = visibleTx.map((e) => e.transaction.id).toSet();
    final visibleSavIdSet = visibleSavings.map((e) => e.entry.id).toSet();
    final visibleTrIdSet = visibleTransfers.map((e) => e.transfer.id).toSet();
    final selectedVisibleCount =
        _selectedTxIds.intersection(visibleTxIdSet).length +
            _selectedSavingIds.intersection(visibleSavIdSet).length +
            _selectedTransferIds.intersection(visibleTrIdSet).length;
    final totalVisible =
        visibleTxIdSet.length + visibleSavIdSet.length + visibleTrIdSet.length;

    setState(() {
      _selectionMode = true;
      if (totalVisible > 0 && selectedVisibleCount == totalVisible) {
        _selectedTxIds.removeAll(visibleTxIdSet);
        _selectedSavingIds.removeAll(visibleSavIdSet);
        _selectedTransferIds.removeAll(visibleTrIdSet);
      } else {
        _selectedTxIds.addAll(visibleTxIdSet);
        _selectedSavingIds.addAll(visibleSavIdSet);
        _selectedTransferIds.addAll(visibleTrIdSet);
      }
    });
  }

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _viewYear = now.year;
    _viewMonth = now.month;
    _selectedDate = DateTime(now.year, now.month, now.day);
    _entryCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 520),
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
    _searchCtrl.dispose();
    super.dispose();
  }

  void _changeMonth(int delta) {
    final target = DateTime(_viewYear, _viewMonth + delta, 1);
    setState(() {
      _viewYear = target.year;
      _viewMonth = target.month;
      _selectedDate = null;
      _selectionMode = false;
      _selectedTxIds.clear();
      _selectedSavingIds.clear();
      _selectedTransferIds.clear();
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final s = ref.watch(appStringsProvider);
    final lowEnd = ref.watch(effectiveLowEndModeProvider);
    final incomesAsync = ref.watch(allIncomeTransactionsProvider);
    final expensesAsync = ref.watch(allExpenseTransactionsProvider);
    final savingEntriesAsync = ref.watch(allSavingEntriesProvider);
    final walletTransfersAsync = ref.watch(allWalletTransfersProvider);

    final isInitialLoading = incomesAsync.isLoading &&
        !incomesAsync.hasValue &&
        expensesAsync.isLoading &&
        !expensesAsync.hasValue &&
        savingEntriesAsync.isLoading &&
        !savingEntriesAsync.hasValue;

    _triggerCascadeOnceReady(
      ready: FimoAppEntryScope.isEntryReady(context) && !isInitialLoading,
      lowEnd: lowEnd,
    );

    final allIncomes = incomesAsync.valueOrNull ?? const <TransactionViewItem>[];
    final allExpenses =
        expensesAsync.valueOrNull ?? const <TransactionViewItem>[];
    final allSavings =
        savingEntriesAsync.valueOrNull ?? const <SavingEntryViewItem>[];
    final allTransfers =
        walletTransfersAsync.valueOrNull ?? const <WalletTransferViewItem>[];

    _ensureMonthCache(
      allIncomes: allIncomes,
      allExpenses: allExpenses,
      allSavings: allSavings,
      allTransfers: allTransfers,
    );
    final monthTx = _cachedMonthTx;
    final monthSavings = _cachedMonthSavings;
    final monthTransfers = _cachedMonthTransfers;
    final dayHasIncome = _cachedDayHasIncome;
    final dayHasExpense = _cachedDayHasExpense;
    final dayHasSaving = _cachedDayHasSaving;
    final dayCounts = _cachedDayCounts;

    // Filter daftar berdasarkan tanggal terpilih (atau semua di bulan ini) + search + filter tipe (memoized O(1))
    final selectedIso =
        _selectedDate != null ? Formatters.isoDate(_selectedDate!) : null;
    final needle = _searchQuery.trim().toLowerCase();

    _ensureFilteredCache(
      monthTx: monthTx,
      monthSavings: monthSavings,
      monthTransfers: monthTransfers,
      selectedIso: selectedIso,
      kindFilter: _kindFilter,
      needle: needle,
    );
    final visibleTx = _cachedVisibleTx;
    final visibleSavings = _cachedVisibleSavings;
    final visibleTransfers = _cachedVisibleTransfers;
    final periodIncome = _cachedPeriodIncome;
    final periodOtherIncome = _cachedPeriodOtherIncome;
    final periodRawCashIn = _cachedPeriodRawCashIn;
    final periodExpense = _cachedPeriodExpense;
    final periodNeeds = _cachedPeriodNeeds;
    final periodWants = _cachedPeriodWants;

    final activeDateForAdd = _selectedDate ?? DateTime(_viewYear, _viewMonth, 1);
    final selectedDayCount = _selectedDate != null
        ? (dayCounts[_selectedDate!.day] ?? 0)
        : (monthTx.length + monthSavings.length + monthTransfers.length);

    final isWide = ResponsiveLayout.isTabletOrLarger(context);
    final isSmall = ResponsiveLayout.isSmallPhone(context);

    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        foregroundColor: Colors.white,
        iconTheme: const IconThemeData(color: Colors.white),
        titleTextStyle: const TextStyle(
          fontFamily: 'Inter',
          fontSize: 21,
          fontWeight: FontWeight.w800,
          color: Colors.white,
          letterSpacing: -0.5,
        ),
        title: Text(
          s.tr('Aktivitas', 'Activity'),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        actions: [
          IconButton(
            visualDensity: isSmall ? VisualDensity.compact : null,
            tooltip: s.tr('Cari deskripsi', 'Search description'),
            onPressed: () {
              setState(() {
                _showSearch = !_showSearch;
                if (!_showSearch) {
                  _searchCtrl.clear();
                  _searchQuery = '';
                }
              });
            },
            icon: Icon(
              _showSearch ? Icons.close_rounded : Icons.search_rounded,
              size: isSmall ? 21 : 23,
              color: Colors.white,
            ),
          ),
          const SizedBox(width: 2),
          Padding(
            padding: EdgeInsets.only(right: isSmall ? 8 : 12),
            child: InkWell(
              borderRadius: BorderRadius.circular(24),
              onTap: () => _pickMonthYear(context),
              child: Container(
                constraints: BoxConstraints(maxWidth: isSmall ? 136 : 210),
                padding: EdgeInsets.symmetric(
                  horizontal: isSmall ? 10 : 13,
                  vertical: 7,
                ),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.20),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.35),
                  ),
                  borderRadius: BorderRadius.circular(24),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Flexible(
                      child: Text(
                        Formatters.monthYear(
                          _viewYear,
                          _viewMonth,
                          isEn: s.isEn,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.labelLarge?.copyWith(
                          fontWeight: FontWeight.w800,
                          color: Colors.white,
                        ),
                      ),
                    ),
                    const SizedBox(width: 4),
                    const Icon(
                      Icons.keyboard_arrow_down_rounded,
                      size: 18,
                      color: Colors.white,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
      floatingActionButton: Padding(
        padding: EdgeInsets.only(
          bottom: isWide
              ? 0
              : (MediaQuery.paddingOf(context).bottom -
                      MediaQuery.viewPaddingOf(context).bottom -
                      2)
                  .clamp(0.0, double.infinity),
        ),
        child: _TxMiniSpeedDialFab(
          dateSuffix: _selectedDate != null
              ? '${_selectedDate!.day} ${Formatters.monthName(_selectedDate!.month, isEn: s.isEn).substring(0, 3)}'
              : null,
          onAddIncome: () => _openForm(
            context,
            initialType: 'income',
            initialDate: activeDateForAdd,
          ),
          onAddExpense: () => _openForm(
            context,
            initialType: 'expense',
            initialDate: activeDateForAdd,
          ),
          onAddSaving: () => SavingScreen.openAddSavingEntrySheet(
            context,
            ref,
            initialDate: activeDateForAdd,
          ),
          onAddTransfer: () => _openTransferForm(
            context,
            initialDate: activeDateForAdd,
          ),
        ),
      ),
      body: isInitialLoading
          ? ActivitySkeleton(animate: !lowEnd)
          : RefreshIndicator(
        onRefresh: () async => notifyDataChanged(ref, silent: true),
        child: isWide
            ? ListView(
                cacheExtent: 650,
                padding: EdgeInsets.fromLTRB(
                  ResponsiveLayout.horizontalPadding(context),
                  6,
                  ResponsiveLayout.horizontalPadding(context),
                  96,
                ),
                children: [
                  ResponsiveSliverItem(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (_showSearch) ...[
                          _buildSearchField(),
                          const SizedBox(height: 12),
                        ],
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              flex: 5,
                              child: Column(
                                children: [
                                  RepaintBoundary(
                                    child: _buildCalendarCard(
                                      context,
                                      dayHasIncome: dayHasIncome,
                                      dayHasExpense: dayHasExpense,
                                      dayHasSaving: dayHasSaving,
                                      selectedDayCount: selectedDayCount,
                                    ),
                                  ),
                                  const SizedBox(height: 12),
                                  _buildPeriodTotalsRow(
                                    context,
                                    expense: periodExpense,
                                    needs: periodNeeds,
                                    wants: periodWants,
                                    income: periodIncome,
                                    otherIncome: periodOtherIncome,
                                    rawCashIn: periodRawCashIn,
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 16),
                            Expanded(
                              flex: 6,
                              child: _buildDayActivitySection(
                                context,
                                visibleTx: visibleTx,
                                visibleSavings: visibleSavings,
                                visibleTransfers: visibleTransfers,
                                activeDateForAdd: activeDateForAdd,
                                periodIncome: periodIncome,
                                periodExpense: periodExpense,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              )
            : _buildVirtualizedPhoneBody(
                context,
                dayHasIncome: dayHasIncome,
                dayHasExpense: dayHasExpense,
                dayHasSaving: dayHasSaving,
                selectedDayCount: selectedDayCount,
                periodExpense: periodExpense,
                periodNeeds: periodNeeds,
                periodWants: periodWants,
                periodIncome: periodIncome,
                periodOtherIncome: periodOtherIncome,
                periodRawCashIn: periodRawCashIn,
                visibleTx: visibleTx,
                visibleSavings: visibleSavings,
                visibleTransfers: visibleTransfers,
                activeDateForAdd: activeDateForAdd,
              ),
      ),
    );
  }

  Widget _buildSearchField() {
    final s = ref.watch(appStringsProvider);
    return TextField(
      controller: _searchCtrl,
      autofocus: true,
      decoration: InputDecoration(
        hintText: s.tr(
          'Cari deskripsi atau kategori...',
          'Search description or category...',
        ),
        prefixIcon: const Icon(Icons.search_rounded),
        isDense: true,
        suffixIcon: _searchQuery.isNotEmpty
            ? IconButton(
                icon: const Icon(Icons.close_rounded),
                onPressed: () {
                  _searchCtrl.clear();
                  setState(() => _searchQuery = '');
                },
              )
            : null,
      ),
      onChanged: (v) => setState(() => _searchQuery = v),
    );
  }

  Widget _buildVirtualizedPhoneBody(
    BuildContext context, {
    required Set<int> dayHasIncome,
    required Set<int> dayHasExpense,
    required Set<int> dayHasSaving,
    required int selectedDayCount,
    required int periodExpense,
    required int periodNeeds,
    required int periodWants,
    required int periodIncome,
    required int periodOtherIncome,
    required int periodRawCashIn,
    required List<TransactionViewItem> visibleTx,
    required List<SavingEntryViewItem> visibleSavings,
    required List<WalletTransferViewItem> visibleTransfers,
    required DateTime activeDateForAdd,
  }) {
    final s = ref.watch(appStringsProvider);
    final hasSearch = _showSearch;
    final headerCount = hasSearch ? 4 : 3;
    final isEmpty =
        visibleTx.isEmpty && visibleSavings.isEmpty && visibleTransfers.isEmpty;
    final totalCount = headerCount +
        (isEmpty
            ? 1
            : (visibleTx.length +
                visibleSavings.length +
                visibleTransfers.length));

    return ListView.builder(
      key: const PageStorageKey<String>('transactions_list_scroll'),
      physics: const ClampingScrollPhysics(
        parent: AlwaysScrollableScrollPhysics(),
      ),
      cacheExtent: 650,
      padding: EdgeInsets.fromLTRB(
        ResponsiveLayout.horizontalPadding(context),
        6,
        ResponsiveLayout.horizontalPadding(context),
        MediaQuery.paddingOf(context).bottom + 76,
      ),
      itemCount: totalCount,
      itemBuilder: (itemCtx, index) {
        final lowEnd = ref.read(effectiveLowEndModeProvider);
        Widget wrap(Widget child) => FimoStaggeredEntranceItem(
              controller: _entryCtrl,
              index: index,
              enabled: !lowEnd,
              child: child,
            );
        var i = index;
        if (hasSearch) {
          if (i == 0) {
            return wrap(
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: _buildSearchField(),
              ),
            );
          }
          i--;
        }
        if (i == 0) {
          return wrap(
            RepaintBoundary(
              child: _buildCalendarCard(
                itemCtx,
                dayHasIncome: dayHasIncome,
                dayHasExpense: dayHasExpense,
                dayHasSaving: dayHasSaving,
                selectedDayCount: selectedDayCount,
              ),
            ),
          );
        }
        if (i == 1) {
          return wrap(
            RepaintBoundary(
              child: Padding(
                padding: const EdgeInsets.only(top: 12),
                child: _buildPeriodTotalsRow(
                  itemCtx,
                  expense: periodExpense,
                  needs: periodNeeds,
                  wants: periodWants,
                  income: periodIncome,
                  otherIncome: periodOtherIncome,
                  rawCashIn: periodRawCashIn,
                ),
              ),
            ),
          );
        }
        if (i == 2) {
          return wrap(
            Padding(
              padding: const EdgeInsets.only(top: 16, bottom: 8),
              child: _buildDayActivityHeader(
                itemCtx,
                activeDateForAdd,
                visibleTx: visibleTx,
                visibleSavings: visibleSavings,
                visibleTransfers: visibleTransfers,
              ),
            ),
          );
        }
        final rowIdx = i - 3;
        if (isEmpty) {
          return wrap(_buildEmptyDayCard(itemCtx, activeDateForAdd));
        }
        if (rowIdx < visibleTx.length) {
          final item = visibleTx[rowIdx];
          final isSelected = _selectedTxIds.contains(item.transaction.id);
          return wrap(
            RepaintBoundary(
              child: Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: _ActivityTxTile(
                  item: item,
                  strings: s,
                  selectionMode: _selectionMode,
                  isSelected: isSelected,
                  onToggleSelect: () => _toggleTxSelection(item.transaction.id),
                  onLongPress: () => _toggleTxSelection(item.transaction.id),
                  onTap: () => showTransactionDetailSheet(itemCtx, ref, item),
                  onEdit: () => _openForm(
                    itemCtx,
                    initialType: item.transaction.type,
                    existing: item,
                  ),
                  onDelete: () => _confirmDelete(itemCtx, item),
                ),
              ),
            ),
          );
        }
        if (rowIdx < visibleTx.length + visibleTransfers.length) {
          final trItem = visibleTransfers[rowIdx - visibleTx.length];
          final isTrSelected =
              _selectedTransferIds.contains(trItem.transfer.id);
          return wrap(
            RepaintBoundary(
              child: Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: _ActivityTransferTile(
                  item: trItem,
                  strings: s,
                  selectionMode: _selectionMode,
                  isSelected: isTrSelected,
                  onToggleSelect: () =>
                      _toggleTransferSelection(trItem.transfer.id),
                  onLongPress: () =>
                      _toggleTransferSelection(trItem.transfer.id),
                  onTap: () =>
                      showWalletTransferDetailSheet(itemCtx, ref, trItem),
                  onEdit: () => _openTransferForm(itemCtx, existing: trItem),
                  onDelete: () => _confirmDeleteTransfer(itemCtx, trItem),
                ),
              ),
            ),
          );
        }
        final savItem =
            visibleSavings[rowIdx - visibleTx.length - visibleTransfers.length];
        final isSavSelected = _selectedSavingIds.contains(savItem.entry.id);
        return wrap(
          RepaintBoundary(
            child: Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: _ActivitySavingTile(
                item: savItem,
                strings: s,
                selectionMode: _selectionMode,
                isSelected: isSavSelected,
                onToggleSelect: () => _toggleSavingSelection(savItem.entry.id),
                onLongPress: () => _toggleSavingSelection(savItem.entry.id),
                onTap: () => showSavingDetailSheet(itemCtx, ref, savItem),
                onEdit: savItem.entry.entryType == 'transfer'
                    ? null
                    : () => SavingScreen.openEditSavingEntrySheet(
                          itemCtx,
                          ref,
                          existing: savItem,
                        ),
                onDelete: () => _confirmDeleteSaving(itemCtx, savItem),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildCalendarCard(
    BuildContext context, {
    required Set<int> dayHasIncome,
    required Set<int> dayHasExpense,
    required Set<int> dayHasSaving,
    required int selectedDayCount,
  }) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final s = ref.watch(appStringsProvider);
    final now = DateTime.now();

    final firstOfMonth = DateTime(_viewYear, _viewMonth, 1);
    final daysInMonth = DateTime(_viewYear, _viewMonth + 1, 0).day;
    // Monday = 1 .. Sunday = 7 -> leading empty slots = weekday - 1
    final leadingEmpty = firstOfMonth.weekday - 1;
    final totalCells = leadingEmpty + daysInMonth;
    final rows = (totalCells / 7).ceil();

    final weekdays = s.isEn
        ? const ['MON', 'TUE', 'WED', 'THU', 'FRI', 'SAT', 'SUN']
        : const ['SEN', 'SEL', 'RAB', 'KAM', 'JUM', 'SAB', 'MIN'];

    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
        child: Column(
          children: [
            // Navigasi bulan cepat di dalam kalender
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                IconButton(
                  visualDensity: VisualDensity.compact,
                  tooltip: s.tr('Bulan sebelumnya', 'Previous month'),
                  onPressed: () => _changeMonth(-1),
                  icon: const Icon(Icons.chevron_left_rounded),
                ),
                Expanded(
                  child: GestureDetector(
                    onTap: () => _pickMonthYear(context),
                    child: Text(
                      Formatters.monthYear(
                        _viewYear,
                        _viewMonth,
                        isEn: s.isEn,
                      ),
                      textAlign: TextAlign.center,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall
                          ?.copyWith(fontWeight: FontWeight.w800),
                    ),
                  ),
                ),
                IconButton(
                  visualDensity: VisualDensity.compact,
                  tooltip: s.tr('Bulan berikutnya', 'Next month'),
                  onPressed: () => _changeMonth(1),
                  icon: const Icon(Icons.chevron_right_rounded),
                ),
              ],
            ),
            const SizedBox(height: 6),

            // Weekday Headers
            Row(
              children: weekdays
                  .map(
                    (w) => Expanded(
                      child: Center(
                        child: Text(
                          w,
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                            fontWeight: FontWeight.w700,
                            fontSize: 10.5,
                            letterSpacing: 0.4,
                          ),
                        ),
                      ),
                    ),
                  )
                  .toList(),
            ),
            const SizedBox(height: 8),

            // Calendar Grid
            Column(
              children: List.generate(rows, (row) {
                return Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Row(
                    children: List.generate(7, (col) {
                      final idx = row * 7 + col;
                      final day = idx - leadingEmpty + 1;
                      if (day < 1 || day > daysInMonth) {
                        return const Expanded(child: SizedBox(height: 44));
                      }

                      final isSelected = _selectedDate != null &&
                          _selectedDate!.year == _viewYear &&
                          _selectedDate!.month == _viewMonth &&
                          _selectedDate!.day == day;
                      final isToday = now.year == _viewYear &&
                          now.month == _viewMonth &&
                          now.day == day;

                      final hasInc = dayHasIncome.contains(day);
                      final hasExp = dayHasExpense.contains(day);
                      final hasSav = dayHasSaving.contains(day);

                      final selectedBg = isDark
                          ? AppColors.primaryLight
                          : AppColors.primary;
                      final selectedFg = isDark
                          ? const Color(0xFF052019)
                          : Colors.white;

                      return Expanded(
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: () {
                            setState(() {
                              _selectedDate = DateTime(_viewYear, _viewMonth, day);
                            });
                          },
                          child: SizedBox(
                            height: 44,
                            child: Center(
                              child: AnimatedContainer(
                                duration: const Duration(milliseconds: 140),
                                width: 38,
                                height: 38,
                                decoration: BoxDecoration(
                                  color: isSelected
                                      ? selectedBg
                                      : Colors.transparent,
                                  shape: BoxShape.circle,
                                  border: !isSelected && isToday
                                      ? Border.all(
                                          color: theme.colorScheme.primary
                                              .withValues(alpha: 0.5),
                                          width: 1.4,
                                        )
                                      : null,
                                ),
                                child: Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Text(
                                      '$day',
                                      style: TextStyle(
                                        fontSize: 13.5,
                                        fontWeight: isSelected || isToday
                                            ? FontWeight.w800
                                            : FontWeight.w500,
                                        color: isSelected
                                            ? selectedFg
                                            : theme.colorScheme.onSurface,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Row(
                                      mainAxisAlignment:
                                          MainAxisAlignment.center,
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        if (hasInc)
                                          _CalendarDot(
                                            color: isSelected
                                                ? (isDark
                                                    ? const Color(0xFF15803D)
                                                    : const Color(0xFF4ADE80))
                                                : AppColors.income,
                                          ),
                                        if (hasExp)
                                          _CalendarDot(
                                            color: isSelected
                                                ? (isDark
                                                    ? const Color(0xFFBE123C)
                                                    : const Color(0xFFFB7185))
                                                : AppColors.expense,
                                          ),
                                        if (hasSav)
                                          _CalendarDot(
                                            color: isSelected
                                                ? (isDark
                                                    ? const Color(0xFF5B21B6)
                                                    : const Color(0xFFC4B5FD))
                                                : AppColors.saving,
                                          ),
                                        if (!hasInc && !hasExp && !hasSav)
                                          const SizedBox(height: 4),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                      );
                    }),
                  ),
                );
              }),
            ),
            const SizedBox(height: 8),

            // Status Bar Bawah Kalender (senada hijau emerald)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
              decoration: BoxDecoration(
                color: isDark
                    ? AppColors.darkSurfaceElevated
                    : AppColors.skyTint,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      _selectedDate != null
                          ? s.tr(
                              'Tanggal ${_selectedDate!.day} ${Formatters.monthName(_selectedDate!.month, isEn: false)} ($selectedDayCount aktivitas)',
                              '${Formatters.monthName(_selectedDate!.month, isEn: true)} ${_selectedDate!.day} ($selectedDayCount ${selectedDayCount == 1 ? 'activity' : 'activities'})',
                            )
                          : s.tr(
                              'Semua ${Formatters.monthName(_viewMonth, isEn: false)} ($selectedDayCount aktivitas)',
                              'All ${Formatters.monthName(_viewMonth, isEn: true)} ($selectedDayCount ${selectedDayCount == 1 ? 'activity' : 'activities'})',
                            ),
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: isDark
                            ? AppColors.primaryLight
                            : AppColors.primaryDeep,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  if (_selectedDate != null)
                    Flexible(
                      child: InkWell(
                        onTap: () => setState(() => _selectedDate = null),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Flexible(
                              child: Text(
                                s.tr('Tampilkan Semua', 'Show All'),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: isDark
                                      ? AppColors.primaryLight
                                      : AppColors.primary,
                                ),
                              ),
                            ),
                            const SizedBox(width: 2),
                            Icon(
                              Icons.close_rounded,
                              size: 15,
                              color: isDark
                                  ? AppColors.primaryLight
                                  : AppColors.primary,
                            ),
                          ],
                        ),
                      ),
                    )
                  else
                    Flexible(
                      child: InkWell(
                        onTap: () {
                          final now = DateTime.now();
                          setState(() {
                            _selectedDate = (now.year == _viewYear &&
                                    now.month == _viewMonth)
                                ? DateTime(now.year, now.month, now.day)
                                : DateTime(_viewYear, _viewMonth, 1);
                          });
                        },
                        child: Text(
                          s.tr('Pilih Tanggal', 'Pick Date'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: isDark
                                ? AppColors.primaryLight
                                : AppColors.primary,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPeriodTotalsRow(
    BuildContext context, {
    required int expense,
    required int needs,
    required int wants,
    required int income,
    required int otherIncome,
    required int rawCashIn,
  }) {
    final s = ref.watch(appStringsProvider);
    final needsPct = expense > 0 ? ((needs * 100) / expense).round() : 0;
    final wantsPct = expense > 0 ? ((wants * 100) / expense).round() : 0;

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final expenseStackItems = <_IosSmartStackItem>[
      _IosSmartStackItem(
        label: s.tr('Pengeluaran', 'Expenses'),
        subtitle: s.tr('Total keluar', 'Total spent'),
        amount: expense,
        icon: Icons.trending_down_rounded,
        accent: AppColors.expense,
        cardBg: isDark ? AppColors.darkSurface : Colors.white,
        cardBorder: isDark
            ? AppColors.expense.withValues(alpha: 0.34)
            : const Color(0xFFF3D5DC),
      ),
      _IosSmartStackItem(
        label: s.tr('Kebutuhan', 'Needs'),
        subtitle: expense > 0
            ? s.tr('$needsPct% dari keluar', '$needsPct% of spent')
            : s.tr('Rutin bulanan', 'Monthly essentials'),
        amount: needs,
        icon: Icons.shopping_bag_outlined,
        accent: AppColors.needs,
        cardBg: isDark ? const Color(0xFF0E2B2A) : const Color(0xFFE7F8F4),
        cardBorder: isDark
            ? AppColors.needs.withValues(alpha: 0.42)
            : const Color(0xFFB7E9DC),
      ),
      _IosSmartStackItem(
        label: s.tr('Keinginan', 'Wants'),
        subtitle: expense > 0
            ? s.tr('$wantsPct% dari keluar', '$wantsPct% of spent')
            : s.tr('Fleksibel', 'Flexible wants'),
        amount: wants,
        icon: Icons.local_mall_outlined,
        accent: AppColors.wants,
        cardBg: isDark ? const Color(0xFF2D2112) : const Color(0xFFFFF4E5),
        cardBorder: isDark
            ? AppColors.wants.withValues(alpha: 0.42)
            : const Color(0xFFF6D9B2),
      ),
    ];

    final incomeStackItems = <_IosSmartStackItem>[
      _IosSmartStackItem(
        label: s.tr('Penghasilan', 'Earnings'),
        subtitle: s.tr('Hasil kerja & usaha', 'Work & business'),
        amount: income,
        icon: Icons.trending_up_rounded,
        accent: AppColors.income,
        cardBg: isDark ? AppColors.darkSurface : Colors.white,
        cardBorder: isDark
            ? AppColors.income.withValues(alpha: 0.34)
            : const Color(0xFFCDEEE2),
      ),
      _IosSmartStackItem(
        label: s.tr('Pendapatan', 'Other In'),
        subtitle: s.tr('Insidental / non-kerja', 'Incidental cash in'),
        amount: otherIncome,
        icon: Icons.card_giftcard_rounded,
        accent: const Color(0xFF0891B2),
        cardBg: isDark ? const Color(0xFF0C2632) : const Color(0xFFE6F6FC),
        cardBorder: isDark
            ? const Color(0xFF0891B2).withValues(alpha: 0.45)
            : const Color(0xFFB8E4F3),
      ),
      _IosSmartStackItem(
        label: s.tr('Semua Masuk', 'All In'),
        subtitle: s.tr('Total uang masuk', 'Total cash in'),
        amount: rawCashIn,
        icon: Icons.account_balance_wallet_outlined,
        accent: const Color(0xFF4F46E5),
        cardBg: isDark ? const Color(0xFF191D3A) : const Color(0xFFEDF0FF),
        cardBorder: isDark
            ? const Color(0xFF6366F1).withValues(alpha: 0.42)
            : const Color(0xFFCBD2FE),
      ),
    ];

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: _IosSmartStackKpiCard(
            cardKey: const Key('activity_expense_stack_card'),
            items: expenseStackItems,
            activeIndex: _expenseStackIdx,
            onIndexChanged: (next) => _expenseStackIdx = next,
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: _IosSmartStackKpiCard(
            cardKey: const Key('activity_income_mode_toggle'),
            items: incomeStackItems,
            activeIndex: _incomeStackIdx,
            onIndexChanged: (next) => _incomeStackIdx = next,
          ),
        ),
      ],
    );
  }

  Widget _buildDayActivityHeader(
    BuildContext context,
    DateTime activeDateForAdd, {
    required List<TransactionViewItem> visibleTx,
    required List<SavingEntryViewItem> visibleSavings,
    required List<WalletTransferViewItem> visibleTransfers,
  }) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final s = ref.watch(appStringsProvider);
    final dateSubtitle = _selectedDate != null
        ? (s.isEn
            ? '${Formatters.monthName(_selectedDate!.month, isEn: true)} ${_selectedDate!.day}'
            : '${_selectedDate!.day} ${Formatters.monthName(_selectedDate!.month, isEn: false)}')
        : '${Formatters.monthName(_viewMonth, isEn: s.isEn)} $_viewYear';

    final totalVisible =
        visibleTx.length + visibleSavings.length + visibleTransfers.length;
    var selectedCount = 0;
    var selectedAmountTotal = 0;
    if (_selectionMode && totalVisible > 0) {
      for (final e in visibleTx) {
        if (_selectedTxIds.contains(e.transaction.id)) {
          selectedCount++;
          selectedAmountTotal += e.transaction.amount;
        }
      }
      for (final sItem in visibleSavings) {
        if (_selectedSavingIds.contains(sItem.entry.id)) {
          selectedCount++;
          selectedAmountTotal += sItem.entry.amount;
        }
      }
      for (final tr in visibleTransfers) {
        if (_selectedTransferIds.contains(tr.transfer.id)) {
          selectedCount++;
          selectedAmountTotal += tr.transfer.amount;
        }
      }
    }
    final allSelected = totalVisible > 0 && selectedCount == totalVisible;

    Widget buildFilterPill(_TxKindFilter kind, String label) {
      final selected = _kindFilter == kind;
      return Padding(
        padding: const EdgeInsets.only(right: 6),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () {
            if (_kindFilter != kind) {
              setState(() => _kindFilter = kind);
            }
          },
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            decoration: BoxDecoration(
              color: selected
                  ? AppColors.primary
                  : (isDark ? AppColors.darkSurface : Colors.white),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                color: selected
                    ? Colors.white.withValues(alpha: 0.35)
                    : (isDark ? AppColors.darkBorder : AppColors.lightBorder),
              ),
            ),
            child: Text(
              label,
              style: TextStyle(
                fontSize: 13,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
                color: selected ? Colors.white : theme.colorScheme.onSurface,
              ),
            ),
          ),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              buildFilterPill(_TxKindFilter.all, s.tr('Semua', 'All')),
              buildFilterPill(
                _TxKindFilter.earnings,
                s.tr('Penghasilan', 'Earnings'),
              ),
              buildFilterPill(
                _TxKindFilter.otherIncome,
                s.tr('Pendapatan', 'Other In'),
              ),
              buildFilterPill(_TxKindFilter.needs, s.tr('Kebutuhan', 'Needs')),
              buildFilterPill(_TxKindFilter.wants, s.tr('Keinginan', 'Wants')),
              buildFilterPill(
                _TxKindFilter.saving,
                s.tr('Tabungan', 'Savings'),
              ),
              buildFilterPill(
                _TxKindFilter.transfer,
                s.tr('Pindah Saldo', 'Transfer'),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        if (_selectionMode && totalVisible > 0)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            decoration: BoxDecoration(
              color: isDark ? AppColors.darkSurface : Colors.white,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(
                color: isDark ? AppColors.darkBorder : AppColors.lightBorder,
              ),
              boxShadow: AppColors.floatingCardShadow(context),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: InkWell(
                        borderRadius: BorderRadius.circular(12),
                        onTap: _bulkDeleting
                            ? null
                            : () => _toggleSelectAll(
                                  visibleTx,
                                  visibleSavings,
                                  visibleTransfers,
                                ),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 2,
                            vertical: 2,
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              SizedBox(
                                width: 24,
                                height: 24,
                                child: Checkbox(
                                  value: allSelected
                                      ? true
                                      : (selectedCount > 0 ? null : false),
                                  tristate: true,
                                  activeColor: AppColors.primary,
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  onChanged: _bulkDeleting
                                      ? null
                                      : (_) => _toggleSelectAll(
                                            visibleTx,
                                            visibleSavings,
                                            visibleTransfers,
                                          ),
                                ),
                              ),
                              const SizedBox(width: 6),
                              Flexible(
                                child: Text(
                                  allSelected
                                      ? s.tr('Batal Semua', 'Clear All')
                                      : s.tr('Pilih Semua', 'Select All'),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 5),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: isDark
                                      ? AppColors.darkSurfaceElevated
                                      : AppColors.skyTint,
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: Text(
                                  '$selectedCount/$totalVisible',
                                  style: TextStyle(
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w800,
                                    color: isDark
                                        ? AppColors.primaryLight
                                        : AppColors.primary,
                                    fontFeatures: const [
                                      FontFeature.tabularFigures(),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: AppColors.expense,
                        foregroundColor: Colors.white,
                        visualDensity: VisualDensity.compact,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 8,
                        ),
                      ),
                      onPressed: (_bulkDeleting || selectedCount == 0)
                          ? null
                          : () => _confirmBulkDelete(
                                context,
                                visibleTx,
                                visibleSavings,
                                visibleTransfers,
                              ),
                      icon: _bulkDeleting
                          ? const SizedBox(
                              width: 14,
                              height: 14,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : const Icon(Icons.delete_outline_rounded, size: 15),
                      label: Text(
                        '${s.tr('Hapus', 'Delete')} ($selectedCount)',
                        style: const TextStyle(
                          fontSize: 11.8,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    const SizedBox(width: 2),
                    IconButton(
                      tooltip: s.tr('Keluar mode pilih', 'Done selecting'),
                      visualDensity: VisualDensity.compact,
                      constraints:
                          const BoxConstraints.tightFor(width: 30, height: 30),
                      padding: EdgeInsets.zero,
                      icon: const Icon(Icons.close_rounded, size: 18),
                      onPressed: _bulkDeleting ? null : _exitSelectionMode,
                    ),
                  ],
                ),
                if (selectedCount > 0) ...[
                  const SizedBox(height: 6),
                  Container(
                    key: const Key('selection_total_amount_bar'),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.primary.withValues(
                        alpha: isDark ? 0.18 : 0.09,
                      ),
                      borderRadius: BorderRadius.circular(11),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Flexible(
                          child: Text(
                            s.tr(
                              'Total Terpilih ($selectedCount item)',
                              'Selected Total ($selectedCount items)',
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                              color: isDark
                                  ? AppColors.primaryLight
                                  : AppColors.primary,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          Formatters.rupiah(selectedAmountTotal),
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w800,
                            color: isDark
                                ? AppColors.primaryLight
                                : AppColors.primary,
                            fontFeatures: const [
                              FontFeature.tabularFigures(),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          )
        else
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      s.tr('Transaksi', 'Activity'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontSize: 15.5,
                        fontWeight: FontWeight.w800,
                        color: Colors.white,
                        height: 1.15,
                        shadows: const [
                          Shadow(
                            color: Color(0x30064E3B),
                            blurRadius: 4,
                            offset: Offset(0, 1),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      dateSubtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontSize: 12.2,
                        fontWeight: FontWeight.w600,
                        color: Colors.white.withValues(alpha: 0.90),
                        shadows: const [
                          Shadow(
                            color: Color(0x28064E3B),
                            blurRadius: 3,
                            offset: Offset(0, 1),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              if (totalVisible > 0) ...[
                InkWell(
                  borderRadius: BorderRadius.circular(20),
                  onTap: () => setState(() => _selectionMode = true),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 11,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.20),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(
                        color: Colors.white.withValues(alpha: 0.42),
                        width: 1,
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.checklist_rounded,
                          size: 15,
                          color: Colors.white,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          s.tr('Pilih', 'Select'),
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 6),
              ],
              InkWell(
                borderRadius: BorderRadius.circular(20),
                onTap: () => _openContextualAdd(context, activeDateForAdd),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 11,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.24),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.45),
                      width: 1,
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.add_rounded,
                        size: 15,
                        color: Colors.white,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        s.tr('Tambah', 'Add'),
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
      ],
    );
  }

  void _openContextualAdd(BuildContext context, DateTime activeDateForAdd) {
    switch (_kindFilter) {
      case _TxKindFilter.earnings:
        _openForm(
          context,
          initialType: 'income',
          initialDate: activeDateForAdd,
          initialCountAsIncome: true,
        );
      case _TxKindFilter.otherIncome:
        _openForm(
          context,
          initialType: 'income',
          initialDate: activeDateForAdd,
          initialCountAsIncome: false,
        );
      case _TxKindFilter.saving:
        SavingScreen.openAddSavingEntrySheet(
          context,
          ref,
          initialDate: activeDateForAdd,
        );
      case _TxKindFilter.transfer:
        _openTransferForm(
          context,
          initialDate: activeDateForAdd,
        );
      case _TxKindFilter.all:
      case _TxKindFilter.needs:
      case _TxKindFilter.wants:
        _openForm(
          context,
          initialType: 'expense',
          initialDate: activeDateForAdd,
        );
    }
  }

  Widget _buildEmptyDayCard(BuildContext context, DateTime activeDateForAdd) {
    final theme = Theme.of(context);
    final s = ref.watch(appStringsProvider);

    final (IconData emptyIcon, String emptyKindId, String emptyKindEn) =
        switch (_kindFilter) {
      _TxKindFilter.earnings => (
          Icons.trending_up_rounded,
          'catatan penghasilan',
          'earnings records',
        ),
      _TxKindFilter.otherIncome => (
          Icons.card_giftcard_rounded,
          'catatan pendapatan',
          'other income records',
        ),
      _TxKindFilter.needs => (
          Icons.shopping_bag_outlined,
          'catatan kebutuhan',
          'needs records',
        ),
      _TxKindFilter.wants => (
          Icons.local_mall_outlined,
          'catatan keinginan',
          'wants records',
        ),
      _TxKindFilter.saving => (
          Icons.account_balance_wallet_outlined,
          'catatan tabungan',
          'savings records',
        ),
      _TxKindFilter.transfer => (
          Icons.swap_horiz_rounded,
          'catatan pindah saldo',
          'transfer records',
        ),
      _TxKindFilter.all => (
          Icons.event_note_outlined,
          'catatan',
          'records',
        ),
    };

    final emptyMessage = _selectedDate != null
        ? s.tr(
            'Belum ada $emptyKindId pada ${_selectedDate!.day} ${Formatters.monthName(_selectedDate!.month, isEn: false)}',
            'No $emptyKindEn on ${Formatters.monthName(_selectedDate!.month, isEn: true)} ${_selectedDate!.day}',
          )
        : s.tr(
            'Belum ada $emptyKindId pada bulan ini',
            'No $emptyKindEn this month yet',
          );

    final List<Widget> actionButtons = switch (_kindFilter) {
      _TxKindFilter.saving => [
          FilledButton.icon(
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.saving,
              foregroundColor: Colors.white,
            ),
            onPressed: () => SavingScreen.openAddSavingEntrySheet(
              context,
              ref,
              initialDate: activeDateForAdd,
            ),
            icon: const RoosterBankIcon(size: 16, color: Colors.white),
            label: Text(s.tr('Setor Tabungan', 'Add Saving')),
          ),
        ],
      _TxKindFilter.transfer => [
          FilledButton.icon(
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFF0284C7),
              foregroundColor: Colors.white,
            ),
            onPressed: () => _openTransferForm(
              context,
              initialDate: activeDateForAdd,
            ),
            icon: const Icon(Icons.swap_horiz_rounded, size: 16),
            label: Text(s.tr('Pindah Saldo', 'Transfer Funds')),
          ),
        ],
      _TxKindFilter.earnings => [
          FilledButton.icon(
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.income,
              foregroundColor: Colors.white,
            ),
            onPressed: () => _openForm(
              context,
              initialType: 'income',
              initialDate: activeDateForAdd,
              initialCountAsIncome: true,
            ),
            icon: const Icon(Icons.arrow_downward_rounded, size: 16),
            label: Text(s.tr('Input Penghasilan', 'Add Earnings')),
          ),
        ],
      _TxKindFilter.otherIncome => [
          FilledButton.icon(
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFF0891B2),
              foregroundColor: Colors.white,
            ),
            onPressed: () => _openForm(
              context,
              initialType: 'income',
              initialDate: activeDateForAdd,
              initialCountAsIncome: false,
            ),
            icon: const Icon(Icons.arrow_downward_rounded, size: 16),
            label: Text(s.tr('Input Pendapatan', 'Add Other Income')),
          ),
        ],
      _TxKindFilter.needs || _TxKindFilter.wants => [
          FilledButton.icon(
            onPressed: () => _openForm(
              context,
              initialType: 'expense',
              initialDate: activeDateForAdd,
            ),
            icon: const Icon(Icons.arrow_upward_rounded, size: 16),
            label: Text(s.tr('Input Pengeluaran', 'Add Expense')),
          ),
        ],
      _TxKindFilter.all => [
          OutlinedButton.icon(
            onPressed: () => _openForm(
              context,
              initialType: 'income',
              initialDate: activeDateForAdd,
            ),
            icon: const Icon(
              Icons.arrow_downward_rounded,
              size: 16,
              color: AppColors.income,
            ),
            label: Text(s.tr('Input Pemasukan', 'Add Income')),
          ),
          FilledButton.icon(
            onPressed: () => _openForm(
              context,
              initialType: 'expense',
              initialDate: activeDateForAdd,
            ),
            icon: const Icon(Icons.arrow_upward_rounded, size: 16),
            label: Text(s.tr('Input Pengeluaran', 'Add Expense')),
          ),
        ],
    };

    return Card(
      key: const Key('activity_empty_state_card'),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 28),
        child: Column(
          children: [
            if (_kindFilter == _TxKindFilter.saving)
              RoosterBankIcon(
                size: 42,
                color: theme.colorScheme.outline,
              )
            else
              Icon(
                emptyIcon,
                size: 40,
                color: theme.colorScheme.outline,
              ),
            const SizedBox(height: 8),
            Text(
              emptyMessage,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              alignment: WrapAlignment.center,
              children: actionButtons,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDayActivitySection(
    BuildContext context, {
    required List<TransactionViewItem> visibleTx,
    required List<SavingEntryViewItem> visibleSavings,
    required List<WalletTransferViewItem> visibleTransfers,
    required DateTime activeDateForAdd,
    required int periodIncome,
    required int periodExpense,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildDayActivityHeader(
          context,
          activeDateForAdd,
          visibleTx: visibleTx,
          visibleSavings: visibleSavings,
          visibleTransfers: visibleTransfers,
        ),
        const SizedBox(height: 8),
        if (visibleTx.isEmpty &&
            visibleSavings.isEmpty &&
            visibleTransfers.isEmpty)
          _buildEmptyDayCard(context, activeDateForAdd)
        else ...[
          ...visibleTx.map(
            (item) => Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: _ActivityTxTile(
                item: item,
                strings: ref.watch(appStringsProvider),
                selectionMode: _selectionMode,
                isSelected: _selectedTxIds.contains(item.transaction.id),
                onToggleSelect: () => _toggleTxSelection(item.transaction.id),
                onLongPress: () => _toggleTxSelection(item.transaction.id),
                onTap: () => showTransactionDetailSheet(context, ref, item),
                onEdit: () => _openForm(
                  context,
                  initialType: item.transaction.type,
                  existing: item,
                ),
                onDelete: () => _confirmDelete(context, item),
              ),
            ),
          ),
          ...visibleTransfers.map(
            (tr) => Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: _ActivityTransferTile(
                item: tr,
                strings: ref.watch(appStringsProvider),
                selectionMode: _selectionMode,
                isSelected: _selectedTransferIds.contains(tr.transfer.id),
                onToggleSelect: () => _toggleTransferSelection(tr.transfer.id),
                onLongPress: () => _toggleTransferSelection(tr.transfer.id),
                onTap: () => showWalletTransferDetailSheet(context, ref, tr),
                onEdit: () => _openTransferForm(context, existing: tr),
                onDelete: () => _confirmDeleteTransfer(context, tr),
              ),
            ),
          ),
          ...visibleSavings.map(
            (sav) => Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: _ActivitySavingTile(
                item: sav,
                strings: ref.watch(appStringsProvider),
                selectionMode: _selectionMode,
                isSelected: _selectedSavingIds.contains(sav.entry.id),
                onToggleSelect: () => _toggleSavingSelection(sav.entry.id),
                onLongPress: () => _toggleSavingSelection(sav.entry.id),
                onDelete: () => _confirmDeleteSaving(context, sav),
              ),
            ),
          ),
        ],
      ],
    );
  }

  Future<void> _pickMonthYear(BuildContext context) async {
    final s = ref.read(appStringsProvider);
    var tempYear = _viewYear;
    var tempMonth = _viewMonth;
    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: Text(s.tr('Pilih Bulan & Tahun', 'Select Month & Year')),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  IconButton(
                    icon: const Icon(Icons.chevron_left_rounded),
                    onPressed: () => setDialogState(() => tempYear--),
                  ),
                  Text(
                    '$tempYear',
                    style: Theme.of(ctx)
                        .textTheme
                        .titleLarge
                        ?.copyWith(fontWeight: FontWeight.w800),
                  ),
                  IconButton(
                    icon: const Icon(Icons.chevron_right_rounded),
                    onPressed: () => setDialogState(() => tempYear++),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: List.generate(12, (idx) {
                  final m = idx + 1;
                  return ChoiceChip(
                    label: Text(
                      Formatters.monthName(m, isEn: s.isEn).substring(0, 3),
                    ),
                    selected: m == tempMonth,
                    onSelected: (_) => setDialogState(() => tempMonth = m),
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
                setState(() {
                  _viewYear = tempYear;
                  _viewMonth = tempMonth;
                  _selectedDate = null;
                });
                Navigator.pop(ctx);
              },
              child: Text(s.tr('Terapkan', 'Apply')),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _openForm(
    BuildContext context, {
    required String initialType,
    DateTime? initialDate,
    TransactionViewItem? existing,
    bool initialCountAsIncome = true,
  }) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => TransactionFormSheet(
        initialType: initialType,
        initialDate: initialDate,
        existingItem: existing,
        initialCountAsIncome: initialCountAsIncome,
      ),
    );
  }

  Future<void> _openTransferForm(
    BuildContext context, {
    DateTime? initialDate,
    WalletTransferViewItem? existing,
  }) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => WalletTransferSheet(
        initialDate: initialDate,
        existingItem: existing,
      ),
    );
  }

  Future<void> _confirmDeleteTransfer(
    BuildContext context,
    WalletTransferViewItem item,
  ) async {
    final s = ref.read(appStringsProvider);
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(s.tr('Hapus Pindah Saldo?', 'Delete Wallet Transfer?')),
        content: Text(
          s.tr(
            'Hapus pindah saldo ${Formatters.rupiah(item.transfer.amount)} (${item.fromMethod.name} → ${item.toMethod.name})? Saldo kedua dompet akan disesuaikan otomatis.',
            'Delete transfer of ${Formatters.rupiah(item.transfer.amount)} (${item.fromMethod.name} → ${item.toMethod.name})? Both wallet balances will adjust automatically.',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(s.tr('Batal', 'Cancel')),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.expense),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(s.tr('Hapus', 'Delete')),
          ),
        ],
      ),
    );
    if (ok == true) {
      await ref
          .read(financeRepositoryProvider)
          .deleteWalletTransfer(item.transfer.id);
      notifyDataChanged(
        ref,
        message: s.tr(
          'Riwayat pindah saldo berhasil dihapus',
          'Wallet transfer deleted',
        ),
        type: ActionFeedbackType.deleted,
      );
    }
  }

  Future<void> _confirmDelete(
    BuildContext context,
    TransactionViewItem item,
  ) async {
    final s = ref.read(appStringsProvider);
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(s.tr('Hapus Transaksi?', 'Delete Transaction?')),
        content: Text(
          s.tr(
            'Hapus "${item.transaction.description}" sebesar ${Formatters.rupiah(item.transaction.amount)}? Saldo berjalan akan otomatis disesuaikan.',
            'Delete "${item.transaction.description}" of ${Formatters.rupiah(item.transaction.amount)}? Your wallet balance will adjust automatically.',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(s.tr('Batal', 'Cancel')),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.expense),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(s.tr('Hapus', 'Delete')),
          ),
        ],
      ),
    );
    if (ok == true) {
      await ref
          .read(financeRepositoryProvider)
          .deleteTransaction(item.transaction.id);
      notifyDataChanged(
        ref,
        message: ref.read(appStringsProvider).tr(
              'Transaksi "${item.transaction.description}" berhasil dihapus',
              'Transaction "${item.transaction.description}" deleted',
            ),
        type: ActionFeedbackType.deleted,
      );
    }
  }

  Future<void> _confirmDeleteSaving(
    BuildContext context,
    SavingEntryViewItem item,
  ) async {
    final s = ref.read(appStringsProvider);
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(s.tr('Hapus Catatan Saving?', 'Delete Saving Entry?')),
        content: Text(
          s.tr(
            'Hapus "${item.entry.description}" (${item.goal.name}) sebesar ${Formatters.rupiah(item.entry.amount)}?',
            'Delete "${item.entry.description}" (${item.goal.name}) of ${Formatters.rupiah(item.entry.amount)}?',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(s.tr('Batal', 'Cancel')),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.expense),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(s.tr('Hapus', 'Delete')),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await ref
          .read(financeRepositoryProvider)
          .deleteSavingEntry(item.entry.id);
      notifyDataChanged(
        ref,
        message: s.tr(
          'Catatan tabungan berhasil dihapus',
          'Savings record deleted',
        ),
        type: ActionFeedbackType.deleted,
      );
    } on FinanceValidationException catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.message)),
        );
      }
    }
  }

  Future<void> _confirmBulkDelete(
    BuildContext context,
    List<TransactionViewItem> visibleTx,
    List<SavingEntryViewItem> visibleSavings,
    List<WalletTransferViewItem> visibleTransfers,
  ) async {
    final s = ref.read(appStringsProvider);
    final txToDelete = visibleTx
        .where((e) => _selectedTxIds.contains(e.transaction.id))
        .toList();
    final savToDelete = visibleSavings
        .where((e) => _selectedSavingIds.contains(e.entry.id))
        .toList();
    final trToDelete = visibleTransfers
        .where((e) => _selectedTransferIds.contains(e.transfer.id))
        .toList();
    final total = txToDelete.length + savToDelete.length + trToDelete.length;
    if (total == 0) return;

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(
          s.tr('Hapus $total Catatan Terpilih?', 'Delete $total Selected Items?'),
        ),
        content: Text(
          s.tr(
            '$total catatan yang dicentang akan dihapus dan saldo dompet akan disesuaikan otomatis.',
            '$total checked entries will be deleted and wallet balances will adjust automatically.',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(s.tr('Batal', 'Cancel')),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.expense),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(s.tr('Hapus ($total)', 'Delete ($total)')),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;

    setState(() => _bulkDeleting = true);
    var deletedCount = 0;
    var skippedCount = 0;
    try {
      final repo = ref.read(financeRepositoryProvider);
      for (final tx in txToDelete) {
        await repo.deleteTransaction(tx.transaction.id);
        deletedCount++;
      }
      for (final tr in trToDelete) {
        await repo.deleteWalletTransfer(tr.transfer.id);
        deletedCount++;
      }
      for (final sav in savToDelete) {
        try {
          await repo.deleteSavingEntry(sav.entry.id);
          deletedCount++;
        } on FinanceValidationException {
          skippedCount++;
        }
      }
      notifyDataChanged(
        ref,
        message: skippedCount > 0
            ? s.tr(
                '$deletedCount catatan dihapus ($skippedCount tabungan dilewati karena dana terpakai)',
                '$deletedCount deleted ($skippedCount savings skipped because funds were used)',
              )
            : s.tr(
                '$deletedCount catatan berhasil dihapus',
                '$deletedCount entries deleted',
              ),
        type: ActionFeedbackType.deleted,
      );
      if (mounted) {
        setState(() {
          _selectionMode = false;
          _selectedTxIds.clear();
          _selectedSavingIds.clear();
          _selectedTransferIds.clear();
        });
      }
    } finally {
      if (mounted) setState(() => _bulkDeleting = false);
    }
  }
}

class _CalendarDot extends StatelessWidget {
  const _CalendarDot({required this.color});
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 4.5,
      height: 4.5,
      margin: const EdgeInsets.symmetric(horizontal: 1),
      decoration: BoxDecoration(color: color, shape: BoxShape.circle),
    );
  }
}

class _ActivityTxTile extends StatelessWidget {
  const _ActivityTxTile({
    required this.item,
    required this.strings,
    required this.onTap,
    required this.onDelete,
    this.onEdit,
    this.selectionMode = false,
    this.isSelected = false,
    this.onToggleSelect,
    this.onLongPress,
  });

  final TransactionViewItem item;
  final AppStrings strings;
  final VoidCallback onTap;
  final VoidCallback? onEdit;
  final VoidCallback onDelete;
  final bool selectionMode;
  final bool isSelected;
  final VoidCallback? onToggleSelect;
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) {
    final s = strings;
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final isIncome = item.transaction.type == 'income';
    final isNonIncomeCashIn = isIncome && !item.transaction.countAsIncome;
    final catColor = Color(item.category.colorHex);

    final cardWidget = Card(
      margin: EdgeInsets.zero,
      color: isSelected
          ? (isDark ? const Color(0xFF10342C) : AppColors.skySoftCard)
          : null,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(22),
        side: BorderSide(
          color: isSelected
              ? AppColors.primary
              : (isDark ? AppColors.darkBorder : AppColors.lightBorder),
          width: isSelected ? 1.5 : 1,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: selectionMode ? onToggleSelect : onTap,
        onLongPress: selectionMode ? null : onLongPress,
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            selectionMode ? 8 : 14,
            13,
            selectionMode ? 14 : 4,
            13,
          ),
          child: Row(
            children: [
              if (selectionMode) ...[
                Checkbox(
                  value: isSelected,
                  activeColor: AppColors.primary,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(6),
                  ),
                  visualDensity: VisualDensity.compact,
                  onChanged: (_) => onToggleSelect?.call(),
                ),
                const SizedBox(width: 2),
              ],
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: catColor.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(13),
                ),
                child: IconCatalog.buildIcon(
                  item.category.iconName,
                  color: catColor,
                  size: 21,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.transaction.description,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodyLarge
                          ?.copyWith(fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(height: 4),
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          '${item.category.name} • ${item.paymentMethod.name}',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                        if (isIncome)
                          _PillTag(
                            text: isNonIncomeCashIn
                                ? s.tr('PENDAPATAN', 'OTHER IN')
                                : s.tr('PENGHASILAN', 'EARNINGS'),
                            color: isNonIncomeCashIn
                                ? const Color(0xFF0891B2)
                                : AppColors.income,
                          ),
                        if (!isIncome && item.category.expenseSubType != null)
                          _PillTag(
                            text: item.category.expenseSubType == 'needs'
                                ? s.tr('KEBUTUHAN', 'NEEDS')
                                : s.tr('KEINGINAN', 'WANTS'),
                            color: item.category.expenseSubType == 'needs'
                                ? AppColors.needs
                                : AppColors.wants,
                          ),
                        if (item.savingGoal != null)
                          _PillTag(
                            text: s.tr(
                              'Tabungan: ${item.savingGoal!.name}',
                              'Saving: ${item.savingGoal!.name}',
                            ),
                            color: AppColors.saving,
                          ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    '${isIncome ? '+' : '-'}${Formatters.rupiah(item.transaction.amount)}',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                      color: isNonIncomeCashIn
                          ? const Color(0xFF0891B2)
                          : (isIncome ? AppColors.income : AppColors.expense),
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    Formatters.dateSlashFromIso(item.transaction.date),
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
              if (!selectionMode) ...[
                const SizedBox(width: 2),
                FimoActionMenuButton(
                  tooltip: s.tr('Opsi', 'Options'),
                  editLabel: s.tr('Edit', 'Edit'),
                  deleteLabel: s.tr('Hapus', 'Delete'),
                  onEdit: onEdit ?? onTap,
                  onDelete: onDelete,
                ),
              ],
            ],
          ),
        ),
      ),
    );

    if (selectionMode) return cardWidget;

    return _SwipeActionCard(
      key: ValueKey('tx_item_${item.transaction.id}'),
      editLabel: s.tr('Edit', 'Edit'),
      deleteLabel: s.tr('Hapus', 'Delete'),
      onEdit: onEdit,
      onDelete: onDelete,
      child: cardWidget,
    );
  }
}

class _ActivitySavingTile extends StatelessWidget {
  const _ActivitySavingTile({
    required this.item,
    required this.strings,
    required this.onDelete,
    this.onTap,
    this.onEdit,
    this.selectionMode = false,
    this.isSelected = false,
    this.onToggleSelect,
    this.onLongPress,
  });
  final SavingEntryViewItem item;
  final AppStrings strings;
  final VoidCallback onDelete;
  final VoidCallback? onTap;
  final VoidCallback? onEdit;
  final bool selectionMode;
  final bool isSelected;
  final VoidCallback? onToggleSelect;
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) {
    final s = strings;
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final isWd = item.entry.entryType == 'withdraw';
    final isTransfer = item.entry.entryType == 'transfer';
    final isWdOut = isWd && item.entry.deductsRealBalance;
    final color = isTransfer
        ? const Color(0xFF0EA5E9)
        : (isWdOut
            ? AppColors.expense
            : (isWd ? AppColors.needs : AppColors.saving));
    final pmText = item.destinationPaymentMethod != null
        ? '${item.paymentMethod.name} → ${item.destinationPaymentMethod!.name}'
        : item.paymentMethod.name;

    final cardWidget = Card(
      margin: EdgeInsets.zero,
      color: isSelected
          ? (isDark ? const Color(0xFF10342C) : AppColors.skySoftCard)
          : null,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(22),
        side: BorderSide(
          color: isSelected
              ? AppColors.primary
              : (isDark ? AppColors.darkBorder : AppColors.lightBorder),
          width: isSelected ? 1.5 : 1,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: selectionMode ? onToggleSelect : onTap,
        onLongPress: selectionMode ? null : onLongPress,
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            selectionMode ? 8 : 14,
            13,
            selectionMode ? 14 : 4,
            13,
          ),
          child: Row(
            children: [
              if (selectionMode) ...[
                Checkbox(
                  value: isSelected,
                  activeColor: AppColors.primary,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(6),
                  ),
                  visualDensity: VisualDensity.compact,
                  onChanged: (_) => onToggleSelect?.call(),
                ),
                const SizedBox(width: 2),
              ],
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(13),
                ),
                child: Center(
                  child: isTransfer
                      ? Icon(Icons.swap_horiz_rounded, color: color, size: 21)
                      : (isWd
                          ? Icon(Icons.output_rounded, color: color, size: 21)
                          : RoosterBankIcon(color: color, size: 22)),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.entry.description,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodyLarge
                          ?.copyWith(fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(height: 4),
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          '${item.goal.name} • $pmText',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                        _PillTag(
                          text: isTransfer
                              ? s.tr('PINDAH TABUNGAN', 'TRANSFER')
                              : (isWdOut
                                  ? s.tr('TARIK KELUAR', 'WD OUT')
                                  : (isWd
                                      ? s.tr('KE SALDO BEBAS', 'TO FREE')
                                      : s.tr('SETOR TABUNGAN', 'DEPOSIT'))),
                          color: color,
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    '${isTransfer ? '' : (isWd ? '-' : '+')}${Formatters.rupiah(item.entry.amount)}',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                      color: color,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    Formatters.dateSlashFromIso(item.entry.date),
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
              if (!selectionMode) ...[
                const SizedBox(width: 2),
                FimoActionMenuButton(
                  tooltip: s.tr('Opsi', 'Options'),
                  editLabel: s.tr('Edit', 'Edit'),
                  deleteLabel: s.tr('Hapus', 'Delete'),
                  onEdit: onEdit,
                  onDelete: onDelete,
                ),
              ],
            ],
          ),
        ),
      ),
    );

    if (selectionMode) return cardWidget;

    return _SwipeActionCard(
      key: ValueKey('sav_item_${item.entry.id}'),
      editLabel: s.tr('Edit', 'Edit'),
      deleteLabel: s.tr('Hapus', 'Delete'),
      onEdit: onEdit,
      onDelete: onDelete,
      child: cardWidget,
    );
  }
}

class _ActivityTransferTile extends StatelessWidget {
  const _ActivityTransferTile({
    required this.item,
    required this.strings,
    required this.onTap,
    required this.onDelete,
    this.onEdit,
    this.selectionMode = false,
    this.isSelected = false,
    this.onToggleSelect,
    this.onLongPress,
  });

  final WalletTransferViewItem item;
  final AppStrings strings;
  final VoidCallback onTap;
  final VoidCallback? onEdit;
  final VoidCallback onDelete;
  final bool selectionMode;
  final bool isSelected;
  final VoidCallback? onToggleSelect;
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) {
    final s = strings;
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    const transferAccent = Color(0xFF0284C7);
    final isIncomeTransfer = item.countsAsIncome;
    final accent = isIncomeTransfer ? AppColors.income : transferAccent;

    final cardWidget = Card(
      margin: EdgeInsets.zero,
      color: isSelected
          ? (isDark ? const Color(0xFF10342C) : AppColors.skySoftCard)
          : null,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(22),
        side: BorderSide(
          color: isSelected
              ? AppColors.primary
              : (isDark ? AppColors.darkBorder : AppColors.lightBorder),
          width: isSelected ? 1.5 : 1,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: selectionMode ? onToggleSelect : onTap,
        onLongPress: selectionMode ? null : onLongPress,
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            selectionMode ? 8 : 14,
            13,
            selectionMode ? 14 : 6,
            13,
          ),
          child: Row(
            children: [
              if (selectionMode) ...[
                SizedBox(
                  width: 26,
                  height: 26,
                  child: Checkbox(
                    value: isSelected,
                    activeColor: AppColors.primary,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(6),
                    ),
                    onChanged: (_) => onToggleSelect?.call(),
                  ),
                ),
                const SizedBox(width: 6),
              ],
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: 0.14),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Icons.swap_horiz_rounded,
                  color: accent,
                  size: 21,
                ),
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.transfer.description,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 14,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Wrap(
                      spacing: 5,
                      runSpacing: 3,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        if (isIncomeTransfer)
                          _PillTag(
                            text:
                                '${s.tr('PENGHASILAN', 'EARNINGS')} • ${item.incomeCategory!.name}',
                            color: AppColors.income,
                          ),
                        _PillTag(
                          text: s.tr('PINDAH SALDO', 'TRANSFER'),
                          color: transferAccent,
                        ),
                        Text(
                          '${item.fromMethod.name} → ${item.toMethod.name}',
                          style: theme.textTheme.bodySmall?.copyWith(
                            fontSize: 11.5,
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    isIncomeTransfer
                        ? '+${Formatters.rupiah(item.transfer.amount)}'
                        : Formatters.rupiah(item.transfer.amount),
                    style: TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 13.5,
                      color: accent,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    Formatters.dateSlashFromIso(item.transfer.date),
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
              if (!selectionMode) ...[
                const SizedBox(width: 2),
                FimoActionMenuButton(
                  tooltip: s.tr('Opsi', 'Options'),
                  editLabel: s.tr('Edit', 'Edit'),
                  deleteLabel: s.tr('Hapus', 'Delete'),
                  onEdit: onEdit,
                  onDelete: onDelete,
                ),
              ],
            ],
          ),
        ),
      ),
    );

    if (selectionMode) return cardWidget;

    return _SwipeActionCard(
      key: ValueKey('dismiss_transfer_${item.transfer.id}'),
      editLabel: s.tr('Edit', 'Edit'),
      deleteLabel: s.tr('Hapus', 'Delete'),
      onEdit: onEdit,
      onDelete: onDelete,
      child: cardWidget,
    );
  }
}

/// Kartu geser mulus khusus Aktivitas:
/// Hanya kartu putihnya yang bergeser di atas latar tombol Edit (kanan) / Hapus (kiri)
/// di dalam satu `ClipRRect(22)` terpadu — 0% celah hijau di sudut melengkung!
class _SwipeActionCard extends StatefulWidget {
  const _SwipeActionCard({
    super.key,
    required this.child,
    required this.editLabel,
    required this.deleteLabel,
    required this.onDelete,
    this.onEdit,
  });

  final Widget child;
  final String editLabel;
  final String deleteLabel;
  final VoidCallback? onEdit;
  final VoidCallback onDelete;

  @override
  State<_SwipeActionCard> createState() => _SwipeActionCardState();
}

class _SwipeActionCardState extends State<_SwipeActionCard>
    with SingleTickerProviderStateMixin {
  static const double _maxExtent = 104.0;
  static const double _triggerThreshold = 62.0;

  // Alokasi AnimationController secara LAZY (hanya saat baris benar-benar digeser horizontal)
  // agar scroll ratusan kartu di daftar Aktivitas 0 overhead Ticker/Controller!
  AnimationController? _snapCtrl;
  Animation<double>? _snapAnim;
  double _offsetX = 0.0;
  bool _passedThresholdHaptic = false;

  AnimationController _ensureSnapController() {
    return _snapCtrl ??= AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 200),
    )..addListener(() {
        if (_snapAnim != null && mounted) {
          setState(() => _offsetX = _snapAnim!.value);
        }
      });
  }

  @override
  void dispose() {
    _snapCtrl?.dispose();
    super.dispose();
  }

  void _animateBackToZero() {
    if (_offsetX == 0.0) return;
    final ctrl = _ensureSnapController();
    ctrl.stop();
    _snapAnim = Tween<double>(begin: _offsetX, end: 0.0).animate(
      CurvedAnimation(parent: ctrl, curve: Curves.easeOutCubic),
    );
    ctrl.forward(from: 0.0);
  }

  void _onDragStart(DragStartDetails details) {
    _snapCtrl?.stop();
    _passedThresholdHaptic = false;
  }

  void _onDragUpdate(DragUpdateDetails details) {
    final canEdit = widget.onEdit != null;
    final minX = -_maxExtent;
    final maxX = canEdit ? _maxExtent : 0.0;
    final next = (_offsetX + details.delta.dx).clamp(minX, maxX);
    if (!_passedThresholdHaptic && next.abs() >= _triggerThreshold) {
      _passedThresholdHaptic = true;
      HapticFeedback.selectionClick();
    } else if (_passedThresholdHaptic && next.abs() < _triggerThreshold - 8) {
      _passedThresholdHaptic = false;
    }
    if (next != _offsetX) {
      setState(() => _offsetX = next);
    }
  }

  void _onDragEnd(DragEndDetails details) {
    final dx = _offsetX;
    _animateBackToZero();
    if (dx >= _triggerThreshold && widget.onEdit != null) {
      HapticFeedback.lightImpact();
      widget.onEdit!();
    } else if (dx <= -_triggerThreshold) {
      HapticFeedback.lightImpact();
      widget.onDelete();
    }
  }

  void _onDragCancel() {
    _animateBackToZero();
  }

  @override
  Widget build(BuildContext context) {
    // Saat diam (sedang scroll vertikal), hindari ClipRRect + Stack + Transform ekstra
    // agar GPU langsung memindahkan kartu tanpa extra clip layer!
    if (_offsetX == 0.0) {
      return GestureDetector(
        behavior: HitTestBehavior.opaque,
        onHorizontalDragStart: _onDragStart,
        onHorizontalDragUpdate: _onDragUpdate,
        onHorizontalDragEnd: _onDragEnd,
        onHorizontalDragCancel: _onDragCancel,
        child: widget.child,
      );
    }

    final showEditBg = _offsetX > 0.5 && widget.onEdit != null;
    final showDeleteBg = _offsetX < -0.5;

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onHorizontalDragStart: _onDragStart,
      onHorizontalDragUpdate: _onDragUpdate,
      onHorizontalDragEnd: _onDragEnd,
      onHorizontalDragCancel: _onDragCancel,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(22),
        child: Stack(
          children: [
            if (showEditBg)
              Positioned.fill(
                child: Container(
                  color: AppColors.primary,
                  alignment: Alignment.centerLeft,
                  padding: const EdgeInsets.only(left: 20),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.edit_outlined,
                        color: Colors.white,
                        size: 20,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        widget.editLabel,
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w700,
                          fontSize: 13,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            if (showDeleteBg)
              Positioned.fill(
                child: Container(
                  color: AppColors.expense,
                  alignment: Alignment.centerRight,
                  padding: const EdgeInsets.only(right: 20),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.delete_outline_rounded,
                        color: Colors.white,
                        size: 20,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        widget.deleteLabel,
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w700,
                          fontSize: 13,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            Transform.translate(
              offset: Offset(_offsetX, 0),
              child: widget.child,
            ),
          ],
        ),
      ),
    );
  }
}

class _PillTag extends StatelessWidget {
  const _PillTag({required this.text, required this.color});
  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 9.5,
          fontWeight: FontWeight.w700,
          color: color,
        ),
      ),
    );
  }
}

/// Ikon kecil mengambang (+) pada halaman Aktivitas yang saat diklik memunculkan
/// tombol ringkas: Pemasukan, Pengeluaran, & Pindah Saldo sesuai tanggal terpilih.
/// Otomatis menutup saat pengguna berpindah ke tab lain.
class _TxMiniSpeedDialFab extends ConsumerStatefulWidget {
  const _TxMiniSpeedDialFab({
    required this.dateSuffix,
    required this.onAddIncome,
    required this.onAddExpense,
    required this.onAddSaving,
    required this.onAddTransfer,
  });

  final String? dateSuffix;
  final VoidCallback onAddIncome;
  final VoidCallback onAddExpense;
  final VoidCallback onAddSaving;
  final VoidCallback onAddTransfer;

  @override
  ConsumerState<_TxMiniSpeedDialFab> createState() =>
      _TxMiniSpeedDialFabState();
}

class _TxMiniSpeedDialFabState extends ConsumerState<_TxMiniSpeedDialFab> {
  bool _expanded = false;

  Widget _pill({
    required String label,
    required IconData icon,
    Widget? iconWidget,
    required Color color,
    required VoidCallback onTap,
  }) {
    return Material(
      color: color,
      borderRadius: BorderRadius.circular(24),
      elevation: 4,
      shadowColor: color.withValues(alpha: 0.36),
      child: InkWell(
        borderRadius: BorderRadius.circular(24),
        onTap: () {
          setState(() => _expanded = false);
          onTap();
        },
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              iconWidget ?? Icon(icon, color: Colors.white, size: 18),
              const SizedBox(width: 8),
              Text(
                label,
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w700,
                  fontSize: 13,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    // Tutup otomatis menu (+) setiap kali pengguna berpindah keluar dari tab Aktivitas (index 1)
    ref.listen<int>(selectedNavIndexProvider, (prev, next) {
      if (next != 1 && _expanded && mounted) {
        setState(() => _expanded = false);
      }
    });
    FimoTourActions.expandActivityFab = () {
      if (!mounted) return;
      if (!_expanded) setState(() => _expanded = true);
      ref
          .read(appTourProvider.notifier)
          .notifyAction(FimoTourEvents.expandedActivityFab);
    };
    FimoTourActions.setActivityFabExpanded = (bool expanded) {
      if (!mounted) return;
      if (_expanded != expanded) setState(() => _expanded = expanded);
    };
    FimoTourActions.openIncomeForm = () {
      if (!mounted) return;
      if (_expanded) setState(() => _expanded = false);
      ref
          .read(appTourProvider.notifier)
          .notifyAction(FimoTourEvents.openedIncomeForm);
      widget.onAddIncome();
    };
    FimoTourActions.openExpenseForm = () {
      if (!mounted) return;
      if (_expanded) setState(() => _expanded = false);
      ref
          .read(appTourProvider.notifier)
          .notifyAction(FimoTourEvents.openedExpenseForm);
      widget.onAddExpense();
    };
    final s = ref.watch(appStringsProvider);
    final suffix = widget.dateSuffix != null ? ' (${widget.dateSuffix})' : '';
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        AnimatedSwitcher(
          duration: const Duration(milliseconds: 220),
          transitionBuilder: (child, anim) => FadeTransition(
            opacity: anim,
            child: SlideTransition(
              position: Tween<Offset>(
                begin: const Offset(0, 0.10),
                end: Offset.zero,
              ).animate(CurvedAnimation(
                parent: anim,
                curve: Curves.easeOutCubic,
              )),
              child: child,
            ),
          ),
          child: _expanded
              ? Padding(
                  key: const ValueKey('tx_fab_open'),
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      _pill(
                        label: '${s.tr('Tabungan', 'Saving')}$suffix',
                        icon: Icons.account_balance_wallet_rounded,
                        iconWidget: const RoosterBankIcon(
                          color: Colors.white,
                          size: 18,
                        ),
                        color: AppColors.saving,
                        onTap: widget.onAddSaving,
                      ),
                      const SizedBox(height: 8),
                      _pill(
                        label: '${s.tr('Pindah Saldo', 'Transfer')}$suffix',
                        icon: Icons.swap_horiz_rounded,
                        color: const Color(0xFF0284C7),
                        onTap: widget.onAddTransfer,
                      ),
                      const SizedBox(height: 8),
                      KeyedSubtree(
                        key: FimoTourKeys.activityIncomePill,
                        child: _pill(
                          label: '${s.tr('Pemasukan', 'Income')}$suffix',
                          icon: Icons.south_west_rounded,
                          color: AppColors.income,
                          onTap: () {
                            if (_expanded) setState(() => _expanded = false);
                            ref
                                .read(appTourProvider.notifier)
                                .notifyAction(FimoTourEvents.openedIncomeForm);
                            widget.onAddIncome();
                          },
                        ),
                      ),
                      const SizedBox(height: 8),
                      KeyedSubtree(
                        key: FimoTourKeys.activityExpensePill,
                        child: _pill(
                          label: '${s.tr('Pengeluaran', 'Expense')}$suffix',
                          icon: Icons.north_east_rounded,
                          color: AppColors.expense,
                          onTap: () {
                            if (_expanded) setState(() => _expanded = false);
                            ref
                                .read(appTourProvider.notifier)
                                .notifyAction(FimoTourEvents.openedExpenseForm);
                            widget.onAddExpense();
                          },
                        ),
                      ),
                    ],
                  ),
                )
              : const SizedBox.shrink(key: ValueKey('tx_fab_closed')),
        ),
        Builder(
          builder: (ctx) {
            final isDark = Theme.of(ctx).brightness == Brightness.dark;
            return KeyedSubtree(
              key: FimoTourKeys.activityFab,
              child: Material(
                color: Colors.transparent,
                shape: const CircleBorder(),
                child: InkWell(
                  key: const Key('tx_mini_fab_toggle'),
                customBorder: const CircleBorder(),
                onTap: () {
                  final next = !_expanded;
                  setState(() => _expanded = next);
                  if (next) {
                    ref
                        .read(appTourProvider.notifier)
                        .notifyAction(FimoTourEvents.expandedActivityFab);
                  }
                },
                child: Container(
                  width: 52,
                  height: 52,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: isDark ? AppColors.primaryLight : Colors.white,
                    border: Border.all(
                      color: isDark
                          ? Colors.white.withValues(alpha: 0.22)
                          : AppColors.lightBorder,
                      width: 1.5,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: isDark
                            ? Colors.black.withValues(alpha: 0.42)
                            : AppColors.primaryDeep.withValues(alpha: 0.22),
                        blurRadius: 14,
                        offset: const Offset(0, 5),
                      ),
                    ],
                  ),
                  child: AnimatedRotation(
                    duration: const Duration(milliseconds: 220),
                    turns: _expanded ? 0.125 : 0.0,
                    child: Icon(
                      Icons.add_rounded,
                      color: isDark
                          ? Theme.of(ctx).colorScheme.onPrimary
                          : AppColors.primaryDeep,
                      size: 27,
                    ),
                  ),
                ),
              ),
            ),
          );
          },
        ),
      ],
    );
  }
}

class _IosSmartStackItem {
  const _IosSmartStackItem({
    required this.label,
    required this.subtitle,
    required this.amount,
    required this.icon,
    required this.accent,
    required this.cardBg,
    required this.cardBorder,
  });

  final String label;
  final String subtitle;
  final int amount;
  final IconData icon;
  final Color accent;
  final Color cardBg;
  final Color cardBorder;
}

/// Tumpukan kartu fisik di dalam **1 frame melengkung rapi** persis iPhone Smart Stack (120Hz):
/// - **100% rapi di dalam frame (`ClipRRect(22)`)** — tidak ada bagian yang keluar/menabrak kalender!
/// - Tiap kartu di dalam tumpukan punya warna permukaan & border berbeda yang lembut.
/// - **Geser ke atas** (atau tap): kartu aktif mengecil & mundur halus di dalam frame, sementara
///   kartu berikutnya meluncur naik menimpa di atasnya dengan sudut melengkung & bayangan fisik.
/// - **Geser ke bawah**: kartu depan tersibak turun mengungkap kartu sebelumnya yang membesar
///   maju dari belakang di dalam frame yang sama.
class _IosSmartStackKpiCard extends StatefulWidget {
  const _IosSmartStackKpiCard({
    required this.cardKey,
    required this.items,
    required this.activeIndex,
    required this.onIndexChanged,
  });

  final Key cardKey;
  final List<_IosSmartStackItem> items;
  final int activeIndex;
  final ValueChanged<int> onIndexChanged;

  @override
  State<_IosSmartStackKpiCard> createState() => _IosSmartStackKpiCardState();
}

class _IosSmartStackKpiCardState extends State<_IosSmartStackKpiCard>
    with SingleTickerProviderStateMixin {
  static const double _cardHeight = 96.0;
  static const double _dragFullDistance = 92.0;
  static const double _commitThreshold = 0.24;

  /// `0.0` = diam, `0.0 -> +1.0` = geser ke atas (kartu berikutnya naik menimpa),
  /// `0.0 -> -1.0` = geser ke bawah (kartu depan tersibak turun mengungkap kartu sebelumnya).
  final ValueNotifier<double> _progressNotifier = ValueNotifier<double>(0.0);
  late final AnimationController _animCtrl;
  late int _localIndex;
  double _animFrom = 0.0;
  double _animTo = 0.0;
  int _pendingStep = 0;
  bool _isDragging = false;

  @override
  void initState() {
    super.initState();
    _localIndex = _wrapIndex(widget.activeIndex);
    _animCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 280),
    )
      ..addListener(() {
        final t = Curves.easeOutCubic.transform(_animCtrl.value);
        _progressNotifier.value = _animFrom + (_animTo - _animFrom) * t;
      })
      ..addStatusListener((status) {
        if (status == AnimationStatus.completed) {
          final step = _pendingStep;
          _pendingStep = 0;
          _progressNotifier.value = 0.0;
          if (step != 0 && mounted && widget.items.isNotEmpty) {
            final nextIdx = _wrapIndex(_localIndex + step);
            setState(() => _localIndex = nextIdx);
            widget.onIndexChanged(nextIdx);
          }
        }
      });
  }

  @override
  void didUpdateWidget(covariant _IosSmartStackKpiCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.activeIndex != widget.activeIndex) {
      _localIndex = _wrapIndex(widget.activeIndex);
    }
  }

  @override
  void dispose() {
    _animCtrl.dispose();
    _progressNotifier.dispose();
    super.dispose();
  }

  int _wrapIndex(int idx) {
    final len = widget.items.length;
    if (len == 0) return 0;
    return ((idx % len) + len) % len;
  }

  void _animateTo(double target, {int commitStep = 0}) {
    _animCtrl.stop();
    _animFrom = _progressNotifier.value;
    _animTo = target;
    _pendingStep = commitStep;
    final dist = (_animTo - _animFrom).abs().clamp(0.20, 1.0);
    _animCtrl.duration =
        Duration(milliseconds: (270 * dist).round().clamp(140, 280));
    _animCtrl.forward(from: 0.0);
  }

  void _handleTapNext() {
    if (widget.items.length <= 1 || _isDragging) return;
    if (_animCtrl.isAnimating && _pendingStep != 0) return;
    HapticFeedback.selectionClick();
    _animateTo(1.0, commitStep: 1);
  }

  void _onDragStart(DragStartDetails details) {
    if (widget.items.length <= 1) return;
    if (_animCtrl.isAnimating) {
      if (_pendingStep != 0) {
        final nextIdx = _wrapIndex(_localIndex + _pendingStep);
        _pendingStep = 0;
        setState(() => _localIndex = nextIdx);
        widget.onIndexChanged(nextIdx);
      }
      _animCtrl.stop();
      _progressNotifier.value = 0.0;
    }
    _isDragging = true;
  }

  void _onDragUpdate(DragUpdateDetails details) {
    if (!_isDragging || widget.items.length <= 1) return;
    final delta = -details.delta.dy / _dragFullDistance;
    _progressNotifier.value = (_progressNotifier.value + delta).clamp(-1.0, 1.0);
  }

  void _onDragEnd(DragEndDetails details) {
    if (!_isDragging) return;
    _isDragging = false;
    final p = _progressNotifier.value;
    final vel = details.primaryVelocity ?? 0.0;
    if (p >= _commitThreshold || vel <= -220) {
      HapticFeedback.selectionClick();
      _animateTo(1.0, commitStep: 1);
    } else if (p <= -_commitThreshold || vel >= 220) {
      HapticFeedback.selectionClick();
      _animateTo(-1.0, commitStep: -1);
    } else {
      _animateTo(0.0, commitStep: 0);
    }
  }

  void _onDragCancel() {
    if (!_isDragging) return;
    _isDragging = false;
    _animateTo(0.0, commitStep: 0);
  }

  Widget _buildCardFace(
    BuildContext context, {
    required _IosSmartStackItem item,
    required bool elevated,
  }) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Container(
      height: _cardHeight,
      decoration: BoxDecoration(
        color: item.cardBg,
        borderRadius: BorderRadius.circular(21),
        border: Border.all(
          color: item.cardBorder,
          width: 1.0,
        ),
        boxShadow: elevated
            ? [
                BoxShadow(
                  color: Colors.black.withValues(alpha: isDark ? 0.42 : 0.14),
                  blurRadius: 12,
                  offset: const Offset(0, -3),
                ),
              ]
            : null,
      ),
      padding: const EdgeInsets.fromLTRB(12, 10, 20, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Row(
            children: [
              Container(
                width: 25,
                height: 25,
                decoration: BoxDecoration(
                  color: item.accent.withValues(
                    alpha: isDark ? 0.22 : 0.15,
                  ),
                  borderRadius: BorderRadius.circular(8.5),
                  border: Border.all(
                    color: item.accent.withValues(alpha: 0.25),
                    width: 0.8,
                  ),
                ),
                child: Icon(
                  item.icon,
                  size: 14,
                  color: item.accent,
                ),
              ),
              const SizedBox(width: 7),
              Expanded(
                child: Text(
                  item.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    fontSize: 12,
                    color: theme.colorScheme.onSurfaceVariant,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Flexible(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: AnimatedCurrencyText(
                amount: item.amount,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontSize: 16.5,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.2,
                  fontFeatures: const [
                    FontFeature.tabularFigures(),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 2),
          Text(
            item.subtitle,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.labelSmall?.copyWith(
              fontSize: 10,
              fontWeight: FontWeight.w600,
              color: item.accent.withValues(
                alpha: isDark ? 0.90 : 0.86,
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final len = widget.items.length;
    final activeIdx = _wrapIndex(_localIndex);
    final currentItem = widget.items[activeIdx];
    final nextIdx = _wrapIndex(activeIdx + 1);
    final prevIdx = _wrapIndex(activeIdx - 1);

    // Pre-build & isolate tekstur GPU kartu di luar loop drag 120Hz (0 rebuild teks & 0 saveLayer Opacity!)
    final currentFlatFace = RepaintBoundary(
      child: _buildCardFace(context, item: currentItem, elevated: false),
    );
    final currentElevatedFace = RepaintBoundary(
      child: _buildCardFace(context, item: currentItem, elevated: true),
    );
    final nextElevatedFace = RepaintBoundary(
      child: _buildCardFace(context, item: widget.items[nextIdx], elevated: true),
    );
    final prevFlatFace = RepaintBoundary(
      child: _buildCardFace(context, item: widget.items[prevIdx], elevated: false),
    );
    final dimBaseColor = isDark ? Colors.black : const Color(0xFF0F172A);

    return RepaintBoundary(
      child: GestureDetector(
        key: widget.cardKey,
        behavior: HitTestBehavior.opaque,
        onTap: _handleTapNext,
        onVerticalDragStart: _onDragStart,
        onVerticalDragUpdate: _onDragUpdate,
        onVerticalDragEnd: _onDragEnd,
        onVerticalDragCancel: _onDragCancel,
        child: ValueListenableBuilder<double>(
          valueListenable: _progressNotifier,
          builder: (context, progress, _) {
            final activeDotIdx = progress >= 0.5
                ? nextIdx
                : (progress <= -0.5 ? prevIdx : activeIdx);
            final dotAccent = widget.items[activeDotIdx].accent;

            // Tentukan kartu belakang & kartu depan yang saling menumpuk di dalam 1 frame rapi
            Widget stackBody;
            if (progress > 0.001) {
              // Geser KE ATAS: kartu saat ini mengecil & meredup (tanpa saveLayer!) di dalam frame,
              // kartu berikutnya meluncur naik menimpa tepat di atasnya!
              final p = progress.clamp(0.0, 1.0);
              final backScale = 1.0 - (0.11 * p);
              final backDy = -12.0 * p;
              final backDimAlpha = (0.28 * p).clamp(0.0, 0.28);
              final frontDy = _cardHeight * (1.0 - p);

              stackBody = Stack(
                fit: StackFit.expand,
                children: [
                  Transform.translate(
                    offset: Offset(0, backDy),
                    child: Transform.scale(
                      scale: backScale,
                      alignment: Alignment.center,
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          currentFlatFace,
                          if (backDimAlpha > 0.01)
                            ColoredBox(
                              color: dimBaseColor.withValues(
                                alpha: backDimAlpha,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                  Transform.translate(
                    offset: Offset(0, frontDy),
                    child: nextElevatedFace,
                  ),
                ],
              );
            } else if (progress < -0.001) {
              // Geser KE BAWAH: kartu sebelumnya membesar maju dari belakang,
              // kartu saat ini tersibak turun keluar dari bawah frame!
              final q = (-progress).clamp(0.0, 1.0);
              final backScale = 0.89 + (0.11 * q);
              final backDy = -12.0 * (1.0 - q);
              final backDimAlpha = (0.28 * (1.0 - q)).clamp(0.0, 0.28);
              final frontDy = _cardHeight * q;

              stackBody = Stack(
                fit: StackFit.expand,
                children: [
                  Transform.translate(
                    offset: Offset(0, backDy),
                    child: Transform.scale(
                      scale: backScale,
                      alignment: Alignment.center,
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          prevFlatFace,
                          if (backDimAlpha > 0.01)
                            ColoredBox(
                              color: dimBaseColor.withValues(
                                alpha: backDimAlpha,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                  Transform.translate(
                    offset: Offset(0, frontDy),
                    child: currentElevatedFace,
                  ),
                ],
              );
            } else {
              // Posisi diam: 1 kartu penuh yang 100% rapi di dalam frame
              stackBody = currentFlatFace;
            }

            return Container(
              height: _cardHeight,
              decoration: BoxDecoration(
                color: isDark
                    ? const Color(0xFF0A1416)
                    : Colors.black.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(22),
                boxShadow: [
                  BoxShadow(
                    color: (isDark ? Colors.black : dotAccent).withValues(
                      alpha: isDark ? 0.34 : 0.11,
                    ),
                    blurRadius: 11,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(22),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    stackBody,
                    // Titik indikator vertikal tipis ala iPhone Smart Stack di tepi kanan dalam frame
                    Positioned(
                      right: 7,
                      top: 0,
                      bottom: 0,
                      child: IgnorePointer(
                        child: Center(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: List.generate(len, (i) {
                              final active = i == activeDotIdx;
                              return AnimatedContainer(
                                duration: const Duration(milliseconds: 160),
                                curve: Curves.easeOutCubic,
                                margin: const EdgeInsets.symmetric(vertical: 2),
                                width: 3.5,
                                height: active ? 10.5 : 3.5,
                                decoration: BoxDecoration(
                                  color: active
                                      ? dotAccent
                                      : theme.colorScheme.onSurfaceVariant
                                          .withValues(alpha: 0.28),
                                  borderRadius: BorderRadius.circular(99),
                                ),
                              );
                            }),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
