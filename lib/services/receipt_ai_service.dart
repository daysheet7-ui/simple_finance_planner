import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:http/http.dart' as http;

import '../core/config/app_config.dart';
import 'receipt_parser.dart';

/// Pilihan mesin pembaca struk yang bisa diganti kapan saja oleh user.
enum ReceiptScanEngine {
  /// 100% Offline: Kamera bingkai tengah + Auto-Crop & Contrast Boost + Google ML Kit + Parser
  offline,

  /// Online Opsional: Memakai Gemini Vision API (gratis via Google AI Studio BYOK)
  /// untuk akurasi baca per huruf ~99%, dengan fallback otomatis ke Offline saat tanpa internet.
  aiVision,
}

class ReceiptAiException implements Exception {
  const ReceiptAiException(this.message, {this.isOffline = false});

  final String message;
  final bool isOffline;

  @override
  String toString() => message;
}

/// Service pembaca struk berbasis Gemini Vision API (HTTPS langsung dari perangkat user,
/// tanpa server backend developer sehingga biaya server = Rp 0).
class ReceiptAiService {
  ReceiptAiService._();

  static const String aiStudioKeyUrl = 'https://aistudio.google.com/apikey';

  static const List<String> _candidateModels = [
    'gemini-2.5-flash',
    'gemini-2.5-flash-lite',
  ];

  /// Mengembalikan API Key efektif: key pribadi user di pengaturan lebih diprioritaskan,
  /// lalu fallback ke `--dart-define=GEMINI_API_KEY=...` jika ada.
  static String resolveApiKey(String savedUserKey) {
    final trimmed = savedUserKey.trim();
    if (trimmed.isNotEmpty) return trimmed;
    return AppConfig.geminiApiKey.trim();
  }

  static bool hasUsableKey(String savedUserKey) =>
      resolveApiKey(savedUserKey).isNotEmpty;

