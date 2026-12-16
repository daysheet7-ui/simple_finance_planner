import 'dart:math' as math;

/// Satu baris teks mentah hasil OCR beserta bounding box (untuk merangkai baris kiri-kanan).
class OcrTextLine {
  const OcrTextLine({
    required this.text,
    this.left = 0,
    this.top = 0,
    this.right = 0,
    this.bottom = 0,
  });

  final String text;
  final double left;
  final double top;
  final double right;
  final double bottom;

  double get centerY => (top + bottom) / 2;
  double get height => math.max(1.0, bottom - top);
  double get width => math.max(1.0, right - left);
}

/// Satu item belanjaan yang diekstrak dari isi struk.
class ParsedReceiptItem {
  const ParsedReceiptItem({
    required this.name,
    required this.quantity,
    required this.totalPrice,
    required this.suggestedSubType,
    this.unitPrice,
  });

  final String name;
  final int quantity;
  final int totalPrice;
  final int? unitPrice;

  /// 'needs' atau 'wants' (saran otomatis berbasis kata kunci item)
  final String suggestedSubType;
}

/// Hasil lengkap pembacaan struk (toko, tanggal, daftar item, total, teks mentah).
class ParsedReceipt {
  const ParsedReceipt({
    required this.merchantName,
    required this.date,
    required this.totalAmount,
    required this.items,
    required this.rawText,
    this.subtotalAmount,
    this.discountAmount,
    this.taxAmount,
    this.suggestedSubType = 'needs',
    this.notes,
    this.engineLabel = 'Offline OCR Pro',
  });

  final String merchantName;
  final DateTime date;
  final int totalAmount;
  final List<ParsedReceiptItem> items;
  final String rawText;
  final int? subtotalAmount;
  final int? discountAmount;
  final int? taxAmount;
  final String suggestedSubType;
  final String? notes;

  /// Label mesin pembaca: 'Offline OCR Pro', 'AI Vision (Gemini)', atau 'Teks Manual'.
  final String engineLabel;

  ParsedReceipt copyWith({
    String? merchantName,
    DateTime? date,
    int? totalAmount,
    List<ParsedReceiptItem>? items,
    String? rawText,
    int? subtotalAmount,
    int? discountAmount,
    int? taxAmount,
    String? suggestedSubType,
    String? notes,
    String? engineLabel,
  }) {
    return ParsedReceipt(
      merchantName: merchantName ?? this.merchantName,
      date: date ?? this.date,
      totalAmount: totalAmount ?? this.totalAmount,
      items: items ?? this.items,
      rawText: rawText ?? this.rawText,
      subtotalAmount: subtotalAmount ?? this.subtotalAmount,
      discountAmount: discountAmount ?? this.discountAmount,
      taxAmount: taxAmount ?? this.taxAmount,
      suggestedSubType: suggestedSubType ?? this.suggestedSubType,
      notes: notes ?? this.notes,
      engineLabel: engineLabel ?? this.engineLabel,
    );
  }

  /// Membuat deskripsi ringkas siap pakai untuk mode "Gabung 1 Transaksi".
  String buildCombinedDescription() {
    final store = merchantName.trim();
    if (items.isEmpty) {
      return store.isNotEmpty ? store : 'Belanja (Scan Struk)';
    }
    final previewNames = items
        .take(3)
        .map((e) => e.quantity > 1 ? '${e.name} x${e.quantity}' : e.name)
        .join(', ');
    final more = items.length > 3 ? ' +${items.length - 3} item' : '';
    if (store.isEmpty) return '$previewNames$more';
    return '$store ($previewNames$more)';
  }
}

/// Parser struk belanja & bukti transaksi Indonesia (100% offline, tanpa AI cloud).
/// Mendukung:
/// - Pengelompokan koordinat Y + anti-tabrakan kolom vertikal dari Google ML Kit
/// - Perbaikan salah baca karakter OCR pada nominal (O→0, l/I→1, S→5, B→8, Rp48.000 tanpa spasi)
/// - Format struk minimarket 1 baris & 2 baris (Indomaret, Alfamart, Superindo)
/// - Format struk laundry / kafe / resto 2-3 baris (nama, qty x harga satuan, subtotal)
/// - Screenshot bukti transfer / QRIS (BCA, Mandiri, BRI, GoPay, DANA, SeaBank, dll)
class ReceiptParser {
  ReceiptParser._();

  static const _summarySkipKeywords = [
    'TOTAL',
    'SUBTOTAL',
    'SUB TOTAL',
    'GRAND TOTAL',
    'HARGA JUAL',
    'NOMINAL',
    'JUMLAH',
    'TUNAI',
    'CASH',
    'KEMBALI',
    'KEMBALIAN',
    'CHANGE',
    'PPN',
    'TAX',
    'PAJAK',
    'PB1',
    'SERVICE CHARGE',
    'SERVICE FEE',
    'DISKON',
    'DISCOUNT',
    'DISC',
    'HEMAT',
    'VOUCHER',
    'POTONGAN',
    'ANDA HEMAT',
    'QRIS',
    'DEBIT',
    'KREDIT',
    'CREDIT',
    'EDC',
    'BCA',
    'MANDIRI',
    'BRI',
    'BNI',
    'GOPAY',
    'OVO',
    'DANA',
    'SHOPEEPAY',
    'SEABANK',
    'NON TUNAI',
    'E-WALLET',
    'TRANSFER',
    'PEMBAYARAN',
    'METODE',
    'BAYAR',
    'TAGIHAN',
    'BIAYA ADMIN',
    'ADMIN',
    'DPP',
    'BKP',
    'ROUNDING',
    'PEMBULATAN',
    'POINT',
    'POIN',
    'MEMBER',
    'KASIR',
    'CASHIER',
    'STRUK',
    'INVOICE',
    'NOTA',
    'NO.',
    'NO REF',
    'ORDER ID',
    'CUSTOMER',
    'PELANGGAN',
    'TERIMA:',
    'ESTIMASI',
    'SELESAI',
    'STATUS',
    'LUNAS',
    'BELUM LUNAS',
    'PARFUM :',
    'PARFUM:',
    'PEWANGI',
    'LAYANAN:',
    'CATATAN:',
    'KETERANGAN:',
    'TELP',
    'NPWP',
    'TERIMA KASIH',
    'THANK YOU',
    'BARANG YANG SUDAH',
    'LAYANAN KONSUMEN',
    'CALL CENTER',
    'WA ',
    'WA:',
    'HP:',
    'WWW.',
    'HTTP',
    'IG:',
    'INSTAGRAM',
  ];

