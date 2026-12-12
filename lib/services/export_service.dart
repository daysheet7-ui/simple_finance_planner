import 'dart:typed_data';

import 'package:excel/excel.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import '../core/config/app_config.dart';
import '../core/utils/formatters.dart';
import '../data/models/finance_models.dart';
import '../data/repositories/finance_repository.dart';
import 'excel_share_helper.dart';

class ExportService {
  ExportService(this.repository);

  final FinanceRepository repository;

  /// Sanitasi karakter non-Latin1 agar font standar PDF (Helvetica) bebas warning.
  String _pdfSafe(String text) {
    return text
        .replaceAll('•', '-')
        .replaceAll('→', '->')
        .replaceAll('←', '<-')
        .replaceAll('—', '-')
        .replaceAll('–', '-')
        .replaceAll('“', '"')
        .replaceAll('”', '"')
        .replaceAll('‘', "'")
        .replaceAll('’', "'")
        .replaceAll('…', '...');
  }

  /// Menghasilkan bytes Excel (.xlsx) multi-sheet lengkap untuk periode yang dipilih.
  Future<Uint8List> buildExcelBytes({
    required DateTime startDate,
    required DateTime endDate,
  }) async {
    final startIso = Formatters.isoDate(startDate);
    final endIso = Formatters.isoDate(endDate);

    final filter = DashboardFilter(
      timeMode: DashboardTimeFilterMode.dateRange,
      startDate: startDate,
      endDate: endDate,
      selectedYear: startDate.year,
      selectedMonth: startDate.month,
    );

    final summary = await repository.getDashboardSummary(filter, recentLimit: 100);
    final balances = await repository.getPaymentMethodBalances();
    final incomes = await repository.getTransactionViewItems(
      type: 'income',
      startDateIso: startIso,
      endDateIso: endIso,
    );
    final expenses = await repository.getTransactionViewItems(
      type: 'expense',
      startDateIso: startIso,
      endDateIso: endIso,
    );
    final savingGoals = await repository.getSavingGoalSummaries();
    final savingEntries = await repository.getSavingEntryViewItems(
      startDateIso: startIso,
      endDateIso: endIso,
    );

    final excel = Excel.createExcel();
    final defaultSheet = excel.getDefaultSheet() ?? 'Sheet1';

    // -------------------------------------------------------------------------
    // SHEET 1: RINGKASAN
    // -------------------------------------------------------------------------
    final ringkasan = excel['Ringkasan'];
    if (defaultSheet != 'Ringkasan') {
      excel.delete(defaultSheet);
    }

    ringkasan.appendRow([TextCellValue(AppConfig.appName)]);
    ringkasan.appendRow([
      TextCellValue('Periode Laporan'),
      TextCellValue('${Formatters.dateShort(startDate)} s/d ${Formatters.dateShort(endDate)}'),
    ]);
    ringkasan.appendRow([
      TextCellValue('Tanggal Export'),
      TextCellValue(Formatters.dateFull(DateTime.now())),
    ]);
    ringkasan.appendRow([TextCellValue('')]);

    ringkasan.appendRow([TextCellValue('RINGKASAN ARUS KAS'), TextCellValue('NOMINAL (Rp)')]);
    ringkasan.appendRow([TextCellValue('Total Pemasukan'), IntCellValue(summary.totalIncome)]);
    ringkasan.appendRow([TextCellValue('Total Pengeluaran'), IntCellValue(summary.totalExpense)]);
    ringkasan.appendRow([TextCellValue('  - Pengeluaran Needs'), IntCellValue(summary.totalNeedsExpense)]);
    ringkasan.appendRow([TextCellValue('  - Pengeluaran Wants'), IntCellValue(summary.totalWantsExpense)]);
    ringkasan.appendRow([TextCellValue('  - Pengeluaran Withdraw Saving'), IntCellValue(summary.totalSavingWithdrawExpense)]);
    ringkasan.appendRow([TextCellValue('Selisih (Net Cashflow)'), IntCellValue(summary.netCashflow)]);
    ringkasan.appendRow([TextCellValue('')]);

    ringkasan.appendRow([
      TextCellValue('SALDO BERJALAN PAYMENT METHOD'),
      TextCellValue('Saldo Awal'),
      TextCellValue('Tgl Saldo Awal'),
      TextCellValue('Saldo Real'),
      TextCellValue('Uang Saving di Dalamnya'),
      TextCellValue('Saldo Bebas'),
    ]);
    for (final b in balances) {
      ringkasan.appendRow([
        TextCellValue(b.paymentMethod.name),
        IntCellValue(b.paymentMethod.initialBalance),
        TextCellValue(b.paymentMethod.initialBalanceDate),
        IntCellValue(b.realBalance),
        IntCellValue(b.totalSavingAllocated),
        IntCellValue(b.freeBalance),
      ]);
    }

    // -------------------------------------------------------------------------
    // SHEET 2: INCOME
    // -------------------------------------------------------------------------
    final incomeSheet = excel['Income'];
    incomeSheet.appendRow([
      TextCellValue('Tanggal'),
      TextCellValue('Deskripsi'),
      TextCellValue('Kategori'),
      TextCellValue('Nominal (Rp)'),
      TextCellValue('Payment Method'),
    ]);
    for (final item in incomes) {
      incomeSheet.appendRow([
        TextCellValue(item.transaction.date),
        TextCellValue(item.transaction.description),
        TextCellValue(item.category.name),
        IntCellValue(item.transaction.amount),
        TextCellValue(item.paymentMethod.name),
      ]);
    }

    // -------------------------------------------------------------------------
    // SHEET 3: EXPENSES
    // -------------------------------------------------------------------------
    final expenseSheet = excel['Expenses'];
    expenseSheet.appendRow([
      TextCellValue('Tanggal'),
      TextCellValue('Sub Tipe'),
      TextCellValue('Deskripsi'),
      TextCellValue('Kategori'),
      TextCellValue('Nominal (Rp)'),
      TextCellValue('Payment Method'),
      TextCellValue('Pakai Saldo Saving'),
    ]);
    for (final item in expenses) {
      expenseSheet.appendRow([
        TextCellValue(item.transaction.date),
        TextCellValue((item.category.expenseSubType ?? '').toUpperCase()),
        TextCellValue(item.transaction.description),
        TextCellValue(item.category.name),
        IntCellValue(item.transaction.amount),
        TextCellValue(item.paymentMethod.name),
        TextCellValue(item.savingGoal?.name ?? '-'),
      ]);
    }

    // -------------------------------------------------------------------------
    // SHEET 4: SAVING
    // -------------------------------------------------------------------------
    final savingSheet = excel['Saving'];
    savingSheet.appendRow([
      TextCellValue('TARGET SAVING'),
      TextCellValue('Target (Rp)'),
      TextCellValue('Terkumpul (Rp)'),
      TextCellValue('Terpakai (Rp)'),
      TextCellValue('Sisa Target (Rp)'),
      TextCellValue('Rincian Split Payment Method'),
    ]);
    for (final g in savingGoals) {
      final splitText = g.methodSplits.isEmpty
          ? '-'
          : g.methodSplits
              .map((s) => '${s.paymentMethod.name}: ${Formatters.rupiah(s.amount)}')
              .join(' | ');
      savingSheet.appendRow([
        TextCellValue(g.goal.name),
        IntCellValue(g.goal.targetAmount),
        IntCellValue(g.currentSaved),
        IntCellValue(g.totalUsed),
        IntCellValue(g.remainingTarget),
        TextCellValue(splitText),
      ]);
    }

    savingSheet.appendRow([TextCellValue('')]);
    savingSheet.appendRow([
      TextCellValue('RIWAYAT SAVING (PERIODE)'),
      TextCellValue('Tipe'),
      TextCellValue('Deskripsi'),
      TextCellValue('Target Saving'),
      TextCellValue('Nominal (Rp)'),
      TextCellValue('Payment Method'),
    ]);
    for (final e in savingEntries) {
      final typeLabel = e.entry.entryType == 'withdraw'
          ? (e.entry.deductsRealBalance
              ? 'WITHDRAW (PENGELUARAN)'
              : 'WITHDRAW (KE SALDO BEBAS)')
          : (e.entry.entryType == 'transfer'
              ? 'PINDAH KARTU SAVING'
              : 'SETOR');
      final methodLabel = e.destinationPaymentMethod != null
          ? '${e.paymentMethod.name} -> ${e.destinationPaymentMethod!.name}'
          : e.paymentMethod.name;
      savingSheet.appendRow([
        TextCellValue(e.entry.date),
        TextCellValue(typeLabel),
        TextCellValue(e.entry.description),
        TextCellValue(e.goal.name),
        IntCellValue(e.entry.amount),
        TextCellValue(methodLabel),
      ]);
    }

    final encoded = excel.encode();
    if (encoded == null) {
      throw Exception('Gagal membuat file Excel.');
    }
    return Uint8List.fromList(encoded);
  }