  /// Menganalisis foto struk dengan Gemini Vision dan mengembalikan [ParsedReceipt] terstruktur.
  static Future<ParsedReceipt> analyzeReceiptImage({
    required Uint8List imageBytes,
    required String apiKey,
    String? ocrHintText,
    DateTime? fallbackDate,
  }) async {
    final cleanKey = apiKey.trim();
    if (cleanKey.isEmpty) {
      throw const ReceiptAiException(
        'API Key Gemini belum diisi. Masukkan API Key gratis dari Google AI Studio terlebih dahulu.',
      );
    }

    // Cek konektivitas sebelum menembak HTTPS agar saat offline langsung fallback cepat
    try {
      final connectivity = await Connectivity().checkConnectivity();
      final online = connectivity.any((r) => r != ConnectivityResult.none);
      if (!online) {
        throw const ReceiptAiException(
          'Tidak ada koneksi internet. Menampilkan hasil pembacaan Offline.',
          isOffline: true,
        );
      }
    } on ReceiptAiException {
      rethrow;
    } catch (_) {
      // Abaikan error platform connectivity dan lanjut mencoba HTTPS
    }

    final base64Image = base64Encode(imageBytes);
    final hintSection = (ocrHintText != null && ocrHintText.trim().isNotEmpty)
        ? '\nTeks OCR lokal sebagai referensi bantu (perbaiki salah baca huruf/angka bila berbeda dari gambar asli):\n'
            '"""\n${ocrHintText.trim().substring(0, ocrHintText.trim().length > 2200 ? 2200 : ocrHintText.trim().length)}\n"""'
        : '';

    final prompt = '''
Kamu adalah pembaca struk belanja & nota transaksi Indonesia yang super akurat.
Baca gambar struk/nota/bukti transfer/QRIS ini secara teliti huruf demi huruf dan angka demi angka.
Kembalikan HANYA JSON valid (tanpa markdown) dengan struktur persis berikut:
{
  "merchant_name": "Nama toko/laundry/kafe/merchant bersih",
  "date": "YYYY-MM-DD atau null jika tidak tertera",
  "total_amount": 0,
  "subtotal_amount": null,
  "discount_amount": null,
  "tax_amount": null,
  "suggested_sub_type": "needs atau wants",
  "notes": "catatan singkat opsional seperti nomor nota / metode bayar / parfum, atau null",
  "items": [
    {
      "name": "nama barang atau layanan yang rapi",
      "quantity": 1,
      "unit_price": null,
      "total_price": 0,
      "suggested_sub_type": "needs atau wants"
    }
  ]
}
Aturan penting:
- Semua nominal Rupiah wajib bilangan bulat (integer) tanpa titik/koma/Rp (contoh: 48000, bukan "48.000").
- Jangan masukkan Subtotal, Grand Total, Tunai, Kembalian, PPN, Diskon, atau baris metadata (Customer/Estimasi/Status/Lunas/Nota) ke dalam array "items".
- Jika struk adalah bukti transfer/QRIS tanpa daftar item, isi "items": [] dan isi "total_amount" serta "merchant_name".
- Klasifikasikan "needs" untuk kebutuhan pokok/rutin (makan sehari-hari, sembako, air, laundry, bensin, obat, tagihan, transport) dan "wants" untuk hiburan/gaya hidup (kopi kekinian, jajan/snack, boba, bioskop, fashion, game, parfum).$hintSection
''';

    final bodyPayload = jsonEncode({
      'contents': [
        {
          'parts': [
            {'text': prompt},
            {
              'inline_data': {
                'mime_type': 'image/jpeg',
                'data': base64Image,
              },
            },
          ],
        },
      ],
      'generationConfig': {
        'temperature': 0.1,
        'responseMimeType': 'application/json',
      },
    });

    ReceiptAiException? lastError;

    for (final model in _candidateModels) {
      final uri = Uri.https(
        'generativelanguage.googleapis.com',
        '/v1beta/models/$model:generateContent',
      );
      if (uri.scheme != 'https') {
        throw const ReceiptAiException('Koneksi harus menggunakan HTTPS.');
      }

      try {
        final response = await http
            .post(
              uri,
              headers: {
                'Content-Type': 'application/json',
                'x-goog-api-key': cleanKey,
              },
              body: bodyPayload,
            )
            .timeout(const Duration(seconds: 18));

        if (response.statusCode == 200) {
          final parsed = _parseGeminiResponse(
            response.body,
            fallbackDate: fallbackDate,
            ocrHintText: ocrHintText,
          );
          if (parsed != null) return parsed;
          lastError = const ReceiptAiException(
            'Respons AI tidak dapat dibaca. Menggunakan hasil Offline.',
          );
          continue;
        }

        if (response.statusCode == 400 ||
            response.statusCode == 401 ||
            response.statusCode == 403) {
          throw const ReceiptAiException(
            'API Key Gemini tidak valid atau belum memiliki akses. Periksa key di Pengaturan.',
          );
        }

        if (response.statusCode == 429) {
          lastError = const ReceiptAiException(
            'Kuota gratis Gemini sedang penuh. Menggunakan hasil Offline.',
          );
          continue;
        }

        lastError = ReceiptAiException(
          'Layanan AI merespons kode ${response.statusCode}. Menggunakan hasil Offline.',
        );
      } on ReceiptAiException {
        rethrow;
      } on TimeoutException {
        lastError = const ReceiptAiException(
          'Koneksi ke AI terlalu lambat (timeout). Menggunakan hasil Offline.',
        );
      } catch (_) {
        lastError = const ReceiptAiException(
          'Gagal terhubung ke AI Vision. Menggunakan hasil Offline.',
          isOffline: true,
        );
      }
    }

    throw lastError ??
        const ReceiptAiException(
          'AI Vision tidak tersedia saat ini. Menggunakan hasil Offline.',
        );
  }