  static const _headerSkipKeywords = [
    'PT.',
    'PT ',
    'CV.',
    'CV ',
    'JL.',
    'JL ',
    'JALAN ',
    'NPWP',
    'TELP',
    'TLP',
    'FAX',
    'KASIR',
    'STRUK',
    'BON ',
    'NOTA',
    'INVOICE',
    'ORDER ID',
    'CUSTOMER',
    'PELANGGAN',
    'TERIMA:',
    'ESTIMASI',
    'STATUS',
    'LUNAS',
    'TANGGAL',
    'TGL',
    'WAKTU',
    'ALAMAT',
    'TRANSAKSI BERHASIL',
    'PEMBAYARAN BERHASIL',
    'TRANSFER BERHASIL',
    'BUKTI TRANSAKSI',
    'RECEIPT',
    'WELCOME',
    'SELAMAT DATANG',
    'WA:',
    'HP:',
  ];

  static const _wantsKeywords = [
    'KOPI',
    'COFFEE',
    'CAFE',
    'KAFE',
    'LATTE',
    'ESPRESSO',
    'CAPPUCCINO',
    'AMERICANO',
    'BOBA',
    'BUBBLE',
    'MIXUE',
    'STARBUCKS',
    'KENANGAN',
    'JANJI JIWA',
    'JANJIJIWA',
    'FORE',
    'TOMORO',
    'TUKU',
    'POINT COFFEE',
    'CHATIME',
    'CHATTIME',
    'KOI THE',
    'HAUS',
    'ES KRIM',
    'ICE CREAM',
    'GELATO',
    'DESSERT',
    'SNACK',
    'CHIPS',
    'CHITATO',
    'LAYS',
    'OREO',
    'COKLAT',
    'CHOCOLATE',
    'SILVERQUEEN',
    'CAKE',
    'CROISSANT',
    'PASTRY',
    'BAKERY',
    'DONAT',
    'J.CO',
    'DUNKIN',
    'CINEMA',
    'BIOSKOP',
    'XXI',
    'CGV',
    'KARAOKE',
    'BILLIARD',
    'NETFLIX',
    'SPOTIFY',
    'GAME',
    'STEAM',
    'UNIQLO',
    'H&M',
    'ZARA',
    'MINISO',
    'MR DIY',
    'SKINCARE',
    'SEPHORA',
    'SOCIOLA',
    'PARFUM',
    'MAKEUP',
    'LIPSTICK',
    'ROKOK',
    'VAPE',
    'SODA',
    'COLA',
    'FANTA',
    'SPRITE',
    'PIZZA',
    'BURGER',
    'KFC',
    'MCD',
    'HOKBEN',
    'SUSHI',
    'RAMEN',
    'TEH PUCUK',
    'THAI TEA',
    'MATCHA',
    'MAINAN',
    'TOYS',
    'GIFT',
    'KADO',
  ];

  static const _needsKeywords = [
    'BERAS',
    'TELUR',
    'MINYAK',
    'GULA',
    'GARAM',
    'TEPUNG',
    'ROTI',
    'SUSU',
    'MILK',
    'INDOMILK',
    'ULTRA',
    'AIR MINERAL',
    'AQUA',
    'LE MINERALE',
    'GALON',
    'SAYUR',
    'BUAH',
    'AYAM',
    'DAGING',
    'IKAN',
    'TEMPE',
    'TAHU',
    'MIE',
    'INDOMIE',
    'WARTEG',
    'NASI',
    'SOTO',
    'BAKSO',
    'PADANG',
    'LAUK',
    'SABUN',
    'SHAMPOO',
    'PASTA GIGI',
    'DETERJEN',
    'TISU',
    'TISSUE',
    'LAUNDRY',
    'CUCI',
    'GOSOK',
    'SETRIKA',
    'DRY CLEAN',
    'OBAT',
    'APOTEK',
    'KIMIA FARMA',
    'K24',
    'HALODOC',
    'KLINIK',
    'DOKTER',
    'RUMAH SAKIT',
    'PUSKESMAS',
    'BPJS',
    'VITAMIN',
    'PARACETAMOL',
    'BENSIN',
    'PERTAMINA',
    'PERTALITE',
    'PERTAMAX',
    'SHELL',
    'BP ',
    'SPBU',
    'BENGKEL',
    'SERVIS',
    'SERVICE MOTOR',
    'OLI',
    'TAMBAL',
    'LISTRIK',
    'PLN',
    'PDAM',
    'GAS LPG',
    'ELPIJI',
    'PULSA',
    'KUOTA',
    'WIFI',
    'INDIHOME',
    'PARKIR',
    'TOL ',
    'KRL',
    'MRT',
    'TRANSJAKARTA',
    'PAMPERS',
    'POPOK',
    'ALAT TULIS',
    'FOTOCOPY',
    'PRINT',
  ];

