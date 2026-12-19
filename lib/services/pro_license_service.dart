import 'dart:convert';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/config/app_config.dart';
import 'local_file_saver.dart';

/// Konfigurasi harga, harga diskon (coret), & Flash Sale fimo Pro dari `wms.daysheet.id`.
///
/// Aturan harga efektif:
/// 1. `flashSaleEnabled == false`:
///    - Jika `discountedPriceIdr` valid (`> 0 && < priceIdr`), harga bayar = `discountedPriceIdr`
///      dan `priceIdr` tampil sebagai harga coret.
///    - Jika tidak ada `discountedPriceIdr`, harga bayar = `priceIdr` tanpa harga coret.
/// 2. `flashSaleEnabled == true` & waktu sekarang berada dalam rentang `[flashSaleStartAt, flashSaleEndAt)`:
///    - Harga bayar = `discountedPriceIdr`, `priceIdr` tampil dicoret, dan banner countdown Flash Sale tampil.
/// 3. `flashSaleEnabled == true` & Flash Sale sudah berakhir (`now >= flashSaleEndAt`) atau belum mulai:
///    - Harga bayar otomatis kembali ke `priceIdr` (harga asli) TANPA harga coret & tanpa countdown.
/// 4. Jika setelah habis admin mematikan toggle `flashSaleEnabled = false`, aturan kembali ke poin (1).
class ProPricingConfig {
  const ProPricingConfig({
    required this.enabled,
    required this.currency,
    required this.priceIdr,
    this.discountedPriceIdr,
    this.flashSaleEnabled = false,
    this.flashSaleStartAt,
    this.flashSaleEndAt,
    this.flashSaleLabel,
    this.promoBadge,
    this.promoNote,
    required this.checkoutUrl,
    required this.supportUrl,
    this.isFromServer = false,
  });

  factory ProPricingConfig.fallback() {
    return const ProPricingConfig(
      enabled: true,
      currency: 'IDR',
      priceIdr: 125000,
      discountedPriceIdr: 99000,
      flashSaleEnabled: false,
      flashSaleStartAt: null,
      flashSaleEndAt: null,
      flashSaleLabel: 'Flash Sale End:',
      promoBadge: null,
      promoNote: 'Sekali bayar seumur hidup • Tanpa langganan bulanan.',
      checkoutUrl: AppConfig.proUpgradeUrl,
      supportUrl: AppConfig.proUpgradeUrl,
      isFromServer: false,
    );
  }

  final bool enabled;
  final String currency;

  /// Harga asli / normal (yang dicoret saat diskon aktif).
  final int priceIdr;

  /// Harga diskon / sale opsional (dipakai saat diskon aktif atau Flash Sale berjalan).
  final int? discountedPriceIdr;

  final bool flashSaleEnabled;
  final DateTime? flashSaleStartAt;
  final DateTime? flashSaleEndAt;
  final String? flashSaleLabel;

  final String? promoBadge;
  final String? promoNote;
  final String checkoutUrl;
  final String supportUrl;
  final bool isFromServer;

  bool get hasValidDiscount =>
      discountedPriceIdr != null &&
      discountedPriceIdr! > 0 &&
      discountedPriceIdr! < priceIdr;

  /// True jika Flash Sale sedang ON dan waktu sekarang masuk jadwal aktif.
  bool isFlashSaleRunningAt(DateTime now) {
    if (!flashSaleEnabled || !hasValidDiscount) return false;
    if (flashSaleStartAt != null && now.isBefore(flashSaleStartAt!)) {
      return false;
    }
    if (flashSaleEndAt != null && !now.isBefore(flashSaleEndAt!)) {
      return false;
    }
    return true;
  }

  /// True jika harga diskon + harga coret harus ditampilkan & dipakai pada waktu [now].
  bool isDiscountActiveAt(DateTime now) {
    if (!hasValidDiscount) return false;
    if (!flashSaleEnabled) return true;
    return isFlashSaleRunningAt(now);
  }

  /// Nominal harga final yang wajib dibayar pembeli pada waktu [now].
  int effectivePriceAt(DateTime now) {
    return isDiscountActiveAt(now) ? discountedPriceIdr! : priceIdr;
  }

  /// Harga asli yang dicoret pada waktu [now] (null jika tidak ada diskon aktif).
  int? strikeThroughPriceAt(DateTime now) {
    return isDiscountActiveAt(now) ? priceIdr : null;
  }

  /// Persentase hemat bulat (contoh: 20 untuk Hemat 20%), atau null jika tidak diskon.
  int? discountPercentAt(DateTime now) {
    if (!isDiscountActiveAt(now) || priceIdr <= 0) return null;
    final pct = (((priceIdr - discountedPriceIdr!) * 100) / priceIdr).round();
    return pct > 0 ? pct : null;
  }

  /// Sisa durasi Flash Sale (null jika Flash Sale tidak berjalan atau tidak punya end date).
  Duration? flashSaleRemainingAt(DateTime now) {
    if (!isFlashSaleRunningAt(now) || flashSaleEndAt == null) return null;
    final diff = flashSaleEndAt!.difference(now);
    return diff.isNegative ? Duration.zero : diff;
  }

