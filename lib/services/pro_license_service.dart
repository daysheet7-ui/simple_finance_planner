import 'dart:convert';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/config/app_config.dart';

/// Konfigurasi harga & pembayaran paket Pro yang dikelola dari panel `wms.daysheet.id`.
///
/// Mendukung dua mode yang bisa diganti kapan saja dari WMS tanpa update APK:
/// 1. Mode **Pay What You Want (Bayar Seikhlasnya)** via Lynk.id (`isPayWhatYouWant = true`),
///    lengkap dengan nominal minimal (`minPriceIdr`) & nominal saran (`suggestedPriceIdr`).
/// 2. Mode **Harga Tetap (Fixed Price)** (`isPayWhatYouWant = false`) menggunakan `priceIdr`.
class ProPricingConfig {
  const ProPricingConfig({
    required this.enabled,
    required this.currency,
    required this.priceIdr,
    this.originalPriceIdr,
    required this.isPayWhatYouWant,
    required this.minPriceIdr,
    required this.suggestedPriceIdr,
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
      priceIdr: 49000,
      originalPriceIdr: null,
      isPayWhatYouWant: true,
      minPriceIdr: 1,
      suggestedPriceIdr: 49000,
      promoBadge: 'Bayar Seikhlasnya',
      promoNote:
          'Dukung pengembangan fimo by daysheet sekali bayar seumur hidup melalui Lynk.id.',
      checkoutUrl: AppConfig.proUpgradeUrl,
      supportUrl: AppConfig.proUpgradeUrl,
      isFromServer: false,
    );
  }

  final bool enabled;
  final String currency;
  final int priceIdr;
  final int? originalPriceIdr;
  final bool isPayWhatYouWant;
  final int minPriceIdr;
  final int suggestedPriceIdr;
  final String? promoBadge;
  final String? promoNote;
  final String checkoutUrl;
  final String supportUrl;
  final bool isFromServer;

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
    final priceIdr = _asInt(
      map['price_idr'] ?? map['priceIdr'] ?? map['price'],
      fallback.priceIdr,
    ).clamp(0, 100000000);
    final originalPriceIdr = _asNullablePositiveInt(
      map['original_price_idr'] ??
          map['originalPriceIdr'] ??
          map['strike_price_idr'],
    );
    final isPayWhatYouWant = _asBool(
      map['is_pay_what_you_want'] ??
          map['isPayWhatYouWant'] ??
          map['pay_what_you_want'],
      fallback.isPayWhatYouWant,
    );
    final minPriceIdr = _asInt(
      map['min_price_idr'] ?? map['minPriceIdr'] ?? map['minimum_price_idr'],
      isPayWhatYouWant ? 1 : priceIdr,
    ).clamp(1, 100000000);
    final suggestedPriceIdr = _asInt(
      map['suggested_price_idr'] ??
          map['suggestedPriceIdr'] ??
          map['price_idr'] ??
          map['price'],
      priceIdr > 0 ? priceIdr : fallback.suggestedPriceIdr,
    ).clamp(0, 100000000);

    final rawBadge =
        (map['promo_badge'] ?? map['promoBadge'] ?? map['badge'] ?? '')
            .toString()
            .trim();
    final rawNote =
        (map['promo_note'] ?? map['promoNote'] ?? map['description'] ?? '')
            .toString()
            .trim();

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
      originalPriceIdr: originalPriceIdr,
      isPayWhatYouWant: isPayWhatYouWant,
      minPriceIdr: minPriceIdr,
      suggestedPriceIdr: suggestedPriceIdr,
      promoBadge: rawBadge.isEmpty ? null : rawBadge,
      promoNote: rawNote.isEmpty ? null : rawNote,
      checkoutUrl: checkoutUrl,
      supportUrl: supportUrl,
      isFromServer: isFromServer,
    );
  }

  Map<String, dynamic> toJson() => {
        'enabled': enabled,
        'currency': currency,
        'price_idr': priceIdr,
        'original_price_idr': originalPriceIdr,
        'is_pay_what_you_want': isPayWhatYouWant,
        'min_price_idr': minPriceIdr,
        'suggested_price_idr': suggestedPriceIdr,
        'promo_badge': promoBadge,
        'promo_note': promoNote,
        'checkout_url': checkoutUrl,
        'support_url': supportUrl,
      };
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