  static double _horizontalOverlapRatio(OcrTextLine a, OcrTextLine b) {
    if (a.right <= a.left || b.right <= b.left) return 0;
    final overlap = math.min(a.right, b.right) - math.max(a.left, b.left);
    if (overlap <= 0) return 0;
    return overlap / math.min(a.width, b.width);
  }

  static double _verticalOverlapRatio(OcrTextLine a, OcrTextLine b) {
    if (a.bottom <= a.top || b.bottom <= b.top) return 0;
    final overlap = math.min(a.bottom, b.bottom) - math.max(a.top, b.top);
    if (overlap <= 0) return 0;
    return overlap / math.min(a.height, b.height);
  }

  /// Parse dari daftar baris OCR berkoordinat (output langsung Google ML Kit).
  static ParsedReceipt parseFromOcrLines(
    List<OcrTextLine> ocrLines, {
    DateTime? fallbackDate,
    String engineLabel = 'Offline OCR Pro',
  }) {
    if (ocrLines.isEmpty) {
      return ParsedReceipt(
        merchantName: '',
        date: fallbackDate ?? DateTime.now(),
        totalAmount: 0,
        items: const [],
        rawText: '',
        engineLabel: engineLabel,
      );
    }

    // Urutkan dari atas ke bawah, lalu kiri ke kanan
    final sorted = List<OcrTextLine>.from(ocrLines)
      ..sort((a, b) {
        final yCmp = a.centerY.compareTo(b.centerY);
        if (yCmp != 0) return yCmp;
        return a.left.compareTo(b.left);
      });

    // Kelompokkan potongan teks yang sejajar horizontal ke dalam 1 baris visual.
    // Guard anti-tabrakan vertikal mencegah 2 baris bertumpuk di kolom yang sama
    // (misal nama item di atas & "6 kg x 8.000" di bawah) ikut tergabung.
    final groupedRows = <List<OcrTextLine>>[];
    for (final line in sorted) {
      final cleaned = line.text.trim();
      if (cleaned.isEmpty) continue;

      if (groupedRows.isEmpty) {
        groupedRows.add([line]);
        continue;
      }

      final lastRow = groupedRows.last;
      final avgY =
          lastRow.fold<double>(0, (s, e) => s + e.centerY) / lastRow.length;
      final avgH =
          lastRow.fold<double>(0, (s, e) => s + e.height) / lastRow.length;

      var hasHorizOverlap = false;
      var maxVertOverlap = 0.0;
      for (final existing in lastRow) {
        if (_horizontalOverlapRatio(line, existing) > 0.30) {
          hasHorizOverlap = true;
        }
        final vOvl = _verticalOverlapRatio(line, existing);
        if (vOvl > maxVertOverlap) maxVertOverlap = vOvl;
      }

      final bool sameVisualRow;
      if (hasHorizOverlap) {
        // Kolom yang sama: hanya gabung bila benar-benar satu garis baseline
        sameVisualRow = maxVertOverlap >= 0.58;
      } else {
        // Kolom kiri & kanan berbeda (toleran terhadap kertas sedikit miring)
        final tolerance = math.max(avgH, line.height) * 0.56;
        sameVisualRow =
            maxVertOverlap >= 0.28 || (line.centerY - avgY).abs() <= tolerance;
      }

      if (sameVisualRow) {
        lastRow.add(line);
      } else {
        groupedRows.add([line]);
      }
    }

    final mergedLines = groupedRows.map((row) {
      row.sort((a, b) => a.left.compareTo(b.left));
      return row.map((e) => e.text.trim()).join('  ');
    }).toList();

    return parseFromRawLines(
      mergedLines,
      fallbackDate: fallbackDate,
      engineLabel: engineLabel,
    );
  }

  /// Parse langsung dari teks mentah (misal hasil tempel manual / simulasi / baris sudah tergabung).
  static ParsedReceipt parseFromRawText(
    String rawText, {
    DateTime? fallbackDate,
    String engineLabel = 'Offline OCR Pro',
  }) {
    final lines = rawText
        .split(RegExp(r'\r?\n'))
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toList();
    return parseFromRawLines(
      lines,
      fallbackDate: fallbackDate,
      engineLabel: engineLabel,
    );
  }

  static ParsedReceipt parseFromRawLines(
    List<String> lines, {
    DateTime? fallbackDate,
    String engineLabel = 'Offline OCR Pro',
  }) {
    final normalizedLines = lines
        .map(_normalizeOcrPriceTokens)
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toList();

    final rawText = normalizedLines.join('\n');
    final now = fallbackDate ?? DateTime.now();

    if (normalizedLines.isEmpty) {
      return ParsedReceipt(
        merchantName: '',
        date: now,
        totalAmount: 0,
        items: const [],
        rawText: '',
        engineLabel: engineLabel,
      );
    }

    final merchant = _extractMerchant(normalizedLines);
    final date = _extractDate(normalizedLines) ?? now;
    final items = _extractItems(normalizedLines, merchantName: merchant);
    final totalInfo = _extractTotals(normalizedLines, items);

    final grandTotal = totalInfo.grandTotal > 0
        ? totalInfo.grandTotal
        : items.fold<int>(0, (s, e) => s + e.totalPrice);

    final overallSubType = _guessOverallSubType(merchant, items, rawText);
    final notes = _extractNotes(normalizedLines);

    return ParsedReceipt(
      merchantName: merchant,
      date: date,
      totalAmount: grandTotal,
      items: items,
      rawText: rawText,
      subtotalAmount: totalInfo.subtotal,
      discountAmount: totalInfo.discount,
      taxAmount: totalInfo.tax,
      suggestedSubType: overallSubType,
      notes: notes,
      engineLabel: engineLabel,
    );
  }

