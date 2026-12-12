import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/responsive/responsive_layout.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../core/utils/icon_catalog.dart';
import '../../data/models/finance_models.dart';
import '../../providers/app_providers.dart';

class BudgetScreen extends ConsumerWidget {
  const BudgetScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final period = ref.watch(budgetPeriodSelectionProvider);
    final budgetAsync = ref.watch(budgetSummaryProvider);
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Budgeting'),
        actions: [
          if (budgetAsync.valueOrNull != null)
            Padding(
              padding: const EdgeInsets.only(right: 10),
              child: FilledButton.tonalIcon(
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.primary.withValues(alpha: 0.12),
                  foregroundColor: AppColors.primary,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(20),
                  ),
                ),
                onPressed: () => _openAllocationEditor(
                  context,
                  ref,
                  budgetAsync.valueOrNull!,
                ),
                icon: const Icon(Icons.edit_note_rounded, size: 18),
                label: const Text(
                  'Atur Budget',
                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5),
                ),
              ),
            ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () async => notifyDataChanged(ref),
        child: ListView(
          padding: EdgeInsets.fromLTRB(
            ResponsiveLayout.horizontalPadding(context),
            8,
            ResponsiveLayout.horizontalPadding(context),
            ResponsiveLayout.isTabletOrLarger(context) ? 36 : 112,
          ),
          children: [
            Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1200),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Pemilih Periode Bulanan (Bulan & Tahun)
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 10),
                        child: Row(
                          children: [
                            IconButton(
                              tooltip: 'Bulan Sebelumnya',
                              icon: const Icon(Icons.chevron_left_rounded),
                              onPressed: () {
                                final prev = DateTime(
                                  period.year,
                                  period.month - 1,
                                );
                                ref
                                    .read(
                                        budgetPeriodSelectionProvider.notifier)
                                    .state = period.copyWith(
                                  periodType: 'monthly',
                                  year: prev.year,
                                  month: prev.month,
                                );
                              },
                            ),
                            Expanded(
                              child: InkWell(
                                borderRadius: BorderRadius.circular(10),
                                onTap: () => _pickMonthYear(context, ref, period),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                      vertical: 10, horizontal: 12),
                                  alignment: Alignment.center,
                                  decoration: BoxDecoration(
                                    border:
                                        Border.all(color: theme.dividerColor),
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
                                          ),
                                          overflow: TextOverflow.ellipsis,
                                          style: theme.textTheme.titleSmall
                                              ?.copyWith(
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
                              tooltip: 'Bulan Berikutnya',
                              icon: const Icon(Icons.chevron_right_rounded),
                              onPressed: () {
                                final next = DateTime(
                                  period.year,
                                  period.month + 1,
                                );
                                ref
                                    .read(
                                        budgetPeriodSelectionProvider.notifier)
                                    .state = period.copyWith(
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
                    const SizedBox(height: 14),

                    budgetAsync.when(
                      data: (summary) =>
                          _buildBudgetContent(context, ref, summary),
                      loading: () => const Center(
                        child: Padding(
                          padding: EdgeInsets.all(24),
                          child: CircularProgressIndicator(),
                        ),
                      ),
                      error: (e, _) => Text('Error: $e'),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _pickMonthYear(
    BuildContext context,
    WidgetRef ref,
    BudgetPeriodSelection period,
  ) async {
    var tempYear = period.year;
    var tempMonth = period.month;
    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('Pilih Bulan & Tahun Budget'),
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
                ref.read(budgetPeriodSelectionProvider.notifier).state =
                    period.copyWith(
                  periodType: 'monthly',
                  year: tempYear,
                  month: tempMonth,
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

  Widget _buildBudgetContent(
    BuildContext context,
    WidgetRef ref,
    BudgetPeriodSummary summary,
  ) {
    final theme = Theme.of(context);
    final allocRatio = summary.maxIncomeCeiling > 0
        ? (summary.totalAllocated / summary.maxIncomeCeiling).clamp(0.0, 1.0)
        : 0.0;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Kartu Max Total Penghasilan + Filter Sumber Kategori Income
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Plafon Max Budget (dari Income)',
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
                            child: Text(
                              Formatters.rupiah(summary.maxIncomeCeiling),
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
                      style: ResponsiveLayout.isSmallPhone(context)
                          ? OutlinedButton.styleFrom(
                              visualDensity: VisualDensity.compact,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 8,
                              ),
                            )
                          : null,
                      onPressed: () =>
                          _openIncomeSourceFilterDialog(context, ref, summary),
                      icon: const Icon(Icons.tune_rounded, size: 16),
                      label: Text(
                        ResponsiveLayout.isSmallPhone(context)
                            ? 'Sumber'
                            : 'Sumber Income',
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  summary.incomeFilterMode == 'all'
                      ? 'Sumber: Semua kategori penghasilan'
                      : 'Sumber: ${summary.selectedIncomeCategoryIds.length} kategori penghasilan terpilih',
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
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    _MiniMetric(
                      label: 'Total Dialokasikan',
                      value: Formatters.rupiah(summary.totalAllocated),
                      color: summary.isOverIncomeCeiling
                          ? AppColors.expense
                          : null,
                    ),
                    _MiniMetric(
                      label: summary.unallocatedIncome >= 0
                          ? 'Sisa Plafon'
                          : 'Melebihi Plafon',
                      value: Formatters.rupiah(summary.unallocatedIncome.abs()),
                      color: summary.unallocatedIncome >= 0
                          ? AppColors.primary
                          : AppColors.expense,
                    ),
                    _MiniMetric(
                      label: 'Total Terpakai',
                      value: Formatters.rupiah(summary.totalSpent),
                      color: summary.isTotalOverBudget
                          ? AppColors.expense
                          : null,
                      subLabel: summary.totalAllocated > 0
                          ? (summary.isTotalOverBudget
                              ? 'Over ${Formatters.rupiah(summary.totalOverBudgetAmount)}'
                              : 'Sisa ${Formatters.rupiah(summary.remainingBudget)}')
                          : (summary.totalSpent > 0
                              ? 'Over ${Formatters.rupiah(summary.totalSpent)}'
                              : null),
                      subColor: summary.isTotalOverBudget ||
                              (summary.totalAllocated == 0 &&
                                  summary.totalSpent > 0)
                          ? AppColors.expense
                          : AppColors.income,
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
                                  'Total Over Budget: ${Formatters.rupiah(summary.totalOverBudgetAmount)} (melebihi alokasi ${Formatters.rupiah(summary.totalAllocated)})',
                                  style: const TextStyle(
                                    color: AppColors.expense,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              if (summary.overBudgetCategories.isNotEmpty)
                                Text(
                                  '${summary.overBudgetCategories.length} kategori over budget: total over ${Formatters.rupiah(summary.totalCategoryOverAmount)}',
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
                    child: const Text(
                      'Peringatan: Total budget yang dialokasikan melebihi total penghasilan periode ini!',
                      style: TextStyle(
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
                    label: const Text('Atur Alokasi Budget Kategori'),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),

        // Ringkasan Needs vs Wants
        Row(
          children: [
            Expanded(
              child: _SubSummaryCard(
                title: 'Needs',
                allocated: summary.needsAllocated,
                spent: summary.needsSpent,
                color: AppColors.needs,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _SubSummaryCard(
                title: 'Wants',
                allocated: summary.wantsAllocated,
                spent: summary.wantsSpent,
                color: AppColors.wants,
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),

        // Daftar Kategori Needs
        _buildCategoryGroup(
          context,
          title: 'Budget Needs (Kebutuhan)',
          color: AppColors.needs,
          items: summary.needsProgresses,
        ),
        const SizedBox(height: 14),

        // Daftar Kategori Wants
        _buildCategoryGroup(
          context,
          title: 'Budget Wants (Keinginan)',
          color: AppColors.wants,
          items: summary.wantsProgresses,
        ),
      ],
    );
  }

  Widget _buildCategoryGroup(
    BuildContext context, {
    required String title,
    required Color color,
    required List<BudgetCategoryProgress> items,
  }) {
    final theme = Theme.of(context);
    return Card(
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
              ],
            ),
            const SizedBox(height: 12),
            if (items.isEmpty)
              const Text('Belum ada kategori pada grup ini.')
            else
              ...items.map((item) {
                final progressColor = item.isOverBudget
                    ? AppColors.expense
                    : (item.ratio >= 0.8 ? AppColors.warning : color);
                return Padding(
                  padding: const EdgeInsets.only(bottom: 14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(
                            IconCatalog.fromName(item.category.iconName),
                            size: 18,
                            color: Color(item.category.colorHex),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              item.category.name,
                              style: const TextStyle(fontWeight: FontWeight.w600),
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
                            ? 'Belum dianggarkan'
                            : (item.remaining >= 0
                                ? 'Sisa budget: ${Formatters.rupiah(item.remaining)}'
                                : 'Over budget: ${Formatters.rupiah(item.remaining.abs())}'),
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: item.isOverBudget
                              ? AppColors.expense
                              : theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                );
              }),
          ],
        ),
      ),
    );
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

    var mode = summary.incomeFilterMode;
    final selected = Set<int>.from(summary.selectedIncomeCategoryIds);

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('Filter Sumber Penghasilan Budget'),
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
                  child: const Column(
                    children: [
                      RadioListTile<String>(
                        contentPadding: EdgeInsets.zero,
                        title: Text('Semua Kategori Penghasilan'),
                        value: 'all',
                      ),
                      RadioListTile<String>(
                        contentPadding: EdgeInsets.zero,
                        title: Text('Pilih Kategori Penghasilan Tertentu'),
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
              child: const Text('Batal'),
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
                notifyDataChanged(ref);
                if (ctx.mounted) Navigator.pop(ctx);
              },
              child: const Text('Simpan'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _openAllocationEditor(
    BuildContext context,
    WidgetRef ref,
    BudgetPeriodSummary summary,
  ) async {
    final controllers = <int, TextEditingController>{
      for (final p in summary.categoryProgresses)
        p.category.id: TextEditingController(
          text: p.allocatedAmount > 0
              ? Formatters.plainNumber(p.allocatedAmount)
              : '',
        ),
    };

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
          final remaining = summary.maxIncomeCeiling - liveTotal;

          return DraggableScrollableSheet(
            expand: false,
            initialChildSize: 0.82,
            maxChildSize: 0.95,
            builder: (ctx, scrollCtrl) => Padding(
              padding: EdgeInsets.fromLTRB(
                16,
                14,
                16,
                MediaQuery.viewInsetsOf(ctx).bottom + 16,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'Atur Alokasi Budget',
                        style: Theme.of(ctx)
                            .textTheme
                            .titleMedium
                            ?.copyWith(fontWeight: FontWeight.w700),
                      ),
                      IconButton(
                        icon: const Icon(Icons.close_rounded),
                        onPressed: () => Navigator.pop(ctx),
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
                            const Text('Max Penghasilan',
                                style: TextStyle(fontSize: 11)),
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
                                  ? 'Sisa Belum Dialokasi'
                                  : 'Melebihi Plafon',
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
                        const Text(
                          'NEEDS (Kebutuhan)',
                          style: TextStyle(
                            fontWeight: FontWeight.w800,
                            color: AppColors.needs,
                          ),
                        ),
                        const SizedBox(height: 8),
                        ...summary.needsProgresses.map(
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
                                helperText:
                                    'Terpakai: ${Formatters.rupiah(item.spentAmount)}',
                              ),
                              onChanged: (_) => setSheetState(() {}),
                            ),
                          ),
                        ),
                        const SizedBox(height: 12),
                        const Text(
                          'WANTS (Keinginan)',
                          style: TextStyle(
                            fontWeight: FontWeight.w800,
                            color: AppColors.wants,
                          ),
                        ),
                        const SizedBox(height: 8),
                        ...summary.wantsProgresses.map(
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
                                helperText:
                                    'Terpakai: ${Formatters.rupiah(item.spentAmount)}',
                              ),
                              onChanged: (_) => setSheetState(() {}),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),
                  FilledButton.icon(
                    onPressed: () async {
                      final map = <int, int>{
                        for (final kv in controllers.entries)
                          kv.key: Formatters.parseRupiah(kv.value.text),
                      };
                      await ref
                          .read(financeRepositoryProvider)
                          .saveBudgetAllocations(
                            periodType: summary.periodType,
                            year: summary.year,
                            month: summary.month,
                            categoryAllocations: map,
                          );
                      notifyDataChanged(ref);
                      if (ctx.mounted) Navigator.pop(ctx);
                    },
                    icon: const Icon(Icons.save_rounded),
                    label: const Text('Simpan Alokasi Budget'),
                  ),
                ],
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
    this.subLabel,
    this.subColor,
  });

  final String label;
  final String value;
  final Color? color;
  final String? subLabel;
  final Color? subColor;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
          ),
          const SizedBox(height: 2),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              style: TextStyle(
                fontWeight: FontWeight.w700,
                color: color,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
          if (subLabel != null) ...[
            const SizedBox(height: 2),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                subLabel!,
                style: TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w700,
                  color: subColor,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _SubSummaryCard extends StatelessWidget {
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
  Widget build(BuildContext context) {
    final ratio = allocated > 0
        ? (spent / allocated).clamp(0.0, 1.0)
        : (spent > 0 ? 1.0 : 0.0);
    final over = (allocated > 0 && spent > allocated) ||
        (allocated == 0 && spent > 0);
    final diff = allocated - spent;

    final statusText = allocated == 0
        ? (spent > 0 ? 'Over: ${Formatters.rupiah(spent)}' : 'Belum dianggarkan')
        : (diff < 0
            ? 'Over: ${Formatters.rupiah(diff.abs())}'
            : 'Sisa: ${Formatters.rupiah(diff)}');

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
              child: Text(
                Formatters.rupiah(spent),
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                      color: over ? AppColors.expense : null,
                    ),
              ),
            ),
            Text(
              'dari ${Formatters.rupiah(allocated)}',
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