  static int _asInt(dynamic value, int fallback) {
    if (value is int) return value;
    if (value is num) return value.round();
    if (value is String) {
      final parsed = num.tryParse(value.replaceAll(RegExp(r'[^0-9.\-]'), ''));
      if (parsed != null) return parsed.round();
    }
    return fallback;
  }

  static int? _asNullablePositiveInt(dynamic value) {
    if (value == null) return null;
    final v = _asInt(value, 0);
    return v > 0 ? v : null;
  }

  static bool _asBool(dynamic value, bool fallback) {
    if (value is bool) return value;
    if (value is num) return value != 0;
    if (value is String) {
      final lower = value.trim().toLowerCase();
      if (lower == 'true' || lower == '1' || lower == 'yes') return true;
      if (lower == 'false' || lower == '0' || lower == 'no') return false;
    }
    return fallback;
  }

  static DateTime? _asDateTime(dynamic value) {
    if (value == null) return null;
    final s = value.toString().trim();
    if (s.isEmpty) return null;
    return DateTime.tryParse(s)?.toLocal();
  }

  static String? _safeHttps(dynamic raw) {
    final s = raw?.toString().trim() ?? '';
    if (s.isEmpty) return null;
    final uri = Uri.tryParse(s);
    if (uri == null || uri.scheme != 'https' || uri.host.isEmpty) return null;
    return s;
  }

  static ProPricingConfig tryParse(
    Map<String, dynamic> raw, {
    bool isFromServer = true,
  }) {
    final map = (raw['config'] is Map)
        ? Map<String, dynamic>.from(raw['config'] as Map)
        : (raw['data'] is Map
            ? Map<String, dynamic>.from(raw['data'] as Map)
            : raw);

    final fallback = ProPricingConfig.fallback();
    final enabled = _asBool(map['enabled'] ?? map['is_enabled'], true);
    final currency = (map['currency'] ?? 'IDR').toString().trim().toUpperCase();

    // Skema baru: `price_idr` = harga asli, `discounted_price_idr` = harga diskon.
    // Tetap dukung fallback skema lama (`original_price_idr` + `price_idr`) agar transisi mulus.
    final rawDiscounted = _asNullablePositiveInt(
      map['discounted_price_idr'] ??
          map['discountedPriceIdr'] ??
          map['sale_price_idr'],
    );
    final rawOriginalLegacy = _asNullablePositiveInt(
      map['original_price_idr'] ??
          map['originalPriceIdr'] ??
          map['strike_price_idr'],
    );
    final rawPrice = _asInt(
      map['price_idr'] ?? map['priceIdr'] ?? map['price'],
      fallback.priceIdr,
    ).clamp(1, 100000000);

    final int priceIdr;
    final int? discountedPriceIdr;
    if (rawDiscounted != null) {
      priceIdr = rawPrice;
      discountedPriceIdr = rawDiscounted < rawPrice ? rawDiscounted : null;
    } else if (rawOriginalLegacy != null && rawOriginalLegacy > rawPrice) {
      priceIdr = rawOriginalLegacy;
      discountedPriceIdr = rawPrice;
    } else {
      priceIdr = rawPrice;
      discountedPriceIdr = null;
    }

    final flashSaleEnabled = _asBool(
      map['flash_sale_enabled'] ?? map['flashSaleEnabled'],
      false,
    );
    final flashSaleStartAt = _asDateTime(
      map['flash_sale_start_at'] ?? map['flashSaleStartAt'],
    );
    final flashSaleEndAt = _asDateTime(
      map['flash_sale_end_at'] ?? map['flashSaleEndAt'],
    );
    final rawFlashLabel =
        (map['flash_sale_label'] ?? map['flashSaleLabel'] ?? '')
            .toString()
            .trim();

    final rawBadge =
        (map['promo_badge'] ?? map['promoBadge'] ?? map['badge'] ?? '')
            .toString()
            .trim();
    final rawNote =
        (map['promo_note'] ?? map['promoNote'] ?? map['description'] ?? '')
            .toString()
            .trim();

    // Saring teks lama "Bayar Seikhlasnya" / "Pay What You Want" agar tidak muncul di UI
    final cleanBadge = rawBadge.toLowerCase().contains('seikhlas') ||
            rawBadge.toLowerCase().contains('pay what you want')
        ? null
        : (rawBadge.isEmpty ? null : rawBadge);
    final cleanNote = rawNote.toLowerCase().contains('seikhlas') ||
            rawNote.toLowerCase().contains('pay what you want')
        ? 'Sekali bayar seumur hidup • Tanpa langganan bulanan.'
        : (rawNote.isEmpty ? null : rawNote);

    final checkoutUrl = _safeHttps(
          map['checkout_url'] ??
              map['checkoutUrl'] ??
              map['lynk_checkout_url'] ??
              map['payment_url'],
        ) ??
        fallback.checkoutUrl;
    final supportUrl = _safeHttps(
          map['support_url'] ?? map['supportUrl'],
        ) ??
        fallback.supportUrl;

    return ProPricingConfig(
      enabled: enabled,
      currency: currency.isEmpty ? 'IDR' : currency,
      priceIdr: priceIdr,
      discountedPriceIdr: discountedPriceIdr,
      flashSaleEnabled: flashSaleEnabled,
      flashSaleStartAt: flashSaleStartAt,
      flashSaleEndAt: flashSaleEndAt,
      flashSaleLabel: rawFlashLabel.isEmpty ? 'Flash Sale End:' : rawFlashLabel,
      promoBadge: cleanBadge,
      promoNote: cleanNote,
      checkoutUrl: checkoutUrl,
      supportUrl: supportUrl,
      isFromServer: isFromServer,
    );
  }

