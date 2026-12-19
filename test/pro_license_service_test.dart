import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:simple_financial_planner/services/pro_license_service.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test('ProPricingConfig parses Pay What You Want & Fixed Price payloads', () {
    final pwyw = ProPricingConfig.tryParse({
      'enabled': true,
      'currency': 'IDR',
      'price_idr': 49000,
      'original_price_idr': 99000,
      'is_pay_what_you_want': true,
      'min_price_idr': 1,
      'suggested_price_idr': 35000,
      'promo_badge': 'Bayar Seikhlasnya',
      'promo_note': 'Support fimo sekali bayar seumur hidup.',
      'checkout_url': 'https://lynk.id/daysheet/fimo-pro',
    });

    expect(pwyw.enabled, isTrue);
    expect(pwyw.isPayWhatYouWant, isTrue);
    expect(pwyw.minPriceIdr, 1);
    expect(pwyw.suggestedPriceIdr, 35000);
    expect(pwyw.originalPriceIdr, 99000);
    expect(pwyw.checkoutUrl, 'https://lynk.id/daysheet/fimo-pro');

    final fixed = ProPricingConfig.tryParse({
      'data': {
        'is_pay_what_you_want': false,
        'price_idr': 59000,
        'checkout_url': 'http://insecure.example.com', // harus ditolak
      },
    });
    expect(fixed.isPayWhatYouWant, isFalse);
    expect(fixed.priceIdr, 59000);
    expect(fixed.checkoutUrl, startsWith('https://'));
  });

  test('ProLicenseService.fetchProConfig caches server response for offline use',
      () async {
    final mockClient = MockClient((req) async {
      expect(req.method, 'GET');
      return http.Response(
        jsonEncode({
          'enabled': true,
          'price_idr': 45000,
          'is_pay_what_you_want': true,
          'min_price_idr': 10000,
          'suggested_price_idr': 45000,
          'promo_badge': 'Promo Early Bird',
          'checkout_url': 'https://lynk.id/daysheet/fimo',
        }),
        200,
      );
    });

    final onlineCfg = await ProLicenseService.fetchProConfig(
      client: mockClient,
      forceOnline: true,
    );
    expect(onlineCfg.isFromServer, isTrue);
    expect(onlineCfg.minPriceIdr, 10000);
    expect(onlineCfg.suggestedPriceIdr, 45000);
    expect(onlineCfg.checkoutUrl, 'https://lynk.id/daysheet/fimo');

    // Saat offline, harus mengembalikan config terakhir dari cache lokal
    final offlineCfg = await ProLicenseService.fetchProConfig(
      forceOnline: false,
    );
    expect(offlineCfg.isFromServer, isFalse);
    expect(offlineCfg.minPriceIdr, 10000);
    expect(offlineCfg.checkoutUrl, 'https://lynk.id/daysheet/fimo');
  });

  test('ProLicenseService.createCheckoutSession uses server URL & falls back safely',
      () async {
    final config = ProPricingConfig.tryParse({
      'checkout_url': 'https://lynk.id/daysheet/fimo-pro',
    });

    final okClient = MockClient((req) async {
      final body = jsonDecode(req.body) as Map<String, dynamic>;
      expect(body['install_id'], 'inst-123');
      expect(body['email'], 'buyer@example.com');
      return http.Response(
        jsonEncode({
          'ok': true,
          'checkout_url': 'https://lynk.id/daysheet/fimo-pro?ref=ORD99',
          'order_ref': 'ORD99',
        }),
        200,
      );
    });

    final serverRes = await ProLicenseService.createCheckoutSession(
      installId: 'inst-123',
      config: config,
      email: 'Buyer@Example.com',
      amountIdr: 49000,
      client: okClient,
      forceOnline: true,
    );
    expect(serverRes.ok, isTrue);
    expect(serverRes.usedFallback, isFalse);
    expect(serverRes.orderRef, 'ORD99');
    expect(
      serverRes.checkoutUrl,
      'https://lynk.id/daysheet/fimo-pro?ref=ORD99',
    );

    // Jika server error 500, tetap fallback mulus ke URL produk Lynk.id dengan email
    final failingClient = MockClient((_) async => http.Response('error', 500));
    final fallbackRes = await ProLicenseService.createCheckoutSession(
      installId: 'inst-123',
      config: config,
      email: 'buyer@example.com',
      client: failingClient,
      forceOnline: true,
    );
    expect(fallbackRes.ok, isTrue);
    expect(fallbackRes.usedFallback, isTrue);
    expect(
      fallbackRes.checkoutUrl,
      'https://lynk.id/daysheet/fimo-pro?email=buyer%40example.com',
    );
  });

  test('ProLicenseService parses Lynk Open API QRIS/VA checkout & payment methods',
      () async {
    final config = ProPricingConfig.fallback();

    final methodsClient = MockClient((req) async {
      expect(req.url.queryParameters['amount'], '49000');
      return http.Response(
        jsonEncode({
          'data': {
            'items': [
              {
                'code': 'SP',
                'name': 'QRIS',
                'category': 'Instant Payment',
                'payment_flow': 'qr',
                'fee': 350,
              },
              {
                'code': 'BC',
                'name': 'BCA Virtual Account',
                'category': 'Virtual Account',
                'payment_flow': 'va_number',
                'fee': 4400,
              },
            ],
          },
        }),
        200,
      );
    });
    final methods = await ProLicenseService.fetchPaymentMethods(
      amountIdr: 49000,
      client: methodsClient,
      forceOnline: true,
    );
    expect(methods.length, 2);
    expect(methods.first.code, 'SP');
    expect(methods.first.paymentFlow, 'qr');
    expect(methods.first.fee, 350);

    final qrisClient = MockClient((req) async {
      final body = jsonDecode(req.body) as Map<String, dynamic>;
      expect(body['payment_method'], 'SP');
      expect(body['amount_idr'], 49000);
      return http.Response(
        jsonEncode({
          'ok': true,
          'mode': 'api',
          'order_ref': 'FIMO-ORD-001',
          'order_id': '04688b2e1dc0b15ea3ce239cb9132df5',
          'checkout_url': 'https://lynk.id/checkout/payme?token=abc',
          'qr_string': '00020101021226610014ID.LINKAJA.WWW01189360091100210304',
          'total': 49000,
          'grand_total': 49350,
          'expires_at': '2026-12-20T10:00:00Z',
        }),
        200,
      );
    });
    final qrisRes = await ProLicenseService.createCheckoutSession(
      installId: 'inst-qris',
      config: config,
      email: 'pembeli@daysheet.id',
      amountIdr: 49000,
      paymentMethod: 'SP',
      client: qrisClient,
      forceOnline: true,
    );
    expect(qrisRes.ok, isTrue);
    expect(qrisRes.mode, 'api');
    expect(qrisRes.hasInAppQr, isTrue);
    expect(qrisRes.orderId, '04688b2e1dc0b15ea3ce239cb9132df5');
    expect(qrisRes.grandTotal, 49350);
  });

  test('ProLicenseService.verifyLicense handles active Pro, not-found, and offline',
      () async {
    final activeClient = MockClient((req) async {
      final body = jsonDecode(req.body) as Map<String, dynamic>;
      expect(body['install_id'], 'inst-abc');
      expect(body['license_code'], 'FIMO-2026-PRO1');
      return http.Response(
        jsonEncode({
          'active': true,
          'plan': 'pro',
          'license_code': 'FIMO-2026-PRO1',
          'email': 'tio@daysheet.id',
          'paid_amount': 50000,
          'activated_at': '2026-12-19T08:00:00Z',
          'message': 'Lisensi fimo Pro aktif seumur hidup!',
        }),
        200,
      );
    });

    final ok = await ProLicenseService.verifyLicense(
      installId: 'inst-abc',
      emailOrCode: 'fimo-2026-pro1',
      client: activeClient,
      forceOnline: true,
    );
    expect(ok.active, isTrue);
    expect(ok.license?.licenseCode, 'FIMO-2026-PRO1');
    expect(ok.license?.email, 'tio@daysheet.id');
    expect(ok.license?.paidAmount, 50000);

    // Simpan & baca ulang lokal agar tetap aktif offline
    await ProLicenseService.saveLocalLicense(ok.license);
    final loaded = await ProLicenseService.loadLocalLicense();
    expect(loaded?.licenseCode, 'FIMO-2026-PRO1');
    expect(loaded?.email, 'tio@daysheet.id');

    // Kasus belum ditemukan
    final notFoundClient = MockClient((req) async {
      final body = jsonDecode(req.body) as Map<String, dynamic>;
      expect(body['email'], 'belumbayar@example.com');
      return http.Response(
        jsonEncode({
          'active': false,
          'plan': 'free',
          'message': 'Pembayaran belum ditemukan.',
        }),
        200,
      );
    });
    final pending = await ProLicenseService.verifyLicense(
      installId: 'inst-abc',
      emailOrCode: 'belumbayar@example.com',
      client: notFoundClient,
      forceOnline: true,
    );
    expect(pending.active, isFalse);
    expect(pending.isNetworkError, isFalse);

    // Kasus offline
    final offline = await ProLicenseService.verifyLicense(
      installId: 'inst-abc',
      emailOrCode: 'tio@daysheet.id',
      forceOnline: false,
    );
    expect(offline.active, isFalse);
    expect(offline.isNetworkError, isTrue);
  });
}
