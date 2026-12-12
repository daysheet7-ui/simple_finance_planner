import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

class Formatters {
  Formatters._();

  static final NumberFormat _idrFormat = NumberFormat.currency(
    locale: 'id_ID',
    symbol: 'Rp ',
    decimalDigits: 0,
  );

  static final NumberFormat _plainNumberFormat = NumberFormat.decimalPattern('id_ID');

  static String rupiah(int amount, {bool showSign = false}) {
    final absFormatted = _idrFormat.format(amount.abs());
    if (amount < 0) return '-$absFormatted';
    if (showSign && amount > 0) return '+$absFormatted';
    return absFormatted;
  }

  static String plainNumber(int amount) => _plainNumberFormat.format(amount);

  /// Ringkas untuk sumbu chart: Rp 1,5 jt / Rp 500 rb
  static String compactRupiah(int amount) {
    final neg = amount < 0 ? '-' : '';
    final v = amount.abs();
    if (v >= 1000000000) {
      final num = v / 1000000000;
      return '${neg}Rp ${num.toStringAsFixed(num >= 10 ? 0 : 1).replaceAll('.', ',')} M';
    }
    if (v >= 1000000) {
      final num = v / 1000000;
      return '${neg}Rp ${num.toStringAsFixed(num >= 10 ? 0 : 1).replaceAll('.', ',')} jt';
    }
    if (v >= 1000) {
      final num = v / 1000;
      return '${neg}Rp ${num.toStringAsFixed(0)} rb';
    }
    return '${neg}Rp $v';
  }

  static int parseRupiah(String input) {
    final digitsOnly = input.replaceAll(RegExp(r'[^0-9]'), '');
    if (digitsOnly.isEmpty) return 0;
    return int.tryParse(digitsOnly) ?? 0;
  }

  static String dateShort(DateTime date) {
    return DateFormat('dd MMM yyyy', 'id_ID').format(date);
  }

  static String dateFull(DateTime date) {
    return DateFormat('EEEE, dd MMM yyyy', 'id_ID').format(date);
  }

  static String monthYear(int year, int month) {
    return DateFormat('MMMM yyyy', 'id_ID').format(DateTime(year, month));
  }

  static String monthName(int month) {
    return DateFormat('MMMM', 'id_ID').format(DateTime(2026, month));
  }

  static String isoDate(DateTime date) {
    final y = date.year.toString().padLeft(4, '0');
    final m = date.month.toString().padLeft(2, '0');
    final d = date.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  static DateTime dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);

  /// Mengubah angka nominal Rupiah menjadi kalimat Terbilang Bahasa Indonesia formal.
  /// Contoh: 7500000 -> "Tujuh Juta Lima Ratus Ribu Rupiah"
  static String terbilangRupiah(int amount) {
    if (amount == 0) return 'Nol Rupiah';
    final prefix = amount < 0 ? 'Minus ' : '';
    final words = _terbilangWords(amount.abs()).trim();
    return '$prefix$words Rupiah';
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
    final digits = newValue.text.replaceAll(RegExp(r'[^0-9]'), '');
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
