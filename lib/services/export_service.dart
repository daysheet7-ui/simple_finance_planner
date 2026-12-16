import 'dart:typed_data';

import 'package:excel/excel.dart';
import 'package:flutter/services.dart' show rootBundle;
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

  static pw.ThemeData? _cachedPdfTheme;

  /// Muat font Inter lokal secara offline untuk semua dokumen PDF.
  /// Fallback otomatis ke Helvetica bila berjalan di unit test tanpa AssetBundle.
  static Future<pw.ThemeData> _loadPdfTheme() async {
    if (_cachedPdfTheme != null) return _cachedPdfTheme!;
    try {
      final regularData = await rootBundle.load('assets/fonts/Inter-Regular.ttf');
      final boldData = await rootBundle.load('assets/fonts/Inter-Bold.ttf');
      final italicData = await rootBundle.load('assets/fonts/Inter-Italic.ttf');
      final regular = pw.Font.ttf(regularData);
      final bold = pw.Font.ttf(boldData);
      final italic = pw.Font.ttf(italicData);
      _cachedPdfTheme = pw.ThemeData.withFont(
        base: regular,
        bold: bold,
        italic: italic,
        boldItalic: bold,
      );
      return _cachedPdfTheme!;
    } catch (_) {
      return pw.ThemeData.withFont(
        base: pw.Font.helvetica(),
        bold: pw.Font.helveticaBold(),
        italic: pw.Font.helveticaOblique(),
        boldItalic: pw.Font.helveticaBoldOblique(),
      );
    }
  }

  // Palet Editorial Emerald-Sage tenang & formal (identik di Laporan Keuangan & Rekening Koran)
  static const _pdfInkDark = PdfColor.fromInt(0xFF0F2622);
  static const _pdfCharcoal = PdfColor.fromInt(0xFF1F3D37);
  static const _pdfDarkGray = PdfColor.fromInt(0xFF3E5C56);
  static const _pdfMutedGray = PdfColor.fromInt(0xFF66807A);
  static const _pdfBrandDeep = PdfColor.fromInt(0xFF115E59); // Deep calm emerald-teal
  static const _pdfBrandPrimary = PdfColor.fromInt(0xFF0F766E); // Refined emerald accent
  static const _pdfAccentLeft = PdfColor.fromInt(0xFF34D399);
  static const _pdfAccentMid = PdfColor.fromInt(0xFF10B981);
  static const _pdfAccentRight = PdfColor.fromInt(0xFF14B8A6);
  static const _pdfCreditGreen = PdfColor.fromInt(0xFF0D9488);
  static const _pdfDebitRed = PdfColor.fromInt(0xFFDC2626);
  static const _pdfBorderSoft = PdfColor.fromInt(0xFFCCE3DC);
  static const _pdfFillHighlight = PdfColor.fromInt(0xFFE7F7F1); // Lembut, tidak ngejreng
  static const _pdfFillLight = PdfColor.fromInt(0xFFEFFAF5);
  static const _pdfFillZebra = PdfColor.fromInt(0xFFF7FCFA);
  static const _pdfBadgeFill = PdfColor.fromInt(0xFFE7F7F1);

  /// Sanitasi karakter agar bersih & rapi di semua PDF viewer offline.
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

  pw.Widget _buildEditorialHeader({
    required String title,
    required String subtitle,
    required DateTime printedAt,
  }) {
    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.stretch,
      children: [
        pw.Row(
          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
          crossAxisAlignment: pw.CrossAxisAlignment.end,
          children: [
            pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Text(
                  title,
                  style: pw.TextStyle(
                    color: _pdfBrandDeep,
                    fontSize: 18.0,
                    fontWeight: pw.FontWeight.bold,
                    letterSpacing: 0.7,
                  ),
                ),
                pw.SizedBox(height: 3),
                pw.Text(
                  _pdfSafe(subtitle),
                  style: pw.TextStyle(
                    color: _pdfBrandPrimary,
                    fontSize: 8.2,
                    fontWeight: pw.FontWeight.bold,
                    letterSpacing: 0.45,
                  ),
                ),
              ],
            ),
            pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.end,
              children: [
                pw.Container(
                  padding: const pw.EdgeInsets.symmetric(
                    horizontal: 7,
                    vertical: 2.5,
                  ),
                  decoration: pw.BoxDecoration(
                    color: _pdfBadgeFill,
                    borderRadius: pw.BorderRadius.circular(10),
                    border: pw.Border.all(color: _pdfBorderSoft, width: 0.6),
                  ),
                  child: pw.Text(
                    'daysheet.id',
                    style: pw.TextStyle(
                      color: _pdfBrandDeep,
                      fontSize: 8.0,
                      fontWeight: pw.FontWeight.bold,
                      letterSpacing: 0.2,
                    ),
                  ),
                ),
                pw.SizedBox(height: 3),
                pw.Text(
                  AppConfig.appName,
                  style: pw.TextStyle(
                    color: _pdfCharcoal,
                    fontSize: 8.0,
                    fontWeight: pw.FontWeight.bold,
                  ),
                ),
                pw.Text(
                  'Dicetak: ${Formatters.dateShort(printedAt)}',
                  style: const pw.TextStyle(color: _pdfMutedGray, fontSize: 7.3),
                ),
              ],
            ),
          ],
        ),
        pw.SizedBox(height: 9),
        // Garis aksen 3-segmen Emerald-Teal yang halus (tidak ngejreng)
        pw.Row(
          children: [
            pw.Expanded(child: pw.Container(height: 2.0, color: _pdfAccentLeft)),
            pw.Expanded(child: pw.Container(height: 2.0, color: _pdfAccentMid)),
            pw.Expanded(child: pw.Container(height: 2.0, color: _pdfAccentRight)),
          ],
        ),
      ],
    );
  }

  pw.Widget _buildEditorialFooter(pw.Context context, DateTime now) {
    return pw.Container(
      margin: const pw.EdgeInsets.only(top: 10),
      padding: const pw.EdgeInsets.only(top: 6),
      decoration: const pw.BoxDecoration(
        border: pw.Border(
          top: pw.BorderSide(color: _pdfBorderSoft, width: 0.7),
        ),
      ),
      child: pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        children: [
          pw.Text(
            'Copyright © ${now.year} daysheet.id  |  ${AppConfig.appName}',
            style: const pw.TextStyle(fontSize: 7.6, color: _pdfMutedGray),
          ),
          pw.Text(
            'Halaman ${context.pageNumber} dari ${context.pagesCount}',
            style: pw.TextStyle(
              fontSize: 7.6,
              fontWeight: pw.FontWeight.bold,
              color: _pdfBrandDeep,
            ),
          ),
        ],
      ),
    );
  }

  pw.Widget _buildEditorialSummaryBox({
    required String label,
    required String value,
    PdfColor? valueColor,
    bool highlighted = false,
  }) {
    return pw.Expanded(
      child: pw.Container(
        padding: const pw.EdgeInsets.symmetric(horizontal: 10, vertical: 9),
        decoration: pw.BoxDecoration(
          color: highlighted ? _pdfFillHighlight : PdfColors.white,
          borderRadius: pw.BorderRadius.circular(6),
          border: pw.Border.all(
            color: highlighted ? _pdfBrandPrimary : _pdfBorderSoft,
            width: highlighted ? 1.0 : 0.8,
          ),
        ),
        child: pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Text(
              label,
              style: pw.TextStyle(
                fontSize: 6.7,
                fontWeight: pw.FontWeight.bold,
                color: highlighted ? _pdfBrandPrimary : _pdfMutedGray,
                letterSpacing: 0.3,
              ),
            ),
            pw.SizedBox(height: 4),
            pw.Text(
              value,
              style: pw.TextStyle(
                fontSize: 9.8,
                fontWeight: pw.FontWeight.bold,
                color: highlighted
                    ? _pdfBrandDeep
                    : (valueColor ?? _pdfInkDark),
              ),
            ),
          ],
        ),
      ),
    );
  }

  pw.Widget _pdfCell(
    String text, {
    pw.TextAlign align = pw.TextAlign.left,
    PdfColor color = _pdfInkDark,
    double size = 8.0,
    bool bold = false,
  }) {
    return pw.Padding(
      padding: const pw.EdgeInsets.symmetric(horizontal: 7, vertical: 6.2),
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

  pw.Widget _pdfSectionHeading(String title, {String? trailing}) {
    return pw.Row(
      mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
      children: [
        pw.Text(
          title,
          style: pw.TextStyle(
            fontSize: 9.2,
            fontWeight: pw.FontWeight.bold,
            color: _pdfBrandDeep,
            letterSpacing: 0.4,
          ),
        ),
        if (trailing != null)
          pw.Text(
            _pdfSafe(trailing),
            style: const pw.TextStyle(fontSize: 7.5, color: _pdfMutedGray),
          ),
      ],
    );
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
      TextCellValue('SALDO BERJALAN DOMPET KEUANGAN'),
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
      TextCellValue('Dompet Keuangan'),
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
      TextCellValue('Dompet Keuangan'),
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
      TextCellValue('Rincian Split Dompet Keuangan'),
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
      TextCellValue('Dompet Keuangan'),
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

  /// Menghasilkan bytes PDF (.pdf) laporan keuangan 100% offline dengan desain
  /// editorial yang seragam dengan Laporan Rekening Koran (Inter + Emerald-Sage).
  Future<Uint8List> buildPdfBytes({
    required DateTime startDate,
    required DateTime endDate,
  }) async {
    final startIso = Formatters.isoDate(startDate);
    final endIso = Formatters.isoDate(endDate);
    final now = DateTime.now();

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

    final totalRealBalance = balances.fold<int>(0, (s, b) => s + b.realBalance);
    final totalSavingLocked =
        balances.fold<int>(0, (s, b) => s + b.totalSavingAllocated);
    final terbilangTotalSaldo = Formatters.terbilangRupiah(totalRealBalance);

    // Gabungkan seluruh transaksi periode secara kronologis (lama -> terbaru) bergaya mutasi koran
    final combinedTx = <TransactionViewItem>[...incomes, ...expenses]
      ..sort((a, b) {
        final d = a.transaction.date.compareTo(b.transaction.date);
        if (d != 0) return d;
        return a.transaction.id.compareTo(b.transaction.id);
      });

    final pdfTheme = await _loadPdfTheme();
    final doc = pw.Document(
      title:
          'Laporan Keuangan - ${Formatters.dateShort(startDate)} s/d ${Formatters.dateShort(endDate)}',
      author: 'daysheet.id',
      creator: '${AppConfig.appName} by daysheet.id',
    );

    doc.addPage(
      pw.MultiPage(
        theme: pdfTheme,
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.fromLTRB(26, 26, 26, 24),
        footer: (context) => _buildEditorialFooter(context, now),
        build: (context) => [
          // 1. Kop Surat Seragam dengan Rekening Koran
          _buildEditorialHeader(
            title: 'LAPORAN KEUANGAN',
            subtitle:
                'REKAPAN ARUS KAS & MUTASI  |  ${Formatters.dateShort(startDate).toUpperCase()} - ${Formatters.dateShort(endDate).toUpperCase()}',
            printedAt: now,
          ),
          pw.SizedBox(height: 12),

          // 2. Kotak Info Cakupan & Periode (seragam Rekening Koran)
          pw.Container(
            padding: const pw.EdgeInsets.symmetric(horizontal: 12, vertical: 9),
            decoration: pw.BoxDecoration(
              color: _pdfFillZebra,
              borderRadius: pw.BorderRadius.circular(6),
              border: pw.Border.all(color: _pdfBorderSoft, width: 0.8),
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
                        'CAKUPAN DOMPET KEUANGAN',
                        style: pw.TextStyle(
                          fontSize: 6.7,
                          fontWeight: pw.FontWeight.bold,
                          color: _pdfMutedGray,
                        ),
                      ),
                      pw.SizedBox(height: 2),
                      pw.Text(
                        'Semua Dompet Keuangan (${balances.length} aktif)',
                        style: pw.TextStyle(
                          fontSize: 9.6,
                          fontWeight: pw.FontWeight.bold,
                          color: _pdfBrandDeep,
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
                          fontSize: 6.7,
                          fontWeight: pw.FontWeight.bold,
                          color: _pdfMutedGray,
                        ),
                      ),
                      pw.SizedBox(height: 2),
                      pw.Text(
                        '${Formatters.dateShort(startDate)} - ${Formatters.dateShort(endDate)}',
                        style: pw.TextStyle(
                          fontSize: 8.6,
                          fontWeight: pw.FontWeight.bold,
                          color: _pdfCharcoal,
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
                        'AKTIVITAS / SELISIH',
                        style: pw.TextStyle(
                          fontSize: 6.7,
                          fontWeight: pw.FontWeight.bold,
                          color: _pdfMutedGray,
                        ),
                      ),
                      pw.SizedBox(height: 2),
                      pw.Text(
                        '${combinedTx.length} trx (${Formatters.rupiah(summary.netCashflow, showSign: true)})',
                        style: pw.TextStyle(
                          fontSize: 8.2,
                          fontWeight: pw.FontWeight.bold,
                          color: summary.netCashflow >= 0
                              ? _pdfCreditGreen
                              : _pdfDebitRed,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          pw.SizedBox(height: 10),

          // 3. Ringkasan 4 Kolom Seragam dengan Rekening Koran
          pw.Row(
            children: [
              _buildEditorialSummaryBox(
                label: 'TOTAL SALDO REAL',
                value: Formatters.rupiah(totalRealBalance),
                valueColor: _pdfBrandDeep,
              ),
              pw.SizedBox(width: 6),
              _buildEditorialSummaryBox(
                label: 'TOTAL KREDIT (MASUK)',
                value: Formatters.rupiah(summary.totalIncome),
                valueColor: _pdfCreditGreen,
              ),
              pw.SizedBox(width: 6),
              _buildEditorialSummaryBox(
                label: 'TOTAL DEBIT (KELUAR)',
                value: Formatters.rupiah(summary.totalExpense),
                valueColor: _pdfDebitRed,
              ),
              pw.SizedBox(width: 6),
              _buildEditorialSummaryBox(
                label: 'SELISIH CASHFLOW',
                value: Formatters.rupiah(summary.netCashflow, showSign: true),
                highlighted: true,
              ),
            ],
          ),
          pw.SizedBox(height: 7),
          pw.Container(
            padding: const pw.EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: pw.BoxDecoration(
              color: _pdfFillLight,
              borderRadius: pw.BorderRadius.circular(5),
              border: pw.Border.all(color: _pdfBorderSoft, width: 0.7),
            ),
            child: pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                pw.Expanded(
                  child: pw.Text(
                    'Rincian Keluar: Needs ${Formatters.rupiah(summary.totalNeedsExpense)}  |  Wants ${Formatters.rupiah(summary.totalWantsExpense)}  |  WD Saving ${Formatters.rupiah(summary.totalSavingWithdrawExpense)}',
                    style: const pw.TextStyle(fontSize: 7.8, color: _pdfDarkGray),
                  ),
                ),
                if (totalSavingLocked > 0)
                  pw.Text(
                    'Saving Terkunci: ${Formatters.rupiah(totalSavingLocked)}',
                    style: pw.TextStyle(
                      fontSize: 7.8,
                      fontWeight: pw.FontWeight.bold,
                      color: _pdfBrandPrimary,
                    ),
                  ),
              ],
            ),
          ),
          pw.SizedBox(height: 14),

          // 4. Tabel Saldo Berjalan per Dompet Keuangan
          _pdfSectionHeading(
            'SALDO BERJALAN REALTIME PER DOMPET KEUANGAN',
            trailing: '${balances.length} dompet',
          ),
          pw.SizedBox(height: 5),
          pw.Table(
            border: const pw.TableBorder(
              top: pw.BorderSide(color: _pdfBrandDeep, width: 0.9),
              bottom: pw.BorderSide(color: _pdfBrandDeep, width: 0.9),
              left: pw.BorderSide(color: _pdfBorderSoft, width: 0.6),
              right: pw.BorderSide(color: _pdfBorderSoft, width: 0.6),
              horizontalInside: pw.BorderSide(color: _pdfBorderSoft, width: 0.5),
            ),
            columnWidths: const {
              0: pw.FlexColumnWidth(2.2),
              1: pw.FixedColumnWidth(96),
              2: pw.FixedColumnWidth(96),
              3: pw.FixedColumnWidth(96),
            },
            children: [
              pw.TableRow(
                repeat: true,
                decoration: const pw.BoxDecoration(color: _pdfBrandDeep),
                children: [
                  _pdfCell('DOMPET KEUANGAN',
                      color: PdfColors.white, size: 7.5, bold: true),
                  _pdfCell('SALDO REAL',
                      align: pw.TextAlign.right,
                      color: PdfColors.white,
                      size: 7.5,
                      bold: true),
                  _pdfCell('UANG SAVING',
                      align: pw.TextAlign.right,
                      color: PdfColors.white,
                      size: 7.5,
                      bold: true),
                  _pdfCell('SALDO BEBAS',
                      align: pw.TextAlign.right,
                      color: PdfColors.white,
                      size: 7.5,
                      bold: true),
                ],
              ),
              ...balances.asMap().entries.map((entry) {
                final b = entry.value;
                return pw.TableRow(
                  decoration: pw.BoxDecoration(
                    color: entry.key.isEven ? PdfColors.white : _pdfFillZebra,
                  ),
                  children: [
                    _pdfCell(
                      '${b.paymentMethod.name} (${b.paymentMethod.cardType})',
                      color: _pdfInkDark,
                      bold: true,
                    ),
                    _pdfCell(
                      Formatters.rupiah(b.realBalance),
                      align: pw.TextAlign.right,
                      color: _pdfBrandDeep,
                      bold: true,
                    ),
                    _pdfCell(
                      Formatters.rupiah(b.totalSavingAllocated),
                      align: pw.TextAlign.right,
                      color: _pdfDarkGray,
                    ),
                    _pdfCell(
                      Formatters.rupiah(b.freeBalance),
                      align: pw.TextAlign.right,
                      color: _pdfCreditGreen,
                      bold: true,
                    ),
                  ],
                );
              }),
            ],
          ),
          pw.SizedBox(height: 14),

          // 5. Tabel Rincian Mutasi Transaksi (Format Kronologis Debit/Kredit ala Rekening Koran)
          _pdfSectionHeading(
            'RINCIAN MUTASI TRANSAKSI PERIODE',
            trailing: '${combinedTx.length} transaksi (lama -> terbaru)',
          ),
          pw.SizedBox(height: 5),
          if (combinedTx.isEmpty)
            pw.Container(
              padding: const pw.EdgeInsets.all(10),
              decoration: pw.BoxDecoration(
                color: _pdfFillZebra,
                borderRadius: pw.BorderRadius.circular(5),
                border: pw.Border.all(color: _pdfBorderSoft, width: 0.6),
              ),
              child: pw.Text(
                'Belum ada transaksi pemasukan atau pengeluaran pada rentang tanggal ini.',
                style: const pw.TextStyle(fontSize: 8.2, color: _pdfMutedGray),
              ),
            )
          else
            pw.Table(
              border: const pw.TableBorder(
                top: pw.BorderSide(color: _pdfBrandDeep, width: 0.9),
                bottom: pw.BorderSide(color: _pdfBrandDeep, width: 0.9),
                left: pw.BorderSide(color: _pdfBorderSoft, width: 0.6),
                right: pw.BorderSide(color: _pdfBorderSoft, width: 0.6),
                horizontalInside:
                    pw.BorderSide(color: _pdfBorderSoft, width: 0.5),
              ),
              columnWidths: const {
                0: pw.FixedColumnWidth(62),
                1: pw.FlexColumnWidth(2.4),
                2: pw.FixedColumnWidth(80),
                3: pw.FixedColumnWidth(84),
                4: pw.FixedColumnWidth(84),
              },
              children: [
                pw.TableRow(
                  repeat: true,
                  decoration: const pw.BoxDecoration(color: _pdfBrandDeep),
                  children: [
                    _pdfCell('TANGGAL',
                        color: PdfColors.white, size: 7.5, bold: true),
                    _pdfCell('KETERANGAN',
                        color: PdfColors.white, size: 7.5, bold: true),
                    _pdfCell('DOMPET',
                        color: PdfColors.white, size: 7.5, bold: true),
                    _pdfCell('DEBIT',
                        align: pw.TextAlign.right,
                        color: PdfColors.white,
                        size: 7.5,
                        bold: true),
                    _pdfCell('KREDIT',
                        align: pw.TextAlign.right,
                        color: PdfColors.white,
                        size: 7.5,
                        bold: true),
                  ],
                ),
                ...combinedTx.asMap().entries.map((entry) {
                  final item = entry.value;
                  final isIncome = item.transaction.type == 'income';
                  final desc = item.savingGoal != null
                      ? '${item.transaction.description} [Saving: ${item.savingGoal!.name}]'
                      : item.transaction.description;
                  final subTag = !isIncome && item.category.expenseSubType != null
                      ? ' (${item.category.expenseSubType!.toUpperCase()})'
                      : '';
                  return pw.TableRow(
                    decoration: pw.BoxDecoration(
                      color: entry.key.isEven ? PdfColors.white : _pdfFillZebra,
                    ),
                    children: [
                      _pdfCell(item.transaction.date,
                          color: _pdfDarkGray, size: 7.8),
                      pw.Padding(
                        padding: const pw.EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 5.8,
                        ),
                        child: pw.Column(
                          crossAxisAlignment: pw.CrossAxisAlignment.start,
                          children: [
                            pw.Text(
                              _pdfSafe(desc),
                              style: pw.TextStyle(
                                fontSize: 8.2,
                                fontWeight: pw.FontWeight.bold,
                                color: _pdfInkDark,
                              ),
                            ),
                            pw.SizedBox(height: 1.5),
                            pw.Text(
                              _pdfSafe('${item.category.name}$subTag'),
                              style: const pw.TextStyle(
                                fontSize: 7.1,
                                color: _pdfMutedGray,
                              ),
                            ),
                          ],
                        ),
                      ),
                      _pdfCell(item.paymentMethod.name,
                          color: _pdfDarkGray, size: 7.8),
                      _pdfCell(
                        !isIncome
                            ? Formatters.rupiah(item.transaction.amount)
                            : '-',
                        align: pw.TextAlign.right,
                        color: !isIncome ? _pdfDebitRed : _pdfMutedGray,
                        bold: !isIncome,
                      ),
                      _pdfCell(
                        isIncome
                            ? Formatters.rupiah(item.transaction.amount)
                            : '-',
                        align: pw.TextAlign.right,
                        color: isIncome ? _pdfCreditGreen : _pdfMutedGray,
                        bold: isIncome,
                      ),
                    ],
                  );
                }),
              ],
            ),

          // 6. Ringkasan Kategori Pengeluaran & Pemasukan (jika ada)
          if (summary.expenseByCategoryDesc.isNotEmpty) ...[
            pw.SizedBox(height: 14),
            _pdfSectionHeading(
              'RINGKASAN PENGELUARAN PER KATEGORI',
              trailing: 'Terbesar -> Terkecil',
            ),
            pw.SizedBox(height: 5),
            pw.Table(
              border: const pw.TableBorder(
                top: pw.BorderSide(color: _pdfBrandDeep, width: 0.9),
                bottom: pw.BorderSide(color: _pdfBrandDeep, width: 0.9),
                left: pw.BorderSide(color: _pdfBorderSoft, width: 0.6),
                right: pw.BorderSide(color: _pdfBorderSoft, width: 0.6),
                horizontalInside:
                    pw.BorderSide(color: _pdfBorderSoft, width: 0.5),
              ),
              columnWidths: const {
                0: pw.FlexColumnWidth(2.4),
                1: pw.FixedColumnWidth(70),
                2: pw.FixedColumnWidth(100),
                3: pw.FixedColumnWidth(62),
              },
              children: [
                pw.TableRow(
                  repeat: true,
                  decoration: const pw.BoxDecoration(color: _pdfBrandDeep),
                  children: [
                    _pdfCell('KATEGORI',
                        color: PdfColors.white, size: 7.5, bold: true),
                    _pdfCell('SUB TIPE',
                        color: PdfColors.white, size: 7.5, bold: true),
                    _pdfCell('NOMINAL',
                        align: pw.TextAlign.right,
                        color: PdfColors.white,
                        size: 7.5,
                        bold: true),
                    _pdfCell('PORSI',
                        align: pw.TextAlign.right,
                        color: PdfColors.white,
                        size: 7.5,
                        bold: true),
                  ],
                ),
                ...summary.expenseByCategoryDesc.asMap().entries.map((entry) {
                  final c = entry.value;
                  return pw.TableRow(
                    decoration: pw.BoxDecoration(
                      color: entry.key.isEven ? PdfColors.white : _pdfFillZebra,
                    ),
                    children: [
                      _pdfCell(c.category.name,
                          color: _pdfInkDark, bold: true),
                      _pdfCell((c.category.expenseSubType ?? '-').toUpperCase(),
                          color: _pdfDarkGray, size: 7.6),
                      _pdfCell(Formatters.rupiah(c.amount),
                          align: pw.TextAlign.right,
                          color: _pdfDebitRed,
                          bold: true),
                      _pdfCell('${c.percentage.toStringAsFixed(1)}%',
                          align: pw.TextAlign.right, color: _pdfDarkGray),
                    ],
                  );
                }),
              ],
            ),
          ],

          if (summary.incomeByCategoryDesc.isNotEmpty) ...[
            pw.SizedBox(height: 14),
            _pdfSectionHeading(
              'RINGKASAN PEMASUKAN PER KATEGORI',
              trailing: 'Terbesar -> Terkecil',
            ),
            pw.SizedBox(height: 5),
            pw.Table(
              border: const pw.TableBorder(
                top: pw.BorderSide(color: _pdfBrandDeep, width: 0.9),
                bottom: pw.BorderSide(color: _pdfBrandDeep, width: 0.9),
                left: pw.BorderSide(color: _pdfBorderSoft, width: 0.6),
                right: pw.BorderSide(color: _pdfBorderSoft, width: 0.6),
                horizontalInside:
                    pw.BorderSide(color: _pdfBorderSoft, width: 0.5),
              ),
              columnWidths: const {
                0: pw.FlexColumnWidth(2.6),
                1: pw.FixedColumnWidth(110),
                2: pw.FixedColumnWidth(68),
              },
              children: [
                pw.TableRow(
                  repeat: true,
                  decoration: const pw.BoxDecoration(color: _pdfBrandDeep),
                  children: [
                    _pdfCell('KATEGORI',
                        color: PdfColors.white, size: 7.5, bold: true),
                    _pdfCell('NOMINAL',
                        align: pw.TextAlign.right,
                        color: PdfColors.white,
                        size: 7.5,
                        bold: true),
                    _pdfCell('PORSI',
                        align: pw.TextAlign.right,
                        color: PdfColors.white,
                        size: 7.5,
                        bold: true),
                  ],
                ),
                ...summary.incomeByCategoryDesc.asMap().entries.map((entry) {
                  final c = entry.value;
                  return pw.TableRow(
                    decoration: pw.BoxDecoration(
                      color: entry.key.isEven ? PdfColors.white : _pdfFillZebra,
                    ),
                    children: [
                      _pdfCell(c.category.name,
                          color: _pdfInkDark, bold: true),
                      _pdfCell(Formatters.rupiah(c.amount),
                          align: pw.TextAlign.right,
                          color: _pdfCreditGreen,
                          bold: true),
                      _pdfCell('${c.percentage.toStringAsFixed(1)}%',
                          align: pw.TextAlign.right, color: _pdfDarkGray),
                    ],
                  );
                }),
              ],
            ),
          ],

          if (savingGoals.isNotEmpty) ...[
            pw.SizedBox(height: 14),
            _pdfSectionHeading(
              'STATUS TARGET SAVING',
              trailing: '${savingGoals.length} target',
            ),
            pw.SizedBox(height: 5),
            pw.Table(
              border: const pw.TableBorder(
                top: pw.BorderSide(color: _pdfBrandDeep, width: 0.9),
                bottom: pw.BorderSide(color: _pdfBrandDeep, width: 0.9),
                left: pw.BorderSide(color: _pdfBorderSoft, width: 0.6),
                right: pw.BorderSide(color: _pdfBorderSoft, width: 0.6),
                horizontalInside:
                    pw.BorderSide(color: _pdfBorderSoft, width: 0.5),
              ),
              columnWidths: const {
                0: pw.FlexColumnWidth(1.6),
                1: pw.FixedColumnWidth(84),
                2: pw.FixedColumnWidth(84),
                3: pw.FlexColumnWidth(1.9),
              },
              children: [
                pw.TableRow(
                  repeat: true,
                  decoration: const pw.BoxDecoration(color: _pdfBrandDeep),
                  children: [
                    _pdfCell('TARGET SAVING',
                        color: PdfColors.white, size: 7.5, bold: true),
                    _pdfCell('TARGET',
                        align: pw.TextAlign.right,
                        color: PdfColors.white,
                        size: 7.5,
                        bold: true),
                    _pdfCell('TERKUMPUL',
                        align: pw.TextAlign.right,
                        color: PdfColors.white,
                        size: 7.5,
                        bold: true),
                    _pdfCell('SPLIT DOMPET',
                        color: PdfColors.white, size: 7.5, bold: true),
                  ],
                ),
                ...savingGoals.asMap().entries.map((entry) {
                  final g = entry.value;
                  final splitText = g.methodSplits.isEmpty
                      ? '-'
                      : g.methodSplits
                          .map((s) =>
                              '${s.paymentMethod.name}: ${Formatters.rupiah(s.amount)}')
                          .join(', ');
                  return pw.TableRow(
                    decoration: pw.BoxDecoration(
                      color: entry.key.isEven ? PdfColors.white : _pdfFillZebra,
                    ),
                    children: [
                      _pdfCell(g.goal.name, color: _pdfInkDark, bold: true),
                      _pdfCell(Formatters.rupiah(g.goal.targetAmount),
                          align: pw.TextAlign.right, color: _pdfDarkGray),
                      _pdfCell(Formatters.rupiah(g.currentSaved),
                          align: pw.TextAlign.right,
                          color: _pdfCreditGreen,
                          bold: true),
                      _pdfCell(splitText, color: _pdfDarkGray, size: 7.5),
                    ],
                  );
                }),
              ],
            ),
          ],

          pw.SizedBox(height: 14),

          // 7. Kotak Penutup + TERBILANG (Identik dengan Rekening Koran)
          pw.Container(
            padding: const pw.EdgeInsets.all(12),
            decoration: pw.BoxDecoration(
              color: _pdfFillZebra,
              borderRadius: pw.BorderRadius.circular(6),
              border: pw.Border.all(color: _pdfBrandPrimary, width: 0.9),
            ),
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.stretch,
              children: [
                pw.Row(
                  mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                  crossAxisAlignment: pw.CrossAxisAlignment.center,
                  children: [
                    pw.Text(
                      'TOTAL SALDO REAL GABUNGAN SAAT INI',
                      style: pw.TextStyle(
                        fontSize: 8.8,
                        fontWeight: pw.FontWeight.bold,
                        color: _pdfBrandDeep,
                        letterSpacing: 0.3,
                      ),
                    ),
                    pw.Text(
                      Formatters.rupiah(totalRealBalance),
                      style: pw.TextStyle(
                        fontSize: 13.0,
                        fontWeight: pw.FontWeight.bold,
                        color: _pdfBrandDeep,
                      ),
                    ),
                  ],
                ),
                pw.SizedBox(height: 7),
                pw.Container(height: 0.6, color: _pdfBorderSoft),
                pw.SizedBox(height: 7),
                pw.Row(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Text(
                      'Terbilang : ',
                      style: pw.TextStyle(
                        fontSize: 8.2,
                        fontWeight: pw.FontWeight.bold,
                        color: _pdfDarkGray,
                      ),
                    ),
                    pw.Expanded(
                      child: pw.Text(
                        terbilangTotalSaldo,
                        style: const pw.TextStyle(
                          fontSize: 8.4,
                          color: _pdfInkDark,
                        ),
                      ),
                    ),
                  ],
                ),
                pw.SizedBox(height: 5),
                pw.Text(
                  'Dokumen ini dibuat otomatis secara offline oleh ${AppConfig.appName} - Copyright © ${now.year} daysheet.id',
                  style: const pw.TextStyle(fontSize: 7.2, color: _pdfMutedGray),
                ),
              ],
            ),
          ),
        ],
      ),
    );

    return doc.save();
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
    final statementTheme = await _loadPdfTheme();
    final doc = pw.Document(
      title:
          'Rekening Koran ${report.accountLabel} - ${Formatters.monthYear(year, month)}',
      author: 'daysheet.id',
      creator: '${AppConfig.appName} by daysheet.id',
    );

    final netDelta = report.totalCredit - report.totalDebit;
    final terbilangAkhir = Formatters.terbilangRupiah(report.closingBalance);

    final tableRows = <pw.TableRow>[
      // Header Tabel Calm Deep Emerald (berulang di setiap halaman)
      pw.TableRow(
        repeat: true,
        decoration: const pw.BoxDecoration(color: _pdfBrandDeep),
        children: [
          _pdfCell('TANGGAL', color: PdfColors.white, size: 7.5, bold: true),
          _pdfCell('KETERANGAN', color: PdfColors.white, size: 7.5, bold: true),
          _pdfCell('DEBIT',
              align: pw.TextAlign.right,
              color: PdfColors.white,
              size: 7.5,
              bold: true),
          _pdfCell('KREDIT',
              align: pw.TextAlign.right,
              color: PdfColors.white,
              size: 7.5,
              bold: true),
          _pdfCell('SISA SALDO',
              align: pw.TextAlign.right,
              color: PdfColors.white,
              size: 7.5,
              bold: true),
        ],
      ),
      // Baris 1: Saldo Sebelumnya (Awal Bulan)
      pw.TableRow(
        decoration: const pw.BoxDecoration(color: _pdfFillLight),
        children: [
          _pdfCell(Formatters.isoDate(startDate),
              color: _pdfBrandDeep, bold: true),
          pw.Padding(
            padding: const pw.EdgeInsets.symmetric(horizontal: 7, vertical: 6.5),
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Text(
                  'SALDO SEBELUMNYA (AWAL BULAN)',
                  style: pw.TextStyle(
                    fontSize: 8.2,
                    fontWeight: pw.FontWeight.bold,
                    color: _pdfBrandDeep,
                  ),
                ),
                pw.Text(
                  'Saldo pembuka periode ${Formatters.monthYear(year, month)}',
                  style: const pw.TextStyle(fontSize: 7.2, color: _pdfMutedGray),
                ),
              ],
            ),
          ),
          _pdfCell('-', align: pw.TextAlign.right, color: _pdfMutedGray),
          _pdfCell('-', align: pw.TextAlign.right, color: _pdfMutedGray),
          _pdfCell(
            Formatters.rupiah(report.openingBalance),
            align: pw.TextAlign.right,
            color: _pdfBrandDeep,
            bold: true,
          ),
        ],
      ),
      // Baris Mutasi Kronologis
      ...report.lines.asMap().entries.map((entry) {
        final idx = entry.key;
        final line = entry.value;
        final desc = report.paymentMethod == null
            ? '${line.description} [${line.paymentMethodName}]'
            : line.description;

        return pw.TableRow(
          decoration: pw.BoxDecoration(
            color: idx.isEven ? PdfColors.white : _pdfFillZebra,
          ),
          children: [
            _pdfCell(line.date, color: _pdfDarkGray, size: 7.9),
            pw.Padding(
              padding: const pw.EdgeInsets.symmetric(horizontal: 7, vertical: 6),
              child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Text(
                    _pdfSafe(desc),
                    style: pw.TextStyle(
                      fontSize: 8.3,
                      fontWeight: pw.FontWeight.bold,
                      color: _pdfInkDark,
                    ),
                  ),
                  pw.SizedBox(height: 1.5),
                  pw.Text(
                    _pdfSafe(line.categoryOrType),
                    style: const pw.TextStyle(
                      fontSize: 7.2,
                      color: _pdfMutedGray,
                    ),
                  ),
                ],
              ),
            ),
            _pdfCell(
              line.debit > 0 ? Formatters.rupiah(line.debit) : '-',
              align: pw.TextAlign.right,
              color: line.debit > 0 ? _pdfDebitRed : _pdfMutedGray,
              bold: line.debit > 0,
            ),
            _pdfCell(
              line.credit > 0 ? Formatters.rupiah(line.credit) : '-',
              align: pw.TextAlign.right,
              color: line.credit > 0 ? _pdfCreditGreen : _pdfMutedGray,
              bold: line.credit > 0,
            ),
            _pdfCell(
              Formatters.rupiah(line.runningBalance),
              align: pw.TextAlign.right,
              color: _pdfInkDark,
              bold: true,
            ),
          ],
        );
      }),
    ];

    doc.addPage(
      pw.MultiPage(
        theme: statementTheme,
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.fromLTRB(26, 26, 26, 24),
        footer: (context) => _buildEditorialFooter(context, now),
        build: (context) => [
          // 1. Kop Surat Editorial Emerald-Sage (Seragam dengan Laporan Keuangan)
          _buildEditorialHeader(
            title: 'REKENING KORAN',
            subtitle:
                'LAPORAN MUTASI BULANAN  |  ${Formatters.monthYear(year, month).toUpperCase()}',
            printedAt: now,
          ),
          pw.SizedBox(height: 12),

          // 2. Informasi Dompet & Periode
          pw.Container(
            padding: const pw.EdgeInsets.symmetric(horizontal: 12, vertical: 9),
            decoration: pw.BoxDecoration(
              color: _pdfFillZebra,
              borderRadius: pw.BorderRadius.circular(6),
              border: pw.Border.all(color: _pdfBorderSoft, width: 0.8),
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
                        'DOMPET KEUANGAN / REKENING',
                        style: pw.TextStyle(
                          fontSize: 6.7,
                          fontWeight: pw.FontWeight.bold,
                          color: _pdfMutedGray,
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
                          color: _pdfBrandDeep,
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
                          fontSize: 6.7,
                          fontWeight: pw.FontWeight.bold,
                          color: _pdfMutedGray,
                        ),
                      ),
                      pw.SizedBox(height: 2),
                      pw.Text(
                        '${Formatters.dateShort(startDate)} - ${Formatters.dateShort(endDate)}',
                        style: pw.TextStyle(
                          fontSize: 8.8,
                          fontWeight: pw.FontWeight.bold,
                          color: _pdfCharcoal,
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
                          fontSize: 6.7,
                          fontWeight: pw.FontWeight.bold,
                          color: _pdfMutedGray,
                        ),
                      ),
                      pw.SizedBox(height: 2),
                      pw.Text(
                        '${report.lines.length} trx (${Formatters.rupiah(netDelta, showSign: true)})',
                        style: pw.TextStyle(
                          fontSize: 8.3,
                          fontWeight: pw.FontWeight.bold,
                          color: netDelta >= 0 ? _pdfCreditGreen : _pdfDebitRed,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          pw.SizedBox(height: 10),

          // 3. Ringkasan 4 Kolom Soft Emerald-Sage (tanpa warna biru ngejreng)
          pw.Row(
            children: [
              _buildEditorialSummaryBox(
                label: 'SALDO SEBELUMNYA',
                value: Formatters.rupiah(report.openingBalance),
                valueColor: _pdfBrandDeep,
              ),
              pw.SizedBox(width: 6),
              _buildEditorialSummaryBox(
                label: 'TOTAL KREDIT (MASUK)',
                value: Formatters.rupiah(report.totalCredit),
                valueColor: _pdfCreditGreen,
              ),
              pw.SizedBox(width: 6),
              _buildEditorialSummaryBox(
                label: 'TOTAL DEBIT (KELUAR)',
                value: Formatters.rupiah(report.totalDebit),
                valueColor: _pdfDebitRed,
              ),
              pw.SizedBox(width: 6),
              _buildEditorialSummaryBox(
                label: 'SISA SALDO AKHIR',
                value: Formatters.rupiah(report.closingBalance),
                highlighted: true,
              ),
            ],
          ),
          if (report.currentSavingAllocated > 0) ...[
            pw.SizedBox(height: 7),
            pw.Container(
              padding: const pw.EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: pw.BoxDecoration(
                color: _pdfFillLight,
                borderRadius: pw.BorderRadius.circular(5),
                border: pw.Border.all(color: _pdfBorderSoft, width: 0.7),
              ),
              child: pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                children: [
                  pw.Text(
                    'Catatan: Alokasi dana Saving di dalam saldo dompet saat ini',
                    style: const pw.TextStyle(fontSize: 8.0, color: _pdfDarkGray),
                  ),
                  pw.Text(
                    Formatters.rupiah(report.currentSavingAllocated),
                    style: pw.TextStyle(
                      fontSize: 8.4,
                      fontWeight: pw.FontWeight.bold,
                      color: _pdfBrandPrimary,
                    ),
                  ),
                ],
              ),
            ),
          ],
          pw.SizedBox(height: 14),

          // 4. Tabel Rincian Mutasi
          _pdfSectionHeading(
            'RINCIAN MUTASI REKENING',
            trailing: 'Kronologis (lama -> terbaru)',
          ),
          pw.SizedBox(height: 5),
          pw.Table(
            border: const pw.TableBorder(
              top: pw.BorderSide(color: _pdfBrandDeep, width: 0.9),
              bottom: pw.BorderSide(color: _pdfBrandDeep, width: 0.9),
              left: pw.BorderSide(color: _pdfBorderSoft, width: 0.6),
              right: pw.BorderSide(color: _pdfBorderSoft, width: 0.6),
              horizontalInside: pw.BorderSide(color: _pdfBorderSoft, width: 0.5),
            ),
            columnWidths: const {
              0: pw.FixedColumnWidth(64),
              1: pw.FlexColumnWidth(2.4),
              2: pw.FixedColumnWidth(84),
              3: pw.FixedColumnWidth(84),
              4: pw.FixedColumnWidth(90),
            },
            children: tableRows,
          ),
          pw.SizedBox(height: 14),

          // 5. Ringkasan Sisa Saldo Akhir + TERBILANG (Tema Soft Emerald-Sage)
          pw.Container(
            padding: const pw.EdgeInsets.all(12),
            decoration: pw.BoxDecoration(
              color: _pdfFillZebra,
              borderRadius: pw.BorderRadius.circular(6),
              border: pw.Border.all(color: _pdfBrandPrimary, width: 0.9),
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
                        fontSize: 8.8,
                        fontWeight: pw.FontWeight.bold,
                        color: _pdfBrandDeep,
                        letterSpacing: 0.3,
                      ),
                    ),
                    pw.Text(
                      Formatters.rupiah(report.closingBalance),
                      style: pw.TextStyle(
                        fontSize: 13.0,
                        fontWeight: pw.FontWeight.bold,
                        color: _pdfBrandDeep,
                      ),
                    ),
                  ],
                ),
                pw.SizedBox(height: 7),
                pw.Container(height: 0.6, color: _pdfBorderSoft),
                pw.SizedBox(height: 7),
                pw.Row(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Text(
                      'Terbilang : ',
                      style: pw.TextStyle(
                        fontSize: 8.3,
                        fontWeight: pw.FontWeight.bold,
                        color: _pdfDarkGray,
                      ),
                    ),
                    pw.Expanded(
                      child: pw.Text(
                        terbilangAkhir,
                        style: const pw.TextStyle(
                          fontSize: 8.5,
                          color: _pdfInkDark,
                        ),
                      ),
                    ),
                  ],
                ),
                pw.SizedBox(height: 5),
                pw.Text(
                  'Dokumen ini dibuat otomatis secara offline oleh ${AppConfig.appName} - Copyright © ${now.year} daysheet.id',
                  style: const pw.TextStyle(fontSize: 7.2, color: _pdfMutedGray),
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