  /// Export Excel ke file lokal & buka Share Sheet (Android/iOS) atau download (Web).
  Future<void> exportAndShareExcel({
    required DateTime startDate,
    required DateTime endDate,
  }) async {
    final bytes = await buildExcelBytes(startDate: startDate, endDate: endDate);
    final filename =
        'Laporan_Keuangan_${Formatters.isoDate(startDate)}_sd_${Formatters.isoDate(endDate)}.xlsx';
    await shareExcelBytes(
      bytes: bytes,
      filename: filename,
      subject:
          'Rekapan Keuangan (${Formatters.dateShort(startDate)} - ${Formatters.dateShort(endDate)})',
    );
  }

  /// Menghasilkan bytes PDF (.pdf) laporan rekapan keuangan 100% offline.
  Future<Uint8List> buildPdfBytes({
    required DateTime startDate,
    required DateTime endDate,
  }) async {
    final startIso = Formatters.isoDate(startDate);
    final endIso = Formatters.isoDate(endDate);

    final filter = DashboardFilter(
      timeMode: DashboardTimeFilterMode.dateRange,
      startDate: startDate,
      endDate: endDate,
      selectedYear: startDate.year,
      selectedMonth: startDate.month,
    );

    final summary = await repository.getDashboardSummary(filter, recentLimit: 100);
    final balances = await repository.getPaymentMethodBalances();
    final incomes = await repository.getTransactionViewItems(
      type: 'income',
      startDateIso: startIso,
      endDateIso: endIso,
    );
    final expenses = await repository.getTransactionViewItems(
      type: 'expense',
      startDateIso: startIso,
      endDateIso: endIso,
    );
    final savingGoals = await repository.getSavingGoalSummaries();

    final doc = pw.Document();
    const teal = PdfColor.fromInt(0xFF0F766E);
    const lightGray = PdfColor.fromInt(0xFFF1F5F9);
    const borderGray = PdfColor.fromInt(0xFFCBD5E1);

    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(28),
        footer: (context) => pw.Container(
          padding: const pw.EdgeInsets.only(top: 6),
          decoration: const pw.BoxDecoration(
            border: pw.Border(
              top: pw.BorderSide(color: borderGray, width: 0.5),
            ),
          ),
          child: pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              pw.Text(
                'Copyright © ${DateTime.now().year} daysheet.id  |  ${AppConfig.appName}',
                style: const pw.TextStyle(fontSize: 8.5, color: PdfColors.grey600),
              ),
              pw.Text(
                'Halaman ${context.pageNumber} dari ${context.pagesCount}',
                style: const pw.TextStyle(fontSize: 8.5, color: PdfColors.grey600),
              ),
            ],
          ),
        ),
        build: (context) => [
          // Header
          pw.Container(
            padding: const pw.EdgeInsets.all(14),
            decoration: pw.BoxDecoration(
              color: teal,
              borderRadius: pw.BorderRadius.circular(8),
            ),
            child: pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Text(
                      AppConfig.appName,
                      style: pw.TextStyle(
                        color: PdfColors.white,
                        fontSize: 16,
                        fontWeight: pw.FontWeight.bold,
                      ),
                    ),
                    pw.SizedBox(height: 4),
                    pw.Text(
                      'Rekapan Keuangan: ${Formatters.dateShort(startDate)} - ${Formatters.dateShort(endDate)}',
                      style: const pw.TextStyle(
                        color: PdfColors.white,
                        fontSize: 10,
                      ),
                    ),
                  ],
                ),
                pw.Text(
                  'Dicetak:\n${Formatters.dateShort(DateTime.now())}',
                  textAlign: pw.TextAlign.right,
                  style: const pw.TextStyle(color: PdfColors.white, fontSize: 9),
                ),
              ],
            ),
          ),
          pw.SizedBox(height: 16),

          // Summary Boxes
          pw.Row(
            children: [
              _pdfMetricBox('Total Pemasukan', Formatters.rupiah(summary.totalIncome), PdfColors.green700),
              pw.SizedBox(width: 8),
              _pdfMetricBox('Total Pengeluaran', Formatters.rupiah(summary.totalExpense), PdfColors.red700),
              pw.SizedBox(width: 8),
              _pdfMetricBox('Selisih Cashflow', Formatters.rupiah(summary.netCashflow, showSign: true), teal),
            ],
          ),
          pw.SizedBox(height: 8),
          pw.Text(
            'Rincian Pengeluaran: Needs ${Formatters.rupiah(summary.totalNeedsExpense)}  |  Wants ${Formatters.rupiah(summary.totalWantsExpense)}  |  WD Saving ${Formatters.rupiah(summary.totalSavingWithdrawExpense)}',
            style: const pw.TextStyle(fontSize: 9.5, color: PdfColors.grey700),
          ),
          pw.SizedBox(height: 16),

          // Saldo Berjalan per Payment Method
          pw.Text(
            'Saldo Berjalan Realtime per Payment Method',
            style: pw.TextStyle(fontSize: 12, fontWeight: pw.FontWeight.bold),
          ),
          pw.SizedBox(height: 6),
          pw.TableHelper.fromTextArray(
            headerDecoration: const pw.BoxDecoration(color: lightGray),
            headerStyle: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 9),
            cellStyle: const pw.TextStyle(fontSize: 9),
            border: pw.TableBorder.all(color: borderGray, width: 0.5),
            headers: ['Payment Method', 'Saldo Real', 'Uang Saving', 'Saldo Bebas'],
            data: balances
                .map((b) => [
                      b.paymentMethod.name,
                      Formatters.rupiah(b.realBalance),
                      Formatters.rupiah(b.totalSavingAllocated),
                      Formatters.rupiah(b.freeBalance),
                    ])
                .toList(),
          ),
          pw.SizedBox(height: 16),

          // Top Pengeluaran & Pemasukan
          if (summary.expenseByCategoryDesc.isNotEmpty) ...[
            pw.Text(
              'Pengeluaran per Kategori (Terbesar ke Terkecil)',
              style: pw.TextStyle(fontSize: 12, fontWeight: pw.FontWeight.bold),
            ),
            pw.SizedBox(height: 6),
            pw.TableHelper.fromTextArray(
              headerDecoration: const pw.BoxDecoration(color: lightGray),
              headerStyle: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 9),
              cellStyle: const pw.TextStyle(fontSize: 9),
              border: pw.TableBorder.all(color: borderGray, width: 0.5),
              headers: ['Kategori', 'Sub', 'Nominal', 'Porsi'],
              data: summary.expenseByCategoryDesc
                  .map((c) => [
                        c.category.name,
                        (c.category.expenseSubType ?? '-').toUpperCase(),
                        Formatters.rupiah(c.amount),
                        '${c.percentage.toStringAsFixed(1)}%',
                      ])
                  .toList(),
            ),
            pw.SizedBox(height: 16),
          ],

          if (summary.incomeByCategoryDesc.isNotEmpty) ...[
            pw.Text(
              'Pemasukan per Kategori (Terbesar ke Terkecil)',
              style: pw.TextStyle(fontSize: 12, fontWeight: pw.FontWeight.bold),
            ),
            pw.SizedBox(height: 6),
            pw.TableHelper.fromTextArray(
              headerDecoration: const pw.BoxDecoration(color: lightGray),
              headerStyle: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 9),
              cellStyle: const pw.TextStyle(fontSize: 9),
              border: pw.TableBorder.all(color: borderGray, width: 0.5),
              headers: ['Kategori', 'Nominal', 'Porsi'],
              data: summary.incomeByCategoryDesc
                  .map((c) => [
                        c.category.name,
                        Formatters.rupiah(c.amount),
                        '${c.percentage.toStringAsFixed(1)}%',
                      ])
                  .toList(),
            ),
            pw.SizedBox(height: 16),
          ],

          // Saving Targets
          if (savingGoals.isNotEmpty) ...[
            pw.Text(
              'Status Target Saving',
              style: pw.TextStyle(fontSize: 12, fontWeight: pw.FontWeight.bold),
            ),
            pw.SizedBox(height: 6),
            pw.TableHelper.fromTextArray(
              headerDecoration: const pw.BoxDecoration(color: lightGray),
              headerStyle: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 9),
              cellStyle: const pw.TextStyle(fontSize: 8.5),
              border: pw.TableBorder.all(color: borderGray, width: 0.5),
              headers: ['Target', 'Target Nominal', 'Terkumpul', 'Sisa', 'Split Payment Method'],
              data: savingGoals
                  .map((g) => [
                        g.goal.name,
                        Formatters.rupiah(g.goal.targetAmount),
                        Formatters.rupiah(g.currentSaved),
                        Formatters.rupiah(g.remainingTarget),
                        g.methodSplits.isEmpty
                            ? '-'
                            : g.methodSplits
                                .map((s) =>
                                    '${s.paymentMethod.name}: ${Formatters.rupiah(s.amount)}')
                                .join(', '),
                      ])
                  .toList(),
            ),
            pw.SizedBox(height: 16),
          ],

          // Detail Income
          if (incomes.isNotEmpty) ...[
            pw.Text(
              'Rincian Pemasukan (${incomes.length} transaksi)',
              style: pw.TextStyle(fontSize: 12, fontWeight: pw.FontWeight.bold),
            ),
            pw.SizedBox(height: 6),
            pw.TableHelper.fromTextArray(
              headerDecoration: const pw.BoxDecoration(color: lightGray),
              headerStyle: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 8.5),
              cellStyle: const pw.TextStyle(fontSize: 8.5),
              border: pw.TableBorder.all(color: borderGray, width: 0.5),
              headers: ['Tanggal', 'Deskripsi', 'Kategori', 'Method', 'Nominal'],
              data: incomes
                  .map((i) => [
                        i.transaction.date,
                        _pdfSafe(i.transaction.description),
                        _pdfSafe(i.category.name),
                        _pdfSafe(i.paymentMethod.name),
                        Formatters.rupiah(i.transaction.amount),
                      ])
                  .toList(),
            ),
            pw.SizedBox(height: 16),
          ],

          // Detail Expenses
          if (expenses.isNotEmpty) ...[
            pw.Text(
              'Rincian Pengeluaran (${expenses.length} transaksi)',
              style: pw.TextStyle(fontSize: 12, fontWeight: pw.FontWeight.bold),
            ),
            pw.SizedBox(height: 6),
            pw.TableHelper.fromTextArray(
              headerDecoration: const pw.BoxDecoration(color: lightGray),
              headerStyle: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 8.5),
              cellStyle: const pw.TextStyle(fontSize: 8.5),
              border: pw.TableBorder.all(color: borderGray, width: 0.5),
              headers: ['Tanggal', 'Sub', 'Deskripsi', 'Kategori', 'Method', 'Nominal'],
              data: expenses
                  .map((e) => [
                        e.transaction.date,
                        (e.category.expenseSubType ?? '-').toUpperCase(),
                        _pdfSafe(e.savingGoal != null
                            ? '${e.transaction.description} [Saving: ${e.savingGoal!.name}]'
                            : e.transaction.description),
                        _pdfSafe(e.category.name),
                        _pdfSafe(e.paymentMethod.name),
                        Formatters.rupiah(e.transaction.amount),
                      ])
                  .toList(),
            ),
          ],
        ],
      ),
    );

    return doc.save();
  }

  pw.Widget _pdfMetricBox(String label, String value, PdfColor accent) {
    return pw.Expanded(
      child: pw.Container(
        padding: const pw.EdgeInsets.all(10),
        decoration: pw.BoxDecoration(
          border: pw.Border.all(color: PdfColors.grey300),
          borderRadius: pw.BorderRadius.circular(6),
        ),
        child: pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Text(label,
                style: const pw.TextStyle(fontSize: 8.5, color: PdfColors.grey700)),
            pw.SizedBox(height: 4),
            pw.Text(
              value,
              style: pw.TextStyle(
                fontSize: 11,
                fontWeight: pw.FontWeight.bold,
                color: accent,
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Export PDF & buka preview/share/print native (100% offline).
  Future<void> exportAndSharePdf({
    required DateTime startDate,
    required DateTime endDate,
  }) async {
    final bytes = await buildPdfBytes(startDate: startDate, endDate: endDate);
    final filename =
        'Laporan_Keuangan_${Formatters.isoDate(startDate)}_sd_${Formatters.isoDate(endDate)}.pdf';
    await Printing.sharePdf(bytes: bytes, filename: filename);
  }

  // ===========================================================================
  // REKENING KORAN BULANAN (PDF & EXCEL ALA BANK / ATM)
  // ===========================================================================

  Future<Uint8List> buildBankStatementPdfBytes({
    required int year,
    required int month,
    int? paymentMethodId,
  }) async {
    final report = await repository.getMonthlyBankStatement(
      year: year,
      month: month,
      paymentMethodId: paymentMethodId,
    );

    final startDate = DateTime(year, month, 1);
    final endDate = DateTime(year, month + 1, 0);
    final now = DateTime.now();
    final doc = pw.Document(
      title:
          'Rekening Koran ${report.accountLabel} - ${Formatters.monthYear(year, month)}',
      author: 'daysheet.id',
      creator: '${AppConfig.appName} by daysheet.id',
    );

    // Palet Formal Monokrom Hitam-Putih (Editorial Bank Statement)
    const inkBlack = PdfColor.fromInt(0xFF111111);
    const charcoal = PdfColor.fromInt(0xFF27272A);
    const darkGray = PdfColor.fromInt(0xFF3F3F46);
    const mutedGray = PdfColor.fromInt(0xFF71717A);
    const borderDark = PdfColor.fromInt(0xFF27272A);
    const borderSoft = PdfColor.fromInt(0xFFD4D4D8);
    const fillLight = PdfColor.fromInt(0xFFF4F4F5);
    const fillZebra = PdfColor.fromInt(0xFFFAFAFA);

    final netDelta = report.totalCredit - report.totalDebit;
    final terbilangAkhir = Formatters.terbilangRupiah(report.closingBalance);

    pw.Widget buildSummaryBox({
      required String label,
      required String value,
      bool inverted = false,
    }) {
      return pw.Expanded(
        child: pw.Container(
          padding: const pw.EdgeInsets.symmetric(horizontal: 10, vertical: 9),
          decoration: pw.BoxDecoration(
            color: inverted ? inkBlack : PdfColors.white,
            borderRadius: pw.BorderRadius.circular(3),
            border: pw.Border.all(
              color: inverted ? inkBlack : borderSoft,
              width: inverted ? 1.0 : 0.8,
            ),
          ),
          child: pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Text(
                label,
                style: pw.TextStyle(
                  fontSize: 7.2,
                  fontWeight: pw.FontWeight.bold,
                  color: inverted ? const PdfColor.fromInt(0xFFD4D4D8) : mutedGray,
                  letterSpacing: 0.3,
                ),
              ),
              pw.SizedBox(height: 4),
              pw.Text(
                value,
                style: pw.TextStyle(
                  fontSize: 10.2,
                  fontWeight: pw.FontWeight.bold,
                  color: inverted ? PdfColors.white : inkBlack,
                ),
              ),
            ],
          ),
        ),
      );
    }

    pw.Widget cellText(
      String text, {
      pw.TextAlign align = pw.TextAlign.left,
      PdfColor color = inkBlack,
      double size = 7.6,
      bool bold = false,
    }) {
      return pw.Padding(
        padding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 6),
        child: pw.Text(
          _pdfSafe(text),
          textAlign: align,
          style: pw.TextStyle(
            fontSize: size,
            fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal,
            color: color,
          ),
        ),
      );
    }

    final tableRows = <pw.TableRow>[
      // Header Tabel Hitam Solid (berulang di setiap halaman)
      pw.TableRow(
        repeat: true,
        decoration: const pw.BoxDecoration(color: inkBlack),
        children: [
          cellText('TANGGAL', color: PdfColors.white, size: 7.6, bold: true),
          cellText('KETERANGAN', color: PdfColors.white, size: 7.6, bold: true),
          cellText('DEBIT',
              align: pw.TextAlign.right,
              color: PdfColors.white,
              size: 7.6,
              bold: true),
          cellText('KREDIT',
              align: pw.TextAlign.right,
              color: PdfColors.white,
              size: 7.6,
              bold: true),
          cellText('SISA SALDO',
              align: pw.TextAlign.right,
              color: PdfColors.white,
              size: 7.6,
              bold: true),
        ],
      ),
      // Baris 1: Saldo Sebelumnya (Awal Bulan)
      pw.TableRow(
        decoration: const pw.BoxDecoration(color: fillLight),
        children: [
          cellText(Formatters.isoDate(startDate), color: inkBlack, bold: true),
          pw.Padding(
            padding: const pw.EdgeInsets.symmetric(horizontal: 7, vertical: 6.5),
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Text(
                  'SALDO SEBELUMNYA (AWAL BULAN)',
                  style: pw.TextStyle(
                    fontSize: 8.1,
                    fontWeight: pw.FontWeight.bold,
                    color: inkBlack,
                  ),
                ),
                pw.Text(
                  'Saldo pembuka periode ${Formatters.monthYear(year, month)}',
                  style: const pw.TextStyle(fontSize: 7.1, color: mutedGray),
                ),
              ],
            ),
          ),
          cellText('-', align: pw.TextAlign.right, color: mutedGray),
          cellText('-', align: pw.TextAlign.right, color: mutedGray),
          cellText(
            Formatters.rupiah(report.openingBalance),
            align: pw.TextAlign.right,
            color: inkBlack,
            bold: true,
          ),
        ],
      ),
      // Baris Mutasi Kronologis (Monokrom Tajam)
      ...report.lines.asMap().entries.map((entry) {
        final idx = entry.key;
        final line = entry.value;
        final desc = report.paymentMethod == null
            ? '${line.description} [${line.paymentMethodName}]'
            : line.description;

        return pw.TableRow(
          decoration: pw.BoxDecoration(
            color: idx.isEven ? PdfColors.white : fillZebra,
          ),
          children: [
            cellText(line.date, color: darkGray, size: 7.9),
            pw.Padding(
              padding: const pw.EdgeInsets.symmetric(horizontal: 7, vertical: 6),
              child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Text(
                    _pdfSafe(desc),
                    style: pw.TextStyle(
                      fontSize: 8.2,
                      fontWeight: pw.FontWeight.bold,
                      color: inkBlack,
                    ),
                  ),
                  pw.SizedBox(height: 1.5),
                  pw.Text(
                    _pdfSafe(line.categoryOrType),
                    style: const pw.TextStyle(
                      fontSize: 7.1,
                      color: mutedGray,
                    ),
                  ),
                ],
              ),
            ),
            cellText(
              line.debit > 0 ? Formatters.rupiah(line.debit) : '-',
              align: pw.TextAlign.right,
              color: line.debit > 0 ? inkBlack : mutedGray,
              bold: line.debit > 0,
            ),
            cellText(
              line.credit > 0 ? Formatters.rupiah(line.credit) : '-',
              align: pw.TextAlign.right,
              color: line.credit > 0 ? charcoal : mutedGray,
              bold: line.credit > 0,
            ),
            cellText(
              Formatters.rupiah(line.runningBalance),
              align: pw.TextAlign.right,
              color: inkBlack,
              bold: true,
            ),
          ],
        );
      }),
    ];

    final statementTheme = pw.ThemeData.withFont(
      base: pw.Font.courier(),
      bold: pw.Font.courierBold(),
      italic: pw.Font.courierOblique(),
      boldItalic: pw.Font.courierBoldOblique(),
    );

    doc.addPage(
      pw.MultiPage(
        theme: statementTheme,
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.fromLTRB(26, 26, 26, 24),
        footer: (context) => pw.Container(
          margin: const pw.EdgeInsets.only(top: 10),
          padding: const pw.EdgeInsets.only(top: 6),
          decoration: const pw.BoxDecoration(
            border: pw.Border(
              top: pw.BorderSide(color: borderSoft, width: 0.7),
            ),
          ),
          child: pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              pw.Text(
                'Copyright © ${now.year} daysheet.id  |  ${AppConfig.appName}',
                style: const pw.TextStyle(fontSize: 7.8, color: mutedGray),
              ),
              pw.Text(
                'Halaman ${context.pageNumber} dari ${context.pagesCount}',
                style: pw.TextStyle(
                  fontSize: 7.8,
                  fontWeight: pw.FontWeight.bold,
                  color: darkGray,
                ),
              ),
            ],
          ),
        ),
        build: (context) => [
          // 1. Kop Surat Formal Hitam-Putih (Editorial Bank Statement Header)
          pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            crossAxisAlignment: pw.CrossAxisAlignment.end,
            children: [
              pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Text(
                    'REKENING KORAN',
                    style: pw.TextStyle(
                      color: inkBlack,
                      fontSize: 18,
                      fontWeight: pw.FontWeight.bold,
                      letterSpacing: 1.0,
                    ),
                  ),
                  pw.SizedBox(height: 3),
                  pw.Text(
                    'LAPORAN MUTASI BULANAN  |  ${Formatters.monthYear(year, month).toUpperCase()}',
                    style: pw.TextStyle(
                      color: mutedGray,
                      fontSize: 8.2,
                      fontWeight: pw.FontWeight.bold,
                      letterSpacing: 0.5,
                    ),
                  ),
                ],
              ),
              pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.end,
                children: [
                  pw.Text(
                    'daysheet.id',
                    style: pw.TextStyle(
                      color: inkBlack,
                      fontSize: 12,
                      fontWeight: pw.FontWeight.bold,
                      letterSpacing: 0.3,
                    ),
                  ),
                  pw.SizedBox(height: 2),
                  pw.Text(
                    AppConfig.appName,
                    style: const pw.TextStyle(color: darkGray, fontSize: 8.2),
                  ),
                  pw.Text(
                    'Dicetak: ${Formatters.dateShort(now)}',
                    style: const pw.TextStyle(color: mutedGray, fontSize: 7.6),
                  ),
                ],
              ),
            ],
          ),
          pw.SizedBox(height: 8),
          // Garis Ganda Formal (Double Hairline Rule)
          pw.Container(height: 1.8, color: inkBlack),
          pw.SizedBox(height: 2),
          pw.Container(height: 0.5, color: inkBlack),
          pw.SizedBox(height: 12),

          // 2. Informasi Rekening & Periode (Kotak Border Monokrom Rapi)
          pw.Container(
            padding: const pw.EdgeInsets.symmetric(horizontal: 12, vertical: 9),
            decoration: pw.BoxDecoration(
              color: fillZebra,
              borderRadius: pw.BorderRadius.circular(3),
              border: pw.Border.all(color: borderSoft, width: 0.8),
            ),
            child: pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                pw.Expanded(
                  flex: 4,
                  child: pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      pw.Text(
                        'REKENING / PAYMENT METHOD',
                        style: pw.TextStyle(
                          fontSize: 7.0,
                          fontWeight: pw.FontWeight.bold,
                          color: mutedGray,
                        ),
                      ),
                      pw.SizedBox(height: 2),
                      pw.Text(
                        _pdfSafe(
                          '${report.accountLabel}${report.paymentMethod != null ? ' (${report.paymentMethod!.cardType})' : ''}',
                        ),
                        style: pw.TextStyle(
                          fontSize: 9.8,
                          fontWeight: pw.FontWeight.bold,
                          color: inkBlack,
                        ),
                      ),
                    ],
                  ),
                ),
                pw.Expanded(
                  flex: 3,
                  child: pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      pw.Text(
                        'RENTANG PERIODE',
                        style: pw.TextStyle(
                          fontSize: 7.0,
                          fontWeight: pw.FontWeight.bold,
                          color: mutedGray,
                        ),
                      ),
                      pw.SizedBox(height: 2),
                      pw.Text(
                        '${Formatters.dateShort(startDate)} - ${Formatters.dateShort(endDate)}',
                        style: pw.TextStyle(
                          fontSize: 8.8,
                          fontWeight: pw.FontWeight.bold,
                          color: charcoal,
                        ),
                      ),
                    ],
                  ),
                ),
                pw.Expanded(
                  flex: 2,
                  child: pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.end,
                    children: [
                      pw.Text(
                        'MUTASI / SELISIH',
                        style: pw.TextStyle(
                          fontSize: 7.0,
                          fontWeight: pw.FontWeight.bold,
                          color: mutedGray,
                        ),
                      ),
                      pw.SizedBox(height: 2),
                      pw.Text(
                        '${report.lines.length} trx (${Formatters.rupiah(netDelta, showSign: true)})',
                        style: pw.TextStyle(
                          fontSize: 8.3,
                          fontWeight: pw.FontWeight.bold,
                          color: inkBlack,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          pw.SizedBox(height: 10),

          // 3. Ringkasan 4 Kolom Monokrom Hitam-Putih
          pw.Row(
            children: [
              buildSummaryBox(
                label: 'SALDO SEBELUMNYA',
                value: Formatters.rupiah(report.openingBalance),
              ),
              pw.SizedBox(width: 6),
              buildSummaryBox(
                label: 'TOTAL KREDIT (MASUK)',
                value: Formatters.rupiah(report.totalCredit),
              ),
              pw.SizedBox(width: 6),
              buildSummaryBox(
                label: 'TOTAL DEBIT (KELUAR)',
                value: Formatters.rupiah(report.totalDebit),
              ),
              pw.SizedBox(width: 6),
              buildSummaryBox(
                label: 'SISA SALDO AKHIR',
                value: Formatters.rupiah(report.closingBalance),
                inverted: true,
              ),
            ],
          ),
          if (report.currentSavingAllocated > 0) ...[
            pw.SizedBox(height: 7),
            pw.Container(
              padding: const pw.EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: pw.BoxDecoration(
                color: fillLight,
                borderRadius: pw.BorderRadius.circular(3),
                border: pw.Border.all(color: borderSoft, width: 0.7),
              ),
              child: pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                children: [
                  pw.Text(
                    'Catatan: Alokasi dana Saving di dalam saldo rekening saat ini',
                    style: const pw.TextStyle(fontSize: 8.0, color: darkGray),
                  ),
                  pw.Text(
                    Formatters.rupiah(report.currentSavingAllocated),
                    style: pw.TextStyle(
                      fontSize: 8.4,
                      fontWeight: pw.FontWeight.bold,
                      color: inkBlack,
                    ),
                  ),
                ],
              ),
            ),
          ],
          pw.SizedBox(height: 14),

          // 4. Tabel Rincian Mutasi (Hitam-Putih Tajam)
          pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              pw.Text(
                'RINCIAN MUTASI REKENING',
                style: pw.TextStyle(
                  fontSize: 9.5,
                  fontWeight: pw.FontWeight.bold,
                  color: inkBlack,
                  letterSpacing: 0.4,
                ),
              ),
              pw.Text(
                'Kronologis (lama -> terbaru)',
                style: const pw.TextStyle(fontSize: 7.6, color: mutedGray),
              ),
            ],
          ),
          pw.SizedBox(height: 5),
          pw.Table(
            border: const pw.TableBorder(
              top: pw.BorderSide(color: borderDark, width: 0.9),
              bottom: pw.BorderSide(color: borderDark, width: 0.9),
              left: pw.BorderSide(color: borderSoft, width: 0.6),
              right: pw.BorderSide(color: borderSoft, width: 0.6),
              horizontalInside: pw.BorderSide(color: borderSoft, width: 0.5),
            ),
            columnWidths: {
              0: const pw.FixedColumnWidth(64),
              1: const pw.FlexColumnWidth(2.4),
              2: const pw.FixedColumnWidth(84),
              3: const pw.FixedColumnWidth(84),
              4: const pw.FixedColumnWidth(90),
            },
            children: tableRows,
          ),
          pw.SizedBox(height: 14),

          // 5. Ringkasan Sisa Saldo Akhir + TERBILANG (Formal Hitam-Putih)
          pw.Container(
            padding: const pw.EdgeInsets.all(12),
            decoration: pw.BoxDecoration(
              color: fillZebra,
              borderRadius: pw.BorderRadius.circular(3),
              border: pw.Border.all(color: borderDark, width: 1.0),
            ),
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.stretch,
              children: [
                pw.Row(
                  mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                  crossAxisAlignment: pw.CrossAxisAlignment.center,
                  children: [
                    pw.Text(
                      'SISA SALDO AKHIR PERIODE ${Formatters.monthYear(year, month).toUpperCase()}',
                      style: pw.TextStyle(
                        fontSize: 9.0,
                        fontWeight: pw.FontWeight.bold,
                        color: inkBlack,
                        letterSpacing: 0.3,
                      ),
                    ),
                    pw.Text(
                      Formatters.rupiah(report.closingBalance),
                      style: pw.TextStyle(
                        fontSize: 13.5,
                        fontWeight: pw.FontWeight.bold,
                        color: inkBlack,
                      ),
                    ),
                  ],
                ),
                pw.SizedBox(height: 7),
                pw.Container(height: 0.6, color: borderSoft),
                pw.SizedBox(height: 7),
                pw.Row(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Text(
                      'Terbilang : ',
                      style: pw.TextStyle(
                        fontSize: 8.3,
                        fontWeight: pw.FontWeight.bold,
                        color: darkGray,
                      ),
                    ),
                    pw.Expanded(
                      child: pw.Text(
                        terbilangAkhir,
                        style: const pw.TextStyle(
                          fontSize: 8.5,
                          color: inkBlack,
                        ),
                      ),
                    ),
                  ],
                ),
                pw.SizedBox(height: 5),
                pw.Text(
                  'Dokumen ini dibuat otomatis secara offline oleh ${AppConfig.appName} - Copyright © ${now.year} daysheet.id',
                  style: const pw.TextStyle(fontSize: 7.2, color: mutedGray),
                ),
              ],
            ),
          ),
        ],
      ),
    );

    return doc.save();
  }

  Future<void> exportAndShareBankStatementPdf({
    required int year,
    required int month,
    int? paymentMethodId,
    String? accountSlug,
  }) async {
    final bytes = await buildBankStatementPdfBytes(
      year: year,
      month: month,
      paymentMethodId: paymentMethodId,
    );
    final slug = (accountSlug ?? 'Semua_Rekening')
        .replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');
    final mm = month.toString().padLeft(2, '0');
    final filename = 'Rekening_Koran_${slug}_$year-$mm.pdf';
    await Printing.sharePdf(bytes: bytes, filename: filename);
  }

  Future<Uint8List> buildBankStatementExcelBytes({
    required int year,
    required int month,
    int? paymentMethodId,
  }) async {
    final report = await repository.getMonthlyBankStatement(
      year: year,
      month: month,
      paymentMethodId: paymentMethodId,
    );

    final excel = Excel.createExcel();
    final defaultSheet = excel.getDefaultSheet() ?? 'Sheet1';
    final sheet = excel['Rekening Koran'];
    if (defaultSheet != 'Rekening Koran') {
      excel.delete(defaultSheet);
    }

    sheet.appendRow([TextCellValue('REKENING KORAN BULANAN - ${AppConfig.appName}')]);
    sheet.appendRow([TextCellValue('Rekening'), TextCellValue(report.accountLabel)]);
    sheet.appendRow([TextCellValue('Periode'), TextCellValue(Formatters.monthYear(year, month))]);
    sheet.appendRow([TextCellValue('Saldo Sebelumnya'), IntCellValue(report.openingBalance)]);
    sheet.appendRow([TextCellValue('Total Kredit (Masuk)'), IntCellValue(report.totalCredit)]);
    sheet.appendRow([TextCellValue('Total Debit (Keluar)'), IntCellValue(report.totalDebit)]);
    sheet.appendRow([TextCellValue('Sisa Saldo Akhir'), IntCellValue(report.closingBalance)]);
    sheet.appendRow([
      TextCellValue('Terbilang'),
      TextCellValue(Formatters.terbilangRupiah(report.closingBalance)),
    ]);
    sheet.appendRow([TextCellValue('')]);

    sheet.appendRow([
      TextCellValue('Tanggal'),
      TextCellValue('Keterangan'),
      TextCellValue('Kategori / Jenis'),
      TextCellValue('Rekening'),
      TextCellValue('Debit (Rp)'),
      TextCellValue('Kredit (Rp)'),
      TextCellValue('Sisa Saldo (Rp)'),
    ]);

    sheet.appendRow([
      TextCellValue(Formatters.isoDate(DateTime(year, month, 1))),
      TextCellValue('SALDO SEBELUMNYA (AWAL BULAN)'),
      TextCellValue('Opening Balance'),
      TextCellValue(report.accountLabel),
      IntCellValue(0),
      IntCellValue(0),
      IntCellValue(report.openingBalance),
    ]);

    for (final line in report.lines) {
      sheet.appendRow([
        TextCellValue(line.date),
        TextCellValue(line.description),
        TextCellValue(line.categoryOrType),
        TextCellValue(line.paymentMethodName),
        IntCellValue(line.debit),
        IntCellValue(line.credit),
        IntCellValue(line.runningBalance),
      ]);
    }

    sheet.appendRow([TextCellValue('')]);
    sheet.appendRow([
      TextCellValue(
        'Copyright © ${DateTime.now().year} daysheet.id - ${AppConfig.appName}',
      ),
    ]);

    final encoded = excel.encode();
    if (encoded == null) {
      throw Exception('Gagal membuat Excel Rekening Koran.');
    }
    return Uint8List.fromList(encoded);
  }

  Future<void> exportAndShareBankStatementExcel({
    required int year,
    required int month,
    int? paymentMethodId,
    String? accountSlug,
  }) async {
    final bytes = await buildBankStatementExcelBytes(
      year: year,
      month: month,
      paymentMethodId: paymentMethodId,
    );
    final slug = (accountSlug ?? 'Semua_Rekening')
        .replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');
    final mm = month.toString().padLeft(2, '0');
    final filename = 'Rekening_Koran_${slug}_$year-$mm.xlsx';
    await shareExcelBytes(
      bytes: bytes,
      filename: filename,
      subject:
          'Rekening Koran ${accountSlug ?? 'Semua Rekening'} (${Formatters.monthYear(year, month)})',
    );
  }
}
