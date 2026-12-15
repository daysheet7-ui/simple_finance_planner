import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/responsive/responsive_layout.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../core/utils/icon_catalog.dart';
import '../../data/models/finance_models.dart';
import '../../providers/app_providers.dart';
import '../scanner/scan_receipt_screen.dart';
import 'transaction_form_sheet.dart';

enum _TxKindFilter { all, income, needs, wants }

class TransactionsScreen extends ConsumerStatefulWidget {
  const TransactionsScreen({super.key});

  @override
  ConsumerState<TransactionsScreen> createState() => _TransactionsScreenState();
}

class _TransactionsScreenState extends ConsumerState<TransactionsScreen> {
  late int _viewYear;
  late int _viewMonth;
  DateTime? _selectedDate; // null = tampilkan seluruh transaksi di bulan ini
  bool _showSearch = false;
  final _searchCtrl = TextEditingController();
  String _searchQuery = '';
  _TxKindFilter _kindFilter = _TxKindFilter.all;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _viewYear = now.year;
    _viewMonth = now.month;
    _selectedDate = DateTime(now.year, now.month, now.day);
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  void _changeMonth(int delta) {
    final target = DateTime(_viewYear, _viewMonth + delta, 1);
    setState(() {
      _viewYear = target.year;
      _viewMonth = target.month;
      _selectedDate = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final incomesAsync = ref.watch(allIncomeTransactionsProvider);
    final expensesAsync = ref.watch(allExpenseTransactionsProvider);
    final savingEntriesAsync = ref.watch(allSavingEntriesProvider);

    final allIncomes = incomesAsync.valueOrNull ?? const <TransactionViewItem>[];
    final allExpenses =
        expensesAsync.valueOrNull ?? const <TransactionViewItem>[];
    final allSavings =
        savingEntriesAsync.valueOrNull ?? const <SavingEntryViewItem>[];

    final monthPrefix =
        '${_viewYear.toString().padLeft(4, '0')}-${_viewMonth.toString().padLeft(2, '0')}-';

    // Kumpulkan transaksi pada bulan yang sedang dibuka di kalender
    final monthTx = <TransactionViewItem>[
      ...allIncomes.where((e) => e.transaction.date.startsWith(monthPrefix)),
      ...allExpenses.where((e) => e.transaction.date.startsWith(monthPrefix)),
    ]..sort((a, b) {
        final d = b.transaction.date.compareTo(a.transaction.date);
        if (d != 0) return d;
        return b.transaction.id.compareTo(a.transaction.id);
      });

    final monthSavings = allSavings
        .where((s) => s.entry.date.startsWith(monthPrefix))
        .toList();

    // Petakan indikator titik per tanggal pada kalender (income, expense, saving)
    final dayHasIncome = <int>{};
    final dayHasExpense = <int>{};
    final dayHasSaving = <int>{};
    final dayCounts = <int, int>{};

    for (final item in monthTx) {
      final day = int.tryParse(item.transaction.date.substring(8, 10));
      if (day == null) continue;
      if (item.transaction.type == 'income') {
        dayHasIncome.add(day);
      } else {
        dayHasExpense.add(day);
      }
      dayCounts[day] = (dayCounts[day] ?? 0) + 1;
    }
    for (final s in monthSavings) {
      final day = int.tryParse(s.entry.date.substring(8, 10));
      if (day == null) continue;
      dayHasSaving.add(day);
      if (s.entry.entryType == 'withdraw' && s.entry.deductsRealBalance) {
        dayHasExpense.add(day);
      }
      dayCounts[day] = (dayCounts[day] ?? 0) + 1;
    }

    // Filter daftar berdasarkan tanggal terpilih (atau semua di bulan ini) + search + filter tipe
    final selectedIso =
        _selectedDate != null ? Formatters.isoDate(_selectedDate!) : null;
    final needle = _searchQuery.trim().toLowerCase();

    final visibleTx = monthTx.where((item) {
      if (selectedIso != null && item.transaction.date != selectedIso) {
        return false;
      }
      if (needle.isNotEmpty &&
          !item.transaction.description.toLowerCase().contains(needle) &&
          !item.category.name.toLowerCase().contains(needle)) {
        return false;
      }
      switch (_kindFilter) {
        case _TxKindFilter.all:
          return true;
        case _TxKindFilter.income:
          return item.transaction.type == 'income';
        case _TxKindFilter.needs:
          return item.transaction.type == 'expense' &&
              item.category.expenseSubType == 'needs';
        case _TxKindFilter.wants:
          return item.transaction.type == 'expense' &&
              item.category.expenseSubType == 'wants';
      }
    }).toList();

    final visibleSavings = monthSavings.where((s) {
      if (_kindFilter != _TxKindFilter.all) return false;
      if (selectedIso != null && s.entry.date != selectedIso) return false;
      if (needle.isNotEmpty &&
          !s.entry.description.toLowerCase().contains(needle) &&
          !s.goal.name.toLowerCase().contains(needle)) {
        return false;
      }
      return true;
    }).toList();

    // Hitung total pemasukan & pengeluaran untuk tanggal terpilih (atau bulan ini)
    var periodIncome = 0;
    var periodExpense = 0;
    for (final item in monthTx) {
      if (selectedIso != null && item.transaction.date != selectedIso) continue;
      if (item.transaction.type == 'income') {
        periodIncome += item.transaction.amount;
      } else {
        periodExpense += item.transaction.amount;
      }
    }
    for (final s in monthSavings) {
      if (selectedIso != null && s.entry.date != selectedIso) continue;
      if (s.entry.entryType == 'withdraw' && s.entry.deductsRealBalance) {
        periodExpense += s.entry.amount;
      }
    }

    final activeDateForAdd = _selectedDate ?? DateTime(_viewYear, _viewMonth, 1);
    final selectedDayCount = _selectedDate != null
        ? (dayCounts[_selectedDate!.day] ?? 0)
        : (monthTx.length + monthSavings.length);

    final isWide = ResponsiveLayout.isTabletOrLarger(context);
    final isSmall = ResponsiveLayout.isSmallPhone(context);

    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Aktivitas',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        actions: [
          IconButton(
            visualDensity: isSmall ? VisualDensity.compact : null,
            tooltip: 'Cari deskripsi',
            onPressed: () {
              setState(() {
                _showSearch = !_showSearch;
                if (!_showSearch) {
                  _searchCtrl.clear();
                  _searchQuery = '';
                }
              });
            },
            icon: Container(
              width: isSmall ? 34 : 38,
              height: isSmall ? 34 : 38,
              decoration: BoxDecoration(
                color: theme.colorScheme.surface,
                shape: BoxShape.circle,
                border: Border.all(color: theme.dividerColor),
              ),
              child: Icon(
                _showSearch ? Icons.close_rounded : Icons.search_rounded,
                size: isSmall ? 17 : 19,
                color: theme.colorScheme.onSurface,
              ),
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
                  gradient: AppColors.brandGradient(context),
                  borderRadius: BorderRadius.circular(24),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Flexible(
                      child: Text(
                        Formatters.monthYear(_viewYear, _viewMonth),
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
          bottom: isWide ? 0 : MediaQuery.paddingOf(context).bottom + 94,
        ),
        child: _TxMiniSpeedDialFab(
          dateSuffix: _selectedDate != null
              ? '${_selectedDate!.day} ${Formatters.monthName(_selectedDate!.month).substring(0, 3)}'
              : null,
          onScanReceipt: () => Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => const ScanReceiptScreen(),
            ),
          ),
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
        ),
      ),
      body: RefreshIndicator(
        onRefresh: () async => notifyDataChanged(ref),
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
                                    income: periodIncome,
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
                periodIncome: periodIncome,
                visibleTx: visibleTx,
                visibleSavings: visibleSavings,
                activeDateForAdd: activeDateForAdd,
              ),
      ),
    );
  }

