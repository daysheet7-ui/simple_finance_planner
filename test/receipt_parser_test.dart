import 'package:flutter_test/flutter_test.dart';
import 'package:simple_financial_planner/services/receipt_parser.dart';

void main() {
  test('Parse struk minimarket campuran 1 baris & 2 baris (Indomaret)', () {
    const raw = '''
INDOMARET SUDIRMAN 2
JL. JEND SUDIRMAN NO. 45
12/12/2026 14:15  KASIR: RINA
--------------------------------
INDOMILK UHT 1L   2  17.000   34.000
ROTI TAWAR SARI   1  16.500   16.500
AQUA BOTOL 600ML
  2 x 4.000                    8.000
KOPI KENANGAN     1  22.000   22.000
CHITATO SAPI PGG  1  12.500   12.500
--------------------------------
SUBTOTAL                      93.000
DISKON                         3.000
TOTAL BELANJA                 90.000
QRIS                          90.000
TERIMA KASIH
''';

    final parsed = ReceiptParser.parseFromRawText(raw);

    expect(parsed.merchantName, 'INDOMARET SUDIRMAN 2');
    expect(parsed.date, DateTime(2026, 12, 12));
    expect(parsed.totalAmount, 90000);
    expect(parsed.subtotalAmount, 93000);
    expect(parsed.discountAmount, 3000);
    expect(parsed.items.length, 5);

    expect(parsed.items[0].name, 'INDOMILK UHT 1L');
    expect(parsed.items[0].quantity, 2);
    expect(parsed.items[0].totalPrice, 34000);
    expect(parsed.items[0].suggestedSubType, 'needs');

    expect(parsed.items[2].name, 'AQUA BOTOL 600ML');
    expect(parsed.items[2].quantity, 2);
    expect(parsed.items[2].totalPrice, 8000);
    expect(parsed.items[2].suggestedSubType, 'needs');

    expect(parsed.items[3].name, 'KOPI KENANGAN');
    expect(parsed.items[3].suggestedSubType, 'wants');

    expect(parsed.items[4].name, 'CHITATO SAPI PGG');
    expect(parsed.items[4].suggestedSubType, 'wants');
  });

  test('Parse baris OCR terpisah kolom kiri & kanan berdasarkan koordinat Y', () {
    const ocrLines = [
      OcrTextLine(text: 'ALFAMART KEMANG', left: 40, top: 10, right: 260, bottom: 34),
      OcrTextLine(text: '10 Des 2026', left: 40, top: 42, right: 150, bottom: 60),
      // Kolom kiri & kanan terpisah blok tapi sejajar Y
      OcrTextLine(text: 'BERAS PANDAN 5KG', left: 20, top: 90, right: 190, bottom: 112),
      OcrTextLine(text: '78.500', left: 250, top: 92, right: 320, bottom: 112),
      OcrTextLine(text: 'TELUR AYAM 1KG', left: 20, top: 122, right: 180, bottom: 144),
      OcrTextLine(text: '31.000', left: 250, top: 121, right: 320, bottom: 143),
      OcrTextLine(text: 'GRAND TOTAL', left: 20, top: 170, right: 160, bottom: 194),
      OcrTextLine(text: 'Rp 109.500', left: 230, top: 171, right: 320, bottom: 194),
    ];

    final parsed = ReceiptParser.parseFromOcrLines(ocrLines);

    expect(parsed.merchantName, 'ALFAMART KEMANG');
    expect(parsed.date, DateTime(2026, 12, 10));
    expect(parsed.totalAmount, 109500);
    expect(parsed.items.length, 2);
    expect(parsed.items[0].name, 'BERAS PANDAN 5KG');
    expect(parsed.items[0].totalPrice, 78500);
    expect(parsed.items[1].name, 'TELUR AYAM 1KG');
    expect(parsed.items[1].totalPrice, 31000);
  });

  test('Parse screenshot bukti pembayaran QRIS / m-Banking', () {
    const raw = '''
TRANSAKSI BERHASIL
11-12-2026 19:20 WIB
Merchant: FORE COFFEE PLAZA
Metode: QRIS
Nominal
Rp 38.000,00
Biaya Admin Rp 0
''';

    final parsed = ReceiptParser.parseFromRawText(raw);

    expect(parsed.merchantName, 'FORE COFFEE PLAZA');
    expect(parsed.date, DateTime(2026, 12, 11));
    expect(parsed.totalAmount, 38000);
    expect(parsed.suggestedSubType, 'wants');
  });

  test('Parse struk laundry 3-baris & perbaikan huruf-angka OCR (Rp48.O00)', () {
    const raw = '''
KLIN LAUNDRY EXPRESS
Nota: TRX/20260402/125
Customer: Nuriati
Terima: 02 Apr 2026 08:30
Estimasi: 05 Apr 2026
Status: Lunas
Parfum: Sakura
--------------------------------
Cuci Kering Gosok Reguler 6 Kilo
48.O00
6 kg x 8.000
--------------------------------
Subtotal : Rp48.O00
Grand Total Rp48.000,-
''';

    final parsed = ReceiptParser.parseFromRawText(raw);

    expect(parsed.merchantName, 'KLIN LAUNDRY EXPRESS');
    expect(parsed.date, DateTime(2026, 4, 2));
    expect(parsed.totalAmount, 48000);
    expect(parsed.suggestedSubType, 'needs');
    expect(parsed.notes, contains('TRX/20260402/125'));
    expect(parsed.items.length, 1);
    expect(parsed.items.first.name, 'Cuci Kering Gosok Reguler 6 Kilo');
    expect(parsed.items.first.quantity, 6);
    expect(parsed.items.first.unitPrice, 8000);
    expect(parsed.items.first.totalPrice, 48000);
  });

  test('Parse struk OCR dengan teks miring & baris bertumpuk di kolom kiri', () {
    const ocrLines = [
      OcrTextLine(text: 'WARTEG BAHARI', left: 30, top: 10, right: 240, bottom: 32),
      OcrTextLine(text: '16/12/2026', left: 30, top: 38, right: 140, bottom: 54),
      // Baris nama item + harga kanan sedikit miring 5px, lalu baris qty tepat di bawah nama item
      OcrTextLine(text: 'Nasi Ayam Goreng', left: 20, top: 80, right: 200, bottom: 100),
      OcrTextLine(text: 'Rp3O.000', left: 250, top: 85, right: 330, bottom: 105),
      OcrTextLine(text: '2 porsi x l5.000', left: 24, top: 102, right: 165, bottom: 118),
      OcrTextLine(text: 'TOTAL', left: 20, top: 145, right: 100, bottom: 166),
      OcrTextLine(text: 'Rp30.000', left: 250, top: 147, right: 330, bottom: 168),
    ];

    final parsed = ReceiptParser.parseFromOcrLines(ocrLines);

    expect(parsed.merchantName, 'WARTEG BAHARI');
    expect(parsed.totalAmount, 30000);
    expect(parsed.items.length, 1);
    expect(parsed.items.first.name, 'Nasi Ayam Goreng');
    expect(parsed.items.first.quantity, 2);
    expect(parsed.items.first.unitPrice, 15000);
    expect(parsed.items.first.totalPrice, 30000);
    expect(parsed.items.first.suggestedSubType, 'needs');
  });
}