  static ParsedReceipt? _parseGeminiResponse(
    String responseBody, {
    DateTime? fallbackDate,
    String? ocrHintText,
  }) {
    final root = jsonDecode(responseBody);
    if (root is! Map<String, dynamic>) return null;

    final candidates = root['candidates'];
    if (candidates is! List || candidates.isEmpty) return null;

    final firstCandidate = candidates.first;
    if (firstCandidate is! Map<String, dynamic>) return null;
    final content = firstCandidate['content'];
    if (content is! Map<String, dynamic>) return null;
    final parts = content['parts'];
    if (parts is! List || parts.isEmpty) return null;

    final rawModelText = parts
        .whereType<Map<String, dynamic>>()
        .map((p) => p['text']?.toString() ?? '')
        .join('\n')
        .trim();
    if (rawModelText.isEmpty) return null;

    // Bersihkan kemungkinan pembungkus ```json ... ```
    var jsonStr = rawModelText;
    final fenced = RegExp(r'```(?:json)?\s*([\s\S]*?)\s*```')
        .firstMatch(rawModelText);
    if (fenced != null && fenced.group(1) != null) {
      jsonStr = fenced.group(1)!.trim();
    }

    final decoded = jsonDecode(jsonStr);
    if (decoded is! Map<String, dynamic>) return null;

    final merchantName = (decoded['merchant_name']?.toString() ?? '').trim();
    final dateStr = decoded['date']?.toString().trim();
    final parsedDate = _parseIsoDate(dateStr) ?? fallbackDate ?? DateTime.now();

    final items = <ParsedReceiptItem>[];
    final rawItems = decoded['items'];
    if (rawItems is List) {
      for (final rawItem in rawItems) {
        if (rawItem is! Map<String, dynamic>) continue;
        final name = (rawItem['name']?.toString() ?? '').trim();
        final total = _toIntPrice(rawItem['total_price']);
        if (name.isEmpty || total <= 0) continue;
        final qty = _toIntPrice(rawItem['quantity']).clamp(1, 999);
        final unit = _toNullableIntPrice(rawItem['unit_price']);
        final subType =
            (rawItem['suggested_sub_type']?.toString().toLowerCase() == 'wants')
                ? 'wants'
                : 'needs';
        items.add(
          ParsedReceiptItem(
            name: name,
            quantity: qty,
            totalPrice: total,
            unitPrice: unit,
            suggestedSubType: subType,
          ),
        );
      }
    }

    var totalAmount = _toIntPrice(decoded['total_amount']);
    if (totalAmount <= 0 && items.isNotEmpty) {
      totalAmount = items.fold<int>(0, (sum, item) => sum + item.totalPrice);
    }

    final subtotalAmount = _toNullableIntPrice(decoded['subtotal_amount']);
    final discountAmount = _toNullableIntPrice(decoded['discount_amount']);
    final taxAmount = _toNullableIntPrice(decoded['tax_amount']);
    final suggestedSubType =
        (decoded['suggested_sub_type']?.toString().toLowerCase() == 'wants')
            ? 'wants'
            : 'needs';
    final notesRaw = decoded['notes']?.toString().trim();
    final notes = (notesRaw != null && notesRaw.isNotEmpty) ? notesRaw : null;

    final rawTextBuilder = StringBuffer();
    if (ocrHintText != null && ocrHintText.trim().isNotEmpty) {
      rawTextBuilder.writeln(ocrHintText.trim());
    } else {
      if (merchantName.isNotEmpty) rawTextBuilder.writeln(merchantName);
      for (final item in items) {
        rawTextBuilder.writeln(
          '${item.name} (x${item.quantity}) - Rp ${item.totalPrice}',
        );
      }
      rawTextBuilder.writeln('Total: Rp $totalAmount');
    }

    return ParsedReceipt(
      merchantName: merchantName,
      date: parsedDate,
      totalAmount: totalAmount,
      items: items,
      rawText: rawTextBuilder.toString().trim(),
      subtotalAmount: subtotalAmount,
      discountAmount: discountAmount,
      taxAmount: taxAmount,
      suggestedSubType: suggestedSubType,
      notes: notes,
      engineLabel: 'AI Vision (Gemini)',
    );
  }

  static DateTime? _parseIsoDate(String? raw) {
    if (raw == null || raw.isEmpty || raw.toLowerCase() == 'null') return null;
    final m = RegExp(r'^(\d{4})-(\d{1,2})-(\d{1,2})').firstMatch(raw);
    if (m == null) return null;
    final y = int.tryParse(m.group(1)!);
    final mo = int.tryParse(m.group(2)!);
    final d = int.tryParse(m.group(3)!);
    if (y == null || mo == null || d == null) return null;
    if (y < 2000 || y > 2100 || mo < 1 || mo > 12 || d < 1 || d > 31) {
      return null;
    }
    return DateTime(y, mo, d);
  }

  static int _toIntPrice(dynamic value) {
    if (value == null) return 0;
    if (value is int) return value < 0 ? 0 : value;
    if (value is double) return value < 0 ? 0 : value.round();
    final digits = value.toString().replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.isEmpty) return 0;
    return int.tryParse(digits) ?? 0;
  }

  static int? _toNullableIntPrice(dynamic value) {
    final parsed = _toIntPrice(value);
    return parsed > 0 ? parsed : null;
  }
}
