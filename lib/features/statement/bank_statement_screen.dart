import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/responsive/responsive_layout.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/daysheet_copyright_footer.dart';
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
    final methodsAsync = ref.watch(paymentMethodsProvider);
    final repo = ref.watch(financeRepositoryProvider);
    ref.watch(dataRevisionProvider);

    final methods = methodsAsync.valueOrNull ?? const <PaymentMethod>[];
    if (_selectedPaymentMethodId != null &&
        methods.isNotEmpty &&
        !methods.any((m) => m.id == _selectedPaymentMethodId)) {
      _selectedPaymentMethodId = null;
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('Rekening Koran'),
      ),
      body: FutureBuilder<BankStatementReport>(
        future: repo.getMonthlyBankStatement(
          year: _year,
          month: _month,
          paymentMethodId: _selectedPaymentMethodId,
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
                                                  _year, _month),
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
                              DropdownButtonFormField<int?>(
                                initialValue: _selectedPaymentMethodId,
                                isExpanded: true,
                                decoration: const InputDecoration(
                                  labelText: 'Pilih Rekening / Payment Method',
                                  prefixIcon: Icon(
                                      Icons.account_balance_rounded),
                                ),
                                items: [
                                  const DropdownMenuItem<int?>(
                                    value: null,
                                    child: Text('Semua Rekening (Gabungan)'),
                                  ),
                                  ...methods.map(
                                    (m) => DropdownMenuItem<int?>(
                                      value: m.id,
                                      child: Text('${m.name} (${m.cardType})'),
                                    ),
                                  ),
                                ],
                                onChanged: (v) => setState(
                                    () => _selectedPaymentMethodId = v),
                              ),
                              const SizedBox(height: 12),
                              Row(
                                children: [
                                  Expanded(
                                    child: FilledButton.icon(
                                      onPressed: (_busy || report == null)
                                          ? null
                                          : () => _downloadPdf(report),
                                      icon: const Icon(
                                          Icons.picture_as_pdf_rounded,
                                          size: 18),
                                      label: const Text('Unduh PDF'),
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: OutlinedButton.icon(
                                      onPressed: (_busy || report == null)
                                          ? null
                                          : () => _downloadExcel(report),
                                      icon: const Icon(Icons.table_view_rounded,
                                          size: 18),
                                      label: const Text('Unduh Excel'),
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
                        const Center(
                          child: Padding(
                            padding: EdgeInsets.all(28),
                            child: CircularProgressIndicator(),
                          ),
                        )
                      else if (snapshot.hasError)
                        Card(
                          child: Padding(
                            padding: const EdgeInsets.all(16),
                            child: Text('Gagal memuat mutasi: ${snapshot.error}'),
                          ),
                        )
                      else if (report != null) ...[
                        // Kartu Ringkasan Saldo Sebelumnya -> Debit/Kredit -> Sisa Saldo
                        _buildSummaryCard(context, report),
                        const SizedBox(height: 14),

                        // Tabel Mutasi Rekening Koran (Tanggal | Keterangan | Debit | Kredit | Sisa Saldo)
                        _buildMutasiTableCard(context, report),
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
    );
  }

  Widget _buildSummaryCard(BuildContext context, BankStatementReport report) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        gradient: AppColors.appBarGradient(context),
        borderRadius: BorderRadius.circular(22),
        boxShadow: AppColors.floatingCardShadow(context),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(
                  color: AppColors.gold,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: const Text(
                  'MUTASI',
                  style: TextStyle(
                    color: Color(0xFF1A1400),
                    fontSize: 9.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  '${report.accountLabel} • ${Formatters.monthYear(report.year, report.month)}',
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: _StatementStat(
                  label: 'Saldo Sebelumnya',
                  value: Formatters.rupiah(report.openingBalance),
                  color: Colors.white,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _StatementStat(
                  label: 'Sisa Saldo Akhir',
                  value: Formatters.rupiah(report.closingBalance),
                  color: const Color(0xFF93C5FD),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Container(height: 1, color: Colors.white.withValues(alpha: 0.08)),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: _StatementStat(
                  label: 'Total Kredit (Masuk)',
                  value: '+${Formatters.rupiah(report.totalCredit)}',
                  color: const Color(0xFF86EFAC),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _StatementStat(
                  label: 'Total Debit (Keluar)',
                  value: '-${Formatters.rupiah(report.totalDebit)}',
                  color: const Color(0xFFFDA4AF),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Text(
              'Terbilang: ${Formatters.terbilangRupiah(report.closingBalance)}',
              style: const TextStyle(
                color: Colors.white,
                fontSize: 11.5,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMutasiTableCard(
    BuildContext context,
    BankStatementReport report,
  ) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final startIso = Formatters.isoDate(DateTime(report.year, report.month, 1));

    return Card(
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
            color: isDark
                ? const Color(0xFF1F2535)
                : const Color(0xFF14171F),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  'Daftar Mutasi Rekening',
                  style: TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w700,
                    fontSize: 14,
                  ),
                ),
                Text(
                  '${report.lines.length} baris',
                  style: const TextStyle(
                    color: Colors.white70,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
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
                isDark
                    ? const Color(0xFF1A202E)
                    : const Color(0xFFF1F5F9),
              ),
              columns: const [
                DataColumn(
                  label: Text('Tanggal',
                      style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12)),
                ),
                DataColumn(
                  label: Text('Keterangan',
                      style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12)),
                ),
                DataColumn(
                  numeric: true,
                  label: Text('Debit',
                      style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12)),
                ),
                DataColumn(
                  numeric: true,
                  label: Text('Kredit',
                      style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12)),
                ),
                DataColumn(
                  numeric: true,
                  label: Text('Sisa Saldo',
                      style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12)),
                ),
              ],
              rows: [
                // Baris Pembuka: Saldo Sebelumnya
                DataRow(
                  color: WidgetStatePropertyAll(
                    isDark
                        ? Colors.white.withValues(alpha: 0.03)
                        : const Color(0xFFF8FAFC),
                  ),
                  cells: [
                    DataCell(Text(startIso,
                        style: const TextStyle(
                            fontSize: 12, fontWeight: FontWeight.w600))),
                    const DataCell(
                      Text(
                        'SALDO SEBELUMNYA',
                        style: TextStyle(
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
                          line.date,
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
                  'Tidak ada mutasi pada bulan ini. Saldo tetap ${Formatters.rupiah(report.closingBalance)}.',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Future<void> _pickMonthYear(BuildContext context) async {
    var tempYear = _year;
    var tempMonth = _month;
    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('Pilih Bulan Rekening Koran'),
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
                  _year = tempYear;
                  _month = tempMonth;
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

  Future<void> _downloadPdf(BankStatementReport report) async {
    setState(() => _busy = true);
    try {
      final export = ExportService(ref.read(financeRepositoryProvider));
      await export.exportAndShareBankStatementPdf(
        year: _year,
        month: _month,
        paymentMethodId: _selectedPaymentMethodId,
        accountSlug: report.accountLabel,
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Gagal unduh PDF Rekening Koran: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _downloadExcel(BankStatementReport report) async {
    setState(() => _busy = true);
    try {
      final export = ExportService(ref.read(financeRepositoryProvider));
      await export.exportAndShareBankStatementExcel(
        year: _year,
        month: _month,
        paymentMethodId: _selectedPaymentMethodId,
        accountSlug: report.accountLabel,
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Gagal unduh Excel Rekening Koran: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }
}

class _StatementStat extends StatelessWidget {
  const _StatementStat({
    required this.label,
    required this.value,
    required this.color,
  });

  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(color: Color(0xFF94A3B8), fontSize: 11),
        ),
        const SizedBox(height: 3),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(
            value,
            style: TextStyle(
              color: color,
              fontSize: 15,
              fontWeight: FontWeight.w800,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ),
      ],
    );
  }
}