class ProCheckoutResult {
  const ProCheckoutResult({
    required this.ok,
    required this.checkoutUrl,
    this.orderRef,
    this.message,
    this.usedFallback = false,
  });

  final bool ok;
  final String checkoutUrl;
  final String? orderRef;
  final String? message;
  final bool usedFallback;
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

/// Service klien fimo Pro yang terhubung aman ke backend `wms.daysheet.id`.
///
/// Seluruh kredensial sensitif Lynk.id (`LYNK_API_KEY`, `LYNK_MERCHANT_KEY`,
/// `LYNK_POOL_BLOCK_ID`) disimpan HANYA di Cloudflare Worker Secrets pada server
/// `wms.daysheet.id` dan tidak pernah ada di dalam APK.
class ProLicenseService {
  ProLicenseService._();

  static const _cachedConfigKey = 'fimo_pro_cached_config_v1';
  static const _localLicenseKey = 'fimo_pro_license_record_v1';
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
    } catch (_) {
      // Abaikan cache korup
    }
    return null;
  }

  static Future<void> _saveCachedConfig(ProPricingConfig config) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_cachedConfigKey, jsonEncode(config.toJson()));
    } catch (_) {}
  }

  /// Mengambil harga & konfigurasi paket Pro terbaru dari `wms.daysheet.id`.
  /// Jika offline atau server belum dikonfigurasi, mengembalikan cache terakhir atau fallback aman.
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
    } catch (_) {
      // Gagal diam-diam agar bottom sheet tetap lancar terbuka
    } finally {
      if (shouldClose) httpClient.close();
    }

    return cached ?? ProPricingConfig.fallback();
  }

  /// Meminta sesi checkout Lynk.id melalui backend `wms.daysheet.id`.
  /// Jika endpoint checkout WMS belum aktif, otomatis fallback ke `config.checkoutUrl`
  /// agar pengguna tetap langsung diarahkan ke halaman pembayaran Lynk.id.
  static Future<ProCheckoutResult> createCheckoutSession({
    required String installId,
    required ProPricingConfig config,
    String? email,
    int? amountIdr,
    String? displayName,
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
        message: 'Tidak ada koneksi internet untuk membuka pembayaran.',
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
      final body = <String, dynamic>{
        'install_id': installId.trim(),
        if (cleanEmail != null && cleanEmail.isNotEmpty) 'email': cleanEmail,
        if (amountIdr != null && amountIdr > 0) 'amount_idr': amountIdr,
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
          .timeout(const Duration(seconds: 8));

      if (res.statusCode >= 200 &&
          res.statusCode < 300 &&
          res.bodyBytes.length <= _maxPayloadBytes) {
        final decoded = jsonDecode(utf8.decode(res.bodyBytes));
        if (decoded is Map) {
          final map = Map<String, dynamic>.from(decoded);
          final serverUrl = ProPricingConfig._safeHttps(
            map['checkout_url'] ?? map['checkoutUrl'] ?? map['url'],
          );
          final orderRef =
              (map['order_ref'] ?? map['orderRef'] ?? '').toString().trim();
          final msg = (map['message'] ?? '').toString().trim();
          if (serverUrl != null) {
            return ProCheckoutResult(
              ok: true,
              checkoutUrl: serverUrl,
              orderRef: orderRef.isEmpty ? null : orderRef,
              message: msg.isEmpty ? null : msg,
            );
          }
        }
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

  /// Memverifikasi apakah pembayaran Lynk.id / kode lisensi sudah aktif di `wms.daysheet.id`.
  static Future<ProVerifyResult> verifyLicense({
    required String installId,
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

    final rawInput = emailOrCode?.trim() ?? '';
    final looksLikeEmail = rawInput.contains('@');
    final payload = <String, dynamic>{
      'install_id': installId.trim(),
      if (rawInput.isNotEmpty && looksLikeEmail)
        'email': rawInput.toLowerCase(),
      if (rawInput.isNotEmpty && !looksLikeEmail)
        'license_code': rawInput.toUpperCase(),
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
                email: looksLikeEmail ? rawInput.toLowerCase() : null,
                licenseCode: !looksLikeEmail && rawInput.isNotEmpty
                    ? rawInput.toUpperCase()
                    : null,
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
              : 'Pembayaran belum ditemukan. Pastikan email sama dengan yang dipakai saat bayar di Lynk.id atau masukkan kode lisensi Pro.',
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