  /// Memperbaiki salah baca huruf-angka OCR pada token nominal Indonesia.
  /// Contoh: "Rp48.O00" → "Rp 48.000", "l7.000,-" → "17.000", "4S.000" → "45.000".
  static String _normalizeOcrPriceTokens(String line) {
    String repairDigits(String token) {
      return token
          .replaceAll('O', '0')
          .replaceAll('o', '0')
          .replaceAll('l', '1')
          .replaceAll('I', '1')
          .replaceAll('|', '1')
          .replaceAll('S', '5')
          .replaceAll('s', '5')
          .replaceAll('B', '8');
    }

    // 1. Token dengan awalan Rp / IDR (boleh tanpa spasi: "Rp48.O00,-")
    var out = line.replaceAllMapped(
      RegExp(
        r'\b(?:Rp|IDR)\.?\s*([0-9OoIl|SsBb]{1,3}(?:[.,][0-9OoIl|SsBb]{3})+(?:[.,]00)?|[0-9OoIl|SsBb]{4,9})(?:,-|/-)?',
        caseSensitive: false,
      ),
      (m) {
        final rawNum = m.group(1) ?? '';
        // Wajib punya minimal 1 digit angka asli agar kata biasa tidak rusak
        if (!RegExp(r'\d').hasMatch(rawNum)) return m.group(0)!;
        return 'Rp ${repairDigits(rawNum)}';
      },
    );

    // 2. Token ribuan tanpa "Rp" (contoh: "48.O00", "l7.000,-", "12,5O0")
    out = out.replaceAllMapped(
      RegExp(
        r'(?<![A-Za-z0-9])([0-9OoIl|SsBb]{1,3}(?:[.,][0-9OoIl|SsBb]{3})+(?:[.,]00)?)(?:,-|/-)?(?![A-Za-z0-9])',
      ),
      (m) {
        final rawNum = m.group(1) ?? '';
        final realDigitCount = RegExp(r'\d').allMatches(rawNum).length;
        // Wajib minimal 2 digit asli agar singkatan seperti "P.T." tidak pernah tersentuh
        if (realDigitCount < 2) return m.group(0)!;
        return repairDigits(rawNum);
      },
    );

    return out;
  }

  static String? _extractNotes(List<String> lines) {
    final parts = <String>[];
    for (final line in lines) {
      final notaM = RegExp(
        r'^(?:NO\.?\s*NOTA|NOTA|INVOICE|ORDER\s*ID)\s*[:#\-]\s*(.+)$',
        caseSensitive: false,
      ).firstMatch(line);
      if (notaM != null) {
        final val = notaM.group(1)?.trim() ?? '';
        if (val.isNotEmpty && parts.length < 2) {
          parts.add('Nota: $val');
        }
      }
      final parfumM = RegExp(
        r'^(?:PARFUM|PEWANGI)\s*[:\-]\s*(.+)$',
        caseSensitive: false,
      ).firstMatch(line);
      if (parfumM != null) {
        final val = parfumM.group(1)?.trim() ?? '';
        if (val.isNotEmpty && parts.length < 2) {
          parts.add('Parfum: $val');
        }
      }
    }
    if (parts.isEmpty) return null;
    return parts.join(' • ');
  }

  static String _extractMerchant(List<String> lines) {
    // Cek kasus bukti transfer / QRIS ("Penerima: ...", "Merchant: ...", "Ke: ...")
    for (var i = 0; i < lines.length; i++) {
      final upper = lines[i].toUpperCase();
      final match = RegExp(
        r'^(?:MERCHANT|PENERIMA|NAMA MERCHANT|TUJUAN|TOKO)\s*[:\-]?\s*(.+)$',
        caseSensitive: false,
      ).firstMatch(lines[i]);
      if (match != null) {
        final candidate = match.group(1)?.trim() ?? '';
        if (candidate.length >= 2 && _extractRightmostPrice(candidate) == null) {
          return _titleClean(candidate);
        }
      }
      if ((upper == 'MERCHANT' ||
              upper == 'PENERIMA' ||
              upper == 'NAMA MERCHANT') &&
          i + 1 < lines.length) {
        final next = lines[i + 1].trim();
        if (next.length >= 2 && _extractRightmostPrice(next) == null) {
          return _titleClean(next);
        }
      }
    }

    // Cek 6 baris teratas struk belanja biasa
    final scanLimit = math.min(6, lines.length);
    for (var i = 0; i < scanLimit; i++) {
      final line = lines[i].trim();
      final upper = line.toUpperCase();
      if (line.length < 3) continue;
      if (RegExp(r'^[\d\W_]+$').hasMatch(line)) continue;
      if (_containsAny(upper, _headerSkipKeywords)) continue;
      if (_extractDate([line]) != null) continue;
      if (_extractRightmostPrice(line) != null) continue;
      // Hindari baris metadata "Key: Value" jadi nama toko
      if (RegExp(r'^[A-Za-z\s]{2,14}:\s*\S+').hasMatch(line)) continue;
      return _titleClean(line);
    }

    // Fallback: baris pertama yang punya huruf
    for (final line in lines.take(4)) {
      if (RegExp(r'[A-Za-z]{3,}').hasMatch(line) &&
          !_containsAny(line.toUpperCase(), _headerSkipKeywords)) {
        return _titleClean(line);
      }
    }
    return '';
  }

