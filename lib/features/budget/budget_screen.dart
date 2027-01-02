import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/config/app_plan.dart';
import '../../core/platform/ios_ui.dart';
import '../../core/responsive/responsive_layout.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../core/utils/icon_catalog.dart';
import '../../core/widgets/fimo_app_tour.dart';
import '../../core/widgets/fimo_dropdown_field.dart';
import '../../core/widgets/fimo_motion_widgets.dart';
import '../../core/widgets/keyboard_inset_padding.dart';
import '../../core/widgets/pro_upgrade_sheet.dart';
import '../../core/widgets/rooster_bank_icon.dart';
import '../../core/widgets/unsaved_changes_guard.dart';
import '../../data/models/finance_models.dart';
import '../../providers/app_providers.dart';

class BudgetScreen extends ConsumerStatefulWidget {
  const BudgetScreen({super.key});

  @override
  ConsumerState<BudgetScreen> createState() => _BudgetScreenState();
}

class _BudgetScreenState extends ConsumerState<BudgetScreen>
    with SingleTickerProviderStateMixin {
  // ValueNotifier agar perubahan visibilitas pil bulan saat scroll HANYA me-rebuild
  // tombol pil di AppBar (0 rebuild daftar kartu Anggaran -> scroll mulus tanpa patah!)
  final ValueNotifier<bool> _showHeaderMonthPill = ValueNotifier<bool>(false);
  late final AnimationController _entryCtrl;
  bool _entryStarted = false;
  BudgetPeriodSummary? _cachedSummary;

  @override
  void initState() {
    super.initState();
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
    _showHeaderMonthPill.dispose();
    super.dispose();
  }

  bool _onScrollNotification(ScrollNotification notification) {
    if (notification.metrics.axis != Axis.vertical) return false;
    final shouldShow = notification.metrics.pixels > 52;
    if (shouldShow != _showHeaderMonthPill.value) {
      _showHeaderMonthPill.value = shouldShow;
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final period = ref.watch(budgetPeriodSelectionProvider);
    final budgetAsync = ref.watch(budgetSummaryProvider);
    final s = ref.watch(appStringsProvider);
    final theme = Theme.of(context);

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
        title: Text(s.tr('Anggaran', 'Budgeting')),
        actions: [
          Padding(
            padding: EdgeInsets.only(right: isSmall ? 10 : 14),
            child: ValueListenableBuilder<bool>(
              valueListenable: _showHeaderMonthPill,
              builder: (context, showPill, pillChild) {
                return IgnorePointer(
                  ignoring: !showPill,
                  child: AnimatedOpacity(
                    duration: const Duration(milliseconds: 180),
                    curve: Curves.easeOutCubic,
                    opacity: showPill ? 1.0 : 0.0,
                    child: AnimatedSlide(
                      duration: const Duration(milliseconds: 180),
                      curve: Curves.easeOutCubic,
                      offset: showPill ? Offset.zero : const Offset(0.16, 0),
                      child: pillChild,
                    ),
                  ),
                );
              },
              child: InkWell(
                key: const Key('budget_appbar_month_pill'),
                borderRadius: BorderRadius.circular(24),
                onTap: () => _pickMonthYear(context, ref, period),
                child: Container(
                  constraints: BoxConstraints(
                    maxWidth: isSmall ? 142 : 210,
                  ),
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
                            period.year,
                            period.month,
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
          ),
        ],
      ),
      body: NotificationListener<ScrollNotification>(
        onNotification: _onScrollNotification,
        child: RefreshIndicator(
          onRefresh: () async => notifyDataChanged(ref, silent: true),
          child: _buildVirtualizedBudgetList(
            context,
            ref,
            theme: theme,
            period: period,
            budgetAsync: budgetAsync,
          ),
        ),
      ),
    );
  }

  Widget _buildVirtualizedBudgetList(
    BuildContext context,
    WidgetRef ref, {
    required ThemeData theme,
    required BudgetPeriodSelection period,
    required AsyncValue<BudgetPeriodSummary> budgetAsync,
  }) {
    final latestSummary = budgetAsync.valueOrNull;
    if (latestSummary != null) _cachedSummary = latestSummary;
    final effectiveSummary = latestSummary ?? _cachedSummary;
    final s = ref.watch(appStringsProvider);
    final lowEnd = ref.watch(effectiveLowEndModeProvider);
    final isEntryReady = FimoAppEntryScope.isEntryReady(context);

    // Saat data awal belum siap, tampilkan 1 halaman Skeleton Anggaran utuh (termasuk bar bulan)
    // tanpa mencampur kartu bulan asli dengan skeleton di bawahnya.
    if (effectiveSummary == null && !budgetAsync.hasError) {
      return ListView(
        physics: const NeverScrollableScrollPhysics(),
        padding: EdgeInsets.fromLTRB(
          ResponsiveLayout.horizontalPadding(context),
          8,
          ResponsiveLayout.horizontalPadding(context),
          MediaQuery.paddingOf(context).bottom + 20,
        ),
        children: [
          ResponsiveSliverItem(
            child: BudgetSkeleton(
              animate: !lowEnd && isEntryReady,
              includeMonthBar: true,
            ),
          ),
        ],
      );
    }

    _triggerCascadeOnceReady(
      ready: isEntryReady && effectiveSummary != null,
      lowEnd: lowEnd,
    );

    final items = <Widget Function(BuildContext)>[
      (ctx) => RepaintBoundary(
            child: Card(
              child: Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                child: Row(
                  children: [
                    IconButton(
                      tooltip: s.tr('Bulan Sebelumnya', 'Previous Month'),
                      icon: const Icon(Icons.chevron_left_rounded),
                      onPressed: () {
                        final prev = DateTime(period.year, period.month - 1);
                        ref.read(budgetPeriodSelectionProvider.notifier).state =
                            period.copyWith(
                          periodType: 'monthly',
                          year: prev.year,
                          month: prev.month,
                        );
                      },
                    ),
                    Expanded(
                      child: InkWell(
                        borderRadius: BorderRadius.circular(10),
                        onTap: () => _pickMonthYear(ctx, ref, period),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                              vertical: 10, horizontal: 12),
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            border: Border.all(color: theme.dividerColor),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(
                                Icons.calendar_month_rounded,
                                size: 16,
                              ),
                              const SizedBox(width: 8),
                              Flexible(
                                child: Text(
                                  Formatters.monthYear(
                                    period.year,
                                    period.month,
                                    isEn: s.isEn,
                                  ),
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.titleSmall?.copyWith(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: s.tr('Bulan Berikutnya', 'Next Month'),
                      icon: const Icon(Icons.chevron_right_rounded),
                      onPressed: () {
                        final next = DateTime(period.year, period.month + 1);
                        ref.read(budgetPeriodSelectionProvider.notifier).state =
                            period.copyWith(
                          periodType: 'monthly',
                          year: next.year,
                          month: next.month,
                        );
                      },
                    ),
                  ],
                ),
              ),
            ),
          ),
      if (effectiveSummary != null)
        ..._buildBudgetItems(ref, effectiveSummary)
      else if (budgetAsync.hasError)
        (_) => Padding(
              padding: const EdgeInsets.only(top: 14),
              child: Text('Error: ${budgetAsync.error}'),
            )
      else
        (_) => BudgetSkeleton(animate: !lowEnd),
    ];

    return ListView.builder(
      key: const PageStorageKey<String>('budget_list_scroll'),
      physics: AppPlatform.scrollPhysics(context, alwaysScrollable: true),
      cacheExtent: 650,
      padding: EdgeInsets.fromLTRB(
        ResponsiveLayout.horizontalPadding(context),
        8,
        ResponsiveLayout.horizontalPadding(context),
        ResponsiveLayout.isTabletOrLarger(context)
            ? 28
            : MediaQuery.paddingOf(context).bottom + 14,
      ),
      itemCount: items.length,
      itemBuilder: (itemCtx, idx) => RepaintBoundary(
        child: ResponsiveSliverItem(
          child: FimoStaggeredEntranceItem(
            controller: _entryCtrl,
            index: idx,
            enabled: !lowEnd,
            child: items[idx](itemCtx),
          ),
        ),
      ),
    );
  }

  Future<void> _pickMonthYear(
    BuildContext context,
    WidgetRef ref,
    BudgetPeriodSelection period,
  ) async {
    final s = ref.read(appStringsProvider);
    var tempYear = period.year;
    var tempMonth = period.month;
    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: Text(
            s.tr('Pilih Bulan & Tahun Budget', 'Select Budget Month & Year'),
          ),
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
                        ?.copyWith(fontWeight: FontWeight.w700),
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
                ref.read(budgetPeriodSelectionProvider.notifier).state =
                    period.copyWith(
                  periodType: 'monthly',
                  year: tempYear,
                  month: tempMonth,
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

  List<Widget Function(BuildContext)> _buildBudgetItems(
    WidgetRef ref,
    BudgetPeriodSummary summary,
  ) {
    final allocRatio = summary.maxIncomeCeiling > 0
        ? (summary.totalAllocated / summary.maxIncomeCeiling).clamp(0.0, 1.0)
        : 0.0;

    return [
      (context) {
        final theme = Theme.of(context);
        final s = ref.watch(appStringsProvider);
        return Padding(
          padding: const EdgeInsets.only(top: 14),
          child: Card(
            child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            s.tr('Total Nilai Penghasilan', 'Total Income Value'),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.labelLarge?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(height: 4),
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerLeft,
                            child: AnimatedCurrencyText(
                              amount: summary.maxIncomeCeiling,
                              style: theme.textTheme.headlineSmall?.copyWith(
                                fontWeight: FontWeight.w800,
                                color: AppColors.income,
                                fontFeatures: const [
                                  FontFeature.tabularFigures(),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        padding: EdgeInsets.symmetric(
                          horizontal:
                              ResponsiveLayout.isSmallPhone(context) ? 10 : 12,
                          vertical: 8,
                        ),
                      ),
                      onPressed: () =>
                          _openIncomeSourceFilterDialog(context, ref, summary),
                      icon: const Icon(Icons.tune_rounded, size: 15),
                      label: Text(
                        ResponsiveLayout.isSmallPhone(context)
                            ? s.tr('Sumber', 'Source')
                            : s.tr('Sumber Pemasukan', 'Income Source'),
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  summary.incomeFilterMode == 'all'
                      ? s.tr(
                          'Sumber: Semua kategori penghasilan',
                          'Source: All income categories',
                        )
                      : s.tr(
                          'Sumber: ${summary.selectedIncomeCategoryIds.length} kategori penghasilan terpilih',
                          'Source: ${summary.selectedIncomeCategoryIds.length} selected income categories',
                        ),
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 14),
                ClipRRect(
                  borderRadius: BorderRadius.circular(6),
                  child: LinearProgressIndicator(
                    value: allocRatio,
                    minHeight: 8,
                    color: summary.isOverIncomeCeiling
                        ? AppColors.expense
                        : AppColors.primary,
                    backgroundColor: theme.dividerColor.withValues(alpha: 0.4),
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _MiniMetric(
                      label: s.tr('Total Dialokasikan', 'Total Allocated'),
                      value: Formatters.rupiah(summary.totalAllocated),
                      color: summary.isOverIncomeCeiling
                          ? AppColors.expense
                          : null,
                    ),
                    const SizedBox(width: 12),
                    _MiniMetric(
                      label: summary.unallocatedIncome >= 0
                          ? s.tr('Sisa Alokasi', 'Remaining Allocation')
                          : s.tr('Melebihi Penghasilan', 'Over Income'),
                      value: Formatters.rupiah(summary.unallocatedIncome.abs()),
                      color: summary.unallocatedIncome >= 0
                          ? AppColors.income
                          : AppColors.expense,
                      alignEnd: true,
                    ),
                  ],
                ),
                if (summary.isTotalOverBudget ||
                    summary.overBudgetCategories.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: AppColors.expense.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: AppColors.expense.withValues(alpha: 0.25),
                      ),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Icon(
                          Icons.warning_amber_rounded,
                          size: 16,
                          color: AppColors.expense,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              if (summary.isTotalOverBudget)
                                Text(
                                  s.tr(
                                    'Melebihi Anggaran: ${Formatters.rupiah(summary.totalOverBudgetAmount)} (melebihi alokasi pengeluaran ${Formatters.rupiah(summary.expenseAllocated)})',
                                    'Total Over Budget: ${Formatters.rupiah(summary.totalOverBudgetAmount)} (exceeds expense budget ${Formatters.rupiah(summary.expenseAllocated)})',
                                  ),
                                  style: const TextStyle(
                                    color: AppColors.expense,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              if (summary.overBudgetCategories.isNotEmpty)
                                Text(
                                  s.tr(
                                    '${summary.overBudgetCategories.length} kategori melebihi anggaran: total lebih ${Formatters.rupiah(summary.totalCategoryOverAmount)}',
                                    '${summary.overBudgetCategories.length} categories over budget: total over ${Formatters.rupiah(summary.totalCategoryOverAmount)}',
                                  ),
                                  style: const TextStyle(
                                    color: AppColors.expense,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
                if (summary.isOverIncomeCeiling) ...[
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: AppColors.expense.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      s.tr(
                        'Peringatan: Total budget yang dialokasikan melebihi total penghasilan periode ini!',
                        'Warning: Total allocated budget exceeds your total income for this period!',
                      ),
                      style: const TextStyle(
                        color: AppColors.expense,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: () =>
                        _openAllocationEditor(context, ref, summary),
                    icon: const Icon(Icons.edit_rounded, size: 18),
                    label: Text(
                      s.tr(
                        'Atur Alokasi Anggaran Kategori',
                        'Edit Category Budget Allocations',
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          ),
        );
      },
      (ctx) {
        final s = ref.watch(appStringsProvider);

        final String subtitle;
        if (summary.savingDepositCount > 0) {
          subtitle = s.tr(
            '${summary.savingDepositCount} setoran periode ini',
            '${summary.savingDepositCount} deposits this period',
          );
        } else {
          subtitle = s.tr(
            'Rencana vs realisasi',
            'Plan vs actual',
          );
        }

        final String statusLine;
        final Color statusColor;
        if (summary.hasSavingPlan) {
          if (summary.savingExceedsPlanAmount > 0) {
            statusLine = s.tr(
              'Lebih dari rencana: +${Formatters.rupiah(summary.savingExceedsPlanAmount)}',
              'Above plan: +${Formatters.rupiah(summary.savingExceedsPlanAmount)}',
            );
            statusColor = AppColors.income;
          } else if (summary.isSavingTargetMet) {
            statusLine = s.tr(
              'Tercapai sesuai rencana (100%)',
              'On plan (100%)',
            );
            statusColor = AppColors.income;
          } else {
            statusLine = s.tr(
              'Kurang: ${Formatters.rupiah(summary.savingRemainingToPlan)} dari rencana',
              'Remaining: ${Formatters.rupiah(summary.savingRemainingToPlan)} to plan',
            );
            statusColor = AppColors.saving;
          }
        } else if (summary.savingDeposited > 0) {
          statusLine = s.tr(
            'Belum dianggarkan • Realita ${Formatters.rupiah(summary.savingDeposited)}',
            'Not budgeted • Actual ${Formatters.rupiah(summary.savingDeposited)}',
          );
          statusColor = AppColors.saving;
        } else {
          statusLine = s.tr('Belum dianggarkan', 'Not budgeted yet');
          statusColor = Theme.of(ctx).colorScheme.onSurfaceVariant;
        }

        return Padding(
          padding: const EdgeInsets.only(top: 12),
          child: _BudgetSavingInfoCard(
            title: s.tr('Tabungan', 'Savings'),
            subtitle: subtitle,
            planLabel: s.tr('Atur', 'Edit'),
            ofPlanLabel: s.tr(
              'dari ${Formatters.rupiah(summary.savingPlannedAmount)}',
              'of ${Formatters.rupiah(summary.savingPlannedAmount)}',
            ),
            statusText: statusLine,
            statusColor: statusColor,
            plannedAmount: summary.savingPlannedAmount,
            depositedAmount: summary.savingDeposited,
            isTargetMet: summary.isSavingTargetMet,
            breakdowns: summary.savingGoalBreakdowns,
            onEditPlan: () => _openSavingPlanEditor(ctx, ref, summary),
          ),
        );
      },
      (ctx) {
        final s = ref.watch(appStringsProvider);
        return Padding(
          padding: const EdgeInsets.only(top: 12),
          child: Row(
            children: [
              Expanded(
                child: _SubSummaryCard(
                  title: s.tr('Kebutuhan', 'Needs'),
                  allocated: summary.needsAllocated,
                  spent: summary.needsSpent,
                  color: AppColors.needs,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _SubSummaryCard(
                  title: s.tr('Keinginan', 'Wants'),
                  allocated: summary.wantsAllocated,
                  spent: summary.wantsSpent,
                  color: AppColors.wants,
                ),
              ),
            ],
          ),
        );
      },
      (ctx) => Padding(
            padding: const EdgeInsets.only(top: 16),
            child: _buildCategoryGroup(
              ctx,
              ref,
              summary: summary,
              subType: 'needs',
              title: ref
                  .watch(appStringsProvider)
                  .tr('Anggaran Kebutuhan', 'Needs Budget'),
              color: AppColors.needs,
              items: summary.needsProgresses,
            ),
          ),
      (ctx) => Padding(
            padding: const EdgeInsets.only(top: 14),
            child: _buildCategoryGroup(
              ctx,
              ref,
              summary: summary,
              subType: 'wants',
              title: ref
                  .watch(appStringsProvider)
                  .tr('Anggaran Keinginan', 'Wants Budget'),
              color: AppColors.wants,
              items: summary.wantsProgresses,
            ),
          ),
    ];
  }

  Widget _buildCategoryGroup(
    BuildContext context,
    WidgetRef ref, {
    required BudgetPeriodSummary summary,
    required String subType,
    required String title,
    required Color color,
    required List<BudgetCategoryProgress> items,
  }) {
    final theme = Theme.of(context);
    final s = ref.watch(appStringsProvider);
    // Hanya tampilkan kategori yang memang sudah ditambahkan ke budget oleh user
    // sehingga Needs & Wants di menu Budget mulai 100% kosong sampai ditambah lewat tombol "+".
    final visibleItems = items
        .where((i) => i.allocatedAmount > 0)
        .toList();

    return Card(
      key: subType == 'needs' ? FimoTourKeys.budgetSummaryCard : null,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 10,
                  height: 10,
                  decoration:
                      BoxDecoration(color: color, shape: BoxShape.circle),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    title,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleMedium
                        ?.copyWith(fontWeight: FontWeight.w700),
                  ),
                ),
                const SizedBox(width: 8),
                if (visibleItems.isNotEmpty) ...[
                  Tooltip(
                    message: s.tr(
                      'Kosongkan semua budget ini',
                      'Clear all budgets in this group',
                    ),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(14),
                      onTap: () async {
                        await ref
                            .read(financeRepositoryProvider)
                            .clearBudgetGroupAllocations(
                              periodType: summary.periodType,
                              year: summary.year,
                              month: summary.month,
                              expenseSubType: subType,
                            );
                        notifyDataChanged(
                          ref,
                          message: ref.read(appStringsProvider).tr(
                                'Semua anggaran $title berhasil dikosongkan',
                                'All $title budgets cleared',
                              ),
                          type: ActionFeedbackType.deleted,
                        );
                      },
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 4,
                        ),
                        child: Text(
                          s.tr('Kosongkan', 'Clear'),
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            color: AppColors.expense.withValues(alpha: 0.85),
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 4),
                ],
                Material(
                  key: subType == 'needs'
                      ? FimoTourKeys.budgetAddNeedsBtn
                      : const Key('budget_add_wants_btn'),
                  color: color.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(18),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(18),
                    onTap: () => _openQuickAddCategoryBudget(
                      context,
                      ref,
                      summary: summary,
                      subType: subType,
                      allGroupItems: items,
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 5,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.add_rounded, size: 17, color: color),
                          const SizedBox(width: 2),
                          Text(
                            s.tr('Tambah', 'Add'),
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w800,
                              color: color,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            if (visibleItems.isEmpty)
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 16,
                ),
                decoration: BoxDecoration(
                  color: theme.colorScheme.surfaceContainerHighest
                      .withValues(alpha: 0.45),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Text(
                  subType == 'needs'
                      ? ref.watch(appStringsProvider).tr(
                            'Belum ada anggaran Kebutuhan. Tekan + Tambah (misal: Transportasi, Kostan, Pribadi, Kuota, Listrik).',
                            'No Needs budget yet. Tap + Add (e.g. Transport, Rent, Personal, Internet, Utilities).',
                          )
                      : ref.watch(appStringsProvider).tr(
                            'Belum ada anggaran Keinginan. Tekan + Tambah untuk membuat alokasi keinginan bulan ini.',
                            'No Wants budget yet. Tap + Add to set this month\'s wants allocation.',
                          ),
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                    height: 1.35,
                  ),
                ),
              )
            else
              ...visibleItems.map((item) {
                final progressColor = item.isOverBudget
                    ? AppColors.expense
                    : (item.ratio >= 0.8 ? AppColors.warning : color);
                return Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(12),
                    onTap: () => _openQuickAddCategoryBudget(
                      context,
                      ref,
                      summary: summary,
                      subType: subType,
                      allGroupItems: items,
                      editingItem: item,
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        vertical: 3,
                        horizontal: 2,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              IconCatalog.buildIcon(
                                item.category.iconName,
                                size: 18,
                                color: Color(item.category.colorHex),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  item.category.name,
                                  style: const TextStyle(
                                      fontWeight: FontWeight.w600),
                                ),
                              ),
                              Text(
                                '${Formatters.rupiah(item.spentAmount)} / ${Formatters.rupiah(item.allocatedAmount)}',
                                style: theme.textTheme.bodySmall?.copyWith(
                                  fontWeight: FontWeight.w700,
                                  color: item.isOverBudget
                                      ? AppColors.expense
                                      : theme.colorScheme.onSurface,
                                  fontFeatures: const [
                                    FontFeature.tabularFigures(),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 4),
                              InkWell(
                                borderRadius: BorderRadius.circular(12),
                                onTap: () async {
                                  await ref
                                      .read(financeRepositoryProvider)
                                      .saveBudgetAllocations(
                                        periodType: summary.periodType,
                                        year: summary.year,
                                        month: summary.month,
                                        categoryAllocations: {
                                          item.category.id: 0,
                                        },
                                      );
                                  notifyDataChanged(
                                    ref,
                                    message: ref.read(appStringsProvider).tr(
                                          'Anggaran "${item.category.name}" berhasil dihapus',
                                          'Budget "${item.category.name}" removed',
                                        ),
                                    type: ActionFeedbackType.deleted,
                                  );
                                },
                                child: Padding(
                                  padding: const EdgeInsets.all(3),
                                  child: Icon(
                                    Icons.delete_outline_rounded,
                                    size: 16,
                                    color: theme.colorScheme.onSurfaceVariant
                                        .withValues(alpha: 0.75),
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(5),
                            child: LinearProgressIndicator(
                              value: item.allocatedAmount > 0
                                  ? item.ratio.clamp(0.0, 1.0)
                                  : (item.spentAmount > 0 ? 1.0 : 0.0),
                              minHeight: 7,
                              color: progressColor,
                              backgroundColor:
                                  progressColor.withValues(alpha: 0.14),
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            item.allocatedAmount == 0
                                ? s.tr(
                                    'Belum dianggarkan (tap untuk atur)',
                                    'Not budgeted (tap to set)',
                                  )
                                : (item.remaining >= 0
                                    ? s.tr(
                                        'Sisa budget: ${Formatters.rupiah(item.remaining)}',
                                        'Budget left: ${Formatters.rupiah(item.remaining)}',
                                      )
                                    : s.tr(
                                        'Melebihi budget: ${Formatters.rupiah(item.remaining.abs())}',
                                        'Over budget: ${Formatters.rupiah(item.remaining.abs())}',
                                      )),
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: item.isOverBudget
                                  ? AppColors.expense
                                  : (item.allocatedAmount > 0
                                      ? AppColors.income
                                      : theme.colorScheme.onSurfaceVariant),
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              }),
          ],
        ),
      ),
    );
  }

  /// Modal tambah/ubah 1 budget kategori cepat dengan dropdown kategori asli dari database
  Future<void> _openQuickAddCategoryBudget(
    BuildContext context,
    WidgetRef ref, {
    required BudgetPeriodSummary summary,
    required String subType,
    required List<BudgetCategoryProgress> allGroupItems,
    BudgetCategoryProgress? editingItem,
  }) async {
    final nameCtrl = TextEditingController(
      text: editingItem?.category.name ?? '',
    );
    final amountCtrl = TextEditingController(
      text: (editingItem != null && editingItem.allocatedAmount > 0)
          ? Formatters.plainNumber(editingItem.allocatedAmount)
          : '',
    );
    var selectedIcon = editingItem?.category.iconName ??
        (subType == 'needs' ? 'transport' : 'shopping');
    var selectedColor = editingItem?.category.colorHex ??
        (subType == 'needs' ? 0xFF0EA5E9 : 0xFFF59E0B);

    final accent = subType == 'needs' ? AppColors.needs : AppColors.wants;
    final initialName = (editingItem?.category.name ?? '').trim();
    final initialAmount = editingItem?.allocatedAmount ?? 0;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) {
          final s = ref.read(appStringsProvider);
          bool hasQuickBudgetChanges() {
            final curName = nameCtrl.text.trim();
            final curAmt = Formatters.parseRupiah(amountCtrl.text);
            if (editingItem == null) {
              return curName.isNotEmpty || curAmt > 0;
            }
            return curName != initialName || curAmt != initialAmount;
          }

          Future<void> saveQuickBudget() async {
            final catName = nameCtrl.text.trim();
            final nominal = Formatters.parseRupiah(amountCtrl.text);
            if (catName.isEmpty) {
              ScaffoldMessenger.of(ctx).showSnackBar(
                SnackBar(
                  content: Text(
                    ref.read(appStringsProvider).tr(
                          'Isi atau pilih nama kategori terlebih dahulu.',
                          'Please enter or pick a category name first.',
                        ),
                  ),
                ),
              );
              return;
            }
            if (nominal <= 0) {
              ScaffoldMessenger.of(ctx).showSnackBar(
                SnackBar(
                  content: Text(
                    ref.read(appStringsProvider).tr(
                          'Nominal budget harus lebih dari Rp 0.',
                          'Budget amount must be greater than Rp 0.',
                        ),
                  ),
                ),
              );
              return;
            }

            final repo = ref.read(financeRepositoryProvider);
            int categoryId;
            if (editingItem != null) {
              categoryId = editingItem.category.id;
            } else {
              final existing = allGroupItems
                  .where(
                    (i) =>
                        i.category.name.trim().toLowerCase() ==
                        catName.toLowerCase(),
                  )
                  .firstOrNull;
              if (existing != null) {
                categoryId = existing.category.id;
              } else {
                final isPro = ref.read(isProPlanProvider);
                final canAdd = AppPlanLimits.canAddCategory(
                  type: 'expense',
                  expenseSubType: subType,
                  currentCount: allGroupItems.length,
                  isPro: isPro,
                );
                if (!canAdd) {
                  final s = ref.read(appStringsProvider);
                  final limit = subType == 'needs'
                      ? AppPlanLimits.freeMaxNeedsCategories
                      : AppPlanLimits.freeMaxWantsCategories;
                  final subLabel = subType == 'needs'
                      ? s.tr('Kebutuhan (Needs)', 'Needs')
                      : s.tr('Keinginan (Wants)', 'Wants');
                  await showProUpgradeSheet(
                    ctx,
                    ref,
                    reason: s.tr(
                      'Paket Free maksimal $limit kategori $subLabel. Upgrade ke fimo Pro untuk menambah kategori tanpa batas.',
                      'Free plan allows up to $limit $subLabel categories. Upgrade to fimo Pro for unlimited categories.',
                    ),
                  );
                  return;
                }
                categoryId = await repo.createCategory(
                  name: catName,
                  type: 'expense',
                  expenseSubType: subType,
                  iconName: selectedIcon,
                  colorHex: selectedColor,
                );
              }
            }

            await repo.saveBudgetAllocations(
              periodType: summary.periodType,
              year: summary.year,
              month: summary.month,
              categoryAllocations: {categoryId: nominal},
            );
            notifyDataChanged(
              ref,
              message: ref.read(appStringsProvider).tr(
                    'Anggaran "$catName" (${Formatters.rupiah(nominal)}) berhasil disimpan',
                    'Budget "$catName" (${Formatters.rupiah(nominal)}) saved',
                  ),
            );
            final tourNotifier = ref.read(appTourProvider.notifier);
            tourNotifier.notifyActionAfterPop(FimoTourEvents.savedBudget);
            if (ctx.mounted) Navigator.pop(ctx);
          }

          return UnsavedChangesScope(
            hasUnsavedChanges: hasQuickBudgetChanges,
            strings: ref.read(appStringsProvider),
            isEdit: editingItem != null,
            onSave: saveQuickBudget,
            child: KeyboardInsetPadding(
              horizontal: 20,
              top: 4,
              extraBottom: 20,
              child: RepaintBoundary(
                child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    editingItem != null
                        ? s.tr(
                            'Ubah Budget ${editingItem.category.name}',
                            'Edit Budget ${editingItem.category.name}',
                          )
                        : (subType == 'needs'
                            ? s.tr('Tambah Budget Kebutuhan', 'Add Needs Budget')
                            : s.tr('Tambah Budget Keinginan', 'Add Wants Budget')),
                    style: const TextStyle(
                      fontSize: 17.5,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  if (editingItem == null && allGroupItems.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    FimoDropdownField<int>(
                      key: const Key('budget_quick_category_dropdown'),
                      value: allGroupItems
                          .where(
                            (item) =>
                                item.category.name.trim().toLowerCase() ==
                                nameCtrl.text.trim().toLowerCase(),
                          )
                          .firstOrNull
                          ?.category
                          .id,
                      hint: Text(
                        s.tr(
                          'Pilih dari kategori yang tersedia...',
                          'Pick from existing categories...',
                        ),
                      ),
                      decoration: InputDecoration(
                        labelText: s.tr(
                          'Pilihan Cepat Kategori',
                          'Quick Pick Category',
                        ),
                        prefixIcon: const Icon(Icons.category_outlined),
                      ),
                      items: allGroupItems
                          .map(
                            (item) => DropdownMenuItem<int>(
                              value: item.category.id,
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  IconCatalog.buildIcon(
                                    item.category.iconName,
                                    size: 17,
                                    color: Color(item.category.colorHex),
                                  ),
                                  const SizedBox(width: 8),
                                  Flexible(
                                    child: Text(
                                      item.category.name,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          )
                          .toList(),
                      onChanged: (catId) {
                        if (catId == null) return;
                        final picked = allGroupItems
                            .where((i) => i.category.id == catId)
                            .firstOrNull;
                        if (picked == null) return;
                        setSheetState(() {
                          nameCtrl.text = picked.category.name;
                          selectedIcon = picked.category.iconName;
                          selectedColor = picked.category.colorHex;
                          if (picked.allocatedAmount > 0 &&
                              amountCtrl.text.trim().isEmpty) {
                            amountCtrl.text = Formatters.plainNumber(
                              picked.allocatedAmount,
                            );
                          }
                        });
                      },
                    ),
                  ],
                  const SizedBox(height: 14),
                  TextField(
                    controller: nameCtrl,
                    enabled: editingItem == null,
                    textCapitalization: TextCapitalization.words,
                    decoration: InputDecoration(
                      labelText: s.tr('Nama Kategori', 'Category Name'),
                      hintText: subType == 'needs'
                          ? s.tr(
                              'Misal: Transportasi, Kostan, Kuota...',
                              'e.g. Transport, Rent, Internet...',
                            )
                          : s.tr(
                              'Misal: Kopi, Hiburan, Belanja...',
                              'e.g. Coffee, Entertainment, Shopping...',
                            ),
                      prefixIcon: const Icon(Icons.label_outline_rounded),
                    ),
                    onChanged: (_) => setSheetState(() {}),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: amountCtrl,
                    keyboardType: TextInputType.number,
                    autofocus: editingItem != null,
                    inputFormatters: [ThousandsSeparatorInputFormatter()],
                    decoration: InputDecoration(
                      labelText: s.tr(
                        'Nominal Budget Bulanan',
                        'Monthly Budget Amount',
                      ),
                      prefixText: 'Rp ',
                      hintText: '500.000',
                    ),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      if (editingItem != null &&
                          editingItem.allocatedAmount > 0) ...[
                        Expanded(
                          child: OutlinedButton(
                            style: OutlinedButton.styleFrom(
                              foregroundColor: AppColors.expense,
                              side: BorderSide(
                                color: AppColors.expense.withValues(alpha: 0.4),
                              ),
                            ),
                            onPressed: () async {
                              await ref
                                  .read(financeRepositoryProvider)
                                  .saveBudgetAllocations(
                                    periodType: summary.periodType,
                                    year: summary.year,
                                    month: summary.month,
                                    categoryAllocations: {
                                      editingItem.category.id: 0,
                                    },
                                  );
                              notifyDataChanged(
                                ref,
                                message: ref.read(appStringsProvider).tr(
                                      'Anggaran "${editingItem.category.name}" berhasil dihapus',
                                      'Budget "${editingItem.category.name}" removed',
                                    ),
                                type: ActionFeedbackType.deleted,
                              );
                              if (ctx.mounted) Navigator.pop(ctx);
                            },
                            child: Text(s.tr('Hapus Budget', 'Remove Budget')),
                          ),
                        ),
                        const SizedBox(width: 10),
                      ],
                      Expanded(
                        flex: 2,
                        child: FilledButton.icon(
                          style: FilledButton.styleFrom(
                            backgroundColor: accent,
                          ),
                          onPressed: saveQuickBudget,
                          icon: const Icon(Icons.check_rounded, size: 19),
                          label: Text(s.tr('Simpan Budget', 'Save Budget')),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            ),
            ),
          );
        },
      ),
    );

    nameCtrl.dispose();
    amountCtrl.dispose();
  }

  Future<void> _openIncomeSourceFilterDialog(
    BuildContext context,
    WidgetRef ref,
    BudgetPeriodSummary summary,
  ) async {
    final incomeCats = await ref
        .read(financeRepositoryProvider)
        .getCategories(type: 'income');
    if (!context.mounted) return;

    final s = ref.read(appStringsProvider);
    var mode = summary.incomeFilterMode;
    final selected = Set<int>.from(summary.selectedIncomeCategoryIds);

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: Text(
            s.tr(
              'Filter Sumber Penghasilan Budget',
              'Budget Income Source Filter',
            ),
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                RadioGroup<String>(
                  groupValue: mode,
                  onChanged: (v) {
                    if (v != null) setDialogState(() => mode = v);
                  },
                  child: Column(
                    children: [
                      RadioListTile<String>(
                        contentPadding: EdgeInsets.zero,
                        title: Text(
                          s.tr(
                            'Semua Kategori Penghasilan',
                            'All Income Categories',
                          ),
                        ),
                        value: 'all',
                      ),
                      RadioListTile<String>(
                        contentPadding: EdgeInsets.zero,
                        title: Text(
                          s.tr(
                            'Pilih Kategori Penghasilan Tertentu',
                            'Select Specific Income Categories',
                          ),
                        ),
                        value: 'selected',
                      ),
                    ],
                  ),
                ),
                if (mode == 'selected') ...[
                  const Divider(),
                  ...incomeCats.map(
                    (c) => CheckboxListTile(
                      contentPadding: EdgeInsets.zero,
                      dense: true,
                      title: Text(c.name),
                      value: selected.contains(c.id),
                      onChanged: (checked) {
                        setDialogState(() {
                          if (checked == true) {
                            selected.add(c.id);
                          } else {
                            selected.remove(c.id);
                          }
                        });
                      },
                    ),
                  ),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text(s.tr('Batal', 'Cancel')),
            ),
            FilledButton(
              onPressed: () async {
                await ref.read(financeRepositoryProvider).saveBudgetIncomeFilter(
                      periodType: summary.periodType,
                      year: summary.year,
                      month: summary.month,
                      incomeFilterMode: mode,
                      selectedIncomeCategoryIds: selected,
                    );
                notifyDataChanged(
                  ref,
                  message: ref.read(appStringsProvider).tr(
                        'Sumber penghasilan anggaran berhasil disimpan',
                        'Budget income source saved',
                      ),
                );
                if (ctx.mounted) Navigator.pop(ctx);
              },
              child: Text(s.tr('Simpan', 'Save')),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _openSavingPlanEditor(
    BuildContext context,
    WidgetRef ref,
    BudgetPeriodSummary summary,
  ) async {
    final s = ref.read(appStringsProvider);
    final amountCtrl = TextEditingController(
      text: summary.savingPlannedAmount > 0
          ? Formatters.plainNumber(summary.savingPlannedAmount)
          : '',
    );
    final initialAmount = summary.savingPlannedAmount;
    final availableForSaving =
        (summary.maxIncomeCeiling - summary.expenseAllocated)
            .clamp(0, 1 << 60);

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) {
          Future<void> savePlan() async {
            final currentParsed = Formatters.parseRupiah(amountCtrl.text);
            await ref.read(financeRepositoryProvider).saveBudgetPlannedSaving(
                  periodType: summary.periodType,
                  year: summary.year,
                  month: summary.month,
                  plannedSavingAmount: currentParsed,
                );
            notifyDataChanged(
              ref,
              message: currentParsed > 0
                  ? s.tr(
                      'Alokasi tabungan ${Formatters.rupiah(currentParsed)} disimpan',
                      'Savings allocation ${Formatters.rupiah(currentParsed)} saved',
                    )
                  : s.tr(
                      'Alokasi tabungan dikosongkan',
                      'Savings allocation cleared',
                    ),
            );
            if (ctx.mounted) Navigator.pop(ctx);
          }

          return UnsavedChangesScope(
            hasUnsavedChanges: () =>
                Formatters.parseRupiah(amountCtrl.text) != initialAmount,
            strings: s,
            isEdit: initialAmount > 0,
            onSave: savePlan,
            child: KeyboardInsetPadding(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 14, 20, 22),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 34,
                          height: 34,
                          decoration: BoxDecoration(
                            color: AppColors.saving.withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(11),
                          ),
                          child: Center(
                            child: RoosterBankIcon(
                              size: 18,
                              color: AppColors.saving,
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            s.tr(
                              'Atur Rencana Tabungan',
                              'Set Savings Plan',
                            ),
                            style: Theme.of(ctx)
                                .textTheme
                                .titleMedium
                                ?.copyWith(fontWeight: FontWeight.w800),
                          ),
                        ),
                        IconButton(
                          icon: const Icon(Icons.close_rounded),
                          onPressed: () => Navigator.maybePop(ctx),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Container(
                      padding: const EdgeInsets.all(11),
                      decoration: BoxDecoration(
                        color: AppColors.saving.withValues(alpha: 0.09),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: AppColors.saving.withValues(alpha: 0.22),
                        ),
                      ),
                      child: Text(
                        s.tr(
                          'Alokasi tabungan ini hanya sebagai rencana/informasi (seperti Kebutuhan & Keinginan) dan tidak memotong saldo dompet. Realita menabung tetap bebas kamu lakukan di menu Tabungan atau Aktivitas.',
                          'This savings allocation is a planner info only (just like Needs & Wants) and does not deduct any wallet balance. Actual saving deposits remain completely free in Savings or Activity.',
                        ),
                        style: Theme.of(ctx).textTheme.bodySmall?.copyWith(
                              fontSize: 12,
                              height: 1.35,
                            ),
                      ),
                    ),
                    const SizedBox(height: 14),
                    TextField(
                      key: const Key('budget_saving_plan_input'),
                      controller: amountCtrl,
                      autofocus: true,
                      keyboardType: TextInputType.number,
                      inputFormatters: [ThousandsSeparatorInputFormatter()],
                      decoration: InputDecoration(
                        labelText: s.tr(
                          'Nominal Rencana Tabungan',
                          'Planned Savings Amount',
                        ),
                        prefixText: 'Rp ',
                        hintText: '0',
                        helperText: summary.savingDeposited > 0
                            ? s.tr(
                                'Sudah disetor periode ini: ${Formatters.rupiah(summary.savingDeposited)}',
                                'Already deposited this period: ${Formatters.rupiah(summary.savingDeposited)}',
                              )
                            : null,
                      ),
                      onChanged: (_) => setSheetState(() {}),
                    ),
                    if (availableForSaving > 0 || summary.savingDeposited > 0) ...[
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        children: [
                          if (availableForSaving > 0)
                            ActionChip(
                              label: Text(
                                s.tr(
                                  'Sisa Plafon (${Formatters.rupiah(availableForSaving)})',
                                  'Remaining (${Formatters.rupiah(availableForSaving)})',
                                ),
                                style: const TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              onPressed: () {
                                setSheetState(() {
                                  amountCtrl.text =
                                      Formatters.plainNumber(availableForSaving);
                                });
                              },
                            ),
                          if (summary.savingDeposited > 0 &&
                              summary.savingDeposited != availableForSaving)
                            ActionChip(
                              label: Text(
                                s.tr(
                                  'Sesuai Realisasi (${Formatters.rupiah(summary.savingDeposited)})',
                                  'Match Deposited (${Formatters.rupiah(summary.savingDeposited)})',
                                ),
                                style: const TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              onPressed: () {
                                setSheetState(() {
                                  amountCtrl.text = Formatters.plainNumber(
                                    summary.savingDeposited,
                                  );
                                });
                              },
                            ),
                        ],
                      ),
                    ],
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        if (initialAmount > 0) ...[
                          Expanded(
                            child: OutlinedButton(
                              style: OutlinedButton.styleFrom(
                                foregroundColor: AppColors.expense,
                                side: BorderSide(
                                  color:
                                      AppColors.expense.withValues(alpha: 0.4),
                                ),
                              ),
                              onPressed: () async {
                                amountCtrl.clear();
                                await ref
                                    .read(financeRepositoryProvider)
                                    .saveBudgetPlannedSaving(
                                      periodType: summary.periodType,
                                      year: summary.year,
                                      month: summary.month,
                                      plannedSavingAmount: 0,
                                    );
                                notifyDataChanged(
                                  ref,
                                  message: s.tr(
                                    'Rencana tabungan dikosongkan',
                                    'Savings plan cleared',
                                  ),
                                );
                                if (ctx.mounted) Navigator.pop(ctx);
                              },
                              child: Text(s.tr('Kosongkan', 'Clear')),
                            ),
                          ),
                          const SizedBox(width: 10),
                        ],
                        Expanded(
                          flex: 2,
                          child: FilledButton.icon(
                            key: const Key('budget_saving_plan_save_btn'),
                            style: FilledButton.styleFrom(
                              backgroundColor: AppColors.saving,
                              foregroundColor: Colors.white,
                            ),
                            onPressed: savePlan,
                            icon: const Icon(Icons.check_rounded, size: 18),
                            label: Text(
                              s.tr('Simpan Rencana', 'Save Plan'),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Future<void> _openAllocationEditor(
    BuildContext context,
    WidgetRef ref,
    BudgetPeriodSummary summary,
  ) async {
    final budgetedNeeds =
        summary.needsProgresses.where((p) => p.allocatedAmount > 0).toList();
    final budgetedWants =
        summary.wantsProgresses.where((p) => p.allocatedAmount > 0).toList();

    if (budgetedNeeds.isEmpty &&
        budgetedWants.isEmpty &&
        summary.savingPlannedAmount == 0) {
      await _openQuickAddCategoryBudget(
        context,
        ref,
        summary: summary,
        subType: 'needs',
        allGroupItems: summary.needsProgresses,
      );
      return;
    }

    final controllers = <int, TextEditingController>{
      for (final p in [...budgetedNeeds, ...budgetedWants])
        p.category.id: TextEditingController(
          text: Formatters.plainNumber(p.allocatedAmount),
        ),
    };

    final initialAmounts = <int, int>{
      for (final p in [...budgetedNeeds, ...budgetedWants])
        p.category.id: p.allocatedAmount,
    };
    final savingPlanCtrl = TextEditingController(
      text: summary.savingPlannedAmount > 0
          ? Formatters.plainNumber(summary.savingPlannedAmount)
          : '',
    );
    final initialSavingPlan = summary.savingPlannedAmount;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) {
          var liveTotal = 0;
          for (final c in controllers.values) {
            liveTotal += Formatters.parseRupiah(c.text);
          }
          final liveSavingPlan = Formatters.parseRupiah(savingPlanCtrl.text);
          final remaining =
              summary.maxIncomeCeiling - liveTotal - liveSavingPlan;

          bool hasAllocationChanges() {
            if (liveSavingPlan != initialSavingPlan) return true;
            for (final kv in controllers.entries) {
              if (Formatters.parseRupiah(kv.value.text) !=
                  (initialAmounts[kv.key] ?? 0)) {
                return true;
              }
            }
            return false;
          }

          Future<void> saveAllocations() async {
            final map = <int, int>{
              for (final kv in controllers.entries)
                kv.key: Formatters.parseRupiah(kv.value.text),
            };
            await ref.read(financeRepositoryProvider).saveBudgetAllocations(
                  periodType: summary.periodType,
                  year: summary.year,
                  month: summary.month,
                  categoryAllocations: map,
                  plannedSavingAmount: liveSavingPlan,
                );
            notifyDataChanged(
              ref,
              message: ref.read(appStringsProvider).tr(
                    'Alokasi anggaran berhasil disimpan',
                    'Budget allocations saved',
                  ),
            );
            if (ctx.mounted) Navigator.pop(ctx);
          }

          return UnsavedChangesScope(
            hasUnsavedChanges: hasAllocationChanges,
            strings: ref.read(appStringsProvider),
            isEdit: true,
            onSave: saveAllocations,
            child: DraggableScrollableSheet(
              expand: false,
              initialChildSize: 0.82,
              maxChildSize: 0.95,
              builder: (ctx, scrollCtrl) => KeyboardInsetPadding(
                horizontal: 16,
                top: 14,
                extraBottom: 16,
                child: RepaintBoundary(
                  child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          ref.read(appStringsProvider).tr(
                                'Atur Alokasi Budget',
                                'Edit Budget Allocations',
                              ),
                          style: Theme.of(ctx)
                              .textTheme
                              .titleMedium
                              ?.copyWith(fontWeight: FontWeight.w700),
                        ),
                        IconButton(
                          icon: const Icon(Icons.close_rounded),
                          onPressed: () => Navigator.maybePop(ctx),
                        ),
                      ],
                    ),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: (remaining < 0 && summary.maxIncomeCeiling > 0)
                          ? AppColors.expense.withValues(alpha: 0.1)
                          : AppColors.primary.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              ref.read(appStringsProvider).tr(
                                    'Max Penghasilan',
                                    'Max Income',
                                  ),
                              style: const TextStyle(fontSize: 11),
                            ),
                            Text(
                              Formatters.rupiah(summary.maxIncomeCeiling),
                              style:
                                  const TextStyle(fontWeight: FontWeight.w800),
                            ),
                          ],
                        ),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Text(
                              remaining >= 0
                                  ? ref.read(appStringsProvider).tr(
                                        'Sisa Belum Dialokasi',
                                        'Unallocated Left',
                                      )
                                  : ref.read(appStringsProvider).tr(
                                        'Melebihi Plafon',
                                        'Over Ceiling',
                                      ),
                              style: const TextStyle(fontSize: 11),
                            ),
                            Text(
                              Formatters.rupiah(remaining.abs()),
                              style: TextStyle(
                                fontWeight: FontWeight.w800,
                                color: remaining >= 0
                                    ? AppColors.primary
                                    : AppColors.expense,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  Expanded(
                    child: ListView(
                      controller: scrollCtrl,
                      children: [
                        Text(
                          ref.read(appStringsProvider).tr(
                                'SAVINGS (Rencana Tabungan)',
                                'SAVINGS (Planned)',
                              ),
                          style: TextStyle(
                            fontWeight: FontWeight.w800,
                            color: AppColors.saving,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Padding(
                          padding: const EdgeInsets.only(bottom: 14),
                          child: TextField(
                            controller: savingPlanCtrl,
                            keyboardType: TextInputType.number,
                            inputFormatters: [
                              ThousandsSeparatorInputFormatter(),
                            ],
                            decoration: InputDecoration(
                              labelText: ref.read(appStringsProvider).tr(
                                    'Rencana Alokasi Tabungan',
                                    'Planned Savings Allocation',
                                  ),
                              prefixText: 'Rp ',
                              hintText: '0',
                              helperText: ref.read(appStringsProvider).tr(
                                    'Realisasi setor periode ini: ${Formatters.rupiah(summary.savingDeposited)}',
                                    'Deposited this period: ${Formatters.rupiah(summary.savingDeposited)}',
                                  ),
                            ),
                            onChanged: (_) => setSheetState(() {}),
                          ),
                        ),
                        Text(
                          ref.read(appStringsProvider).tr(
                                'NEEDS (Kebutuhan)',
                                'NEEDS',
                              ),
                          style: const TextStyle(
                            fontWeight: FontWeight.w800,
                            color: AppColors.needs,
                          ),
                        ),
                        const SizedBox(height: 8),
                        ...budgetedNeeds.map(
                          (item) => Padding(
                            padding: const EdgeInsets.only(bottom: 10),
                            child: TextField(
                              controller: controllers[item.category.id],
                              keyboardType: TextInputType.number,
                              inputFormatters: [
                                ThousandsSeparatorInputFormatter(),
                              ],
                              decoration: InputDecoration(
                                labelText: item.category.name,
                                prefixText: 'Rp ',
                                helperText: ref.read(appStringsProvider).tr(
                                      'Terpakai: ${Formatters.rupiah(item.spentAmount)}',
                                      'Spent: ${Formatters.rupiah(item.spentAmount)}',
                                    ),
                              ),
                              onChanged: (_) => setSheetState(() {}),
                            ),
                          ),
                        ),
                        if (budgetedNeeds.isEmpty)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 8),
                            child: Text(
                              ref.read(appStringsProvider).tr(
                                    'Belum ada budget Needs. Tambahkan lewat tombol + di kartu Needs.',
                                    'No Needs budgets yet. Add one via the + button on the Needs card.',
                                  ),
                              style: Theme.of(ctx).textTheme.bodySmall,
                            ),
                          ),
                        const SizedBox(height: 12),
                        Text(
                          ref.read(appStringsProvider).tr(
                                'WANTS (Keinginan)',
                                'WANTS',
                              ),
                          style: const TextStyle(
                            fontWeight: FontWeight.w800,
                            color: AppColors.wants,
                          ),
                        ),
                        const SizedBox(height: 8),
                        ...budgetedWants.map(
                          (item) => Padding(
                            padding: const EdgeInsets.only(bottom: 10),
                            child: TextField(
                              controller: controllers[item.category.id],
                              keyboardType: TextInputType.number,
                              inputFormatters: [
                                ThousandsSeparatorInputFormatter(),
                              ],
                              decoration: InputDecoration(
                                labelText: item.category.name,
                                prefixText: 'Rp ',
                                helperText: ref.read(appStringsProvider).tr(
                                      'Terpakai: ${Formatters.rupiah(item.spentAmount)}',
                                      'Spent: ${Formatters.rupiah(item.spentAmount)}',
                                    ),
                              ),
                              onChanged: (_) => setSheetState(() {}),
                            ),
                          ),
                        ),
                        if (budgetedWants.isEmpty)
                          Text(
                            ref.read(appStringsProvider).tr(
                                  'Belum ada budget Wants. Tambahkan lewat tombol + di kartu Wants.',
                                  'No Wants budgets yet. Add one via the + button on the Wants card.',
                                ),
                            style: Theme.of(ctx).textTheme.bodySmall,
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),
                  FilledButton.icon(
                    onPressed: saveAllocations,
                    icon: const Icon(Icons.save_rounded),
                    label: Text(
                      ref.read(appStringsProvider).tr(
                            'Simpan Alokasi Budget',
                            'Save Budget Allocations',
                          ),
                    ),
                  ),
                ],
              ),
            ),
            ),
            ),
          );
        },
      ),
    );

    for (final c in controllers.values) {
      c.dispose();
    }
  }
}

class _MiniMetric extends StatelessWidget {
  const _MiniMetric({
    required this.label,
    required this.value,
    this.color,
    this.alignEnd = false,
  });

  final String label;
  final String value;
  final Color? color;
  final bool alignEnd;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Column(
        crossAxisAlignment:
            alignEnd ? CrossAxisAlignment.end : CrossAxisAlignment.start,
        children: [
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
          ),
          const SizedBox(height: 2),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: alignEnd ? Alignment.centerRight : Alignment.centerLeft,
            child: Text(
              value,
              style: TextStyle(
                fontWeight: FontWeight.w700,
                color: color,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SubSummaryCard extends ConsumerWidget {
  const _SubSummaryCard({
    required this.title,
    required this.allocated,
    required this.spent,
    required this.color,
  });

  final String title;
  final int allocated;
  final int spent;
  final Color color;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(appStringsProvider);
    final ratio = allocated > 0
        ? (spent / allocated).clamp(0.0, 1.0)
        : (spent > 0 ? 1.0 : 0.0);
    final over = (allocated > 0 && spent > allocated) ||
        (allocated == 0 && spent > 0);
    final diff = allocated - spent;

    final statusText = allocated == 0
        ? (spent > 0
            ? s.tr(
                'Lebih: ${Formatters.rupiah(spent)}',
                'Over: ${Formatters.rupiah(spent)}',
              )
            : s.tr('Belum dianggarkan', 'Not budgeted yet'))
        : (diff < 0
            ? s.tr(
                'Lebih: ${Formatters.rupiah(diff.abs())}',
                'Over: ${Formatters.rupiah(diff.abs())}',
              )
            : s.tr(
                'Sisa: ${Formatters.rupiah(diff)}',
                'Left: ${Formatters.rupiah(diff)}',
              ));

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: TextStyle(fontWeight: FontWeight.w800, color: color),
            ),
            const SizedBox(height: 6),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: AnimatedCurrencyText(
                amount: spent,
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                      color: over ? AppColors.expense : null,
                    ),
              ),
            ),
            Text(
              s.tr(
                'dari ${Formatters.rupiah(allocated)}',
                'of ${Formatters.rupiah(allocated)}',
              ),
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
            ),
            const SizedBox(height: 8),
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(
                value: ratio,
                minHeight: 6,
                color: over ? AppColors.expense : color,
                backgroundColor: color.withValues(alpha: 0.14),
              ),
            ),
            const SizedBox(height: 6),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                statusText,
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: over
                          ? AppColors.expense
                          : (allocated > 0
                              ? AppColors.income
                              : Theme.of(context).colorScheme.onSurfaceVariant),
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Kartu Tabungan (Niat Alokasi vs Realita) pada halaman Anggaran:
/// - Konsep 100% selaras dengan Kebutuhan & Keinginan: alokasi tabungan murni
///   sebagai informasi/planner (niat nabung bulan ini), sedangkan realita setoran
///   ditarik otomatis dari aktivitas Tabungan dan tetap bebas berapapun.
class _BudgetSavingInfoCard extends StatelessWidget {
  const _BudgetSavingInfoCard({
    required this.title,
    required this.subtitle,
    required this.planLabel,
    required this.ofPlanLabel,
    required this.statusText,
    required this.statusColor,
    required this.plannedAmount,
    required this.depositedAmount,
    required this.isTargetMet,
    required this.breakdowns,
    required this.onEditPlan,
  });

  final String title;
  final String subtitle;
  final String planLabel;
  final String ofPlanLabel;
  final String statusText;
  final Color statusColor;
  final int plannedAmount;
  final int depositedAmount;
  final bool isTargetMet;
  final List<BudgetSavingGoalBreakdown> breakdowns;
  final VoidCallback onEditPlan;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final color = AppColors.saving;
    final barColor = isTargetMet ? AppColors.income : color;
    final double ratio;
    if (plannedAmount > 0) {
      ratio = (depositedAmount / plannedAmount).clamp(0.0, 1.0);
    } else {
      ratio = depositedAmount > 0 ? 1.0 : 0.0;
    }

    return Card(
      key: const Key('budget_saving_info_card'),
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(22),
        side: BorderSide(
          color: barColor.withValues(alpha: isDark ? 0.34 : 0.24),
          width: 1,
        ),
      ),
      child: InkWell(
        onTap: onEditPlan,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final textScale = MediaQuery.textScalerOf(context).scale(1.0);
              final stackActionBelow =
                  constraints.maxWidth < 250 || textScale > 1.5;

              final planButton = OutlinedButton.icon(
                key: const Key('budget_edit_saving_plan_btn'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: color,
                  side: BorderSide(
                    color: color.withValues(alpha: isDark ? 0.45 : 0.35),
                  ),
                  visualDensity: VisualDensity.compact,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  minimumSize: Size.zero,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                ),
                onPressed: onEditPlan,
                icon: const Icon(Icons.edit_outlined, size: 13.5),
                label: Text(
                  planLabel,
                  style: const TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              );

              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Container(
                        width: 34,
                        height: 34,
                        decoration: BoxDecoration(
                          color: color.withValues(alpha: isDark ? 0.22 : 0.13),
                          borderRadius: BorderRadius.circular(11),
                          border: Border.all(
                            color: color.withValues(alpha: 0.26),
                            width: 0.9,
                          ),
                        ),
                        child: Center(
                          child: RoosterBankIcon(size: 18, color: color),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.titleSmall?.copyWith(
                                fontWeight: FontWeight.w800,
                                color: color,
                              ),
                            ),
                            const SizedBox(height: 1),
                            Text(
                              subtitle,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.labelSmall?.copyWith(
                                fontSize: 11,
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (!stackActionBelow) ...[
                        const SizedBox(width: 8),
                        planButton,
                      ],
                    ],
                  ),
                  if (stackActionBelow) ...[
                    const SizedBox(height: 8),
                    planButton,
                  ],
                  const SizedBox(height: 10),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.baseline,
                    textBaseline: TextBaseline.alphabetic,
                    children: [
                      Expanded(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: AnimatedCurrencyText(
                            amount: depositedAmount,
                            style: theme.textTheme.titleLarge?.copyWith(
                              fontSize: 20,
                              fontWeight: FontWeight.w800,
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Flexible(
                        child: Text(
                          ofPlanLabel,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.labelSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: LinearProgressIndicator(
                      value: ratio,
                      minHeight: 6,
                      color: barColor,
                      backgroundColor: barColor.withValues(alpha: 0.14),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    statusText,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: statusColor,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                  if (breakdowns.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: breakdowns.map((b) {
                        final goalColor = Color(b.goal.colorHex);
                        return Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: goalColor.withValues(
                              alpha: isDark ? 0.18 : 0.10,
                            ),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: goalColor.withValues(alpha: 0.25),
                              width: 0.8,
                            ),
                          ),
                          child: Text(
                            '${b.goal.name} • ${Formatters.rupiah(b.amount)}',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: isDark
                                  ? theme.colorScheme.onSurface
                                  : goalColor,
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                  ],
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}
