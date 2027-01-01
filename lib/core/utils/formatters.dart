import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

class Formatters {
  Formatters._();

  /// Sinkron otomatis dengan AppLanguageNotifier agar semua format tanggal,
  /// bulan, singkatan angka, & terbilang mengikuti bahasa aktif (ID / EN).
  static bool isEnglish = false;

  static void setEnglish(bool value) {
    isEnglish = value;
  }

  static final NumberFormat _idrFormat = NumberFormat.currency(
    locale: 'id_ID',
    symbol: 'Rp ',
    decimalDigits: 0,
  );

  static final NumberFormat _plainNumberFormat =
      NumberFormat.decimalPattern('id_ID');
  static final RegExp _nonDigitsRegex = RegExp(r'[^0-9]');

  // Cache DateFormat per locale agar tidak mengalokasi & parsing pola ICU
  // ratusan kali per detik saat scroll kalender/daftar transaksi.
  static DateFormat? _dateShortId;
  static DateFormat? _dateShortEn;
  static DateFormat? _dateFullId;
  static DateFormat? _dateFullEn;
  static DateFormat? _monthYearId;
  static DateFormat? _monthYearEn;
  static DateFormat? _monthNameId;
  static DateFormat? _monthNameEn;

  static DateFormat _shortFmt(bool en) => en
      ? (_dateShortEn ??= DateFormat('dd MMM yyyy', 'en_US'))
      : (_dateShortId ??= DateFormat('dd MMM yyyy', 'id_ID'));

  static DateFormat _fullFmt(bool en) => en
      ? (_dateFullEn ??= DateFormat('EEEE, dd MMM yyyy', 'en_US'))
      : (_dateFullId ??= DateFormat('EEEE, dd MMM yyyy', 'id_ID'));

  static DateFormat _monthYearFmt(bool en) => en
      ? (_monthYearEn ??= DateFormat('MMMM yyyy', 'en_US'))
      : (_monthYearId ??= DateFormat('MMMM yyyy', 'id_ID'));

  static DateFormat _monthNameFmt(bool en) => en
      ? (_monthNameEn ??= DateFormat('MMMM', 'en_US'))
      : (_monthNameId ??= DateFormat('MMMM', 'id_ID'));

  static String rupiah(int amount, {bool showSign = false}) {
    final absFormatted = _idrFormat.format(amount.abs());
    if (amount < 0) return '-$absFormatted';
    if (showSign && amount > 0) return '+$absFormatted';
    return absFormatted;
  }

  static String plainNumber(int amount) => _plainNumberFormat.format(amount);

  /// Ringkas untuk sumbu chart: Rp 1,5 jt / Rp 500 rb (ID) atau Rp 1.5M / Rp 500K (EN)
  static String compactRupiah(int amount, {bool? isEn}) {
    final en = isEn ?? isEnglish;
    final neg = amount < 0 ? '-' : '';
    final v = amount.abs();
    if (v >= 1000000000) {
      final num = v / 1000000000;
      final s = num.toStringAsFixed(num >= 10 ? 0 : 1);
      return en ? '${neg}Rp ${s}B' : '${neg}Rp ${s.replaceAll('.', ',')} M';
    }
    if (v >= 1000000) {
      final num = v / 1000000;
      final s = num.toStringAsFixed(num >= 10 ? 0 : 1);
      return en ? '${neg}Rp ${s}M' : '${neg}Rp ${s.replaceAll('.', ',')} jt';
    }
    if (v >= 1000) {
      final num = v / 1000;
      return en
          ? '${neg}Rp ${num.toStringAsFixed(0)}K'
          : '${neg}Rp ${num.toStringAsFixed(0)} rb';
    }
    return '${neg}Rp $v';
  }

  static int parseRupiah(String input) {
    final digitsOnly = input.replaceAll(_nonDigitsRegex, '');
    if (digitsOnly.isEmpty) return 0;
    return int.tryParse(digitsOnly) ?? 0;
  }

  static String dateShort(DateTime date, {bool? isEn}) {
    return _shortFmt(isEn ?? isEnglish).format(date);
  }

  static String dateFull(DateTime date, {bool? isEn}) {
    return _fullFmt(isEn ?? isEnglish).format(date);
  }

  static String monthYear(int year, int month, {bool? isEn}) {
    return _monthYearFmt(isEn ?? isEnglish).format(DateTime(year, month));
  }

  static String monthName(int month, {bool? isEn}) {
    return _monthNameFmt(isEn ?? isEnglish).format(DateTime(2026, month));
  }

  static String isoDate(DateTime date) {
    final y = date.year.toString().padLeft(4, '0');
    final m = date.month.toString().padLeft(2, '0');
    final d = date.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  /// Format tanggal ringkas `dd/MM/yyyy` (contoh: `01/01/2027`).
  static String dateSlash(DateTime date) {
    final d = date.day.toString().padLeft(2, '0');
    final m = date.month.toString().padLeft(2, '0');
    final y = date.year.toString().padLeft(4, '0');
    return '$d/$m/$y';
  }

  /// Mengubah string ISO `YYYY-MM-DD` (mis. dari SQLite) menjadi tampilan `dd/MM/yyyy`.
  static String dateSlashFromIso(String iso) {
    final t = iso.trim();
    if (t.length >= 10 && t[4] == '-' && t[7] == '-') {
      return '${t.substring(8, 10)}/${t.substring(5, 7)}/${t.substring(0, 4)}';
    }
    final parsed = DateTime.tryParse(t);
    if (parsed != null) return dateSlash(parsed);
    return t;
  }

  static DateTime dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);