  static DateTime? _extractDate(List<String> lines) {
    final monthsId = {
      'JAN': 1,
      'JANUARI': 1,
      'JANUARY': 1,
      'FEB': 2,
      'FEBRUARI': 2,
      'FEBRUARY': 2,
      'MAR': 3,
      'MARET': 3,
      'MARCH': 3,
      'APR': 4,
      'APRIL': 4,
      'MEI': 5,
      'MAY': 5,
      'JUN': 6,
      'JUNI': 6,
      'JUNE': 6,
      'JUL': 7,
      'JULI': 7,
      'JULY': 7,
      'AGU': 8,
      'AGUSTUS': 8,
      'AUG': 8,
      'AUGUST': 8,
      'SEP': 9,
      'SEPT': 9,
      'SEPTEMBER': 9,
      'OKT': 10,
      'OKTOBER': 10,
      'OCT': 10,
      'OCTOBER': 10,
      'NOV': 11,
      'NOVEMBER': 11,
      'DES': 12,
      'DESEMBER': 12,
      'DEC': 12,
      'DECEMBER': 12,
    };

    final isoRe =
        RegExp(r'\b(20\d{2})[-/.](0?[1-9]|1[0-2])[-/.](0?[1-9]|[12]\d|3[01])\b');
    final dmyRe =
        RegExp(r'\b(0?[1-9]|[12]\d|3[01])[-/.](0?[1-9]|1[0-2])[-/.](20\d{2}|\d{2})\b');
    final textMonthRe = RegExp(
      r'\b(0?[1-9]|[12]\d|3[01])\s+([A-Za-z]{3,9})\s+(20\d{2}|\d{2})\b',
    );

    for (final line in lines) {
      // Abaikan tanggal estimasi selesai (laundry/bengkel) agar tanggal transaksi asli yang diambil
      final upper = line.toUpperCase();
      if (upper.contains('ESTIMASI') || upper.contains('AMBIL')) continue;

      final iso = isoRe.firstMatch(line);
      if (iso != null) {
        final y = int.parse(iso.group(1)!);
        final m = int.parse(iso.group(2)!);
        final d = int.parse(iso.group(3)!);
        final dt = _safeDate(y, m, d);
        if (dt != null) return dt;
      }

      final textM = textMonthRe.firstMatch(line);
      if (textM != null) {
        final d = int.parse(textM.group(1)!);
        final mKey = textM.group(2)!.toUpperCase();
        var y = int.parse(textM.group(3)!);
        if (y < 100) y += 2000;
        final m = monthsId[mKey];
        if (m != null) {
          final dt = _safeDate(y, m, d);
          if (dt != null) return dt;
        }
      }

      final dmy = dmyRe.firstMatch(line);
      if (dmy != null) {
        final d = int.parse(dmy.group(1)!);
        final m = int.parse(dmy.group(2)!);
        var y = int.parse(dmy.group(3)!);
        if (y < 100) y += 2000;
        final dt = _safeDate(y, m, d);
        if (dt != null) return dt;
      }
    }
    return null;
  }

  static DateTime? _safeDate(int y, int m, int d) {
    if (y < 2000 || y > 2100 || m < 1 || m > 12 || d < 1 || d > 31) {
      return null;
    }
    final dt = DateTime(y, m, d);
    if (dt.year != y || dt.month != m || dt.day != d) return null;
    return dt;
  }

  /// Cek apakah satu baris hanya berisi detail qty × harga satuan (tanpa total kanan),
  /// contoh: "6 kg x 8.000", "2 pcs x Rp 15.000", "3 x @12.500".
  static ({int qty, int unitPrice})? _parseQtyUnitOnlyLine(String line) {
    final m = RegExp(
      r'^\s*(\d+(?:[.,]\d+)?)\s*(?:KG|KILO|PCS|PC|BTL|BOX|PACK|PORSI|CUP|GELAS|ITEM|LBR|GR|GRAM|ML|L)?\s*[xX*@]\s*@?\s*(?:Rp\.?\s*)?([\d]{1,3}(?:[.,]\d{3})+|\d{3,8})(?:[.,]00)?\s*$',
      caseSensitive: false,
    ).firstMatch(line.trim());
    if (m == null) return null;
    final rawQty = (m.group(1) ?? '1').replaceAll(',', '.');
    final qtyDouble = double.tryParse(rawQty);
    final unit = _parseIndonesianPrice(m.group(2) ?? '');
    if (qtyDouble == null || qtyDouble <= 0 || unit == null || unit < 100) {
      return null;
    }
    return (qty: qtyDouble.round().clamp(1, 999), unitPrice: unit);
  }

  /// Cek apakah satu baris hanya berisi angka harga tunggal, contoh: "48.000" atau "Rp 48.000".
  static int? _parseStandalonePriceLine(String line) {
    final m = RegExp(
      r'^\s*(?:Rp\.?\s*)?([\d]{1,3}(?:[.,]\d{3})+(?:[.,]00)?|\d{4,8})\s*$',
      caseSensitive: false,
    ).firstMatch(line.trim());
    if (m == null) return null;
    final raw = m.group(1) ?? '';
    if (raw.startsWith('0')) return null;
    if (RegExp(r'^20[2-3]\d$').hasMatch(raw) && !line.toUpperCase().contains('RP')) {
      return null;
    }
    final price = _parseIndonesianPrice(raw);
    if (price == null || price < 500 || price > 500000000) return null;
    return price;
  }

  static bool _isCandidateItemNameLine(String line, {required String merchantName}) {
    final trimmed = line.trim();
    final upper = trimmed.toUpperCase();
    if (trimmed.length < 3) return false;
    if (!RegExp(r'[A-Za-z]{2,}').hasMatch(trimmed)) return false;
    if (_isSummaryOrNoiseLine(upper)) return false;
    if (_containsAny(upper, _headerSkipKeywords)) return false;
    if (_extractDate([trimmed]) != null) return false;
    if (_extractRightmostPrice(trimmed) != null) return false;
    if (merchantName.isNotEmpty &&
        upper == merchantName.trim().toUpperCase()) {
      return false;
    }
    // Abaikan baris metadata "Key: Value" seperti "Customer: Budi" / "Parfum: Sakura"
    if (RegExp(r'^[A-Za-z\s]{2,15}:\s*.+$').hasMatch(trimmed)) return false;
    return true;
  }

