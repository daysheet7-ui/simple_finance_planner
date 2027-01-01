import 'dart:typed_data';

import 'package:excel/excel.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import '../core/config/app_config.dart';
import '../core/utils/formatters.dart';
import '../core/widgets/payment_bank_card.dart';
import '../data/models/finance_models.dart';
import '../data/repositories/finance_repository.dart';
import 'excel_share_helper.dart';
import 'local_file_saver.dart';

/// Layanan ekspor Rekening Koran (PDF & Excel) 100% offline.
/// Baik unduhan bulanan maupun rentang tanggal bebas menghasilkan format
/// **REKENING KORAN** resmi yang seragam (Saldo Sebelumnya, Mutasi Kronologis,
/// Sisa Saldo Akhir, & Terbilang).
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

  // Palet Editorial Emerald-Sage tenang & formal khusus Rekening Koran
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
  static const _pdfFillHighlight = PdfColor.fromInt(0xFFE7F7F1);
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
    required bool isEn,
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
                  isEn
                      ? 'Printed: ${Formatters.dateShort(printedAt, isEn: true)}'
                      : 'Dicetak: ${Formatters.dateShort(printedAt, isEn: false)}',
                  style: const pw.TextStyle(color: _pdfMutedGray, fontSize: 7.3),
                ),
              ],
            ),
          ],
        ),
        pw.SizedBox(height: 9),
        // Garis aksen 3-segmen Emerald-Teal yang halus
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

  pw.Widget _buildEditorialFooter(
    pw.Context context,
    DateTime now, {
    required bool isEn,
  }) {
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
            isEn
                ? 'Page ${context.pageNumber} of ${context.pagesCount}'
                : 'Halaman ${context.pageNumber} dari ${context.pagesCount}',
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

  // ===========================================================================
  // REKENING KORAN RENTANG TANGGAL (EKSPOR LANGSUNG DARI PENGATURAN)
  // ===========================================================================

  /// Menghasilkan bytes Excel (.xlsx) Rekening Koran untuk rentang tanggal terpilih.
  Future<Uint8List> buildExcelBytes({
    required DateTime startDate,
    required DateTime endDate,
    int? paymentMethodId,
    bool isEn = false,
  }) async {
    final normalizedStart = startDate.isAfter(endDate) ? endDate : startDate;
    final normalizedEnd = startDate.isAfter(endDate) ? startDate : endDate;
    final report = await repository.getBankStatementForRange(
      startDate: normalizedStart,
      endDate: normalizedEnd,
      paymentMethodId: paymentMethodId,
      isEn: isEn,
    );
    final periodLabel =
        '${Formatters.dateShort(normalizedStart, isEn: isEn)} - ${Formatters.dateShort(normalizedEnd, isEn: isEn)}';
    return _buildBankStatementExcelFromReport(
      report: report,
      startDate: normalizedStart,
      periodLabel: periodLabel,
      openingSubtitle: isEn
          ? 'Opening balance for period $periodLabel'
          : 'Saldo pembuka periode $periodLabel',
      isEn: isEn,
    );
  }

  /// Ekspor Excel Rekening Koran langsung ke folder `Download/fimo by daysheet/Rekening Koran/`.
  Future<SavedLocalFile> saveExcelToAppFolder({
    required DateTime startDate,
    required DateTime endDate,
    int? paymentMethodId,
    bool isEn = false,
  }) async {
    final normalizedStart = startDate.isAfter(endDate) ? endDate : startDate;
    final normalizedEnd = startDate.isAfter(endDate) ? startDate : endDate;
    final bytes = await buildExcelBytes(
      startDate: normalizedStart,
      endDate: normalizedEnd,
      paymentMethodId: paymentMethodId,
      isEn: isEn,
    );
    final filename = isEn
        ? 'Bank_Statement_${Formatters.isoDate(normalizedStart)}_to_${Formatters.isoDate(normalizedEnd)}.xlsx'
        : 'Rekening_Koran_${Formatters.isoDate(normalizedStart)}_sd_${Formatters.isoDate(normalizedEnd)}.xlsx';
    return saveFileToAppFolder(
      bytes: bytes,
      fileName: filename,
      mimeType:
          'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
      subFolder: isEn ? 'Bank Statement' : 'Rekening Koran',
      notificationTitle: isEn
          ? 'Bank Statement (Excel) Downloaded'
          : 'Rekening Koran Excel Selesai Diunduh',
    );
  }

  /// Ekspor Excel Rekening Koran ke file lokal & buka Share Sheet / download.
  Future<void> exportAndShareExcel({
    required DateTime startDate,
    required DateTime endDate,
    int? paymentMethodId,
    bool isEn = false,
  }) async {
    final normalizedStart = startDate.isAfter(endDate) ? endDate : startDate;
    final normalizedEnd = startDate.isAfter(endDate) ? startDate : endDate;
    final bytes = await buildExcelBytes(
      startDate: normalizedStart,
      endDate: normalizedEnd,
      paymentMethodId: paymentMethodId,
      isEn: isEn,
    );
    final filename = isEn
        ? 'Bank_Statement_${Formatters.isoDate(normalizedStart)}_to_${Formatters.isoDate(normalizedEnd)}.xlsx'
        : 'Rekening_Koran_${Formatters.isoDate(normalizedStart)}_sd_${Formatters.isoDate(normalizedEnd)}.xlsx';
    await shareExcelBytes(
      bytes: bytes,
      filename: filename,
      subject: isEn
          ? 'Bank Statement (${Formatters.dateShort(normalizedStart, isEn: true)} - ${Formatters.dateShort(normalizedEnd, isEn: true)})'
          : 'Rekening Koran (${Formatters.dateShort(normalizedStart, isEn: false)} - ${Formatters.dateShort(normalizedEnd, isEn: false)})',
    );
  }

  /// Menghasilkan bytes PDF (.pdf) Rekening Koran untuk rentang tanggal terpilih.
  Future<Uint8List> buildPdfBytes({
    required DateTime startDate,
    required DateTime endDate,
    int? paymentMethodId,
    bool isEn = false,
  }) async {
    final normalizedStart = startDate.isAfter(endDate) ? endDate : startDate;
    final normalizedEnd = startDate.isAfter(endDate) ? startDate : endDate;
    final report = await repository.getBankStatementForRange(
      startDate: normalizedStart,
      endDate: normalizedEnd,
      paymentMethodId: paymentMethodId,
      isEn: isEn,
    );
    final periodLabel =
        '${Formatters.dateShort(normalizedStart, isEn: isEn)} - ${Formatters.dateShort(normalizedEnd, isEn: isEn)}';
    final accountLabel = report.localizedAccountLabel(isEn: isEn);
    return _buildBankStatementPdfFromReport(
      report: report,
      startDate: normalizedStart,
      endDate: normalizedEnd,
      docTitle: isEn
          ? 'Bank Statement $accountLabel - $periodLabel'
          : 'Rekening Koran $accountLabel - $periodLabel',
      headerSubtitle: isEn
          ? 'ACCOUNT STATEMENT  |  ${periodLabel.toUpperCase()}'
          : 'MUTASI REKENING  |  ${periodLabel.toUpperCase()}',
      openingTitle: isEn
          ? 'OPENING BALANCE (START OF PERIOD)'
          : 'SALDO SEBELUMNYA (AWAL PERIODE)',
      openingSubtitle: isEn
          ? 'Opening balance for period $periodLabel'
          : 'Saldo pembuka periode $periodLabel',
      closingLabel: isEn
          ? 'CLOSING BALANCE ($periodLabel)'
          : 'SISA SALDO AKHIR ($periodLabel)',
      isEn: isEn,
    );
  }

  /// Ekspor PDF Rekening Koran langsung ke folder `Download/fimo by daysheet/Rekening Koran/`.
  Future<SavedLocalFile> savePdfToAppFolder({
    required DateTime startDate,
    required DateTime endDate,
    int? paymentMethodId,
    bool isEn = false,
  }) async {
    final normalizedStart = startDate.isAfter(endDate) ? endDate : startDate;
    final normalizedEnd = startDate.isAfter(endDate) ? startDate : endDate;
    final bytes = await buildPdfBytes(
      startDate: normalizedStart,
      endDate: normalizedEnd,
      paymentMethodId: paymentMethodId,
      isEn: isEn,
    );
    final filename = isEn
        ? 'Bank_Statement_${Formatters.isoDate(normalizedStart)}_to_${Formatters.isoDate(normalizedEnd)}.pdf'
        : 'Rekening_Koran_${Formatters.isoDate(normalizedStart)}_sd_${Formatters.isoDate(normalizedEnd)}.pdf';
    return saveFileToAppFolder(
      bytes: bytes,
      fileName: filename,
      mimeType: 'application/pdf',
      subFolder: isEn ? 'Bank Statement' : 'Rekening Koran',
      notificationTitle: isEn
          ? 'Bank Statement (PDF) Downloaded'
          : 'Rekening Koran PDF Selesai Diunduh',
    );
  }

  /// Ekspor PDF Rekening Koran & buka preview/share/print native (100% offline).
  Future<void> exportAndSharePdf({
    required DateTime startDate,
    required DateTime endDate,
    int? paymentMethodId,
    bool isEn = false,
  }) async {
    final normalizedStart = startDate.isAfter(endDate) ? endDate : startDate;
    final normalizedEnd = startDate.isAfter(endDate) ? startDate : endDate;
    final bytes = await buildPdfBytes(
      startDate: normalizedStart,
      endDate: normalizedEnd,
      paymentMethodId: paymentMethodId,
      isEn: isEn,
    );
    final filename = isEn
        ? 'Bank_Statement_${Formatters.isoDate(normalizedStart)}_to_${Formatters.isoDate(normalizedEnd)}.pdf'
        : 'Rekening_Koran_${Formatters.isoDate(normalizedStart)}_sd_${Formatters.isoDate(normalizedEnd)}.pdf';
    await Printing.sharePdf(bytes: bytes, filename: filename);
  }

  // ===========================================================================
  // REKENING KORAN BULANAN (PDF & EXCEL ALA BANK / ATM)
  // ===========================================================================

  Future<Uint8List> buildBankStatementPdfBytes({
    required int year,
    required int month,
    int? paymentMethodId,
    bool isEn = false,
  }) async {
    final report = await repository.getMonthlyBankStatement(
      year: year,
      month: month,
      paymentMethodId: paymentMethodId,
      isEn: isEn,
    );
    final startDate = DateTime(year, month, 1);
    final endDate = DateTime(year, month + 1, 0);
    final monthLabel = Formatters.monthYear(year, month, isEn: isEn);
    final accountLabel = report.localizedAccountLabel(isEn: isEn);

    return _buildBankStatementPdfFromReport(
      report: report,
      startDate: startDate,
      endDate: endDate,
      docTitle: isEn
          ? 'Bank Statement $accountLabel - $monthLabel'
          : 'Rekening Koran $accountLabel - $monthLabel',
      headerSubtitle: isEn
          ? 'MONTHLY STATEMENT  |  ${monthLabel.toUpperCase()}'
          : 'MUTASI BULANAN  |  ${monthLabel.toUpperCase()}',
      openingTitle: isEn
          ? 'OPENING BALANCE (START OF MONTH)'
          : 'SALDO SEBELUMNYA (AWAL BULAN)',
      openingSubtitle: isEn
          ? 'Opening balance for $monthLabel'
          : 'Saldo pembuka periode $monthLabel',
      closingLabel: isEn
          ? 'CLOSING BALANCE FOR ${monthLabel.toUpperCase()}'
          : 'SISA SALDO AKHIR PERIODE ${monthLabel.toUpperCase()}',
      isEn: isEn,
    );
  }

  /// Ekspor PDF Rekening Koran bulanan langsung ke folder `Download/fimo by daysheet/Rekening Koran/`.
  Future<SavedLocalFile> saveBankStatementPdfToAppFolder({
    required int year,
    required int month,
    int? paymentMethodId,
    String? accountSlug,
    bool isEn = false,
  }) async {
    final bytes = await buildBankStatementPdfBytes(
      year: year,
      month: month,
      paymentMethodId: paymentMethodId,
      isEn: isEn,
    );
    final fallbackSlug = isEn ? 'All_Wallets' : 'Semua_Dompet';
    final slug = (accountSlug ?? fallbackSlug)
        .replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');
    final mm = month.toString().padLeft(2, '0');
    final filename = isEn
        ? 'Bank_Statement_${slug}_$year-$mm.pdf'
        : 'Rekening_Koran_${slug}_$year-$mm.pdf';
    return saveFileToAppFolder(
      bytes: bytes,
      fileName: filename,
      mimeType: 'application/pdf',
      subFolder: isEn ? 'Bank Statement' : 'Rekening Koran',
      notificationTitle: isEn
          ? 'Bank Statement (PDF) Downloaded'
          : 'Rekening Koran PDF Selesai Diunduh',
    );
  }

  Future<void> exportAndShareBankStatementPdf({
    required int year,
    required int month,
    int? paymentMethodId,
    String? accountSlug,
    bool isEn = false,
  }) async {
    final bytes = await buildBankStatementPdfBytes(
      year: year,
      month: month,
      paymentMethodId: paymentMethodId,
      isEn: isEn,
    );
    final fallbackSlug = isEn ? 'All_Wallets' : 'Semua_Dompet';
    final slug = (accountSlug ?? fallbackSlug)
        .replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');
    final mm = month.toString().padLeft(2, '0');
    final filename = isEn
        ? 'Bank_Statement_${slug}_$year-$mm.pdf'
        : 'Rekening_Koran_${slug}_$year-$mm.pdf';
    await Printing.sharePdf(bytes: bytes, filename: filename);
  }

  Future<Uint8List> buildBankStatementExcelBytes({
    required int year,
    required int month,
    int? paymentMethodId,
    bool isEn = false,
  }) async {
    final report = await repository.getMonthlyBankStatement(
      year: year,
      month: month,
      paymentMethodId: paymentMethodId,
      isEn: isEn,
    );
    final monthLabel = Formatters.monthYear(year, month, isEn: isEn);
    return _buildBankStatementExcelFromReport(
      report: report,
      startDate: DateTime(year, month, 1),
      periodLabel: monthLabel,
      openingSubtitle: isEn
          ? 'Opening balance for $monthLabel'
          : 'Saldo pembuka periode $monthLabel',
      isEn: isEn,
    );
  }

  /// Ekspor Excel Rekening Koran bulanan langsung ke folder `Download/fimo by daysheet/Rekening Koran/`.
  Future<SavedLocalFile> saveBankStatementExcelToAppFolder({
    required int year,
    required int month,
    int? paymentMethodId,
    String? accountSlug,
    bool isEn = false,
  }) async {
    final bytes = await buildBankStatementExcelBytes(
      year: year,
      month: month,
      paymentMethodId: paymentMethodId,
      isEn: isEn,
    );
    final fallbackSlug = isEn ? 'All_Wallets' : 'Semua_Dompet';
    final slug = (accountSlug ?? fallbackSlug)
        .replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');
    final mm = month.toString().padLeft(2, '0');
    final filename = isEn
        ? 'Bank_Statement_${slug}_$year-$mm.xlsx'
        : 'Rekening_Koran_${slug}_$year-$mm.xlsx';
    return saveFileToAppFolder(
      bytes: bytes,
      fileName: filename,
      mimeType:
          'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
      subFolder: isEn ? 'Bank Statement' : 'Rekening Koran',
      notificationTitle: isEn
          ? 'Bank Statement (Excel) Downloaded'
          : 'Rekening Koran Excel Selesai Diunduh',
    );
  }

  Future<void> exportAndShareBankStatementExcel({
    required int year,
    required int month,
    int? paymentMethodId,
    String? accountSlug,
    bool isEn = false,
  }) async {
    final bytes = await buildBankStatementExcelBytes(
      year: year,
      month: month,
      paymentMethodId: paymentMethodId,
      isEn: isEn,
    );
    final fallbackSlug = isEn ? 'All_Wallets' : 'Semua_Dompet';
    final slug = (accountSlug ?? fallbackSlug)
        .replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');
    final mm = month.toString().padLeft(2, '0');
    final filename = isEn
        ? 'Bank_Statement_${slug}_$year-$mm.xlsx'
        : 'Rekening_Koran_${slug}_$year-$mm.xlsx';
    await shareExcelBytes(
      bytes: bytes,
      filename: filename,
      subject: isEn
          ? 'Bank Statement ${accountSlug ?? 'All Wallets'} (${Formatters.monthYear(year, month, isEn: true)})'
          : 'Rekening Koran ${accountSlug ?? 'Semua Dompet'} (${Formatters.monthYear(year, month, isEn: false)})',
    );
  }

  // ===========================================================================
  // CORE BUILDER TUNGGAL REKENING KORAN (PDF & EXCEL)
  // ===========================================================================

  Future<Uint8List> _buildBankStatementPdfFromReport({
    required BankStatementReport report,
    required DateTime startDate,
    required DateTime endDate,
    required String docTitle,
    required String headerSubtitle,
    required String openingTitle,
    required String openingSubtitle,
    required String closingLabel,
    required bool isEn,
  }) async {
    final now = DateTime.now();
    final statementTheme = await _loadPdfTheme();
    final doc = pw.Document(
      title: _pdfSafe(docTitle),
      author: 'daysheet.id',
      creator: '${AppConfig.appName} by daysheet.id',
    );

    final netDelta = report.totalCredit - report.totalDebit;
    final terbilangAkhir =
        Formatters.terbilangRupiah(report.closingBalance, isEn: isEn);
    final accountLabel = report.localizedAccountLabel(isEn: isEn);
    final localizedType = report.paymentMethod != null
        ? CardStyleCatalog.localizedCardType(
            report.paymentMethod!.cardType,
            isEn: isEn,
          )
        : '';

    final tableRows = <pw.TableRow>[
      // Header Tabel Calm Deep Emerald (berulang di setiap halaman)
      pw.TableRow(
        repeat: true,
        decoration: const pw.BoxDecoration(color: _pdfBrandDeep),
        children: [
          _pdfCell(
            isEn ? 'DATE' : 'TANGGAL',
            color: PdfColors.white,
            size: 7.5,
            bold: true,
          ),
          _pdfCell(
            isEn ? 'DESCRIPTION' : 'KETERANGAN',
            color: PdfColors.white,
            size: 7.5,
            bold: true,
          ),
          _pdfCell('DEBIT',
              align: pw.TextAlign.right,
              color: PdfColors.white,
              size: 7.5,
              bold: true),
          _pdfCell(
            isEn ? 'CREDIT' : 'KREDIT',
            align: pw.TextAlign.right,
            color: PdfColors.white,
            size: 7.5,
            bold: true,
          ),
          _pdfCell(
            isEn ? 'BALANCE' : 'SISA SALDO',
            align: pw.TextAlign.right,
            color: PdfColors.white,
            size: 7.5,
            bold: true,
          ),
        ],
      ),
      // Baris 1: Saldo Sebelumnya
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
                  openingTitle,
                  style: pw.TextStyle(
                    fontSize: 8.2,
                    fontWeight: pw.FontWeight.bold,
                    color: _pdfBrandDeep,
                  ),
                ),
                pw.Text(
                  _pdfSafe(openingSubtitle),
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
            _pdfCell(
              Formatters.dateSlashFromIso(line.date),
              color: _pdfDarkGray,
              size: 7.9,
            ),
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
        footer: (context) => _buildEditorialFooter(context, now, isEn: isEn),
        build: (context) => [
          // 1. Kop Surat Resmi Rekening Koran / Bank Statement
          _buildEditorialHeader(
            title: isEn ? 'BANK STATEMENT' : 'REKENING KORAN',
            subtitle: headerSubtitle,
            printedAt: now,
            isEn: isEn,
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
                        isEn
                            ? 'WALLET / ACCOUNT'
                            : 'DOMPET KEUANGAN / REKENING',
                        style: pw.TextStyle(
                          fontSize: 6.7,
                          fontWeight: pw.FontWeight.bold,
                          color: _pdfMutedGray,
                        ),
                      ),
                      pw.SizedBox(height: 2),
                      pw.Text(
                        _pdfSafe(
                          '$accountLabel${report.paymentMethod != null ? ' ($localizedType)' : ''}',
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
                        isEn ? 'STATEMENT PERIOD' : 'RENTANG PERIODE',
                        style: pw.TextStyle(
                          fontSize: 6.7,
                          fontWeight: pw.FontWeight.bold,
                          color: _pdfMutedGray,
                        ),
                      ),
                      pw.SizedBox(height: 2),
                      pw.Text(
                        '${Formatters.dateShort(startDate, isEn: isEn)} - ${Formatters.dateShort(endDate, isEn: isEn)}',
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
                        isEn ? 'TRANSACTIONS / NET' : 'MUTASI / SELISIH',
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

          // 3. Ringkasan 4 Kolom Soft Emerald-Sage
          pw.Row(
            children: [
              _buildEditorialSummaryBox(
                label: isEn ? 'OPENING BALANCE' : 'SALDO SEBELUMNYA',
                value: Formatters.rupiah(report.openingBalance),
                valueColor: _pdfBrandDeep,
              ),
              pw.SizedBox(width: 6),
              _buildEditorialSummaryBox(
                label: isEn ? 'TOTAL CREDIT (IN)' : 'TOTAL KREDIT (MASUK)',
                value: Formatters.rupiah(report.totalCredit),
                valueColor: _pdfCreditGreen,
              ),
              pw.SizedBox(width: 6),
              _buildEditorialSummaryBox(
                label: isEn ? 'TOTAL DEBIT (OUT)' : 'TOTAL DEBIT (KELUAR)',
                value: Formatters.rupiah(report.totalDebit),
                valueColor: _pdfDebitRed,
              ),
              pw.SizedBox(width: 6),
              _buildEditorialSummaryBox(
                label: isEn ? 'CLOSING BALANCE' : 'SISA SALDO AKHIR',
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
                    isEn
                        ? 'Note: Savings allocation currently held inside wallet balance'
                        : 'Catatan: Alokasi dana Tabungan di dalam saldo dompet saat ini',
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
            isEn ? 'TRANSACTION STATEMENT DETAILS' : 'RINCIAN MUTASI REKENING',
            trailing: isEn
                ? 'Chronological (oldest -> newest)'
                : 'Kronologis (lama -> terbaru)',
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

          // 5. Ringkasan Sisa Saldo Akhir + TERBILANG / IN WORDS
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
                    pw.Expanded(
                      child: pw.Text(
                        _pdfSafe(closingLabel),
                        style: pw.TextStyle(
                          fontSize: 8.8,
                          fontWeight: pw.FontWeight.bold,
                          color: _pdfBrandDeep,
                          letterSpacing: 0.3,
                        ),
                      ),
                    ),
                    pw.SizedBox(width: 8),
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
                      isEn ? 'In Words : ' : 'Terbilang : ',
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
                  isEn
                      ? 'This document was automatically generated offline by ${AppConfig.appName} - Copyright © ${now.year} daysheet.id'
                      : 'Dokumen ini dibuat otomatis secara luring oleh ${AppConfig.appName} - Copyright © ${now.year} daysheet.id',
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

  Uint8List _buildBankStatementExcelFromReport({
    required BankStatementReport report,
    required DateTime startDate,
    required String periodLabel,
    required String openingSubtitle,
    required bool isEn,
  }) {
    final excel = Excel.createExcel();
    final defaultSheet = excel.getDefaultSheet() ?? 'Sheet1';
    final sheetName = isEn ? 'Bank Statement' : 'Rekening Koran';
    final sheet = excel[sheetName];
    if (defaultSheet != sheetName) {
      excel.delete(defaultSheet);
    }

    final accountLabel = report.localizedAccountLabel(isEn: isEn);

    sheet.appendRow([
      TextCellValue(
        isEn
            ? 'BANK STATEMENT - ${AppConfig.appName}'
            : 'REKENING KORAN - ${AppConfig.appName}',
      ),
    ]);
    sheet.appendRow([
      TextCellValue(isEn ? 'Wallet / Account' : 'Dompet / Rekening'),
      TextCellValue(accountLabel),
    ]);
    sheet.appendRow([
      TextCellValue(isEn ? 'Period' : 'Periode'),
      TextCellValue(periodLabel),
    ]);
    sheet.appendRow([
      TextCellValue(isEn ? 'Opening Balance' : 'Saldo Sebelumnya'),
      IntCellValue(report.openingBalance),
    ]);
    sheet.appendRow([
      TextCellValue(isEn ? 'Total Credit (In)' : 'Total Kredit (Masuk)'),
      IntCellValue(report.totalCredit),
    ]);
    sheet.appendRow([
      TextCellValue(isEn ? 'Total Debit (Out)' : 'Total Debit (Keluar)'),
      IntCellValue(report.totalDebit),
    ]);
    sheet.appendRow([
      TextCellValue(isEn ? 'Closing Balance' : 'Sisa Saldo Akhir'),
      IntCellValue(report.closingBalance),
    ]);
    sheet.appendRow([
      TextCellValue(isEn ? 'In Words' : 'Terbilang'),
      TextCellValue(
        Formatters.terbilangRupiah(report.closingBalance, isEn: isEn),
      ),
    ]);
    sheet.appendRow([TextCellValue('')]);

    sheet.appendRow([
      TextCellValue(isEn ? 'Date' : 'Tanggal'),
      TextCellValue(isEn ? 'Description' : 'Keterangan'),
      TextCellValue(isEn ? 'Category / Type' : 'Kategori / Jenis'),
      TextCellValue(isEn ? 'Wallet' : 'Dompet'),
      TextCellValue('Debit (Rp)'),
      TextCellValue(isEn ? 'Credit (Rp)' : 'Kredit (Rp)'),
      TextCellValue(isEn ? 'Balance (Rp)' : 'Sisa Saldo (Rp)'),
    ]);

    sheet.appendRow([
      TextCellValue(Formatters.isoDate(startDate)),
      TextCellValue(isEn ? 'OPENING BALANCE' : 'SALDO SEBELUMNYA'),
      TextCellValue(openingSubtitle),
      TextCellValue(accountLabel),
      IntCellValue(0),
      IntCellValue(0),
      IntCellValue(report.openingBalance),
    ]);

    for (final line in report.lines) {
      sheet.appendRow([
        TextCellValue(Formatters.dateSlashFromIso(line.date)),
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
      throw Exception(
        isEn
            ? 'Failed to generate Bank Statement Excel.'
            : 'Gagal membuat Excel Rekening Koran.',
      );
    }
    return Uint8List.fromList(encoded);
  }
}