  /// Mengubah angka nominal Rupiah menjadi kalimat Terbilang (ID) atau In Words (EN).
  /// Contoh ID: 1000000 -> "Satu Juta Rupiah"
  /// Contoh EN: 1000000 -> "One Million Rupiah"
  static String terbilangRupiah(int amount, {bool? isEn}) {
    final en = isEn ?? isEnglish;
    if (en) {
      if (amount == 0) return 'Zero Rupiah';
      final prefix = amount < 0 ? 'Minus ' : '';
      final words = _englishWords(amount.abs()).trim();
      return '$prefix$words Rupiah';
    }
    if (amount == 0) return 'Nol Rupiah';
    final prefix = amount < 0 ? 'Minus ' : '';
    final words = _terbilangWords(amount.abs()).trim();
    return '$prefix$words Rupiah';
  }

  static String _englishWords(int n) {
    const belowTwenty = [
      '',
      'One',
      'Two',
      'Three',
      'Four',
      'Five',
      'Six',
      'Seven',
      'Eight',
      'Nine',
      'Ten',
      'Eleven',
      'Twelve',
      'Thirteen',
      'Fourteen',
      'Fifteen',
      'Sixteen',
      'Seventeen',
      'Eighteen',
      'Nineteen',
    ];
    const tens = [
      '',
      '',
      'Twenty',
      'Thirty',
      'Forty',
      'Fifty',
      'Sixty',
      'Seventy',
      'Eighty',
      'Ninety',
    ];

    if (n < 20) return belowTwenty[n];
    if (n < 100) {
      final rem = n % 10;
      return rem == 0 ? tens[n ~/ 10] : '${tens[n ~/ 10]} ${belowTwenty[rem]}';
    }
    if (n < 1000) {
      final rem = n % 100;
      final head = '${belowTwenty[n ~/ 100]} Hundred';
      return rem == 0 ? head : '$head ${_englishWords(rem)}';
    }
    if (n < 1000000) {
      final rem = n % 1000;
      final head = '${_englishWords(n ~/ 1000)} Thousand';
      return rem == 0 ? head : '$head ${_englishWords(rem)}';
    }
    if (n < 1000000000) {
      final rem = n % 1000000;
      final head = '${_englishWords(n ~/ 1000000)} Million';
      return rem == 0 ? head : '$head ${_englishWords(rem)}';
    }
    if (n < 1000000000000) {
      final rem = n % 1000000000;
      final head = '${_englishWords(n ~/ 1000000000)} Billion';
      return rem == 0 ? head : '$head ${_englishWords(rem)}';
    }
    final rem = n % 1000000000000;
    final head = '${_englishWords(n ~/ 1000000000000)} Trillion';
    return rem == 0 ? head : '$head ${_englishWords(rem)}';
  }

  static String _terbilangWords(int n) {
    const satuan = [
      '',
      'Satu',
      'Dua',
      'Tiga',
      'Empat',
      'Lima',
      'Enam',
      'Tujuh',
      'Delapan',
      'Sembilan',
      'Sepuluh',
      'Sebelas',
    ];

    if (n < 12) return satuan[n];
    if (n < 20) return '${_terbilangWords(n - 10)} Belas';
    if (n < 100) {
      final puluhan = '${satuan[n ~/ 10]} Puluh';
      final sisa = n % 10;
      return sisa == 0 ? puluhan : '$puluhan ${_terbilangWords(sisa)}';
    }
    if (n < 200) {
      final sisa = n - 100;
      return sisa == 0 ? 'Seratus' : 'Seratus ${_terbilangWords(sisa)}';
    }
    if (n < 1000) {
      final ratusan = '${satuan[n ~/ 100]} Ratus';
      final sisa = n % 100;
      return sisa == 0 ? ratusan : '$ratusan ${_terbilangWords(sisa)}';
    }
    if (n < 2000) {
      final sisa = n - 1000;
      return sisa == 0 ? 'Seribu' : 'Seribu ${_terbilangWords(sisa)}';
    }
    if (n < 1000000) {
      final ribuan = '${_terbilangWords(n ~/ 1000)} Ribu';
      final sisa = n % 1000;
      return sisa == 0 ? ribuan : '$ribuan ${_terbilangWords(sisa)}';
    }
    if (n < 1000000000) {
      final jutaan = '${_terbilangWords(n ~/ 1000000)} Juta';
      final sisa = n % 1000000;
      return sisa == 0 ? jutaan : '$jutaan ${_terbilangWords(sisa)}';
    }
    if (n < 1000000000000) {
      final miliaran = '${_terbilangWords(n ~/ 1000000000)} Miliar';
      final sisa = n % 1000000000;
      return sisa == 0 ? miliaran : '$miliaran ${_terbilangWords(sisa)}';
    }
    final triliunan = '${_terbilangWords(n ~/ 1000000000000)} Triliun';
    final sisa = n % 1000000000000;
    return sisa == 0 ? triliunan : '$triliunan ${_terbilangWords(sisa)}';
  }
}

/// Formatter input nominal agar otomatis tampil pemisah ribuan (1.500.000) saat diketik.
class ThousandsSeparatorInputFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final digits = newValue.text.replaceAll(Formatters._nonDigitsRegex, '');
    if (digits.isEmpty) {
      return const TextEditingValue(text: '');
    }
    final parsed = int.tryParse(digits);
    if (parsed == null) return oldValue;
    final formatted = Formatters.plainNumber(parsed);
    return TextEditingValue(
      text: formatted,
      selection: TextSelection.collapsed(offset: formatted.length),
    );
  }
}