  static List<ParsedReceiptItem> _extractItems(
    List<String> lines, {
    String merchantName = '',
  }) {
    final items = <ParsedReceiptItem>[];
    final consumed = <int>{};

    // Pola baris kedua format 2-baris: "2 x 17.000   34.000" atau "6 kg x 8.000   48.000"
    final twoLineQtyRe = RegExp(
      r'^\s*(\d+(?:[.,]\d+)?)\s*(?:PCS|PC|BTL|BOX|PACK|KG|KILO|GR|PORSI|CUP|ITEM|X|\*)?\s*[xX*@]\s*@?\s*(?:Rp\.?\s*)?([\d.,]+)\s+(?:Rp\.?\s*)?([\d]{1,3}(?:[.,]\d{3})+|\d{4,8})(?:[.,]00)?\s*$',
      caseSensitive: false,
    );
    // Pola format Indomaret 1 baris: "INDOMILK UHT 1L  2  17.000  34.000"
    final indomaret1LineRe = RegExp(
      r'^(.+?)\s+(\d{1,3})\s+(?:[xX*@]\s*)?(?:Rp\.?\s*)?([\d]{1,3}(?:[.,]\d{3})+)\s+(?:Rp\.?\s*)?([\d]{1,3}(?:[.,]\d{3})+)(?:[.,]00)?\s*$',
    );
    // Pola umum 1 baris: "[2x ]NAMA ITEM ... HARGA"
    final simple1LineRe = RegExp(
      r'^(?:(\d{1,3})\s*[xX*]\s+)?(.+?)\s+(?:Rp\.?\s*)?([\d]{1,3}(?:[.,]\d{3})+(?:[.,]00)?|\d{4,8})\s*$',
    );

    for (var i = 0; i < lines.length; i++) {
      if (consumed.contains(i)) continue;

      final line = lines[i].trim();
      final upper = line.toUpperCase();

      if (line.length < 3) continue;
      if (_isSummaryOrNoiseLine(upper)) continue;
      if (_extractDate([line]) != null) continue;

      // 1. Format 2 baris ("2 x 4.000  8.000" atau "6 kg x 8.000  48.000", baris sebelumnya nama item)
      final twoM = twoLineQtyRe.firstMatch(line);
      if (twoM != null && i > 0 && !consumed.contains(i - 1)) {
        final prevLine = lines[i - 1].trim();
        if (_isCandidateItemNameLine(prevLine, merchantName: merchantName)) {
          final qtyDouble =
              double.tryParse((twoM.group(1) ?? '1').replaceAll(',', '.')) ?? 1;
          final unit = _parseIndonesianPrice(twoM.group(2) ?? '');
          final price = _parseIndonesianPrice(twoM.group(3) ?? '');
          if (price != null && price >= 500) {
            final cleanName = _cleanItemName(prevLine);
            if (cleanName.isNotEmpty) {
              consumed.addAll([i - 1, i]);
              items.add(
                ParsedReceiptItem(
                  name: cleanName,
                  quantity: qtyDouble.round().clamp(1, 999),
                  totalPrice: price,
                  unitPrice: unit,
                  suggestedSubType: _guessItemSubType(cleanName),
                ),
              );
              continue;
            }
          }
        }
      }

      // 2. Format 1 baris Indomaret ("NAMA  QTY  HARGA_SATUAN  SUBTOTAL")
      final indoM = indomaret1LineRe.firstMatch(line);
      if (indoM != null) {
        final rawName = indoM.group(1)?.trim() ?? '';
        final qty = int.tryParse(indoM.group(2) ?? '1') ?? 1;
        final unit = _parseIndonesianPrice(indoM.group(3) ?? '');
        final total = _parseIndonesianPrice(indoM.group(4) ?? '');
        if (total != null &&
            total >= 500 &&
            RegExp(r'[A-Za-z]{2,}').hasMatch(rawName) &&
            !_isSummaryOrNoiseLine(rawName.toUpperCase())) {
          final cleanName = _cleanItemName(rawName);
          if (cleanName.isNotEmpty) {
            consumed.add(i);
            items.add(
              ParsedReceiptItem(
                name: cleanName,
                quantity: qty.clamp(1, 999),
                totalPrice: total,
                unitPrice: unit,
                suggestedSubType: _guessItemSubType(cleanName),
              ),
            );
            continue;
          }
        }
      }

      // 3. Format 1 baris umum ("[2x] NAMA ITEM   48.000"), boleh diikuti baris detail "6 kg x 8.000"
      final simpleM = simple1LineRe.firstMatch(line);
      if (simpleM != null) {
        var qty = int.tryParse(simpleM.group(1) ?? '1') ?? 1;
        int? unitPrice;
        final rawName = simpleM.group(2)?.trim() ?? '';
        final price = _parseIndonesianPrice(simpleM.group(3) ?? '');
        if (price != null &&
            price >= 500 &&
            rawName.length >= 2 &&
            RegExp(r'[A-Za-z]{2,}').hasMatch(rawName) &&
            !_isSummaryOrNoiseLine(rawName.toUpperCase()) &&
            !_containsAny(rawName.toUpperCase(), _headerSkipKeywords)) {
          // Hindari baris yang sebenarnya diskon negatif seperti "DISC -2.000"
          if (line.contains(' -') && !rawName.contains('-')) continue;
          final cleanName = _cleanItemName(rawName);
          if (cleanName.isNotEmpty) {
            consumed.add(i);
            // Cek apakah baris berikutnya adalah rincian qty x harga satuan ("6 kg x 8.000")
            if (i + 1 < lines.length && !consumed.contains(i + 1)) {
              final nextDetail = _parseQtyUnitOnlyLine(lines[i + 1]);
              if (nextDetail != null) {
                qty = nextDetail.qty;
                unitPrice = nextDetail.unitPrice;
                consumed.add(i + 1);
              }
            }
            items.add(
              ParsedReceiptItem(
                name: cleanName,
                quantity: qty.clamp(1, 999),
                totalPrice: price,
                unitPrice: unitPrice,
                suggestedSubType: _guessItemSubType(cleanName),
              ),
            );
            continue;
          }
        }
      }

      // 4. Format multi-baris Laundry / Kafe (nama di baris i, lalu harga &/atau "6 kg x 8.000" di baris i+1 / i+2)
      if (_isCandidateItemNameLine(line, merchantName: merchantName) &&
          i + 1 < lines.length &&
          !consumed.contains(i + 1)) {
        final nextLine = lines[i + 1].trim();
        final nextStandalonePrice = _parseStandalonePriceLine(nextLine);
        final nextQtyUnit = _parseQtyUnitOnlyLine(nextLine);

        // 4A: Nama (i) + Harga tunggal (i+1) + opsional "6 kg x 8.000" (i+2)
        if (nextStandalonePrice != null) {
          var qty = 1;
          int? unitPrice;
          consumed.addAll([i, i + 1]);
          if (i + 2 < lines.length && !consumed.contains(i + 2)) {
            final thirdQtyUnit = _parseQtyUnitOnlyLine(lines[i + 2]);
            if (thirdQtyUnit != null) {
              qty = thirdQtyUnit.qty;
              unitPrice = thirdQtyUnit.unitPrice;
              consumed.add(i + 2);
            }
          }
          final cleanName = _cleanItemName(line);
          if (cleanName.isNotEmpty) {
            items.add(
              ParsedReceiptItem(
                name: cleanName,
                quantity: qty,
                totalPrice: nextStandalonePrice,
                unitPrice: unitPrice,
                suggestedSubType: _guessItemSubType(cleanName),
              ),
            );
            continue;
          }
        }

        // 4B: Nama (i) + "6 kg x 8.000" (i+1) + opsional Harga tunggal (i+2)
        if (nextQtyUnit != null) {
          var totalPrice = nextQtyUnit.qty * nextQtyUnit.unitPrice;
          consumed.addAll([i, i + 1]);
          if (i + 2 < lines.length && !consumed.contains(i + 2)) {
            final thirdPrice = _parseStandalonePriceLine(lines[i + 2]);
            if (thirdPrice != null) {
              totalPrice = thirdPrice;
              consumed.add(i + 2);
            }
          }
          final cleanName = _cleanItemName(line);
          if (cleanName.isNotEmpty && totalPrice >= 500) {
            items.add(
              ParsedReceiptItem(
                name: cleanName,
                quantity: nextQtyUnit.qty,
                totalPrice: totalPrice,
                unitPrice: nextQtyUnit.unitPrice,
                suggestedSubType: _guessItemSubType(cleanName),
              ),
            );
            continue;
          }
        }
      }
    }

    return items;
  }