  Map<String, dynamic> toJson() => {
        'enabled': enabled,
        'currency': currency,
        'price_idr': priceIdr,
        'discounted_price_idr': discountedPriceIdr,
        'flash_sale_enabled': flashSaleEnabled,
        'flash_sale_start_at': flashSaleStartAt?.toIso8601String(),
        'flash_sale_end_at': flashSaleEndAt?.toIso8601String(),
        'flash_sale_label': flashSaleLabel,
        'promo_badge': promoBadge,
        'promo_note': promoNote,
        'checkout_url': checkoutUrl,
        'support_url': supportUrl,
      };
}

/// Pilihan metode pembayaran resmi Lynk.id Open API (`GET /v1/payment-methods` via WMS).
class ProPaymentMethodOption {
  const ProPaymentMethodOption({
    required this.code,
    required this.name,
    required this.category,
    required this.paymentFlow,
    this.fee,
  });

  final String code;
  final String name;
  final String category;
  final String paymentFlow; // 'qr' | 'va_number' | 'redirect'
  final int? fee;

  static const List<ProPaymentMethodOption> defaults = [
    ProPaymentMethodOption(
      code: 'SQ',
      name: 'QRIS',
      category: 'Instant Payment',
      paymentFlow: 'qr',
    ),
    ProPaymentMethodOption(
      code: 'BC',
      name: 'BCA Virtual Account',
      category: 'Virtual Account',
      paymentFlow: 'va_number',
    ),
    ProPaymentMethodOption(
      code: 'M2',
      name: 'Mandiri Virtual Account',
      category: 'Virtual Account',
      paymentFlow: 'va_number',
    ),
    ProPaymentMethodOption(
      code: 'BR',
      name: 'BRI Virtual Account',
      category: 'Virtual Account',
      paymentFlow: 'va_number',
    ),
    ProPaymentMethodOption(
      code: 'DA',
      name: 'DANA',
      category: 'Instant Payment',
      paymentFlow: 'redirect',
    ),
  ];

  static ProPaymentMethodOption? tryParse(Map<String, dynamic> map) {
    final code = (map['code'] ?? '').toString().trim().toUpperCase();
    final name = (map['name'] ?? '').toString().trim();
    if (code.isEmpty || name.isEmpty) return null;
    final category = (map['category'] ?? '').toString().trim();
    final flow = (map['payment_flow'] ?? map['paymentFlow'] ?? 'redirect')
        .toString()
        .trim()
        .toLowerCase();
    final rawFee = map['fee'];
    int? fee;
    if (rawFee is num && rawFee >= 0) {
      fee = rawFee.round();
    } else if (rawFee is String) {
      final parsed = num.tryParse(rawFee);
      if (parsed != null && parsed >= 0) fee = parsed.round();
    }
    return ProPaymentMethodOption(
      code: code,
      name: name,
      category: category,
      paymentFlow: flow.isEmpty ? 'redirect' : flow,
      fee: fee,
    );
  }
}

/// Bukti lisensi Pro yang tersimpan lokal agar status Pro tetap aktif 100% offline.
class ProLicenseRecord {
  const ProLicenseRecord({
    this.licenseCode,
    this.email,
    this.paidAmount,
    this.activatedAt,
  });

  final String? licenseCode;
  final String? email;
  final int? paidAmount;
  final DateTime? activatedAt;

  Map<String, dynamic> toJson() => {
        'license_code': licenseCode,
        'email': email,
        'paid_amount': paidAmount,
        'activated_at': activatedAt?.toIso8601String(),
      };

  static ProLicenseRecord? tryParse(Map<String, dynamic> map) {
    final code = (map['license_code'] ?? map['licenseCode'] ?? '')
        .toString()
        .trim();
    final email = (map['email'] ?? '').toString().trim();
    final paidRaw = map['paid_amount'] ?? map['paidAmount'];
    int? paidAmount;
    if (paidRaw is num && paidRaw > 0) {
      paidAmount = paidRaw.round();
    } else if (paidRaw is String) {
      final parsed = num.tryParse(paidRaw);
      if (parsed != null && parsed > 0) paidAmount = parsed.round();
    }
    final rawDate = (map['activated_at'] ?? map['activatedAt'] ?? '')
        .toString()
        .trim();
    final activatedAt =
        rawDate.isNotEmpty ? DateTime.tryParse(rawDate)?.toLocal() : null;

    if (code.isEmpty && email.isEmpty && paidAmount == null) {
      return null;
    }
    return ProLicenseRecord(
      licenseCode: code.isEmpty ? null : code,
      email: email.isEmpty ? null : email,
      paidAmount: paidAmount,
      activatedAt: activatedAt,
    );
  }
}

