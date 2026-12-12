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
}