  static _ParsedTotals _extractTotals(
    List<String> lines,
    List<ParsedReceiptItem> items,
  ) {
    int? grandTotal;
    int? subtotal;
    int? discount;
    int? tax;

    // Urutan prioritas kata kunci total (dari paling spesifik ke umum)
    final primaryTotalPatterns = [
      RegExp(r'\bGRAND\s*TOTAL\b', caseSensitive: false),
      RegExp(
        r'\bTOTAL\s*(?:BAYAR|BELANJA|TAGIHAN|PEMBAYARAN|TRANSAKSI|HARGA)\b',
        caseSensitive: false,
      ),
      RegExp(r'\bHARGA\s*JUAL\b', caseSensitive: false),
      RegExp(r'\bJUMLAH\s*(?:BAYAR|TAGIHAN)\b', caseSensitive: false),
      RegExp(r'\bTOTAL\s*NOMINAL\b', caseSensitive: false),
    ];
    final fallbackTotalPatterns = [
      RegExp(r'^\s*TOTAL\b', caseSensitive: false),
      RegExp(r'\bTOTAL\b', caseSensitive: false),
      RegExp(r'\bNOMINAL\b', caseSensitive: false),
      RegExp(r'\bJUMLAH\b', caseSensitive: false),
    ];

    int? findPriceOnLineOrNext(int idx) {
      final p = _extractRightmostPrice(lines[idx]);
      if (p != null) return p;
      if (idx + 1 < lines.length) {
        final next = lines[idx + 1].trim();
        // Hanya ambil baris berikutnya kalau isinya memang nominal harga
        if (RegExp(r'^(?:Rp\.?\s*)?[\d.,]+$', caseSensitive: false)
            .hasMatch(next)) {
          return _extractRightmostPrice(next);
        }
      }
      return null;
    }

    // Cek subtotal, diskon, pajak terlebih dahulu
    for (var i = 0; i < lines.length; i++) {
      final upper = lines[i].toUpperCase();
      if (upper.contains('SUBTOTAL') || upper.contains('SUB TOTAL')) {
        subtotal ??= findPriceOnLineOrNext(i);
      } else if (upper.contains('DISKON') ||
          upper.contains('DISCOUNT') ||
          upper.contains('ANDA HEMAT') ||
          upper.contains('POTONGAN')) {
        discount ??= findPriceOnLineOrNext(i);
      } else if (upper.contains('PPN') ||
          upper.contains('PAJAK') ||
          upper.contains('TAX') ||
          upper.contains('PB1')) {
        tax ??= findPriceOnLineOrNext(i);
      }
    }

    // 1. Cari total prioritas tinggi (scan dari bawah ke atas karena grand total biasanya di bawah)
    for (final pattern in primaryTotalPatterns) {
      for (var i = lines.length - 1; i >= 0; i--) {
        final upper = lines[i].toUpperCase();
        if (upper.contains('SUBTOTAL') ||
            upper.contains('SUB TOTAL') ||
            upper.contains('TOTAL ITEM') ||
            upper.contains('TOTAL QTY') ||
            upper.contains('TOTAL DISKON')) {
          continue;
        }
        if (pattern.hasMatch(lines[i])) {
          final p = findPriceOnLineOrNext(i);
          if (p != null && p >= 100) {
            grandTotal = p;
            break;
          }
        }
      }
      if (grandTotal != null) break;
    }

    // 2. Jika belum ketemu, cari pola fallback ("TOTAL", "NOMINAL", "JUMLAH")
    if (grandTotal == null) {
      for (final pattern in fallbackTotalPatterns) {
        for (var i = lines.length - 1; i >= 0; i--) {
          final upper = lines[i].toUpperCase();
          if (upper.contains('SUBTOTAL') ||
              upper.contains('SUB TOTAL') ||
              upper.contains('TOTAL ITEM') ||
              upper.contains('TOTAL QTY') ||
              upper.contains('TOTAL DISKON') ||
              upper.contains('TOTAL HEMAT')) {
            continue;
          }
          if (pattern.hasMatch(lines[i])) {
            final p = findPriceOnLineOrNext(i);
            if (p != null && p >= 100) {
              grandTotal = p;
              break;
            }
          }
        }
        if (grandTotal != null) break;
      }
    }

    // 3. Fallback terakhir: jumlahkan item, atau ambil angka harga wajar terbesar di struk
    if (grandTotal == null) {
      final sumItems = items.fold<int>(0, (s, e) => s + e.totalPrice);
      if (sumItems > 0) {
        grandTotal = sumItems;
      } else {
        var maxPrice = 0;
        for (final line in lines) {
          final upper = line.toUpperCase();
          if (upper.contains('KEMBALI') || upper.contains('CHANGE')) continue;
          final p = _extractRightmostPrice(line);
          if (p != null && p > maxPrice && p <= 500000000) {
            maxPrice = p;
          }
        }
        grandTotal = maxPrice;
      }
    }

    return _ParsedTotals(
      grandTotal: grandTotal,
      subtotal: subtotal,
      discount: discount,
      tax: tax,
    );
  }