/// Hasil inisiasi checkout dari `POST /api/public/fimo/pro-checkout`.
class ProCheckoutResult {
  const ProCheckoutResult({
    required this.ok,
    required this.checkoutUrl,
    this.mode = 'link',
    this.orderRef,
    this.orderId,
    this.qrString,
    this.vaNumber,
    this.paymentMethod,
    this.total,
    this.grandTotal,
    this.expiresAt,
    this.message,
    this.usedFallback = false,
  });

  final bool ok;
  final String checkoutUrl;
  final String mode; // 'api' | 'link'
  final String? orderRef;
  final String? orderId;
  final String? qrString;
  final String? vaNumber;
  final String? paymentMethod;
  final int? total;
  final int? grandTotal;
  final DateTime? expiresAt;
  final String? message;
  final bool usedFallback;

  bool get hasInAppQr => qrString != null && qrString!.trim().isNotEmpty;
  bool get hasInAppVa => vaNumber != null && vaNumber!.trim().isNotEmpty;
  bool get hasInAppPayment => hasInAppQr || hasInAppVa;
}

class ProVerifyResult {
  const ProVerifyResult({
    required this.active,
    this.license,
    required this.message,
    this.isNetworkError = false,
  });

  final bool active;
  final ProLicenseRecord? license;
  final String message;
  final bool isNetworkError;
}

enum ProRevalidationOutcome { skipped, stillPro, revoked }

class ProRevalidationResult {
  const ProRevalidationResult({
    required this.outcome,
    this.license,
    this.message,
  });

  final ProRevalidationOutcome outcome;
  final ProLicenseRecord? license;
  final String? message;
}

/// Service klien fimo Pro yang terhubung aman ke backend `wms.daysheet.id`.
///
/// Seluruh kredensial sensitif Lynk.id (`LYNK_API_KEY`, `LYNK_MERCHANT_KEY`,
/// `LYNK_POOL_BLOCK_ID`) disimpan HANYA di Cloudflare Worker Secrets pada server
/// `wms.daysheet.id` dan tidak pernah ada di dalam APK.
class ProLicenseService {
  ProLicenseService._();

  static const _cachedConfigKey = 'fimo_pro_cached_config_v2';
  static const _localLicenseKey = 'fimo_pro_license_record_v1';
  static const _licenseFileSyncSigKey = 'fimo_pro_license_file_sync_sig_v1';
  static const String licenseFileSubFolder = 'Kode Lisensi';
  static const String licenseFileName = 'Kode_Lisensi_fimo_Pro.txt';
  static const int _maxPayloadBytes = 64 * 1024;

  static Future<bool> _isOnline() async {
    try {
      final connectivity = await Connectivity().checkConnectivity();
      return connectivity.any((c) => c != ConnectivityResult.none);
    } catch (_) {
      return false;
    }
  }

