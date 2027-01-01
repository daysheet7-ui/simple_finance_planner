import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/responsive/responsive_layout.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/daysheet_copyright_footer.dart';
import '../../core/widgets/fimo_app_tour.dart';
import '../../core/widgets/fimo_dropdown_field.dart';
import '../../core/widgets/fimo_logo_loader.dart';
import '../../core/widgets/payment_bank_card.dart';
import '../../core/widgets/saved_file_sheet.dart';
import '../../data/database/app_database.dart';
import '../../data/models/finance_models.dart';
import '../../providers/app_providers.dart';
import '../../services/export_service.dart';

/// Halaman Laporan Rekening Koran Bulanan ala Bank / ATM:
/// Bisa pilih Bulan & Payment Method, lihat preview mutasi (Tanggal, Debit, Kredit,
/// Saldo Sebelumnya, Sisa Saldo), dan unduh dalam format PDF atau Excel.
class BankStatementScreen extends ConsumerStatefulWidget {
  const BankStatementScreen({
    super.key,
    this.initialPaymentMethodId,
  });

  final int? initialPaymentMethodId;

  @override
  ConsumerState<BankStatementScreen> createState() =>
      _BankStatementScreenState();
}

class _BankStatementScreenState extends ConsumerState<BankStatementScreen> {
  late int _year;
  late int _month;
  int? _selectedPaymentMethodId; // null = Semua Rekening
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _year = now.year;
    _month = now.month;
    _selectedPaymentMethodId = widget.initialPaymentMethodId;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      ref
          .read(appTourProvider.notifier)
          .triggerContextualTourIfNeeded(FimoMiniTourIds.statement);
    });
  }

  void _changeMonth(int delta) {
    final d = DateTime(_year, _month + delta, 1);
    setState(() {
      _year = d.year;
      _month = d.month;
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final s = ref.watch(appStringsProvider);
    final methodsAsync = ref.watch(orderedPaymentMethodsAsyncProvider);
    final repo = ref.watch(financeRepositoryProvider);
    ref.watch(dataRevisionProvider);

    final methods = methodsAsync.valueOrNull ?? const <PaymentMethod>[];
    if (_selectedPaymentMethodId != null &&
        methods.isNotEmpty &&
        !methods.any((m) => m.id == _selectedPaymentMethodId)) {
      _selectedPaymentMethodId = null;
    }

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: AppColors.pageBackdropGradient(context),
        ),
        child: Scaffold(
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
            title: Text(s.tr('Rekening Koran', 'Bank Statement')),
          ),
          body: FutureBuilder<BankStatementReport>(
        future: repo.getMonthlyBankStatement(
          year: _year,
          month: _month,
          paymentMethodId: _selectedPaymentMethodId,
          isEn: s.isEn,
        ),
        builder: (context, snapshot) {
          final report = snapshot.data;

          return ListView(
            padding: EdgeInsets.fromLTRB(
              ResponsiveLayout.horizontalPadding(context),
              8,
              ResponsiveLayout.horizontalPadding(context),
              36,
            ),
            children: [
              Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 1100),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // Pemilih Bulan & Rekening
                      Card(
                        child: Padding(
                          padding: const EdgeInsets.all(14),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Row(
                                children: [
                                  IconButton(
                                    visualDensity: VisualDensity.compact,
                                    onPressed: () => _changeMonth(-1),
                                    icon: const Icon(Icons.chevron_left_rounded),
                                  ),
                                  Expanded(
                                    child: InkWell(
                                      borderRadius: BorderRadius.circular(12),
                                      onTap: () => _pickMonthYear(context),
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(
                                            vertical: 10),
                                        alignment: Alignment.center,
                                        decoration: BoxDecoration(
                                          border: Border.all(
                                              color: theme.dividerColor),
                                          borderRadius:
                                              BorderRadius.circular(12),
                                        ),
                                        child: Row(
                                          mainAxisAlignment:
                                              MainAxisAlignment.center,
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            const Icon(
                                                Icons.calendar_month_rounded,
                                                size: 16),
                                            const SizedBox(width: 8),
                                            Text(
                                              Formatters.monthYear(
                                                _year,
                                                _month,
                                                isEn: s.isEn,
                                              ),
                                              style: theme.textTheme.titleSmall
                                                  ?.copyWith(
                                                fontWeight: FontWeight.w800,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ),
                                  IconButton(
                                    visualDensity: VisualDensity.compact,
                                    onPressed: () => _changeMonth(1),
                                    icon:
                                        const Icon(Icons.chevron_right_rounded),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 12),
                              FimoDropdownField<int?>(
                                key: ValueKey<String>(
                                  'stmt_pm_${methods.length}_${_selectedPaymentMethodId ?? "all"}',
                                ),
                                initialValue: methods.any(
                                  (m) => m.id == _selectedPaymentMethodId,
                                )
                                    ? _selectedPaymentMethodId
                                    : null,
                                isExpanded: true,
                                decoration: InputDecoration(
                                  labelText: s.tr(
                                    'Pilih Dompet Keuangan / Rekening',
                                    'Select Wallet / Account',
                                  ),
                                  prefixIcon: const Icon(
                                    Icons.account_balance_rounded,
                                  ),
                                ),
                                items: [
                                  DropdownMenuItem<int?>(
                                    value: null,
                                    child: Text(
                                      s.tr(
                                        'Semua Dompet (Gabungan)',
                                        'All Wallets (Combined)',
                                      ),
                                    ),
                                  ),
                                  ...methods.map(
                                    (m) => DropdownMenuItem<int?>(
                                      value: m.id,
                                      child: Text(
                                        '${m.name} (${CardStyleCatalog.localizedCardType(m.cardType, isEn: s.isEn)})',
                                      ),
                                    ),
                                  ),
                                ],
                                onChanged: (v) => setState(
                                    () => _selectedPaymentMethodId = v),
                              ),
                              const SizedBox(height: 12),
                              Row(
                                key: FimoTourKeys.statementExportRow,
                                children: [
                                  Expanded(
                                    child: FilledButton.icon(
                                      key: const Key('statement_export_pdf_btn'),
                                      style: FilledButton.styleFrom(
                                        minimumSize: const Size(0, 46),
                                        fixedSize: const Size.fromHeight(46),
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 10,
                                        ),
                                      ),
                                      onPressed: (_busy || report == null)
                                          ? null
                                          : () => _downloadPdf(report),
                                      icon: const Icon(
                                        Icons.picture_as_pdf_rounded,
                                        size: 18,
                                      ),
                                      label: FittedBox(
                                        fit: BoxFit.scaleDown,
                                        child: Text(
                                          s.tr('Unduh PDF', 'Download PDF'),
                                          maxLines: 1,
                                        ),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: OutlinedButton.icon(
                                      key: const Key(
                                          'statement_export_excel_btn'),
                                      style: OutlinedButton.styleFrom(
                                        minimumSize: const Size(0, 46),
                                        fixedSize: const Size.fromHeight(46),
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 10,
                                        ),
                                      ),
                                      onPressed: (_busy || report == null)
                                          ? null
                                          : () => _downloadExcel(report),
                                      icon: const Icon(
                                        Icons.table_view_rounded,
                                        size: 18,
                                      ),
                                      label: FittedBox(
                                        fit: BoxFit.scaleDown,
                                        child: Text(
                                          s.tr('Unduh Excel', 'Download Excel'),
                                          maxLines: 1,
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              if (_busy) ...[
                                const SizedBox(height: 10),
                                const LinearProgressIndicator(),
                              ],
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 14),

                      if (snapshot.connectionState == ConnectionState.waiting &&
                          report == null)
                        Center(
                          child: Padding(
                            padding: const EdgeInsets.all(28),
                            child: FimoLogoLoader(
                              width: 88,
                              message: s.tr(
                                'Menyiapkan mutasi rekening...',
                                'Preparing bank statement...',
                              ),
                            ),
                          ),
                        )
                      else if (snapshot.hasError)
                        Card(
                          child: Padding(
                            padding: const EdgeInsets.all(16),
                            child: Text(
                              s.tr(
                                'Gagal memuat mutasi: ${snapshot.error}',
                                'Failed to load statement: ${snapshot.error}',
                              ),
                            ),
                          ),
                        )
                      else if (report != null) ...[
                        // Kartu Ringkasan Saldo Sebelumnya -> Debit/Kredit -> Sisa Saldo
                        _buildSummaryCard(context, report, s),
                        const SizedBox(height: 14),

                        // Tabel Mutasi Rekening Koran (Tanggal | Keterangan | Debit | Kredit | Sisa Saldo)
                        _buildMutasiTableCard(context, report, s),
                        const SizedBox(height: 18),
                        const DaysheetCopyrightFooter(),
                      ],
                    ],
                  ),
                ),
              ),
            ],
          );
        },
      ),
        ),
      ),
    );
  }

  Widget _buildSummaryCard(
    BuildContext context,
    BankStatementReport report,
    AppStrings s,
  ) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final primaryText = isDark ? AppColors.primaryLight : AppColors.primary;
    final accountLabel = report.localizedAccountLabel(isEn: s.isEn);

    return Container(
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
              // Header strip bertema selaras tanpa border bocor di sudut atas
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
                decoration: BoxDecoration(
                  gradient: AppColors.emeraldHeaderGradient(context),
                ),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 2.5,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.24),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    s.tr('MUTASI', 'STATEMENT'),
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 9.5,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.4,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    '$accountLabel • ${Formatters.monthYear(report.year, report.month, isEn: s.isEn)}',
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ],
            ),
          ),
          // Konten statistik di atas permukaan putih/gelap kontras tinggi
          Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: _StatementStatTile(
                        label: s.tr('Saldo Sebelumnya', 'Opening Balance'),
                        value: Formatters.rupiah(report.openingBalance),
                        valueColor: theme.colorScheme.onSurface,
                        bgColor: isDark
                            ? AppColors.darkSurfaceElevated
                            : AppColors.skySoftCard,
                        borderColor: isDark
                            ? AppColors.darkBorder
                            : AppColors.lightBorder,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _StatementStatTile(
                        label: s.tr('Sisa Saldo Akhir', 'Closing Balance'),
                        value: Formatters.rupiah(report.closingBalance),
                        valueColor: primaryText,
                        bgColor: isDark
                            ? const Color(0xFF10382F)
                            : AppColors.skyTint,
                        borderColor: primaryText.withValues(alpha: 0.32),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: _StatementStatTile(
                        label: s.tr('Total Kredit (Masuk)', 'Total Credit (In)'),
                        value: '+${Formatters.rupiah(report.totalCredit)}',
                        valueColor: AppColors.income,
                        bgColor: AppColors.bentoBg(context, AppColors.bentoSage),
                        borderColor: AppColors.income.withValues(alpha: 0.22),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _StatementStatTile(
                        label: s.tr('Total Debit (Keluar)', 'Total Debit (Out)'),
                        value: '-${Formatters.rupiah(report.totalDebit)}',
                        valueColor: AppColors.expense,
                        bgColor:
                            AppColors.bentoBg(context, AppColors.bentoBlush),
                        borderColor: AppColors.expense.withValues(alpha: 0.22),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 11),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 9,
                  ),
                  decoration: BoxDecoration(
                    color: isDark
                        ? AppColors.darkSurfaceElevated
                        : AppColors.skySoftCard,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color:
                          isDark ? AppColors.darkBorder : AppColors.lightBorder,
                    ),
                  ),
                  child: RichText(
                    text: TextSpan(
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontSize: 11.5,
                        height: 1.35,
                        color: theme.colorScheme.onSurface,
                      ),
                      children: [
                        TextSpan(
                          text: s.tr('Terbilang: ', 'In Words: '),
                          style: TextStyle(
                            fontWeight: FontWeight.w800,
                            color: primaryText,
                          ),
                        ),
                        TextSpan(
                          text: Formatters.terbilangRupiah(
                            report.closingBalance,
                            isEn: s.isEn,
                          ),
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
          ),
        ),
      ),
    );
  }

  Widget _buildMutasiTableCard(
    BuildContext context,
    BankStatementReport report,
    AppStrings s,
  ) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final startIso = Formatters.isoDate(DateTime(report.year, report.month, 1));

    return Container(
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
                      const Icon(
                        Icons.receipt_long_rounded,
                        color: Colors.white,
                        size: 17,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          s.tr('Daftar Mutasi Rekening', 'Statement Transactions'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w800,
                            fontSize: 14,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 9,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.22),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    s.tr(
                      '${report.lines.length} baris',
                      '${report.lines.length} rows',
                    ),
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
          ),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: DataTable(
              columnSpacing: 18,
              headingRowHeight: 40,
              dataRowMinHeight: 46,
              dataRowMaxHeight: 62,
              headingRowColor: WidgetStatePropertyAll(
                isDark ? AppColors.darkSurfaceElevated : AppColors.skyTint,
              ),
              columns: [
                DataColumn(
                  label: Text(
                    s.tr('Tanggal', 'Date'),
                    style: const TextStyle(
                        fontWeight: FontWeight.w700, fontSize: 12),
                  ),
                ),
                DataColumn(
                  label: Text(
                    s.tr('Keterangan', 'Description'),
                    style: const TextStyle(
                        fontWeight: FontWeight.w700, fontSize: 12),
                  ),
                ),
                const DataColumn(
                  numeric: true,
                  label: Text(
                    'Debit',
                    style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12),
                  ),
                ),
                DataColumn(
                  numeric: true,
                  label: Text(
                    s.tr('Kredit', 'Credit'),
                    style: const TextStyle(
                        fontWeight: FontWeight.w700, fontSize: 12),
                  ),
                ),
                DataColumn(
                  numeric: true,
                  label: Text(
                    s.tr('Sisa Saldo', 'Balance'),
                    style: const TextStyle(
                        fontWeight: FontWeight.w700, fontSize: 12),
                  ),
                ),
              ],
              rows: [
                // Baris Pembuka: Saldo Sebelumnya
                DataRow(
                  color: WidgetStatePropertyAll(
                    isDark
                        ? AppColors.darkSurfaceElevated.withValues(alpha: 0.65)
                        : AppColors.skySoftCard,
                  ),
                  cells: [
                    DataCell(Text(startIso,
                        style: const TextStyle(
                            fontSize: 12, fontWeight: FontWeight.w600))),
                    DataCell(
                      Text(
                        s.tr('SALDO SEBELUMNYA', 'OPENING BALANCE'),
                        style: const TextStyle(
                            fontSize: 12, fontWeight: FontWeight.w800),
                      ),
                    ),
                    const DataCell(Text('-', style: TextStyle(fontSize: 12))),
                    const DataCell(Text('-', style: TextStyle(fontSize: 12))),
                    DataCell(
                      Text(
                        Formatters.rupiah(report.openingBalance),
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                          fontFeatures: [FontFeature.tabularFigures()],
                        ),
                      ),
                    ),
                  ],
                ),
                // Baris Mutasi Bulan Ini
                ...report.lines.map(
                  (line) => DataRow(
                    cells: [
                      DataCell(
                        Text(
                          Formatters.dateSlashFromIso(line.date),
                          style: const TextStyle(
                            fontSize: 12,
                            fontFeatures: [FontFeature.tabularFigures()],
                          ),
                        ),
                      ),
                      DataCell(
                        ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 210),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                line.description,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              Text(
                                report.paymentMethod == null
                                    ? '${line.categoryOrType} • ${line.paymentMethodName}'
                                    : line.categoryOrType,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 10.5,
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      DataCell(
                        Text(
                          line.debit > 0 ? Formatters.rupiah(line.debit) : '-',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: line.debit > 0
                                ? FontWeight.w700
                                : FontWeight.w400,
                            color: line.debit > 0
                                ? AppColors.expense
                                : theme.colorScheme.onSurfaceVariant,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ),
                      DataCell(
                        Text(
                          line.credit > 0
                              ? Formatters.rupiah(line.credit)
                              : '-',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: line.credit > 0
                                ? FontWeight.w700
                                : FontWeight.w400,
                            color: line.credit > 0
                                ? AppColors.income
                                : theme.colorScheme.onSurfaceVariant,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ),
                      DataCell(
                        Text(
                          Formatters.rupiah(line.runningBalance),
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            fontFeatures: [FontFeature.tabularFigures()],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          if (report.lines.isEmpty)
            Padding(
              padding: const EdgeInsets.all(20),
              child: Center(
                child: Text(
                  s.tr(
                    'Tidak ada mutasi pada bulan ini. Saldo tetap ${Formatters.rupiah(report.closingBalance)}.',
                    'No transactions this month. Balance remains ${Formatters.rupiah(report.closingBalance)}.',
                  ),
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            ),
        ],
          ),
        ),
      ),
    );
  }

  Future<void> _pickMonthYear(BuildContext context) async {
    final s = ref.read(appStringsProvider);
    var tempYear = _year;
    var tempMonth = _month;
    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: Text(
            s.tr('Pilih Bulan Rekening Koran', 'Select Statement Month'),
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
                  _year = tempYear;
                  _month = tempMonth;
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

  Future<void> _downloadPdf(BankStatementReport report) async {
    final s = ref.read(appStringsProvider);
    final accountLabel = report.localizedAccountLabel(isEn: s.isEn);
    setState(() => _busy = true);
    try {
      final export = ExportService(ref.read(financeRepositoryProvider));
      final saved = await runWithGlobalLoading(
        ref,
        () => export.saveBankStatementPdfToAppFolder(
          year: _year,
          month: _month,
          paymentMethodId: _selectedPaymentMethodId,
          accountSlug: accountLabel,
          isEn: s.isEn,
        ),
        message: s.tr(
          'Menyimpan PDF Rekening Koran...',
          'Saving Bank Statement PDF...',
        ),
      );
      if (!mounted) return;
      showActionFeedback(
        ref,
        s.tr(
          'PDF Rekening Koran tersimpan di folder Download/fimo by daysheet',
          'Bank Statement PDF saved to Download/fimo by daysheet',
        ),
      );
      ref
          .read(appTourProvider.notifier)
          .notifyAction(FimoTourEvents.exportedStatement);
      await showSavedFileResultSheet(
        context,
        ref,
        savedFile: saved,
        title: s.tr('PDF Rekening Koran Tersimpan', 'Statement PDF Saved'),
        shareSubject: s.tr(
          'Rekening Koran $accountLabel (${Formatters.monthYear(_year, _month, isEn: false)})',
          'Bank Statement $accountLabel (${Formatters.monthYear(_year, _month, isEn: true)})',
        ),
        icon: Icons.picture_as_pdf_rounded,
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              s.tr(
                'Gagal unduh PDF Rekening Koran: $e',
                'Failed to download Bank Statement PDF: $e',
              ),
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _downloadExcel(BankStatementReport report) async {
    final s = ref.read(appStringsProvider);
    final accountLabel = report.localizedAccountLabel(isEn: s.isEn);
    setState(() => _busy = true);
    try {
      final export = ExportService(ref.read(financeRepositoryProvider));
      final saved = await runWithGlobalLoading(
        ref,
        () => export.saveBankStatementExcelToAppFolder(
          year: _year,
          month: _month,
          paymentMethodId: _selectedPaymentMethodId,
          accountSlug: accountLabel,
          isEn: s.isEn,
        ),
        message: s.tr(
          'Menyimpan Excel Rekening Koran...',
          'Saving Bank Statement Excel...',
        ),
      );
      if (!mounted) return;
      showActionFeedback(
        ref,
        s.tr(
          'Excel Rekening Koran tersimpan di folder Download/fimo by daysheet',
          'Bank Statement Excel saved to Download/fimo by daysheet',
        ),
      );
      ref
          .read(appTourProvider.notifier)
          .notifyAction(FimoTourEvents.exportedStatement);
      await showSavedFileResultSheet(
        context,
        ref,
        savedFile: saved,
        title: s.tr('Excel Rekening Koran Tersimpan', 'Statement Excel Saved'),
        shareSubject: s.tr(
          'Rekening Koran $accountLabel (${Formatters.monthYear(_year, _month, isEn: false)})',
          'Bank Statement $accountLabel (${Formatters.monthYear(_year, _month, isEn: true)})',
        ),
        icon: Icons.table_view_rounded,
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              s.tr(
                'Gagal unduh Excel Rekening Koran: $e',
                'Failed to download Bank Statement Excel: $e',
              ),
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }
}

class _StatementStatTile extends StatelessWidget {
  const _StatementStatTile({
    required this.label,
    required this.value,
    required this.valueColor,
    required this.bgColor,
    required this.borderColor,
  });

  final String label;
  final String value;
  final Color valueColor;
  final Color bgColor;
  final Color borderColor;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: borderColor, width: 0.9),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.labelSmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
              fontSize: 10.8,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 4),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              style: TextStyle(
                color: valueColor,
                fontSize: 14.5,
                fontWeight: FontWeight.w800,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