  static int? _extractRightmostPrice(String line) {
    final matches = RegExp(
      r'(?:Rp\.?\s*)?(\d{1,3}(?:[.,]\d{3})+(?:[.,]00)?|\d{4,9})',
      caseSensitive: false,
    ).allMatches(line).toList();
    if (matches.isEmpty) return null;

    for (var i = matches.length - 1; i >= 0; i--) {
      final raw = matches[i].group(1) ?? '';
      // Abaikan angka seperti nomor HP (mulai dengan 0) atau tahun tunggal (2024-2035)
      if (raw.startsWith('0')) continue;
      if (RegExp(r'^20[2-3]\d$').hasMatch(raw) &&
          !line.toUpperCase().contains('RP')) {
        continue;
      }
      final parsed = _parseIndonesianPrice(raw);
      if (parsed != null && parsed >= 100 && parsed <= 999999999) {
        return parsed;
      }
    }
    return null;
  }

  static int? _parseIndonesianPrice(String raw) {
    var s = raw.trim().replaceAll(RegExp(r'[^0-9.,]'), '');
    if (s.isEmpty) return null;

    // Hilangkan desimal sen ",00" atau ".00" di akhir
    s = s.replaceAll(RegExp(r'[.,]00$'), '');

    // Hapus pemisah ribuan "." dan ","
    final digits = s.replaceAll(RegExp(r'[.,]'), '');
    if (digits.isEmpty || digits.length > 9) return null;
    return int.tryParse(digits);
  }

  static bool _isSummaryOrNoiseLine(String upper) {
    if (upper.startsWith('---') ||
        upper.startsWith('===') ||
        upper.startsWith('***')) {
      return true;
    }
    return _containsAny(upper, _summarySkipKeywords);
  }

  static bool _containsAny(String haystackUpper, List<String> needles) {
    for (final n in needles) {
      if (haystackUpper.contains(n)) return true;
    }
    return false;
  }

  static String _cleanItemName(String raw) {
    var s = raw
        .replaceAll(RegExp(r'^[\-\*\•\d\.\)\s]+'), '')
        .replaceAll(RegExp(r'\s{2,}'), ' ')
        .trim();
    if (s.isEmpty) return raw.trim();
    return s;
  }

  static String _titleClean(String raw) {
    final compact = raw.replaceAll(RegExp(r'\s{2,}'), ' ').trim();
    if (compact.length > 44) return compact.substring(0, 44).trim();
    return compact;
  }

  static String _guessItemSubType(String text) {
    final upper = text.toUpperCase();
    if (_containsAny(upper, _wantsKeywords)) return 'wants';
    if (_containsAny(upper, _needsKeywords)) return 'needs';
    return 'needs';
  }

  static String _guessOverallSubType(
    String merchant,
    List<ParsedReceiptItem> items,
    String rawText,
  ) {
    final merchantUpper = merchant.toUpperCase();
    if (_containsAny(merchantUpper, _wantsKeywords)) return 'wants';
    if (_containsAny(merchantUpper, _needsKeywords)) return 'needs';
    if (items.isNotEmpty) {
      final wantsCount =
          items.where((i) => i.suggestedSubType == 'wants').length;
      if (wantsCount > items.length / 2) return 'wants';
    }
    return 'needs';
  }
}

class _ParsedTotals {
  const _ParsedTotals({
    required this.grandTotal,
    this.subtotal,
    this.discount,
    this.tax,
  });

  final int grandTotal;
  final int? subtotal;
  final int? discount;
  final int? tax;
}