  /// Membaca konfigurasi harga Pro terakhir yang sempat tersimpan lokal (untuk mode offline).
  static Future<ProPricingConfig?> loadCachedConfig() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_cachedConfigKey);
      if (raw == null || raw.trim().isEmpty) return null;
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) {
        return ProPricingConfig.tryParse(decoded, isFromServer: false);
      }
      if (decoded is Map) {
        return ProPricingConfig.tryParse(
          Map<String, dynamic>.from(decoded),
          isFromServer: false,
        );
      }
    } catch (_) {}
    return null;
  }

  static Future<void> _saveCachedConfig(ProPricingConfig config) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_cachedConfigKey, jsonEncode(config.toJson()));
    } catch (_) {}
  }

  /// Mengambil harga & konfigurasi Flash Sale Pro terbaru dari `wms.daysheet.id`.
  static Future<ProPricingConfig> fetchProConfig({
    http.Client? client,
    bool? forceOnline,
  }) async {
    final cached = await loadCachedConfig();
    if (!AppConfig.isProApiConfigured) {
      return cached ?? ProPricingConfig.fallback();
    }

    final online = forceOnline ?? await _isOnline();
    if (!online) {
      return cached ?? ProPricingConfig.fallback();
    }

    final uri = Uri.tryParse(AppConfig.proConfigUrl.trim());
    if (uri == null || uri.scheme != 'https' || uri.host.isEmpty) {
      return cached ?? ProPricingConfig.fallback();
    }

    final httpClient = client ?? http.Client();
    final shouldClose = client == null;
    try {
      final res = await httpClient
          .get(
            uri,
            headers: const {
              'Accept': 'application/json',
              'Cache-Control': 'no-cache',
            },
          )
          .timeout(const Duration(seconds: 5));

      if (res.statusCode == 200 && res.bodyBytes.length <= _maxPayloadBytes) {
        final decoded = jsonDecode(utf8.decode(res.bodyBytes));
        if (decoded is Map) {
          final parsed = ProPricingConfig.tryParse(
            Map<String, dynamic>.from(decoded),
            isFromServer: true,
          );
          await _saveCachedConfig(parsed);
          return parsed;
        }
      }
    } catch (_) {} finally {
      if (shouldClose) httpClient.close();
    }

    return cached ?? ProPricingConfig.fallback();
  }

  /// Mengambil daftar metode bayar aktif dari Lynk.id Open API via `wms.daysheet.id`.
  static Future<List<ProPaymentMethodOption>> fetchPaymentMethods({
    int? amountIdr,
    http.Client? client,
    bool? forceOnline,
  }) async {
    final online = forceOnline ?? await _isOnline();
    if (!online) return ProPaymentMethodOption.defaults;

    final baseUri = Uri.tryParse(AppConfig.proPaymentMethodsUrl.trim());
    if (baseUri == null || baseUri.scheme != 'https' || baseUri.host.isEmpty) {
      return ProPaymentMethodOption.defaults;
    }

    final uri = (amountIdr != null && amountIdr > 0)
        ? baseUri.replace(
            queryParameters: {
              ...baseUri.queryParameters,
              'amount': amountIdr.toString(),
            },
          )
        : baseUri;

    final httpClient = client ?? http.Client();
    final shouldClose = client == null;
    try {
      final res = await httpClient
          .get(
            uri,
            headers: const {'Accept': 'application/json'},
          )
          .timeout(const Duration(seconds: 5));

      if (res.statusCode == 200 && res.bodyBytes.length <= _maxPayloadBytes) {
        final decoded = jsonDecode(utf8.decode(res.bodyBytes));
        List<dynamic> rawItems = const [];
        if (decoded is List) {
          rawItems = decoded;
        } else if (decoded is Map) {
          final data = decoded['data'];
          if (data is Map && data['items'] is List) {
            rawItems = data['items'] as List;
          } else if (decoded['items'] is List) {
            rawItems = decoded['items'] as List;
          }
        }

        final parsed = rawItems
            .whereType<Map>()
            .map((m) => ProPaymentMethodOption.tryParse(
                Map<String, dynamic>.from(m)))
            .whereType<ProPaymentMethodOption>()
            .where((m) => m.code != 'VC' && m.code != 'MC')
            .toList();
        if (parsed.isNotEmpty) {
          parsed.sort((a, b) {
            final aQr = a.paymentFlow == 'qr' ? 0 : 1;
            final bQr = b.paymentFlow == 'qr' ? 0 : 1;
            return aQr.compareTo(bQr);
          });
          return List<ProPaymentMethodOption>.unmodifiable(parsed);
        }
      }
    } catch (_) {} finally {
      if (shouldClose) httpClient.close();
    }

    return ProPaymentMethodOption.defaults;
  }

  /// Meminta sesi checkout Lynk.id (QRIS / VA / E-Wallet) melalui backend `wms.daysheet.id`.
  /// Nominal bayar ditentukan secara ketat dari harga aktif di panel admin WMS
  /// (termasuk aturan Flash Sale aktif vs berakhir).
  static Future<ProCheckoutResult> createCheckoutSession({
    required String installId,
    required ProPricingConfig config,
    String? email,
    int? amountIdr,
    String? displayName,
    String paymentMethod = 'SQ',
    http.Client? client,
    bool? forceOnline,
  }) async {
    final cleanEmail = email?.trim().toLowerCase();
    final fallbackUrl = _appendEmailIfNeeded(config.checkoutUrl, cleanEmail);

    final online = forceOnline ?? await _isOnline();
    if (!online) {
      return ProCheckoutResult(
        ok: false,
        checkoutUrl: fallbackUrl,
        message: 'Tidak ada koneksi internet untuk membuat pembayaran.',
        usedFallback: true,
      );
    }

    final uri = Uri.tryParse(AppConfig.proCheckoutUrl.trim());
    if (uri == null || uri.scheme != 'https' || uri.host.isEmpty) {
      return ProCheckoutResult(
        ok: true,
        checkoutUrl: fallbackUrl,
        usedFallback: true,
      );
    }

    final httpClient = client ?? http.Client();
    final shouldClose = client == null;
    try {
      final cleanMethod = paymentMethod.trim().toUpperCase();
      final effectiveAmount = amountIdr ?? config.effectivePriceAt(DateTime.now());
      final body = <String, dynamic>{
        'install_id': installId.trim(),
        'payment_method': cleanMethod.isEmpty ? 'SQ' : cleanMethod,
        if (cleanEmail != null && cleanEmail.isNotEmpty) 'email': cleanEmail,
        if (effectiveAmount > 0) 'amount_idr': effectiveAmount,
        if (displayName != null && displayName.trim().isNotEmpty)
          'display_name': displayName.trim(),
      };

      final res = await httpClient
          .post(
            uri,
            headers: const {
              'Content-Type': 'application/json',
              'Accept': 'application/json',
            },
            body: jsonEncode(body),
          )
          .timeout(const Duration(seconds: 12));

      if (res.statusCode >= 200 &&
          res.statusCode < 300 &&
          res.bodyBytes.length <= _maxPayloadBytes) {
        final decoded = jsonDecode(utf8.decode(res.bodyBytes));
        if (decoded is Map) {
          final map = Map<String, dynamic>.from(decoded);
          final serverUrl = ProPricingConfig._safeHttps(
            map['checkout_url'] ??
                map['checkoutUrl'] ??
                map['payment_url'] ??
                map['paymentUrl'] ??
                map['url'],
          );
          final qrRaw = (map['qr_string'] ?? map['qrString'] ?? '')
              .toString()
              .trim();
          final vaRaw = (map['va_number'] ?? map['vaNumber'] ?? '')
              .toString()
              .trim();
          final orderRef =
              (map['order_ref'] ?? map['orderRef'] ?? '').toString().trim();
          final orderId =
              (map['order_id'] ?? map['orderId'] ?? '').toString().trim();
          final mode = (map['mode'] ??
                  (qrRaw.isNotEmpty || vaRaw.isNotEmpty ? 'api' : 'link'))
              .toString()
              .trim()
              .toLowerCase();
          final total = ProPricingConfig._asNullablePositiveInt(map['total']);
          final grandTotal = ProPricingConfig._asNullablePositiveInt(
            map['grand_total'] ?? map['grandTotal'],
          );
          final expRaw =
              (map['expires_at'] ?? map['expiresAt'] ?? '').toString().trim();
          final expiresAt =
              expRaw.isNotEmpty ? DateTime.tryParse(expRaw)?.toLocal() : null;
          final msg = (map['message'] ?? '').toString().trim();

          if (serverUrl != null || qrRaw.isNotEmpty || vaRaw.isNotEmpty) {
            return ProCheckoutResult(
              ok: true,
              mode: mode,
              checkoutUrl: serverUrl ?? fallbackUrl,
              orderRef: orderRef.isEmpty ? null : orderRef,
              orderId: orderId.isEmpty ? null : orderId,
              qrString: qrRaw.isEmpty ? null : qrRaw,
              vaNumber: vaRaw.isEmpty ? null : vaRaw,
              paymentMethod:
                  (map['payment_method'] ?? cleanMethod).toString().trim(),
              total: total,
              grandTotal: grandTotal,
              expiresAt: expiresAt,
              message: msg.isEmpty ? null : msg,
            );
          }
        }
      } else if (res.bodyBytes.length <= _maxPayloadBytes) {
        try {
          final decoded = jsonDecode(utf8.decode(res.bodyBytes));
          if (decoded is Map) {
            final errMsg =
                (decoded['message'] ?? decoded['error'] ?? '').toString().trim();
            if (res.statusCode == 400 || res.statusCode == 422) {
              if (errMsg.isNotEmpty) {
                return ProCheckoutResult(
                  ok: false,
                  checkoutUrl: fallbackUrl,
                  message: errMsg,
                  usedFallback: true,
                );
              }
            }
          }
        } catch (_) {}
      }
    } catch (_) {
      // Fallback aman ke link checkout dari config WMS
    } finally {
      if (shouldClose) httpClient.close();
    }

    return ProCheckoutResult(
      ok: true,
      checkoutUrl: fallbackUrl,
      usedFallback: true,
    );
  }

  /// Memverifikasi apakah lisensi Pro aktif di `wms.daysheet.id`.
  ///
  /// - Untuk aktivasi / pemulihan manual (reinstall, pindah HP, atau kode gratis dari admin):
  ///   WAJIB memakai [licenseCode] (`FIMO-XXXX-XXXX`), bukan email.
  /// - Saat auto-check sesaat setelah checkout QRIS/VA: [licenseCode] kosong, sehingga server
  ///   memeriksa order aktif milik [installId] tersebut.
  static Future<ProVerifyResult> verifyLicense({
    required String installId,
    String? licenseCode,
    String? emailOrCode,
    http.Client? client,
    bool? forceOnline,
  }) async {
    final online = forceOnline ?? await _isOnline();
    if (!online) {
      return const ProVerifyResult(
        active: false,
        isNetworkError: true,
        message:
            'Koneksi internet diperlukan untuk memeriksa status pembayaran Pro.',
      );
    }

    final uri = Uri.tryParse(AppConfig.proVerifyUrl.trim());
    if (uri == null || uri.scheme != 'https' || uri.host.isEmpty) {
      return const ProVerifyResult(
        active: false,
        isNetworkError: true,
        message: 'Endpoint verifikasi Pro belum dikonfigurasi.',
      );
    }

    final explicitCode = licenseCode?.trim().toUpperCase() ?? '';
    final rawFallback = emailOrCode?.trim() ?? '';
    final effectiveCode = explicitCode.isNotEmpty
        ? explicitCode
        : (!rawFallback.contains('@') && rawFallback.isNotEmpty
            ? rawFallback.toUpperCase()
            : '');
    final checkoutEmail = (explicitCode.isEmpty && rawFallback.contains('@'))
        ? rawFallback.toLowerCase()
        : '';

    final payload = <String, dynamic>{
      'install_id': installId.trim(),
      if (effectiveCode.isNotEmpty) 'license_code': effectiveCode,
      if (checkoutEmail.isNotEmpty) 'email': checkoutEmail,
    };

    final httpClient = client ?? http.Client();
    final shouldClose = client == null;
    try {
      final res = await httpClient
          .post(
            uri,
            headers: const {
              'Content-Type': 'application/json',
              'Accept': 'application/json',
            },
            body: jsonEncode(payload),
          )
          .timeout(const Duration(seconds: 8));

      if (res.bodyBytes.length > _maxPayloadBytes) {
        return const ProVerifyResult(
          active: false,
          isNetworkError: true,
          message: 'Respons server terlalu besar.',
        );
      }

      Map<String, dynamic> map = const {};
      try {
        final decoded = jsonDecode(utf8.decode(res.bodyBytes));
        if (decoded is Map) {
          map = Map<String, dynamic>.from(decoded);
        }
      } catch (_) {}

      final serverMsg = (map['message'] ?? map['error'] ?? '').toString().trim();

      if (res.statusCode >= 200 && res.statusCode < 300) {
        final active = ProPricingConfig._asBool(
          map['active'] ?? map['is_pro'] ?? (map['plan'] == 'pro'),
          false,
        );
        if (active) {
          final license = ProLicenseRecord.tryParse(map) ??
              ProLicenseRecord(
                licenseCode: effectiveCode.isEmpty ? null : effectiveCode,
                email: checkoutEmail.isEmpty ? null : checkoutEmail,
                activatedAt: DateTime.now(),
              );
          return ProVerifyResult(
            active: true,
            license: license,
            message: serverMsg.isNotEmpty
                ? serverMsg
                : 'Selamat! Paket fimo Pro berhasil diaktifkan seumur hidup.',
          );
        }

        return ProVerifyResult(
          active: false,
          message: serverMsg.isNotEmpty
              ? serverMsg
              : 'Kode lisensi tidak ditemukan atau tidak aktif. Periksa kembali kode lisensi Pro kamu (FIMO-XXXX-XXXX) atau hubungi admin.',
        );
      }

      return ProVerifyResult(
        active: false,
        isNetworkError: res.statusCode >= 500,
        message: serverMsg.isNotEmpty
            ? serverMsg
            : 'Gagal memeriksa lisensi (HTTP ${res.statusCode}).',
      );
    } catch (_) {
      return const ProVerifyResult(
        active: false,
        isNetworkError: true,
        message:
            'Tidak dapat terhubung ke server wms.daysheet.id. Coba lagi saat koneksi stabil.',
      );
    } finally {
      if (shouldClose) httpClient.close();
    }
  }

  /// Menyusun isi file teks cadangan Kode Lisensi Pro yang rapi & mudah dibaca di File Manager.
  static String buildLicenseBackupText(ProLicenseRecord record) {
    final code = record.licenseCode?.trim() ?? '-';
    final activated = record.activatedAt?.toIso8601String().split('T').first ??
        DateTime.now().toIso8601String().split('T').first;
    final lines = <String>[
      '================================================',
      '  KODE LISENSI fimo by daysheet (PRO)',
      '================================================',
      'Kode Lisensi : $code',
      'Status       : PRO AKTIF (Seumur Hidup)',
      'Tanggal      : $activated',
      if (record.email != null && record.email!.trim().isNotEmpty)
        'Email        : ${record.email!.trim()}',
      '',
      'Cara mengaktifkan / memulihkan fimo Pro di HP baru atau setelah install ulang:',
      '1. Buka aplikasi fimo by daysheet -> tab Profil -> Upgrade ke Pro',
      '2. Klik "Sudah Pernah Beli / Punya Kode Lisensi?"',
      '3. Masukkan Kode Lisensi di atas ($code) lalu klik "Aktifkan / Pulihkan fimo Pro"',
      '',
      'Simpan file ini baik-baik. Jika lupa kode atau butuh bantuan reset perangkat,',
      'hubungi admin fimo by daysheet.',
    ];
    return '${lines.join('\n')}\n';
  }

  /// Menyalin Kode Lisensi Pro ke folder publik HP:
  /// `Download/fimo by daysheet/Kode Lisensi/Kode_Lisensi_fimo_Pro.txt`.
  ///
  /// Secara otomatis terpanggil saat Pro baru aktif, serta saat pertama kali install /
  /// setelah update APK ke versi baru (1x per kombinasi kode + build agar tidak duplikat).
  static Future<SavedLocalFile?> backupLicenseCodeToDownloads(
    ProLicenseRecord record, {
    bool force = false,
    bool showNotification = true,
    String? buildNumberOverride,
  }) async {
    final code = record.licenseCode?.trim() ?? '';
    if (code.isEmpty || kIsWeb) return null;

    try {
      String buildNumber = buildNumberOverride ?? '';
      if (buildNumber.isEmpty) {
        try {
          buildNumber = (await PackageInfo.fromPlatform()).buildNumber;
        } catch (_) {
          buildNumber = '0';
        }
      }

      final sig = '$code|$buildNumber';
      final prefs = await SharedPreferences.getInstance();
      if (!force && prefs.getString(_licenseFileSyncSigKey) == sig) {
        return null;
      }

      final bytes = Uint8List.fromList(utf8.encode(buildLicenseBackupText(record)));
      final saved = await saveFileToAppFolder(
        bytes: bytes,
        fileName: licenseFileName,
        mimeType: 'text/plain',
        subFolder: licenseFileSubFolder,
        showNotification: showNotification,
        notificationTitle: 'Kode Lisensi fimo Pro Tersimpan',
        replaceExisting: true,
      );
      await prefs.setString(_licenseFileSyncSigKey, sig);
      return saved;
    } catch (_) {
      return null;
    }
  }

  /// Mengecek ulang status lisensi Pro lokal ke `wms.daysheet.id` HANYA saat online.
  ///
  /// - Offline / timeout / server error -> `skipped` (tetap Pro 100% ramah offline!).
  /// - Server WMS menjawab HTTP 200 `{ active: false }` (mis. admin klik `Revoke`) -> `revoked`,
  ///   sehingga APK otomatis menurunkan paket ke Free.
  static Future<ProRevalidationResult> revalidateStoredProLicenseIfOnline({
    required String installId,
    ProLicenseRecord? storedLicense,
    http.Client? client,
    bool? forceOnline,
  }) async {
    final record = storedLicense ?? await loadLocalLicense();
    final code = record?.licenseCode?.trim() ?? '';
    if (code.isEmpty) {
      return const ProRevalidationResult(
        outcome: ProRevalidationOutcome.skipped,
      );
    }

    final res = await verifyLicense(
      installId: installId,
      licenseCode: code,
      client: client,
      forceOnline: forceOnline,
    );
    if (res.isNetworkError) {
      return const ProRevalidationResult(
        outcome: ProRevalidationOutcome.skipped,
      );
    }
    if (res.active) {
      return ProRevalidationResult(
        outcome: ProRevalidationOutcome.stillPro,
        license: res.license ?? record,
        message: res.message,
      );
    }
    return ProRevalidationResult(
      outcome: ProRevalidationOutcome.revoked,
      message: res.message,
    );
  }

  /// Dipanggil saat startup aplikasi: jika perangkat sudah berstatus Pro dan memiliki
  /// Kode Lisensi (misal baru update APK ke Sub Versi baru), otomatis menyalin ulang
  /// file Kode Lisensi ke `Download/fimo by daysheet/Kode Lisensi/`.
  static Future<void> syncSavedLicenseFileIfNeeded() async {
    if (kIsWeb) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      if (prefs.getString('fimo_app_plan_tier_v1') != 'pro') return;
      final record = await loadLocalLicense();
      if (record == null || (record.licenseCode?.trim().isEmpty ?? true)) {
        return;
      }
      await backupLicenseCodeToDownloads(
        record,
        force: false,
        showNotification: false,
      );
    } catch (_) {}
  }

  /// Menyimpan detail lisensi Pro secara lokal agar tetap tampil & aktif 100% offline.
  static Future<void> saveLocalLicense(ProLicenseRecord? record) async {
    final prefs = await SharedPreferences.getInstance();
    if (record == null) {
      await prefs.remove(_localLicenseKey);
      return;
    }
    await prefs.setString(_localLicenseKey, jsonEncode(record.toJson()));
  }

  static Future<ProLicenseRecord?> loadLocalLicense() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_localLicenseKey);
      if (raw == null || raw.trim().isEmpty) return null;
      final decoded = jsonDecode(raw);
      if (decoded is Map) {
        return ProLicenseRecord.tryParse(Map<String, dynamic>.from(decoded));
      }
    } catch (_) {}
    return null;
  }

  static Future<bool> openCheckoutUrl(String url) async {
    final uri = Uri.tryParse(url.trim());
    if (uri == null || uri.scheme != 'https' || uri.host.isEmpty) return false;
    try {
      return await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {
      return false;
    }
  }

  static String _appendEmailIfNeeded(String url, String? email) {
    final clean = email?.trim() ?? '';
    if (clean.isEmpty) return url;
    final uri = Uri.tryParse(url);
    if (uri == null || uri.scheme != 'https') return url;
    if (uri.queryParameters.containsKey('email')) return url;
    final nextParams = Map<String, String>.from(uri.queryParameters)
      ..['email'] = clean;
    return uri.replace(queryParameters: nextParams).toString();
  }
}