  Widget _buildSearchField() {
    return TextField(
      controller: _searchCtrl,
      autofocus: true,
      decoration: InputDecoration(
        hintText: 'Cari deskripsi atau kategori...',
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
    required int periodIncome,
    required List<TransactionViewItem> visibleTx,
    required List<SavingEntryViewItem> visibleSavings,
    required DateTime activeDateForAdd,
  }) {
    final hasSearch = _showSearch;
    final headerCount = hasSearch ? 4 : 3;
    final isEmpty = visibleTx.isEmpty && visibleSavings.isEmpty;
    final totalCount = headerCount +
        (isEmpty ? 1 : (visibleTx.length + visibleSavings.length));

    return ListView.builder(
      physics: const AlwaysScrollableScrollPhysics(),
      cacheExtent: 650,
      padding: EdgeInsets.fromLTRB(
        ResponsiveLayout.horizontalPadding(context),
        6,
        ResponsiveLayout.horizontalPadding(context),
        MediaQuery.paddingOf(context).bottom + 175,
      ),
      itemCount: totalCount,
      itemBuilder: (ctx, index) {
        var i = index;
        if (hasSearch) {
          if (i == 0) {
            return Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: _buildSearchField(),
            );
          }
          i--;
        }
        if (i == 0) {
          return RepaintBoundary(
            child: _buildCalendarCard(
              ctx,
              dayHasIncome: dayHasIncome,
              dayHasExpense: dayHasExpense,
              dayHasSaving: dayHasSaving,
              selectedDayCount: selectedDayCount,
            ),
          );
        }
        if (i == 1) {
          return Padding(
            padding: const EdgeInsets.only(top: 12),
            child: _buildPeriodTotalsRow(
              ctx,
              expense: periodExpense,
              income: periodIncome,
            ),
          );
        }
        if (i == 2) {
          return Padding(
            padding: const EdgeInsets.only(top: 16, bottom: 8),
            child: _buildDayActivityHeader(ctx, activeDateForAdd),
          );
        }
        final rowIdx = i - 3;
        if (isEmpty) {
          return _buildEmptyDayCard(ctx, activeDateForAdd);
        }
        if (rowIdx < visibleTx.length) {
          final item = visibleTx[rowIdx];
          return Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: _ActivityTxTile(
              item: item,
              onTap: () => _openForm(
                ctx,
                initialType: item.transaction.type,
                existing: item,
              ),
              onDelete: () => _confirmDelete(ctx, item),
            ),
          );
        }
        final savItem = visibleSavings[rowIdx - visibleTx.length];
        return Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: _ActivitySavingTile(item: savItem),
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
    final now = DateTime.now();

    final firstOfMonth = DateTime(_viewYear, _viewMonth, 1);
    final daysInMonth = DateTime(_viewYear, _viewMonth + 1, 0).day;
    // Monday = 1 .. Sunday = 7 -> leading empty slots = weekday - 1
    final leadingEmpty = firstOfMonth.weekday - 1;
    final totalCells = leadingEmpty + daysInMonth;
    final rows = (totalCells / 7).ceil();

    const weekdays = ['SEN', 'SEL', 'RAB', 'KAM', 'JUM', 'SAB', 'MIN'];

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
                  tooltip: 'Bulan sebelumnya',
                  onPressed: () => _changeMonth(-1),
                  icon: const Icon(Icons.chevron_left_rounded),
                ),
                Expanded(
                  child: GestureDetector(
                    onTap: () => _pickMonthYear(context),
                    child: Text(
                      Formatters.monthYear(_viewYear, _viewMonth),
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
                  tooltip: 'Bulan berikutnya',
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
                          ? const Color(0xFF93C5FD)
                          : const Color(0xFF14171F);
                      final selectedFg = isDark
                          ? const Color(0xFF0D0F14)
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

            // Status Bar Bawah Kalender (persis referensi: Tanggal X (N transaksi) | Tampilkan Semua x)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
              decoration: BoxDecoration(
                color: isDark
                    ? const Color(0xFF1C2742)
                    : const Color(0xFFEFF3FB),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      _selectedDate != null
                          ? 'Tanggal ${_selectedDate!.day} ${Formatters.monthName(_selectedDate!.month)} ($selectedDayCount aktivitas)'
                          : 'Semua ${Formatters.monthName(_viewMonth)} ($selectedDayCount aktivitas)',
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: isDark
                            ? const Color(0xFF93C5FD)
                            : const Color(0xFF1D4ED8),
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
                                'Tampilkan Semua',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: isDark
                                      ? const Color(0xFFBFDBFE)
                                      : const Color(0xFF1D4ED8),
                                ),
                              ),
                            ),
                            const SizedBox(width: 2),
                            Icon(
                              Icons.close_rounded,
                              size: 15,
                              color: isDark
                                  ? const Color(0xFFBFDBFE)
                                  : const Color(0xFF1D4ED8),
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
                          'Pilih Tanggal',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: isDark
                                ? const Color(0xFFBFDBFE)
                                : const Color(0xFF1D4ED8),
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
    required int income,
  }) {
    final theme = Theme.of(context);
    return Row(
      children: [
        Expanded(
          child: Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 26,
                        height: 26,
                        decoration: BoxDecoration(
                          color: AppColors.expense.withValues(alpha: 0.14),
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(
                          Icons.trending_down_rounded,
                          size: 15,
                          color: AppColors.expense,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Pengeluaran',
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                            fontWeight: FontWeight.w600,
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
                      Formatters.rupiah(expense),
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w800,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 26,
                        height: 26,
                        decoration: BoxDecoration(
                          color: AppColors.income.withValues(alpha: 0.14),
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(
                          Icons.trending_up_rounded,
                          size: 15,
                          color: AppColors.income,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Pemasukan',
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                            fontWeight: FontWeight.w600,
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
                      Formatters.rupiah(income),
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w800,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildDayActivityHeader(
    BuildContext context,
    DateTime activeDateForAdd,
  ) {
    final theme = Theme.of(context);
    final headerTitle = _selectedDate != null
        ? 'Transaksi ${_selectedDate!.day} ${Formatters.monthName(_selectedDate!.month)}'
        : 'Transaksi ${Formatters.monthName(_viewMonth)} $_viewYear';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              ChoiceChip(
                label: const Text('Semua'),
                selected: _kindFilter == _TxKindFilter.all,
                onSelected: (_) =>
                    setState(() => _kindFilter = _TxKindFilter.all),
              ),
              const SizedBox(width: 6),
              ChoiceChip(
                label: const Text('Income'),
                selected: _kindFilter == _TxKindFilter.income,
                onSelected: (_) =>
                    setState(() => _kindFilter = _TxKindFilter.income),
              ),
              const SizedBox(width: 6),
              ChoiceChip(
                label: const Text('Needs'),
                selected: _kindFilter == _TxKindFilter.needs,
                onSelected: (_) =>
                    setState(() => _kindFilter = _TxKindFilter.needs),
              ),
              const SizedBox(width: 6),
              ChoiceChip(
                label: const Text('Wants'),
                selected: _kindFilter == _TxKindFilter.wants,
                onSelected: (_) =>
                    setState(() => _kindFilter = _TxKindFilter.wants),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Expanded(
              child: Text(
                headerTitle,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
            const SizedBox(width: 8),
            TextButton.icon(
              style: TextButton.styleFrom(
                visualDensity: VisualDensity.compact,
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              ),
              onPressed: () => _openForm(
                context,
                initialType: 'expense',
                initialDate: activeDateForAdd,
              ),
              icon: const Icon(Icons.add_rounded, size: 16),
              label: Text(
                ResponsiveLayout.isSmallPhone(context)
                    ? 'Tambah'
                    : 'Tambah di Tgl Ini',
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildEmptyDayCard(BuildContext context, DateTime activeDateForAdd) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 28),
        child: Column(
          children: [
            Icon(
              Icons.event_note_outlined,
              size: 40,
              color: theme.colorScheme.outline,
            ),
            const SizedBox(height: 8),
            Text(
              _selectedDate != null
                  ? 'Belum ada catatan pada ${_selectedDate!.day} ${Formatters.monthName(_selectedDate!.month)}'
                  : 'Belum ada catatan pada bulan ini',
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
              children: [
                OutlinedButton.icon(
                  onPressed: () => _openForm(
                    context,
                    initialType: 'income',
                    initialDate: activeDateForAdd,
                  ),
                  icon: const Icon(Icons.arrow_downward_rounded,
                      size: 16, color: AppColors.income),
                  label: const Text('Input Income'),
                ),
                FilledButton.icon(
                  onPressed: () => _openForm(
                    context,
                    initialType: 'expense',
                    initialDate: activeDateForAdd,
                  ),
                  icon: const Icon(Icons.arrow_upward_rounded, size: 16),
                  label: const Text('Input Expenses'),
                ),
              ],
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
    required DateTime activeDateForAdd,
    required int periodIncome,
    required int periodExpense,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildDayActivityHeader(context, activeDateForAdd),
        const SizedBox(height: 8),
        if (visibleTx.isEmpty && visibleSavings.isEmpty)
          _buildEmptyDayCard(context, activeDateForAdd)
        else ...[
          ...visibleTx.map(
            (item) => Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: _ActivityTxTile(
                item: item,
                onTap: () => _openForm(
                  context,
                  initialType: item.transaction.type,
                  existing: item,
                ),
                onDelete: () => _confirmDelete(context, item),
              ),
            ),
          ),
          ...visibleSavings.map(
            (s) => Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: _ActivitySavingTile(item: s),
            ),
          ),
        ],
      ],
    );
  }

  Future<void> _pickMonthYear(BuildContext context) async {
    var tempYear = _viewYear;
    var tempMonth = _viewMonth;
    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('Pilih Bulan & Tahun'),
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
                    label: Text(Formatters.monthName(m).substring(0, 3)),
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
              child: const Text('Batal'),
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
              child: const Text('Terapkan'),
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
  }) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => TransactionFormSheet(
        initialType: initialType,
        initialDate: initialDate,
        existingItem: existing,
      ),
    );
  }

  Future<void> _confirmDelete(
    BuildContext context,
    TransactionViewItem item,
  ) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Hapus Transaksi?'),
        content: Text(
          'Hapus "${item.transaction.description}" sebesar ${Formatters.rupiah(item.transaction.amount)}? Saldo berjalan akan otomatis disesuaikan.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Batal'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.expense),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Hapus'),
          ),
        ],
      ),
    );
    if (ok == true) {
      await ref
          .read(financeRepositoryProvider)
          .deleteTransaction(item.transaction.id);
      notifyDataChanged(ref);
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
    required this.onTap,
    required this.onDelete,
  });

  final TransactionViewItem item;
  final VoidCallback onTap;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isIncome = item.transaction.type == 'income';
    final catColor = Color(item.category.colorHex);

    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
          child: Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: catColor.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(13),
                ),
                child: Icon(
                  IconCatalog.fromName(item.category.iconName),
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
                        if (!isIncome && item.category.expenseSubType != null)
                          _PillTag(
                            text: item.category.expenseSubType!.toUpperCase(),
                            color: item.category.expenseSubType == 'needs'
                                ? AppColors.needs
                                : AppColors.wants,
                          ),
                        if (item.savingGoal != null)
                          _PillTag(
                            text: 'Saving: ${item.savingGoal!.name}',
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
                      color: isIncome ? AppColors.income : AppColors.expense,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                  const SizedBox(height: 3),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        item.transaction.date,
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(width: 6),
                      InkWell(
                        onTap: onDelete,
                        child: Icon(
                          Icons.delete_outline_rounded,
                          size: 16,
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ActivitySavingTile extends StatelessWidget {
  const _ActivitySavingTile({required this.item});
  final SavingEntryViewItem item;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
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

    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
        child: Row(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(13),
              ),
              child: Icon(
                isTransfer
                    ? Icons.swap_horiz_rounded
                    : (isWd ? Icons.output_rounded : Icons.savings_rounded),
                color: color,
                size: 21,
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
                            ? 'PINDAH SAVING'
                            : (isWdOut
                                ? 'WD KELUAR'
                                : (isWd ? 'KE SALDO BEBAS' : 'SETOR SAVING')),
                        color: color,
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
                  '${isTransfer ? '' : (isWd ? '-' : '+')}${Formatters.rupiah(item.entry.amount)}',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                    color: color,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  item.entry.date,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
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
/// 2 tombol ringkas: Pemasukan & Pengeluaran sesuai tanggal terpilih.
class _TxMiniSpeedDialFab extends StatefulWidget {
  const _TxMiniSpeedDialFab({
    required this.dateSuffix,
    required this.onScanReceipt,
    required this.onAddIncome,
    required this.onAddExpense,
  });

  final String? dateSuffix;
  final VoidCallback onScanReceipt;
  final VoidCallback onAddIncome;
  final VoidCallback onAddExpense;

  @override
  State<_TxMiniSpeedDialFab> createState() => _TxMiniSpeedDialFabState();
}

class _TxMiniSpeedDialFabState extends State<_TxMiniSpeedDialFab> {
  bool _expanded = false;

  Widget _pill({
    required String label,
    required IconData icon,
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
              Icon(icon, color: Colors.white, size: 18),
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
                begin: const Offset(0, 0.25),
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
                        label: 'Scan Struk',
                        icon: Icons.document_scanner_rounded,
                        color: AppColors.primary,
                        onTap: widget.onScanReceipt,
                      ),
                      const SizedBox(height: 8),
                      _pill(
                        label: 'Pemasukan$suffix',
                        icon: Icons.south_west_rounded,
                        color: AppColors.income,
                        onTap: widget.onAddIncome,
                      ),
                      const SizedBox(height: 8),
                      _pill(
                        label: 'Pengeluaran$suffix',
                        icon: Icons.north_east_rounded,
                        color: AppColors.expense,
                        onTap: widget.onAddExpense,
                      ),
                    ],
                  ),
                )
              : const SizedBox.shrink(key: ValueKey('tx_fab_closed')),
        ),
        Material(
          color: Colors.transparent,
          shape: const CircleBorder(),
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: () => setState(() => _expanded = !_expanded),
            child: Container(
              width: 50,
              height: 50,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: AppColors.brandGradient(context),
                boxShadow: AppColors.brandGlowShadow(context),
              ),
              child: AnimatedRotation(
                duration: const Duration(milliseconds: 220),
                turns: _expanded ? 0.125 : 0.0,
                child: const Icon(
                  Icons.add_rounded,
                  color: Colors.white,
                  size: 26,
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
