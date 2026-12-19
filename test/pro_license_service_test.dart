import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:simple_financial_planner/services/device_tracker_service.dart';
import 'package:simple_financial_planner/services/pro_license_service.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test('ProPricingConfig handles all 4 Price / Discount / Flash Sale states',
      () {
    final now = DateTime(2026, 12, 19, 17, 0);

    // 1. Flash Sale OFF + ada Discounted Price -> bayar 99.500 + coret 125.000 (Hemat 20%)
    final discountOff = ProPricingConfig.tryParse({
      'enabled': true,
      'currency': 'IDR',
      'price_idr': 125000,
      'discounted_price_idr': 99500,
      'flash_sale_enabled': false,
    });
    expect(discountOff.effectivePriceAt(now), 99500);
    expect(discountOff.strikeThroughPriceAt(now), 125000);
    expect(discountOff.discountPercentAt(now), 20);
    expect(discountOff.isFlashSaleRunningAt(now), isFalse);

    // 2. Flash Sale ON & sedang berjalan -> bayar 99.500 + coret 125.000 + countdown aktif
    final flashActive = ProPricingConfig.tryParse({
      'price_idr': 125000,
      'discounted_price_idr': 99500,
      'flash_sale_enabled': true,
      'flash_sale_start_at': '2026-12-19T16:00:00',
      'flash_sale_end_at': '2026-12-19T19:00:00',
      'flash_sale_label': 'Flash Sale End:',
    });
    expect(flashActive.isFlashSaleRunningAt(now), isTrue);
    expect(flashActive.effectivePriceAt(now), 99500);
    expect(flashActive.strikeThroughPriceAt(now), 125000);
    expect(flashActive.discountPercentAt(now), 20);
    expect(flashActive.flashSaleRemainingAt(now), const Duration(hours: 2));

    // 3. Flash Sale ON & sudah habis -> balik ke harga asli 125.000, TANPA harga coret & countdown
    final afterEnd = DateTime(2026, 12, 19, 19, 5);
    expect(flashActive.isFlashSaleRunningAt(afterEnd), isFalse);
    expect(flashActive.effectivePriceAt(afterEnd), 125000);
    expect(flashActive.strikeThroughPriceAt(afterEnd), isNull);
    expect(flashActive.discountPercentAt(afterEnd), isNull);
    expect(flashActive.flashSaleRemainingAt(afterEnd), isNull);

    // 4. Flash Sale dimatikan (OFF) setelah habis -> harga diskon & coret aktif lagi!
    final turnedOffAgain = ProPricingConfig.tryParse({
      'price_idr': 125000,
      'discounted_price_idr': 99500,
      'flash_sale_enabled': false,
      'flash_sale_start_at': '2026-12-19T16:00:00',
      'flash_sale_end_at': '2026-12-19T19:00:00',
    });
    expect(turnedOffAgain.effectivePriceAt(afterEnd), 99500);
    expect(turnedOffAgain.strikeThroughPriceAt(afterEnd), 125000);
    expect(turnedOffAgain.isFlashSaleRunningAt(afterEnd), isFalse);

    // 5. Tanpa discounted price -> harga asli tanpa coret
    final noDiscount = ProPricingConfig.tryParse({
      'price_idr': 125000,
      'discounted_price_idr': null,
      'checkout_url': 'http://insecure.example.com', // harus ditolak
    });
    expect(noDiscount.effectivePriceAt(now), 125000);
    expect(noDiscount.strikeThroughPriceAt(now), isNull);
    expect(noDiscount.checkoutUrl, startsWith('https://'));
  });

  test('ProLicenseService.fetchProConfig caches server response for offline use',
      () async {
    final mockClient = MockClient((req) async {
      expect(req.method, 'GET');
      return http.Response(
        jsonEncode({
          'enabled': true,
          'price_idr': 125000,
          'discounted_price_idr': 99500,
          'flash_sale_enabled': false,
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
    expect(onlineCfg.priceIdr, 125000);
    expect(onlineCfg.discountedPriceIdr, 99500);
    expect(onlineCfg.checkoutUrl, 'https://lynk.id/daysheet/fimo');

    final offlineCfg = await ProLicenseService.fetchProConfig(
      forceOnline: false,
    );
    expect(offlineCfg.isFromServer, isFalse);
    expect(offlineCfg.priceIdr, 125000);
    expect(offlineCfg.discountedPriceIdr, 99500);
  });

  test('ProLicenseService parses Lynk Open API QRIS/VA checkout & prioritizes QRIS',
      () async {
    final config = ProPricingConfig.fallback();

    final methodsClient = MockClient((req) async {
      expect(req.url.queryParameters['amount'], '99000');
      return http.Response(
        jsonEncode({
          'data': {
            'items': [
              {
                'code': 'SA',
                'name': 'ShopeePay',
                'category': 'Instant Payment',
                'payment_flow': 'redirect',
                'fee': 818,
              },
              {
                'code': 'SQ',
                'name': 'QRIS',
                'category': 'Instant Payment',
                'payment_flow': 'qr',
                'fee': 343,
              },
              {
                'code': 'VC',
                'name': 'Credit card',
                'category': 'Card',
                'payment_flow': 'redirect',
                'fee': 3921,
              },
            ],
          },
        }),
        200,
      );
    });
    final methods = await ProLicenseService.fetchPaymentMethods(
      amountIdr: 99000,
      client: methodsClient,
      forceOnline: true,
    );
    // QRIS otomatis di urutan pertama, VC (kartu kredit) disaring keluar
    expect(methods.length, 2);
    expect(methods.first.code, 'SQ');
    expect(methods.first.paymentFlow, 'qr');

    final qrisClient = MockClient((req) async {
      final body = jsonDecode(req.body) as Map<String, dynamic>;
      expect(body['payment_method'], 'SQ');
      expect(body['amount_idr'], 99500);
      return http.Response(
        jsonEncode({
          'ok': true,
          'mode': 'api',
          'order_ref': 'FIMO-ORD-001',
          'order_id': '04688b2e1dc0b15ea3ce239cb9132df5',
          'checkout_url': 'https://lynk.id/checkout/payme?token=abc',
          'qr_string': '00020101021226610014ID.LINKAJA.WWW01189360091100210304',
          'total': 99500,
          'grand_total': 99843,
          'expires_at': '2026-12-20T10:00:00Z',
        }),
        200,
      );
    });
    final qrisRes = await ProLicenseService.createCheckoutSession(
      installId: 'inst-qris',
      config: config,
      email: 'pembeli@daysheet.id',
      amountIdr: 99500,
      paymentMethod: 'SQ',
      client: qrisClient,
      forceOnline: true,
    );
    expect(qrisRes.ok, isTrue);
    expect(qrisRes.mode, 'api');
    expect(qrisRes.hasInAppQr, isTrue);
    expect(qrisRes.orderId, '04688b2e1dc0b15ea3ce239cb9132df5');
    expect(qrisRes.grandTotal, 99843);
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
          'paid_amount': 99500,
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
    expect(ok.license?.paidAmount, 99500);

    await ProLicenseService.saveLocalLicense(ok.license);
    final loaded = await ProLicenseService.loadLocalLicense();
    expect(loaded?.licenseCode, 'FIMO-2026-PRO1');

    final offline = await ProLicenseService.verifyLicense(
      installId: 'inst-abc',
      emailOrCode: 'tio@daysheet.id',
      forceOnline: false,
    );
    expect(offline.active, isFalse);
    expect(offline.isNetworkError, isTrue);
  });

  test('DeviceTrackerService.syncDeviceIfOnline posts to WMS & re-syncs when upgrading Free -> Pro',
      () async {
    final sentPayloads = <Map<String, dynamic>>[];
    final mockClient = MockClient((req) async {
      expect(req.method, 'POST');
      expect(req.url.path, '/api/public/fimo/device-sync');
      sentPayloads.add(jsonDecode(req.body) as Map<String, dynamic>);
      return http.Response(jsonEncode({'ok': true}), 200);
    });

    // 1. Sync pertama (Free) -> terkirim ke WMS
    final first = await DeviceTrackerService.syncDeviceIfOnline(
      client: mockClient,
      forceOnline: true,
      appVersionOverride: '1.1.0',
      buildNumberOverride: '5037',
      planTierOverride: 'free',
    );
    expect(first, isTrue);
    expect(sentPayloads.length, 1);
    expect(sentPayloads.first['sub_version'], '0008');
    expect(sentPayloads.first['plan_tier'], 'free');
    expect((sentPayloads.first['install_id'] as String).isNotEmpty, isTrue);

    // 2. Dipanggil ulang dalam <24 jam dengan versi & plan sama -> skip (hemat bandwidth)
    final skipped = await DeviceTrackerService.syncDeviceIfOnline(
      client: mockClient,
      forceOnline: true,
      appVersionOverride: '1.1.0',
      buildNumberOverride: '5037',
      planTierOverride: 'free',
    );
    expect(skipped, isFalse);
    expect(sentPayloads.length, 1);

    // 3. Begitu naik ke Pro -> otomatis langsung kirim ulang ke WMS!
    final upgraded = await DeviceTrackerService.syncDeviceIfOnline(
      client: mockClient,
      forceOnline: true,
      appVersionOverride: '1.1.0',
      buildNumberOverride: '5037',
      planTierOverride: 'pro',
    );
    expect(upgraded, isTrue);
    expect(sentPayloads.length, 2);
    expect(sentPayloads.last['plan_tier'], 'pro');
  });

  test('ProLicenseService.buildLicenseBackupText formats readable backup for Kode Lisensi folder',
      () {
    final text = ProLicenseService.buildLicenseBackupText(
      ProLicenseRecord(
        licenseCode: 'FIMO-FREE-2026',
        email: 'user@daysheet.id',
        activatedAt: DateTime(2026, 12, 19),
      ),
    );
    expect(text, contains('FIMO-FREE-2026'));
    expect(text, contains('PRO AKTIF'));
    expect(text, contains('Sudah Pernah Beli / Punya Kode Lisensi?'));
  });

  test('ProLicenseService.revalidateStoredProLicenseIfOnline skips offline & downgrades on explicit revoke',
      () async {
    final stored = ProLicenseRecord(
      licenseCode: 'FIMO-TEST-REVK',
      email: 'user@daysheet.id',
      activatedAt: DateTime(2026, 12, 19),
    );

    // 1. Offline -> skipped (tetap Pro, aman offline-first)
    final offline = await ProLicenseService.revalidateStoredProLicenseIfOnline(
      installId: 'stable-dev-1',
      storedLicense: stored,
      forceOnline: false,
    );
    expect(offline.outcome, ProRevalidationOutcome.skipped);

    // 2. Server 500 -> skipped (jangan turunkan user karena error server sementara)
    final errClient = MockClient((_) async => http.Response('err', 500));
    final serverErr = await ProLicenseService.revalidateStoredProLicenseIfOnline(
      installId: 'stable-dev-1',
      storedLicense: stored,
      client: errClient,
      forceOnline: true,
    );
    expect(serverErr.outcome, ProRevalidationOutcome.skipped);

    // 3. Server 200 active=true -> stillPro
    final activeClient = MockClient((_) async => http.Response(
          jsonEncode({
            'active': true,
            'plan': 'pro',
            'license_code': 'FIMO-TEST-REVK',
          }),
          200,
        ));
    final stillPro = await ProLicenseService.revalidateStoredProLicenseIfOnline(
      installId: 'stable-dev-1',
      storedLicense: stored,
      client: activeClient,
      forceOnline: true,
    );
    expect(stillPro.outcome, ProRevalidationOutcome.stillPro);

    // 4. Server 200 active=false (admin klik Revoke) -> revoked (otomatis turun ke Free)
    final revokedClient = MockClient((_) async => http.Response(
          jsonEncode({
            'active': false,
            'plan': 'free',
            'message': 'Kode lisensi tidak ditemukan atau tidak aktif.',
          }),
          200,
        ));
    final revoked = await ProLicenseService.revalidateStoredProLicenseIfOnline(
      installId: 'stable-dev-1',
      storedLicense: stored,
      client: revokedClient,
      forceOnline: true,
    );
    expect(revoked.outcome, ProRevalidationOutcome.revoked);
  });
}
