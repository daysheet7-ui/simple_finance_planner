import 'dart:async';
import 'dart:typed_data';

import 'package:drift/native.dart';
import 'package:flutter/foundation.dart'
    show debugDefaultTargetPlatformOverride;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img_pkg;
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:simple_financial_planner/app.dart';
import 'package:simple_financial_planner/core/config/app_config.dart';
import 'package:simple_financial_planner/core/config/app_plan.dart';
import 'package:simple_financial_planner/core/l10n/app_strings.dart';
import 'package:simple_financial_planner/core/theme/app_theme.dart';
import 'package:simple_financial_planner/core/utils/formatters.dart';
import 'package:simple_financial_planner/core/widgets/fimo_app_tour.dart';
import 'package:simple_financial_planner/core/widgets/fimo_dropdown_field.dart';
import 'package:simple_financial_planner/core/widgets/fimo_logo_loader.dart';
import 'package:simple_financial_planner/core/widgets/fimo_motion_widgets.dart';
import 'package:simple_financial_planner/core/widgets/fimo_splash_overlay.dart';
import 'package:simple_financial_planner/core/widgets/modern_bottom_nav_bar.dart';
import 'package:simple_financial_planner/core/widgets/payment_bank_card.dart';
import 'package:simple_financial_planner/core/widgets/profile_photo_cropper_dialog.dart';
import 'package:simple_financial_planner/core/widgets/sliding_pill_control.dart';
import 'package:simple_financial_planner/core/widgets/stacked_bank_card_deck.dart';
import 'package:simple_financial_planner/services/privacy_shield_guard.dart';
import 'package:simple_financial_planner/services/reset_undo_service.dart';
import 'package:simple_financial_planner/data/database/app_database.dart';
import 'package:simple_financial_planner/data/models/finance_models.dart';
import 'package:simple_financial_planner/data/repositories/finance_repository.dart';
import 'package:simple_financial_planner/features/ads/ads_notifications_screen.dart';
import 'package:simple_financial_planner/features/ads/promo_banner_carousel.dart';
import 'package:simple_financial_planner/features/dashboard/widgets/category_bar_chart.dart';
import 'package:simple_financial_planner/features/dashboard/widgets/planned_actual_bar_chart.dart';
import 'package:simple_financial_planner/features/onboarding/onboarding_screen.dart';
import 'package:simple_financial_planner/features/statement/bank_statement_screen.dart';
import 'package:simple_financial_planner/features/transactions/transaction_form_sheet.dart';
import 'package:simple_financial_planner/features/transactions/wallet_transfer_sheet.dart';
import 'package:simple_financial_planner/providers/ads_providers.dart';
import 'package:simple_financial_planner/providers/app_providers.dart';
import 'package:simple_financial_planner/services/ads_service.dart';
import 'package:simple_financial_planner/services/export_service.dart';
import 'package:simple_financial_planner/services/pro_license_service.dart';

void main() {
  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await initializeDateFormatting('id_ID', null);
    await initializeDateFormatting('en_US', null);
  });

  testWidgets(
      'Phone layout (360x800) renders blue theme, Telegram capsule bar, Dompet eye toggle, Budget clean state & Livin avatars without overflow',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final testDb = AppDatabase.forTesting(NativeDatabase.memory());
    addTearDown(() => testDb.close());

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          databaseProvider.overrideWithValue(testDb),
          updateCheckProvider.overrideWith((ref) async => null),
          promoAdsProvider.overrideWith(
            (ref) async => const AdsFeedResult(isOnline: false, items: []),
          ),
          onboardingCompletedProvider.overrideWith(
            (ref) => OnboardingCompletedNotifier(initialCompleted: true),
          ),
        ],
        child: const SimpleFinancialPlannerApp(),
      ),
    );
    await tester.pumpAndSettle();

    // Cek elemen utama Beranda (Dompet, tombol mata Saldo, Atur, Lihat semua dompet tanpa angka jumlah)
    expect(find.text('Dompet'), findsOneWidget);
    expect(find.text('Saldo'), findsOneWidget);
    expect(find.text('Atur'), findsOneWidget);
    expect(find.text('Lihat semua dompet'), findsOneWidget);
    expect(find.textContaining('Lihat semua dompet ('), findsNothing);
    expect(find.text('Menu Cepat'), findsOneWidget);
    expect(find.text('Tabung Lebih Cerdas'), findsNothing);
    expect(find.byType(StackedBankCardDeck), findsOneWidget);
    expect(find.byType(ModernBottomNavBar), findsOneWidget);
    expect(find.byType(BackdropFilter), findsNothing);

    // Test toggle tombol mata Saldo di sebelah Atur
    await tester.tap(find.text('Saldo'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Saldo'));
    await tester.pumpAndSettle();

    // Test swipe vertikal ke atas pada StackedBankCardDeck
    final deckRect = tester.getRect(find.byType(StackedBankCardDeck));
    await tester.dragFrom(
      Offset(deckRect.center.dx, deckRect.bottom - 30),
      const Offset(0, -110),
    );
    await tester.pumpAndSettle();

    // Scroll turun untuk verifikasi Informasi Tabungan tampil DI ATAS Chart Planned vs Actual
    await tester.dragFrom(const Offset(180, 620), const Offset(0, -520));
    await tester.pumpAndSettle();
    await tester.dragFrom(const Offset(180, 620), const Offset(0, -480));
    await tester.pumpAndSettle();
    expect(find.text('Informasi Tabungan'), findsOneWidget);
    expect(find.byType(PlannedActualBarChart), findsOneWidget);
    expect(find.text('Kebutuhan, Keinginan & Tabungan'), findsOneWidget);
    expect(find.text('Rencana'), findsOneWidget);
    expect(find.text('Realisasi'), findsOneWidget);
    final savingsRect = tester.getRect(find.text('Informasi Tabungan'));
    final chartRect = tester.getRect(find.byType(PlannedActualBarChart));
    expect(savingsRect.top, lessThan(chartRect.top));

    // Scroll kembali ke paling atas
    await tester.dragFrom(const Offset(180, 200), const Offset(0, 600));
    await tester.pumpAndSettle();
    await tester.dragFrom(const Offset(180, 200), const Offset(0, 600));
    await tester.pumpAndSettle();

    // Buka Tabungan dari Menu Cepat lalu kembali
    await tester.tap(find.text('Tabungan').last);
    await tester.pumpAndSettle();
    expect(find.text('Tabungan & Target'), findsOneWidget);
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();

    // Buka layar "Atur Dompet Keuangan di Beranda" lalu kembali
    await tester.tap(find.text('Atur'));
    await tester.pumpAndSettle();
    expect(find.text('Atur Dompet Keuangan di Beranda'), findsOneWidget);
    expect(find.text('Tampilkan Saldo'), findsOneWidget);
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();

    // Pastikan toolbar kapsul bawah hanya memiliki 4 menu (tanpa Pindai Struk)
    expect(find.text('Pindai Struk'), findsNothing);
    expect(
      tester.widget<ModernBottomNavBar>(find.byType(ModernBottomNavBar)).items.length,
      4,
    );

    // Tab Anggaran: Total Nilai Penghasilan, Sisa Alokasi di samping Total Dialokasikan, Kebutuhan & Keinginan kosong
    await tester.tap(find.descendant(
      of: find.byType(ModernBottomNavBar),
      matching: find.text('Anggaran'),
    ));
    await tester.pumpAndSettle();
    expect(find.text('Total Nilai Penghasilan'), findsOneWidget);
    expect(find.text('Total Dialokasikan'), findsOneWidget);
    expect(find.text('Sisa Alokasi'), findsOneWidget);
    expect(find.text('Atur Budget'), findsNothing);
    expect(find.text('Total Terpakai'), findsNothing);
    expect(find.text('Sisa Plafon'), findsNothing);
    await tester.dragFrom(const Offset(180, 550), const Offset(0, -350));
    await tester.pumpAndSettle();
    expect(find.text('Tambah'), findsAtLeastNWidgets(1));

    // Tab Profil (Pengaturan): cek label bahasa Indonesia penuh & 3 avatar cepat ala Livin'
    await tester.tap(find.descendant(
      of: find.byType(ModernBottomNavBar),
      matching: find.text('Profil'),
    ));
    await tester.pumpAndSettle();
    expect(find.text('Kelola Dompet Keuangan'), findsOneWidget);
    expect(
      find.text('Atur kartu atau rekening aktif serta input saldo awal'),
      findsOneWidget,
    );
    expect(find.text('Atur sub kategori pemasukan'), findsOneWidget);
    expect(find.text('Laporan Rekening Koran'), findsOneWidget);
    expect(find.text('Rekening Koran'), findsOneWidget);
    expect(find.text('Rekening Koran (Luring)'), findsNothing);
    expect(
      find.text('Unduh Laporan Bank/ATM dalam bentuk PDF/Excel'),
      findsOneWidget,
    );

    // Buka Edit Profil lewat lingkaran avatar berikon pensil (tanpa tombol Ubah Foto)
    await tester.tap(find.byKey(const Key('profile_avatar_edit_btn')));
    await tester.pumpAndSettle();
    expect(find.text('Pilihan Cepat Avatar'), findsOneWidget);
    expect(find.text('Kasual'), findsOneWidget);
    expect(find.text('Elegan'), findsOneWidget);
    expect(find.text('Smart'), findsOneWidget);
    await tester.tap(find.text('Smart'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Simpan Profil'));
    await tester.pumpAndSettle();

    // Tab Aktivitas & kembali ke Beranda
    await tester.tap(find.descendant(
      of: find.byType(ModernBottomNavBar),
      matching: find.text('Aktivitas'),
    ));
    await tester.pumpAndSettle();

    // Verifikasi posisi FAB (+) di tab Aktivitas: tepat di atas kapsul toolbar (14px), tidak terlalu tinggi & tidak overlap
    final navRect = tester.getRect(find.byType(ModernBottomNavBar));
    final fabIconFinder = find.byWidgetPredicate(
      (w) => w is Icon && w.icon == Icons.add_rounded && w.size == 27,
    );
    final fabCircleFinder = find.ancestor(
      of: fabIconFinder,
      matching: find.byType(InkWell),
    ).first;
    final fabCircleRect = tester.getRect(fabCircleFinder);
    final fabCircleGap = navRect.top - fabCircleRect.bottom;
    expect(fabCircleGap, greaterThanOrEqualTo(10.0));
    expect(fabCircleGap, lessThanOrEqualTo(20.0));

    await tester.tap(find.descendant(
      of: find.byType(ModernBottomNavBar),
      matching: find.text('Beranda'),
    ));
    await tester.pumpAndSettle();
    expect(find.text('Dompet'), findsOneWidget);

    // Scroll Beranda ke paling bawah & cek jarak Copyright ke kapsul toolbar rapi tanpa space kosong berlebih
    final dashList = find.byType(ListView).first;
    final dashScrollable = tester.state<ScrollableState>(
      find.descendant(of: dashList, matching: find.byType(Scrollable)).first,
    );
    dashScrollable.position.jumpTo(dashScrollable.position.maxScrollExtent);
    await tester.pumpAndSettle();
    final copyrightRect = tester.getRect(find.textContaining('Copyright'));
    final copyrightGap = navRect.top - copyrightRect.bottom;
    expect(copyrightGap, greaterThanOrEqualTo(10.0));
    expect(copyrightGap, lessThanOrEqualTo(32.0));
  });

  testWidgets('Tablet layout (900x800) uses NavigationRail without overflow',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(900, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final testDb = AppDatabase.forTesting(NativeDatabase.memory());
    addTearDown(() => testDb.close());

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          databaseProvider.overrideWithValue(testDb),
          updateCheckProvider.overrideWith((ref) async => null),
          promoAdsProvider.overrideWith(
            (ref) async => const AdsFeedResult(isOnline: false, items: []),
          ),
          onboardingCompletedProvider.overrideWith(
            (ref) => OnboardingCompletedNotifier(initialCompleted: true),
          ),
        ],
        child: const SimpleFinancialPlannerApp(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(NavigationRail), findsOneWidget);
  });

  testWidgets(
      'Compact low-end phone (320x568, 1.4x system text scale, Low-End Mode) renders all tabs without overflow',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1.0;
    tester.platformDispatcher.textScaleFactorTestValue = 1.4;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

    final testDb = AppDatabase.forTesting(NativeDatabase.memory());
    addTearDown(() => testDb.close());

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          databaseProvider.overrideWithValue(testDb),
          updateCheckProvider.overrideWith((ref) async => null),
          promoAdsProvider.overrideWith(
            (ref) async => const AdsFeedResult(isOnline: false, items: []),
          ),
          effectiveLowEndModeProvider.overrideWithValue(true),
          onboardingCompletedProvider.overrideWith(
            (ref) => OnboardingCompletedNotifier(initialCompleted: true),
          ),
        ],
        child: const SimpleFinancialPlannerApp(),
      ),
    );
    await tester.pumpAndSettle();

    // Pastikan tidak ada BackdropFilter GPU blur berat di kapsul bar
    expect(find.byType(BackdropFilter), findsNothing);

    // Kunjungi seluruh 4 tab di layar sempit 320px tanpa satu pun RenderFlex overflow
    for (final label in ['Aktivitas', 'Anggaran', 'Profil', 'Beranda']) {
      await tester.tap(find.descendant(
        of: find.byType(ModernBottomNavBar),
        matching: find.text(label),
      ));
      await tester.pumpAndSettle();
    }
  });

  testWidgets(
      'Tapping item in Beranda Aktivitas Terbaru opens Detail Sheet with Ubah Data & Hapus actions',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final testDb = AppDatabase.forTesting(NativeDatabase.memory());
    addTearDown(() => testDb.close());
    final repo = FinanceRepository(testDb);
    final methods = await repo.getPaymentMethods();
    final incomeCats = await repo.getCategories(type: 'income');
    final expenseCats = await repo.getCategories(type: 'expense');
    final today = DateTime.now();

    await repo.addTransaction(
      type: 'income',
      date: today,
      description: 'Bonus Proyek UI',
      categoryId: incomeCats.first.id,
      amount: 1000000,
      paymentMethodId: methods.first.id,
    );
    await repo.addTransaction(
      type: 'expense',
      date: today,
      description: 'Belanja Bahan Masakan Mingguan',
      categoryId: expenseCats.first.id,
      amount: 90000,
      paymentMethodId: methods.first.id,
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          databaseProvider.overrideWithValue(testDb),
          updateCheckProvider.overrideWith((ref) async => null),
          promoAdsProvider.overrideWith(
            (ref) async => const AdsFeedResult(isOnline: false, items: []),
          ),
          onboardingCompletedProvider.overrideWith(
            (ref) => OnboardingCompletedNotifier(initialCompleted: true),
          ),
        ],
        child: const SimpleFinancialPlannerApp(),
      ),
    );
    await tester.pumpAndSettle();

    // Scroll Beranda ke paling bawah agar Aktivitas Terbaru tampil
    final dashList = find.byType(ListView).first;
    final dashScrollable = tester.state<ScrollableState>(
      find.descendant(of: dashList, matching: find.byType(Scrollable)).first,
    );
    dashScrollable.position.jumpTo(dashScrollable.position.maxScrollExtent);
    await tester.pumpAndSettle();

    expect(find.text('Belanja Bahan Masakan Mingguan'), findsOneWidget);

    // Klik item aktivitas -> buka Detail Transaksi
    await tester.tap(find.text('Belanja Bahan Masakan Mingguan'));
    await tester.pumpAndSettle();
    expect(find.text('Detail Transaksi'), findsOneWidget);
    expect(find.text('Ubah Data'), findsOneWidget);
    expect(find.text('Hapus'), findsOneWidget);

    // Uji tombol Ubah Data membuka form edit
    await tester.tap(find.text('Ubah Data'));
    await tester.pumpAndSettle();
    expect(find.text('Ubah Transaksi'), findsOneWidget);
    await tester.tap(find.byIcon(Icons.close_rounded).first);
    await tester.pumpAndSettle();

    // Klik lagi lalu hapus lewat Detail Transaksi
    await tester.tap(find.text('Belanja Bahan Masakan Mingguan'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Hapus'));
    await tester.pumpAndSettle();
    expect(find.text('Hapus Transaksi?'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Hapus'));
    await tester.pumpAndSettle();

    expect(find.text('Belanja Bahan Masakan Mingguan'), findsNothing);
  });

  testWidgets(
      'Toolbar slider only switches page on finger release and cancels on upward recent-apps swipe',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final testDb = AppDatabase.forTesting(NativeDatabase.memory());
    addTearDown(() => testDb.close());

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          databaseProvider.overrideWithValue(testDb),
          updateCheckProvider.overrideWith((ref) async => null),
          promoAdsProvider.overrideWith(
            (ref) async => const AdsFeedResult(isOnline: false, items: []),
          ),
          onboardingCompletedProvider.overrideWith(
            (ref) => OnboardingCompletedNotifier(initialCompleted: true),
          ),
        ],
        child: const SimpleFinancialPlannerApp(),
      ),
    );
    await tester.pumpAndSettle();

    final navRect = tester.getRect(find.byType(ModernBottomNavBar));
    final capsuleCenterY = navRect.top + 29.0;

    // 1. Geser horizontal dari Beranda (tab 0) ke Anggaran (tab 2 dari 4 -> x ~220px):
    // saat jari masih menempel, halaman BELUM berubah!
    final gesture = await tester.startGesture(Offset(55, capsuleCenterY));
    await gesture.moveTo(Offset(135, capsuleCenterY));
    await tester.pump(const Duration(milliseconds: 80));
    await gesture.moveTo(Offset(220, capsuleCenterY));
    await tester.pump(const Duration(milliseconds: 80));
    // Halaman masih di Beranda (Total Nilai Penghasilan dari Anggaran belum muncul)
    expect(find.text('Total Nilai Penghasilan'), findsNothing);
    expect(find.text('Dompet'), findsOneWidget);

    // Angkat jari di posisi Anggaran -> BARU pindah ke halaman Anggaran!
    await gesture.up();
    await tester.pumpAndSettle();
    expect(find.text('Total Nilai Penghasilan'), findsOneWidget);

    // 2. Geser horizontal lalu tarik ke atas (simulasi swipe Recent Apps) -> BATAL, tetap di Anggaran!
    final abortGesture = await tester.startGesture(Offset(220, capsuleCenterY));
    await abortGesture.moveTo(Offset(115, capsuleCenterY));
    await tester.pump(const Duration(milliseconds: 60));
    await abortGesture.moveTo(Offset(115, capsuleCenterY - 60));
    await tester.pump(const Duration(milliseconds: 60));
    await abortGesture.up();
    await tester.pumpAndSettle();
    expect(find.text('Total Nilai Penghasilan'), findsOneWidget);
  });

  testWidgets(
      'Theme switcher shows only Terang & Gelap and refreshes all tabs immediately on switch',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final testDb = AppDatabase.forTesting(NativeDatabase.memory());
    addTearDown(() => testDb.close());

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          databaseProvider.overrideWithValue(testDb),
          updateCheckProvider.overrideWith((ref) async => null),
          promoAdsProvider.overrideWith(
            (ref) async => const AdsFeedResult(isOnline: false, items: []),
          ),
          onboardingCompletedProvider.overrideWith(
            (ref) => OnboardingCompletedNotifier(initialCompleted: true),
          ),
        ],
        child: const SimpleFinancialPlannerApp(),
      ),
    );
    await tester.pumpAndSettle();

    // Awal Terang (Light)
    expect(
      Theme.of(tester.element(find.text('Dompet'))).brightness,
      Brightness.light,
    );

    // Buka tab Profil & gulir ke bagian Tema Aplikasi
    await tester.tap(find.descendant(
      of: find.byType(ModernBottomNavBar),
      matching: find.text('Profil'),
    ));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Gelap'),
      300,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.pumpAndSettle();

    // Pastikan hanya ada 2 pilihan: Terang & Gelap (tanpa Sistem)
    expect(find.text('Sistem'), findsNothing);
    expect(find.text('Terang'), findsOneWidget);
    expect(find.text('Gelap'), findsOneWidget);

    // Pindah ke mode Gelap -> harus langsung berubah di Profil DAN di Beranda tanpa refresh
    await tester.tap(find.text('Gelap'));
    await tester.pumpAndSettle();
    expect(
      Theme.of(tester.element(find.text('Tema Aplikasi'))).brightness,
      Brightness.dark,
    );

    // Kembali ke Beranda -> harus langsung mode Gelap tanpa ada widget nyangkut
    await tester.tap(find.descendant(
      of: find.byType(ModernBottomNavBar),
      matching: find.text('Beranda'),
    ));
    await tester.pumpAndSettle();
    expect(
      Theme.of(tester.element(find.text('Dompet'))).brightness,
      Brightness.dark,
    );
    expect(
      Theme.of(tester.element(find.text('Menu Cepat'))).brightness,
      Brightness.dark,
    );
  });

  testWidgets(
      'E-Wallet templates follow wallet name & PaymentBankCard supports custom topLabel and badgeLabel for all cards',
      (WidgetTester tester) async {
    expect(CardStyleCatalog.byId('ovo_plum').badgeLabel, 'OVO');
    expect(CardStyleCatalog.byId('dana_azure').badgeLabel, 'DANA');
    expect(CardStyleCatalog.byId('gopay_sky').badgeLabel, 'GOPAY');

    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: Column(
            children: [
              PaymentBankCard(
                name: 'OVO Utama',
                cardStyleId: 'ovo_plum',
                cardType: 'E-Wallet',
                realBalance: 250000,
                savingAllocated: 0,
              ),
              SizedBox(height: 12),
              PaymentBankCard(
                name: 'Mandiri Custom',
                cardStyleId: 'mandiri_navy',
                cardType: 'Debit',
                topLabel: 'MANDIRI',
                badgeLabel: 'VISA',
                realBalance: 1500000,
                savingAllocated: 0,
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('OVO'), findsOneWidget);
    expect(find.text('E-WALLET'), findsNothing);
    expect(find.text('MANDIRI'), findsOneWidget);
    expect(find.text('VISA'), findsOneWidget);

    // Uji persistensi kolom custom label & customDesignName pada SQLite
    final testDb = AppDatabase.forTesting(NativeDatabase.memory());
    addTearDown(() => testDb.close());
    final repo = FinanceRepository(testDb);
    final newId = await repo.createPaymentMethod(
      name: 'DANA Harian',
      initialBalance: 100000,
      initialBalanceDate: DateTime(2026, 12, 17),
      cardStyle: 'custom',
      cardType: 'E-Wallet',
      cardTopLabel: 'DANA PRIBADI',
      cardBadgeLabel: 'QRIS',
      customDesignName: 'Desain Anime',
    );
    final saved = (await repo.getPaymentMethods())
        .firstWhere((pm) => pm.id == newId);
    expect(saved.cardTopLabel, 'DANA PRIBADI');
    expect(saved.cardBadgeLabel, 'QRIS');
    expect(saved.customDesignName, 'Desain Anime');
  });

  testWidgets(
      'FimoSplashOverlay renders optimized splash portrait and FimoLogoLoader pulses cleanly',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final testDb = AppDatabase.forTesting(NativeDatabase.memory());
    addTearDown(() => testDb.close());

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          databaseProvider.overrideWithValue(testDb),
          updateCheckProvider.overrideWith((ref) async => null),
          promoAdsProvider.overrideWith(
            (ref) async => const AdsFeedResult(isOnline: false, items: []),
          ),
          onboardingCompletedProvider.overrideWith(
            (ref) => OnboardingCompletedNotifier(initialCompleted: true),
          ),
        ],
        child: const SimpleFinancialPlannerApp(showSplash: true),
      ),
    );

    await tester.pump(const Duration(milliseconds: 200));
    expect(find.byType(FimoSplashOverlay), findsOneWidget);
    expect(find.bySemanticsLabel('Splash fimo by daysheet'), findsOneWidget);

    // Pastikan opening screen bertahan minimal > 1.5 detik (target 3.5 detik, tidak hilang < 1 detik)
    await tester.pump(const Duration(milliseconds: 1600));
    expect(find.byType(FimoSplashOverlay), findsOneWidget);

    await tester.pump(const Duration(milliseconds: 2000));
    await tester.pumpAndSettle();
    expect(find.byType(FimoSplashOverlay), findsNothing);
    expect(find.text('Dompet'), findsOneWidget);

    // Uji FimoActionPulseToast terpasang & FimoLogoLoader me-render logotype gede-kecil
    expect(find.byType(FimoActionPulseToast), findsOneWidget);

    // Trigger notifikasi aksi -> menampilkan pesan informasi jelas (bukan loading screen kosong)
    final container = ProviderScope.containerOf(
      tester.element(find.text('Dompet')),
    );
    container.read(actionFeedbackProvider.notifier).state = const ActionFeedback(
      id: 99,
      message: 'Transaksi Rp 50.000 berhasil disimpan',
      type: ActionFeedbackType.success,
    );
    await tester.pump(const Duration(milliseconds: 220));
    expect(find.byType(FimoActionPulseToast), findsOneWidget);
    expect(find.text('Transaksi Rp 50.000 berhasil disimpan'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(FimoActionPulseToast),
        matching: find.byType(ScaleTransition),
      ),
      findsOneWidget,
    );
    await tester.pump(const Duration(milliseconds: 2300));
    await tester.pumpAndSettle();

    // Uji screenshot-safe: AppLifecycleState.inactive (dipicu screenshot/notifikasi)
    // TIDAK menutupi layar dengan privacy shield (privasi Recent Apps ditangani native Android
    // lewat onTopResumedActivityChanged/onUserLeaveHint/onPause).
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await tester.pump();
    expect(find.bySemanticsLabel('fimo privacy shield'), findsNothing);
    expect(find.text('Dompet'), findsOneWidget);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    expect(find.text('Dompet'), findsOneWidget);
  });

  testWidgets(
      'Fresh install shows 3.5s splash then 2-stage Onboarding with ID/EN switch & Name input saving profile',
      (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final testDb = AppDatabase.forTesting(NativeDatabase.memory());
    addTearDown(() => testDb.close());

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          databaseProvider.overrideWithValue(testDb),
          updateCheckProvider.overrideWith((ref) async => null),
          promoAdsProvider.overrideWith(
            (ref) async => const AdsFeedResult(isOnline: false, items: []),
          ),
          onboardingCompletedProvider.overrideWith(
            (ref) => OnboardingCompletedNotifier(initialCompleted: false),
          ),
        ],
        child: const SimpleFinancialPlannerApp(showSplash: true),
      ),
    );

    // 1. Opening screen tampil tajam selama ~3.5 detik
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byType(FimoSplashOverlay), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 2000));
    expect(find.byType(FimoSplashOverlay), findsOneWidget);

    // 2. Setelah 3.5 detik selesai -> tampil Onboarding Tahap 1 Slide 1
    await tester.pump(const Duration(milliseconds: 1400));
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.byType(FimoSplashOverlay), findsNothing);
    expect(find.byType(OnboardingScreen), findsOneWidget);
    expect(find.text('Semua dompet, satu layar.'), findsOneWidget);
    expect(find.text('Mulai'), findsOneWidget);
    expect(find.byKey(const Key('onboarding_slides_skip_btn')), findsOneWidget);

    // 3. Uji toggle bahasa ID -> EN -> ID, Slide 2 (offline/export), & Slide 3 (Gratis Selamanya vs Pro)
    await tester.tap(find.byKey(const Key('onboarding_lang_toggle')));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('All wallets, one screen.'), findsOneWidget);
    expect(find.text('Start'), findsOneWidget);
    await tester.tap(find.byKey(const Key('onboarding_lang_toggle')));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Mulai'), findsOneWidget);

    // Geser ke Slide 2
    await tester.drag(find.byType(PageView), const Offset(-320, 0));
    await tester.pump(const Duration(milliseconds: 450));
    expect(find.text('Data aman di HP, ekspor rekap mudah.'), findsOneWidget);
    expect(
      find.text(
        'Bisa digunakan meski tanpa koneksi internet. Mau simpan arsip? Cukup unduh PDF atau Excel.',
      ),
      findsOneWidget,
    );
    expect(find.text('Lanjut'), findsOneWidget);
    expect(find.byKey(const Key('onboarding_slides_skip_btn')), findsOneWidget);
    expect(find.textContaining('struk'), findsNothing);
    expect(find.textContaining('Struk'), findsNothing);

    // Geser ke Slide 3 (terakhir): Gratis Selamanya vs Pro (tanpa tombol Lewati)
    await tester.drag(find.byType(PageView), const Offset(-320, 0));
    await tester.pump(const Duration(milliseconds: 450));
    expect(
      find.text('Coba gratis, atau naik ke Pro.'),
      findsOneWidget,
    );
    expect(find.byKey(const Key('onboarding_plan_cards')), findsOneWidget);
    expect(find.text('PAKET GRATIS'), findsOneWidget);
    expect(find.text('FIMO PRO'), findsOneWidget);
    expect(find.text('Coba Gratis'), findsOneWidget);
    expect(find.byKey(const Key('onboarding_slides_skip_btn')), findsNothing);
    expect(find.byKey(const Key('onboarding_view_pro_btn')), findsOneWidget);

    // Klik Lihat Detail Paket Pro -> muncul sheet perbandingan Free vs Pro
    await tester.tap(find.byKey(const Key('onboarding_view_pro_btn')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('pro_upgrade_sheet_header')), findsOneWidget);
    await tester.ensureVisible(find.text('Nanti Saja'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Nanti Saja'));
    await tester.pumpAndSettle();

    // 4. Klik Coba Gratis Selamanya -> masuk Tahap 2 (Input Nama) dengan headline baru
    await tester.tap(find.byKey(const Key('onboarding_start_btn')));
    await tester.pumpAndSettle();
    expect(find.text('Atur batas belanja,\ncapai targetmu.'), findsOneWidget);
    expect(find.text('Siapa nama panggilan kamu?'), findsOneWidget);
    expect(find.text('Lewati dulu'), findsOneWidget);

    // 5. Ketik nama panggilan -> tombol berubah menjadi Lanjut -> simpan ke profil & masuk Beranda
    await tester.enterText(
      find.byKey(const Key('onboarding_name_input')),
      'Fathan',
    );
    await tester.pump();
    expect(find.text('Lanjut'), findsOneWidget);
    await tester.tap(find.byKey(const Key('onboarding_continue_btn')));
    await tester.pumpAndSettle();

    expect(find.byType(OnboardingScreen), findsNothing);
    expect(find.text('Dompet'), findsOneWidget);
    expect(find.text('Fathan'), findsOneWidget);

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getBool(OnboardingCompletedNotifier.prefKey), isTrue);
  });

  testWidgets(
      'Onboarding allows skipping name on compact 320x568 phone without overflow',
      (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final testDb = AppDatabase.forTesting(NativeDatabase.memory());
    addTearDown(() => testDb.close());

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          databaseProvider.overrideWithValue(testDb),
          updateCheckProvider.overrideWith((ref) async => null),
          promoAdsProvider.overrideWith(
            (ref) async => const AdsFeedResult(isOnline: false, items: []),
          ),
          onboardingCompletedProvider.overrideWith(
            (ref) => OnboardingCompletedNotifier(initialCompleted: false),
          ),
        ],
        child: const SimpleFinancialPlannerApp(showSplash: false),
      ),
    );
    await tester.pump(const Duration(milliseconds: 200));

    expect(find.byType(OnboardingScreen), findsOneWidget);
    await tester.tap(find.byKey(const Key('onboarding_start_btn')));
    await tester.pumpAndSettle();
    expect(find.text('Siapa nama panggilan kamu?'), findsOneWidget);

    // Langsung klik Lewati di pojok kanan atas tanpa mengisi nama
    await tester.tap(find.byKey(const Key('onboarding_name_skip_btn')));
    await tester.pumpAndSettle();

    expect(find.byType(OnboardingScreen), findsNothing);
    expect(find.text('Dompet'), findsOneWidget);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getBool(OnboardingCompletedNotifier.prefKey), isTrue);
  });

  testWidgets(
      'Sub Versi formatting, WMS Ads Notification bell (sorted newest->oldest + date) & Profile online-only banner carousel',
      (WidgetTester tester) async {
    // 1. Uji format Sub Versi 0001 / 0002 (tanpa Build 5030)
    expect(AppConfig.formatSubVersionLabel(5030), 'Sub Versi 0001');
    expect(AppConfig.formatSubVersionLabel(5031), 'Sub Versi 0002');
    expect(
      AppConfig.formatFullVersion('1.1.0', 5030),
      'v1.1.0 • Sub Versi 0001',
    );
    expect(
      AppConfig.formatFullVersion('1.1.0', 5030, isEn: true),
      'v1.1.0 • Sub Version 0001',
    );

    // 2. Uji parsing & pengurutan iklan dari WMS (terbaru/terbesar -> terlama/terkecil)
    final parsed = AdsService.parseFeedJson({
      'ads': [
        {
          'id': 'ad-old',
          'title': 'Promo Lama November',
          'description': 'Info promo lama',
          'badge': 'Info',
          'published_at': '2026-11-10T09:00:00+07:00',
          'is_active': true,
        },
        {
          'id': 'ad-new',
          'title': 'Promo Spesial Desember',
          'description': 'Diskon akhir tahun fimo',
          'badge': 'Promo',
          'published_at': '2026-12-18T10:00:00+07:00',
          'is_active': true,
        },
        {
          'id': 'ad-inactive',
          'title': 'Iklan Nonaktif',
          'published_at': '2026-12-19T10:00:00+07:00',
          'is_active': false,
        },
      ],
    });
    expect(parsed.length, 2);
    expect(parsed.first.id, 'ad-new');
    expect(parsed.last.id, 'ad-old');

    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final testDb = AppDatabase.forTesting(NativeDatabase.memory());
    addTearDown(() => testDb.close());

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          databaseProvider.overrideWithValue(testDb),
          updateCheckProvider.overrideWith((ref) async => null),
          onboardingCompletedProvider.overrideWith(
            (ref) => OnboardingCompletedNotifier(initialCompleted: true),
          ),
          promoAdsProvider.overrideWith(
            (ref) async => AdsFeedResult(isOnline: true, items: parsed),
          ),
        ],
        child: const SimpleFinancialPlannerApp(showSplash: false),
      ),
    );
    await tester.pumpAndSettle();

    // 3. Ikon lonceng notifikasi muncul di samping Pengaturan di Beranda dengan badge 2 unread
    expect(find.byKey(const Key('dashboard_ads_notification_btn')), findsOneWidget);
    expect(find.text('2'), findsOneWidget);

    // Tap lonceng -> buka AdsNotificationsScreen terurut terbaru ke terlama + tanggal publish
    await tester.tap(find.byKey(const Key('dashboard_ads_notification_btn')));
    await tester.pumpAndSettle();
    expect(find.byType(AdsNotificationsScreen), findsOneWidget);
    expect(find.text('Promo Spesial Desember'), findsOneWidget);
    expect(find.text('Promo Lama November'), findsOneWidget);
    expect(find.text('18 Des 2026'), findsOneWidget);
    expect(find.text('10 Nov 2026'), findsOneWidget);
    expect(
      tester.getRect(find.text('Promo Spesial Desember')).top,
      lessThan(tester.getRect(find.text('Promo Lama November')).top),
    );

    // Kembali ke Beranda -> badge 2 otomatis bersih karena sudah dibaca
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(
      find.descendant(
        of: find.byKey(const Key('dashboard_ads_notification_btn')),
        matching: find.text('2'),
      ),
      findsNothing,
    );

    // 4. Tab Profil -> Banner iklan portrait tampil di KIRI berdampingan dengan Data Utama di KANAN ala Shopee
    await tester.tap(find.descendant(
      of: find.byType(ModernBottomNavBar),
      matching: find.text('Profil'),
    ));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byType(PromoBannerCarousel), findsOneWidget);
    expect(find.text('Promo Spesial Desember'), findsOneWidget);
    expect(find.text('Data Utama'), findsOneWidget);
    expect(find.text('Rekening Koran'), findsOneWidget);
    expect(find.text('Rekening Koran (Luring)'), findsNothing);
    final bannerRect = tester.getRect(find.byType(PromoBannerCarousel));
    final masterRect = tester.getRect(find.text('Data Utama'));
    expect(bannerRect.height, greaterThan(bannerRect.width));
    expect(bannerRect.right, lessThan(masterRect.left));
  });

  testWidgets(
      'English mode translates Wallets, Wallet Detail Sheet, Bank Statement UI, and English PDF/Excel exports',
      (WidgetTester tester) async {
    expect(Formatters.terbilangRupiah(1000000, isEn: true), 'One Million Rupiah');
    expect(Formatters.terbilangRupiah(0, isEn: true), 'Zero Rupiah');
    expect(Formatters.monthYear(2026, 12, isEn: true), 'December 2026');
    expect(
      CardStyleCatalog.localizedCardType('Tabungan', isEn: true),
      'Savings',
    );

    SharedPreferences.setMockInitialValues({'fimo_app_language_v1': 'en'});
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final testDb = AppDatabase.forTesting(NativeDatabase.memory());
    addTearDown(() => testDb.close());
    final repo = FinanceRepository(testDb);
    await repo.createPaymentMethod(
      name: 'Mandiri',
      initialBalance: 1000000,
      initialBalanceDate: DateTime(2026, 12, 16),
      cardStyle: 'mandiri_navy',
      cardType: 'Tabungan',
    );
    final export = ExportService(repo);

    // Uji generasi bytes PDF & Excel dalam Bahasa Inggris
    final pdfBytesEn = await export.buildBankStatementPdfBytes(
      year: 2026,
      month: 12,
      isEn: true,
    );
    expect(pdfBytesEn.length, greaterThan(500));
    final excelBytesEn = await export.buildBankStatementExcelBytes(
      year: 2026,
      month: 12,
      isEn: true,
    );
    expect(excelBytesEn.length, greaterThan(500));

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          databaseProvider.overrideWithValue(testDb),
          updateCheckProvider.overrideWith((ref) async => null),
          promoAdsProvider.overrideWith(
            (ref) async => const AdsFeedResult(isOnline: false, items: []),
          ),
          onboardingCompletedProvider.overrideWith(
            (ref) => OnboardingCompletedNotifier(initialCompleted: true),
          ),
        ],
        child: const SimpleFinancialPlannerApp(showSplash: false),
      ),
    );
    await tester.pumpAndSettle();

    // Beranda dalam English: Hello, Full free balance, Savings badge, Swipe hint
    expect(find.text('Hello,'), findsOneWidget);
    expect(find.text('Wallets'), findsOneWidget);
    expect(find.text('Savings'), findsAtLeastNWidgets(1));
    expect(find.text('Full free balance'), findsAtLeastNWidgets(1));
    expect(find.text('Saldo bebas penuh'), findsNothing);
    expect(
      find.text('Swipe card up / down to switch wallet'),
      findsOneWidget,
    );

    // Buka detail dompet -> semua baris detail berbahasa Inggris
    await tester.tap(find.byType(PaymentBankCard).last);
    await tester.pumpAndSettle();
    expect(find.textContaining('Opening Balance'), findsOneWidget);
    expect(find.text('Current Balance (Actual)'), findsOneWidget);
    expect(find.text('Includes Savings Balance'), findsOneWidget);
    expect(find.text('Free Balance (Excl. Savings)'), findsOneWidget);
    expect(find.textContaining('View / Download'), findsOneWidget);

    // Tap tombol ke Bank Statement -> semua label & terbilang berbahasa Inggris
    await tester.tap(find.textContaining('View / Download'));
    await tester.pumpAndSettle();
    expect(find.byType(BankStatementScreen), findsOneWidget);
    expect(find.text('Bank Statement'), findsOneWidget);
    expect(find.text('Download PDF'), findsOneWidget);
    expect(find.text('Download Excel'), findsOneWidget);
    expect(find.text('Opening Balance'), findsOneWidget);
    expect(find.text('Closing Balance'), findsOneWidget);
    expect(find.text('Total Credit (In)'), findsOneWidget);
    expect(find.text('Total Debit (Out)'), findsOneWidget);
    expect(find.text('Statement Transactions'), findsOneWidget);
    expect(find.text('OPENING BALANCE'), findsOneWidget);
    expect(find.text('Saldo Sebelumnya'), findsNothing);
    expect(find.text('Daftar Mutasi Rekening'), findsNothing);

    // Pastikan Formatters kembali ke default ID setelah tes selesai
    Formatters.setEnglish(false);
    expect(AppLanguage.id.name, 'id');
  });

  testWidgets(
      'Tap outside dismisses focused keyboard and unsaved changes guard offers Simpan, Lanjut Edit, & Buang on Add & Edit forms',
      (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final testDb = AppDatabase.forTesting(NativeDatabase.memory());
    addTearDown(() => testDb.close());
    final repo = FinanceRepository(testDb);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          databaseProvider.overrideWithValue(testDb),
          updateCheckProvider.overrideWith((ref) async => null),
          promoAdsProvider.overrideWith(
            (ref) async => const AdsFeedResult(isOnline: false, items: []),
          ),
          onboardingCompletedProvider.overrideWith(
            (ref) => OnboardingCompletedNotifier(initialCompleted: true),
          ),
        ],
        child: const SimpleFinancialPlannerApp(showSplash: false),
      ),
    );
    await tester.pumpAndSettle();

    // 1. Buka form Catat Pemasukan dari Menu Cepat -> langsung tutup tanpa edit -> tutup seketika tanpa dialog
    await tester.tap(find.text('Masuk'));
    await tester.pumpAndSettle();
    expect(find.text('Catat Pemasukan'), findsOneWidget);
    await tester.tap(find.byIcon(Icons.close_rounded));
    await tester.pumpAndSettle();
    expect(find.text('Catat Pemasukan'), findsNothing);
    expect(find.text('Data belum disimpan'), findsNothing);

    // 2. Buka lagi -> ketik deskripsi -> cek fokus aktif -> tap judul di luar TextField -> keyboard/fokus hilang!
    await tester.tap(find.text('Masuk'));
    await tester.pumpAndSettle();
    final descField = find.byType(TextFormField).at(1);
    await tester.tap(descField);
    await tester.pump();
    await tester.enterText(descField, 'Gaji Tambahan');
    await tester.pump();
    expect(FocusManager.instance.primaryFocus?.hasPrimaryFocus, isTrue);

    // Tap di luar input (pada teks judul 'Catat Pemasukan') -> fokus otomatis dilepas (keyboard turun)
    await tester.tap(find.text('Catat Pemasukan'));
    await tester.pump();
    expect(
      FocusManager.instance.primaryFocus?.context?.widget is EditableText,
      isFalse,
    );

    // 3. Tutup saat sudah ada data -> muncul dialog konfirmasi (Simpan Data / Buang / Lanjut Edit)
    await tester.tap(find.byIcon(Icons.close_rounded));
    await tester.pumpAndSettle();
    expect(find.text('Data belum disimpan'), findsOneWidget);
    expect(find.byKey(const Key('unsaved_dialog_save_btn')), findsOneWidget);
    expect(find.byKey(const Key('unsaved_dialog_discard_btn')), findsOneWidget);
    expect(find.byKey(const Key('unsaved_dialog_continue_btn')), findsOneWidget);

    // Pilih "Lanjut Edit" -> form tetap terbuka dan teks tidak hilang
    await tester.tap(find.byKey(const Key('unsaved_dialog_continue_btn')));
    await tester.pumpAndSettle();
    expect(find.text('Catat Pemasukan'), findsOneWidget);
    expect(find.text('Gaji Tambahan'), findsOneWidget);

    // Tutup lagi lalu pilih "Buang" -> form tertutup & tidak tersimpan ke DB
    await tester.tap(find.byIcon(Icons.close_rounded));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('unsaved_dialog_discard_btn')));
    await tester.pumpAndSettle();
    expect(find.text('Catat Pemasukan'), findsNothing);
    expect((await testDb.select(testDb.transactions).get()).isEmpty, isTrue);

    // 4. Buka lagi, isi nominal + deskripsi -> tap X -> pilih "Simpan Data" -> tersimpan ke DB & form tutup!
    await tester.tap(find.text('Masuk'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField).at(0), '250000');
    await tester.enterText(find.byType(TextFormField).at(1), 'Bonus Freelance');
    await tester.pump();
    await tester.tap(find.byIcon(Icons.close_rounded));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('unsaved_dialog_save_btn')));
    await tester.pumpAndSettle();
    expect(find.text('Catat Pemasukan'), findsNothing);
    final savedTxs = await testDb.select(testDb.transactions).get();
    expect(savedTxs.length, 1);
    expect(savedTxs.first.description, 'Bonus Freelance');
    expect(savedTxs.first.amount, 250000);
    expect(repo, isNotNull);
  });

  testWidgets(
      'TransactionFormSheet multi-input supports queuing multiple Income & Expense entries, editing/removing queue, unsaved guard, and saving all at once',
      (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final testDb = AppDatabase.forTesting(NativeDatabase.memory());
    addTearDown(() => testDb.close());

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          databaseProvider.overrideWithValue(testDb),
          updateCheckProvider.overrideWith((ref) async => null),
          promoAdsProvider.overrideWith(
            (ref) async => const AdsFeedResult(isOnline: false, items: []),
          ),
          onboardingCompletedProvider.overrideWith(
            (ref) => OnboardingCompletedNotifier(initialCompleted: true),
          ),
        ],
        child: const SimpleFinancialPlannerApp(showSplash: false),
      ),
    );
    await tester.pumpAndSettle();

    // 1. Buka form Catat Pemasukan
    await tester.tap(find.text('Masuk'));
    await tester.pumpAndSettle();
    expect(find.text('Catat Pemasukan'), findsOneWidget);
    expect(find.byKey(const Key('tx_add_another_btn')), findsOneWidget);

    // Input Pemasukan 1 -> tap "Tambah Data Lagi"
    await tester.enterText(find.byType(TextFormField).at(0), '500000');
    await tester.enterText(find.byType(TextFormField).at(1), 'Gaji Harian');
    await tester.pump();
    await tester.ensureVisible(find.byKey(const Key('tx_add_another_btn')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('tx_add_another_btn')));
    await tester.pumpAndSettle();

    // Cek kartu antrean muncul & form otomatis kosong siap input ke-2
    expect(find.byKey(const Key('tx_queued_list_card')), findsOneWidget);
    expect(find.text('Gaji Harian'), findsOneWidget);
    expect(find.text('+1 antrean'), findsOneWidget);
    expect(find.text('Simpan Semua (1 Data)'), findsOneWidget);

    // Input Pemasukan 2 -> tap "Tambah Data Lagi"
    await tester.ensureVisible(find.byType(TextFormField).at(0));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField).at(0), '200000');
    await tester.enterText(find.byType(TextFormField).at(1), 'Bonus Klien');
    await tester.pump();
    await tester.ensureVisible(find.byKey(const Key('tx_add_another_btn')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('tx_add_another_btn')));
    await tester.pumpAndSettle();
    expect(find.text('+2 antrean'), findsOneWidget);
    expect(find.text('Simpan Semua (2 Data)'), findsOneWidget);

    // Tutup saat form aktif kosong tapi antrean ada 2 -> dialog UnsavedChangesScope wajib muncul!
    await tester.ensureVisible(find.byIcon(Icons.close_rounded).first);
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.close_rounded).first);
    await tester.pumpAndSettle();
    expect(find.text('Data belum disimpan'), findsOneWidget);
    await tester.tap(find.byKey(const Key('unsaved_dialog_continue_btn')));
    await tester.pumpAndSettle();

    // Isi item ke-3 (langsung di form aktif tanpa tap Tambah Data Lagi) lalu tap Simpan Semua (3 Data)!
    await tester.ensureVisible(find.byType(TextFormField).at(0));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField).at(0), '150000');
    await tester.enterText(find.byType(TextFormField).at(1), 'Cashback Promo');
    await tester.pump();
    await tester.ensureVisible(find.byKey(const Key('tx_submit_btn')));
    await tester.pumpAndSettle();
    expect(find.text('Simpan Semua (3 Data)'), findsOneWidget);
    await tester.tap(find.byKey(const Key('tx_submit_btn')));
    await tester.pumpAndSettle();

    // Pastikan seluruh 3 pemasukan tersimpan ke SQLite sekaligus!
    var savedTxs = await testDb.select(testDb.transactions).get();
    expect(savedTxs.length, 3);
    expect(
      savedTxs.map((t) => t.description).toSet(),
      {'Gaji Harian', 'Bonus Klien', 'Cashback Promo'},
    );

    // 2. Uji multi-input Pengeluaran (saldo sekarang Rp 850.000) -> 2 pengeluaran disimpan sekaligus!
    await tester.tap(find.text('Keluar'));
    await tester.pumpAndSettle();
    expect(find.text('Catat Pengeluaran'), findsOneWidget);

    await tester.enterText(find.byType(TextFormField).at(0), '100000');
    await tester.enterText(find.byType(TextFormField).at(1), 'Makan Siang');
    await tester.pump();
    await tester.ensureVisible(find.byKey(const Key('tx_add_another_btn')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('tx_add_another_btn')));
    await tester.pumpAndSettle();
    expect(find.text('Makan Siang'), findsOneWidget);

    await tester.ensureVisible(find.byType(TextFormField).at(0));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField).at(0), '50000');
    await tester.enterText(find.byType(TextFormField).at(1), 'Parkir & Tol');
    await tester.pump();
    await tester.ensureVisible(find.byKey(const Key('tx_submit_btn')));
    await tester.pumpAndSettle();
    expect(find.text('Simpan Semua (2 Data)'), findsOneWidget);
    await tester.tap(find.byKey(const Key('tx_submit_btn')));
    await tester.pumpAndSettle();

    savedTxs = await testDb.select(testDb.transactions).get();
    expect(savedTxs.length, 5);
    expect(
      savedTxs.where((t) => t.type == 'expense').map((t) => t.description).toSet(),
      {'Makan Siang', 'Parkir & Tol'},
    );
  });

  testWidgets(
      'Dashboard period arrows & Rentang/Bulan/Tahun switching keep scroll position stable without flashing spinner dot',
      (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final testDb = AppDatabase.forTesting(NativeDatabase.memory());
    addTearDown(() => testDb.close());

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          databaseProvider.overrideWithValue(testDb),
          updateCheckProvider.overrideWith((ref) async => null),
          promoAdsProvider.overrideWith(
            (ref) async => const AdsFeedResult(isOnline: false, items: []),
          ),
          onboardingCompletedProvider.overrideWith(
            (ref) => OnboardingCompletedNotifier(initialCompleted: true),
          ),
        ],
        child: const SimpleFinancialPlannerApp(showSplash: false),
      ),
    );
    await tester.pumpAndSettle();

    // Scroll ke bawah sampai Analisis & Ringkasan Periode + Uang Masuk/Keluar terlihat
    final listFinder = find.byType(ListView).first;
    final scrollableState = tester.state<ScrollableState>(
      find.descendant(of: listFinder, matching: find.byType(Scrollable)).first,
    );
    scrollableState.position.jumpTo(320.0);
    await tester.pumpAndSettle();

    final posBefore = scrollableState.position.pixels;
    expect(posBefore, greaterThanOrEqualTo(300.0));
    expect(find.text('Uang Masuk'), findsOneWidget);
    expect(find.text('Uang Keluar'), findsOneWidget);

    // Tap panah bulan sebelumnya berulang kali -> tidak boleh ada CircularProgressIndicator & scroll tidak boleh meloncat!
    for (var i = 0; i < 3; i++) {
      await tester.tap(find.byKey(const Key('dashboard_prev_month_btn')));
      await tester.pump();
      expect(find.byType(CircularProgressIndicator), findsNothing);
      expect(find.text('Uang Masuk'), findsOneWidget);
      expect(find.text('Uang Keluar'), findsOneWidget);
      await tester.pumpAndSettle();
      expect((scrollableState.position.pixels - posBefore).abs(), lessThanOrEqualTo(1.0));
    }

    // Pindah ke Tahun & Rentang -> tetap stabil tanpa titik loading & tanpa loncat scroll
    await tester.tap(find.text('Tahun'));
    await tester.pump();
    expect(find.byType(CircularProgressIndicator), findsNothing);
    await tester.pumpAndSettle();
    expect((scrollableState.position.pixels - posBefore).abs(), lessThanOrEqualTo(1.0));

    await tester.tap(find.byKey(const Key('dashboard_next_year_btn')));
    await tester.pump();
    expect(find.byType(CircularProgressIndicator), findsNothing);
    await tester.pumpAndSettle();
    expect((scrollableState.position.pixels - posBefore).abs(), lessThanOrEqualTo(1.0));

    await tester.tap(find.text('Rentang'));
    await tester.pump();
    expect(find.byType(CircularProgressIndicator), findsNothing);
    await tester.pumpAndSettle();
    expect((scrollableState.position.pixels - posBefore).abs(), lessThanOrEqualTo(1.0));
  });

  testWidgets(
      'Free plan enforces all 6 limits & shows Free status + Upgrade to Pro in Profile, while Pro unlocks everything',
      (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final testDb = AppDatabase.forTesting(NativeDatabase.memory());
    addTearDown(() => testDb.close());
    final repo = FinanceRepository(testDb);

    // Pastikan fresh seed kategori Needs = 5 & Wants = 5
    expect((await repo.getCategories(type: 'expense', expenseSubType: 'needs')).length, 5);
    expect((await repo.getCategories(type: 'expense', expenseSubType: 'wants')).length, 5);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          databaseProvider.overrideWithValue(testDb),
          updateCheckProvider.overrideWith((ref) async => null),
          promoAdsProvider.overrideWith(
            (ref) async => const AdsFeedResult(isOnline: false, items: []),
          ),
          onboardingCompletedProvider.overrideWith(
            (ref) => OnboardingCompletedNotifier(initialCompleted: true),
          ),
          appPlanProvider.overrideWith(
            (ref) => AppPlanNotifier(initialTier: AppPlanTier.free),
          ),
        ],
        child: const SimpleFinancialPlannerApp(showSplash: false),
      ),
    );
    await tester.pumpAndSettle();

    // 1. Free Dashboard: Grafik Pengeluaran Terboros & Pendapatan Terbesar TIDAK tampil
    final dashList = find.byType(ListView).first;
    final dashScroll = tester.state<ScrollableState>(
      find.descendant(of: dashList, matching: find.byType(Scrollable)).first,
    );
    dashScroll.position.jumpTo(dashScroll.position.maxScrollExtent);
    await tester.pumpAndSettle();
    expect(find.text('Pengeluaran Terboros'), findsNothing);
    expect(find.text('Pendapatan Terbesar'), findsNothing);

    // 2. Tab Profil: profil menyatu di dalam kotak putih bersama badge FREE & tombol Upgrade Pro
    await tester.tap(find.descendant(
      of: find.byType(ModernBottomNavBar),
      matching: find.text('Profil'),
    ));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('profile_plan_status_badge')), findsOneWidget);
    expect(find.byKey(const Key('settings_plan_card')), findsOneWidget);
    expect(find.text('Status: Free'), findsNothing);
    expect(find.textContaining('Maks. 4 dompet'), findsNothing);
    expect(find.text('Ubah Foto'), findsNothing);
    expect(
      find.descendant(
        of: find.byKey(const Key('settings_plan_card')),
        matching: find.byKey(const Key('profile_avatar_edit_btn')),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byKey(const Key('settings_plan_card')),
        matching: find.byKey(const Key('settings_upgrade_pro_btn')),
      ),
      findsOneWidget,
    );

    Future<void> dismissProSheet() async {
      await tester.ensureVisible(find.text('Nanti Saja'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Nanti Saja'));
      await tester.pumpAndSettle();
    }

    await tester.tap(find.byKey(const Key('settings_upgrade_pro_btn')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('pro_upgrade_sheet_header')), findsOneWidget);
    expect(find.text('Upgrade ke fimo Pro'), findsOneWidget);
    await dismissProSheet();

    // 3. Edit Profil pada Free: upload foto galeri terkunci -> buka Upgrade Pro
    await tester.tap(find.byKey(const Key('profile_avatar_edit_btn')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('profile_gallery_upload_btn')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('pro_upgrade_sheet_header')), findsOneWidget);
    await dismissProSheet();
    // Tutup Edit Profil bottom sheet
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();

    // 4. Kelola Dompet pada Free: desain ke-4 terkunci & maks 4 dompet
    await tester.tap(find.text('Kelola Dompet Keuangan'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('wallets_add_fab')));
    await tester.pumpAndSettle();
    // Desain ke-4 (mandiri_navy) & Gambar Galeri memicu Upgrade Pro
    await tester.tap(find.byKey(const Key('wallet_card_gallery_btn')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('pro_upgrade_sheet_header')), findsOneWidget);
    await dismissProSheet();
    await tester.tap(find.byIcon(Icons.close_rounded));
    await tester.pumpAndSettle();

    // Tambah 3 dompet lagi -> total 4 dompet (batas Free tercapai)
    for (var i = 1; i <= 3; i++) {
      await repo.createPaymentMethod(
        name: 'Dompet $i',
        initialBalance: 0,
        initialBalanceDate: DateTime(2026, 12, 1),
      );
    }
    ProviderScope.containerOf(
      tester.element(find.byType(SimpleFinancialPlannerApp)),
    ).read(dataRevisionProvider.notifier).state++;
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('wallets_add_fab')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('pro_upgrade_sheet_header')), findsOneWidget);
    await dismissProSheet();
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();

    // 5. Kelola Kategori pada Free: Needs (5/5) & Wants (5/5) memicu Upgrade Pro
    await tester.tap(find.text('Kelola Kategori'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Kebutuhan'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('categories_add_fab')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('pro_upgrade_sheet_header')), findsOneWidget);
    await dismissProSheet();

    await tester.tap(find.text('Keinginan'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('categories_add_fab')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('pro_upgrade_sheet_header')), findsOneWidget);
    await dismissProSheet();

    // 5b. Batas Free maks. 4 Target Tabungan (Saving Goals)
    for (var i = 1; i <= 4; i++) {
      await repo.createSavingGoal(
        name: 'Target $i',
        targetAmount: 1000000,
      );
    }
    ProviderScope.containerOf(
      tester.element(find.byType(SimpleFinancialPlannerApp)),
    ).read(dataRevisionProvider.notifier).state++;
    await tester.pumpAndSettle();
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    await tester.tap(find.descendant(
      of: find.byType(ModernBottomNavBar),
      matching: find.text('Beranda'),
    ));
    await tester.pumpAndSettle();
    // Scroll kembali ke atas Beranda agar Menu Cepat -> Tabungan terlihat
    final backTopScroll = tester.state<ScrollableState>(
      find
          .descendant(
            of: find.byType(ListView).first,
            matching: find.byType(Scrollable),
          )
          .first,
    );
    backTopScroll.position.jumpTo(0);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tabungan').last);
    await tester.pumpAndSettle();
    expect(find.text('Tabungan & Target'), findsOneWidget);
    await tester.tap(find.byKey(const Key('saving_add_goal_appbar_btn')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('pro_upgrade_sheet_header')), findsOneWidget);
    await dismissProSheet();
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();

    // 6. Verifikasi Mode PRO secara reaktif (switch Free -> Pro langsung aktif tanpa restart!)
    await ProviderScope.containerOf(
      tester.element(find.byType(SimpleFinancialPlannerApp)),
    ).read(appPlanProvider.notifier).setPlanTier(AppPlanTier.pro);
    await tester.pumpAndSettle();

    // Cek grafik Pengeluaran Terboros & Pendapatan Terbesar tampil penuh di Beranda Pro
    final proScrollable = find
        .descendant(
          of: find.byType(ListView).first,
          matching: find.byType(Scrollable),
        )
        .first;
    await tester.scrollUntilVisible(
      find.text('Pengeluaran Terboros'),
      260,
      scrollable: proScrollable,
    );
    expect(find.text('Pengeluaran Terboros'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Pendapatan Terbesar'),
      260,
      scrollable: proScrollable,
    );
    expect(find.text('Pendapatan Terbesar'), findsOneWidget);

    // Pindah ke tab Profil -> status fimo Pro aktif, lalu uji Hapus Data Aplikasi -> balik ke Welcome & Onboarding!
    await tester.tap(find.descendant(
      of: find.byType(ModernBottomNavBar),
      matching: find.text('Profil'),
    ));
    await tester.pumpAndSettle();
    expect(
      find.descendant(
        of: find.byKey(const Key('profile_plan_status_badge')),
        matching: find.text('PRO'),
      ),
      findsOneWidget,
    );
    expect(find.text('Lihat Detail Paket Pro'), findsOneWidget);

    final settingsScrollable = find
        .descendant(
          of: find.byKey(const PageStorageKey<String>('settings_list_scroll')),
          matching: find.byType(Scrollable),
        )
        .first;
    await tester.scrollUntilVisible(
      find.byKey(const Key('settings_reset_all_data_btn')),
      260,
      scrollable: settingsScrollable,
    );
    await tester.ensureVisible(find.byKey(const Key('settings_reset_all_data_btn')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('settings_reset_all_data_btn')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('confirm_reset_all_data_btn')));
    await tester.pump(const Duration(milliseconds: 250));

    // Welcome Splash + Onboarding langsung muncul kembali tanpa perlu uninstall!
    expect(find.byType(FimoSplashOverlay), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 3600));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byType(OnboardingScreen), findsOneWidget);
    expect((await repo.getSavingGoals()).isEmpty, isTrue);
    expect((await repo.getPaymentMethods()).length, 1);
  });

  testWidgets(
      'SlidingPillControl (Bahasa, Tema, Performa, Periode, dll) defers change until finger release on hovered slot',
      (WidgetTester tester) async {
    var selected = 'id';
    final changes = <String>[];

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: 300,
              child: StatefulBuilder(
                builder: (ctx, setState) => SlidingPillControl<String>(
                  selectedValue: selected,
                  options: const [
                    SlidingPillOption(value: 'id', label: 'Indonesia (ID)'),
                    SlidingPillOption(value: 'en', label: 'English (EN)'),
                  ],
                  onChanged: (next) {
                    changes.add(next);
                    setState(() => selected = next);
                  },
                ),
              ),
            ),
          ),
        ),
      ),
    );

    final rect = tester.getRect(find.byType(SlidingPillControl<String>));
    // Mulai drag dari kiri (ID) ke kanan (EN) — selama jari masih nempel, onChanged BELUM terpanggil!
    final gesture = await tester.startGesture(
      Offset(rect.left + 40, rect.center.dy),
    );
    await gesture.moveTo(Offset(rect.right - 40, rect.center.dy));
    await tester.pump();
    expect(changes, isEmpty);
    expect(selected, 'id');

    // Geser balik ke kiri lalu ke kanan lagi saat jari masih menempel -> tetap belum berubah
    await gesture.moveTo(Offset(rect.left + 40, rect.center.dy));
    await tester.pump();
    await gesture.moveTo(Offset(rect.right - 40, rect.center.dy));
    await tester.pump();
    expect(changes, isEmpty);

    // Lepas jari di sisi kanan (EN) -> baru berubah 1x ke 'en'!
    await gesture.up();
    await tester.pumpAndSettle();
    expect(changes, ['en']);
    expect(selected, 'en');
  });

  testWidgets(
      'Menu Pindah Saldo di Beranda memindahkan dana antar dompet tanpa menambah Uang Keluar dan tampil di Aktivitas',
      (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final testDb = AppDatabase.forTesting(NativeDatabase.memory());
    addTearDown(() => testDb.close());
    final repo = FinanceRepository(testDb);
    final wallets = await repo.getPaymentMethods();
    // Beri saldo awal Rp 1.000.000 pada dompet default & buat dompet kedua (GoPay)
    await repo.updatePaymentMethod(
      id: wallets.first.id,
      name: 'BCA',
      iconName: wallets.first.iconName,
      colorHex: wallets.first.colorHex,
      initialBalance: 1000000,
      initialBalanceDate: DateTime(2026, 12, 1),
    );
    final gopayId = await repo.createPaymentMethod(
      name: 'GoPay',
      initialBalance: 0,
      initialBalanceDate: DateTime(2026, 12, 1),
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          databaseProvider.overrideWithValue(testDb),
          updateCheckProvider.overrideWith((ref) async => null),
          promoAdsProvider.overrideWith(
            (ref) async => const AdsFeedResult(isOnline: false, items: []),
          ),
          onboardingCompletedProvider.overrideWith(
            (ref) => OnboardingCompletedNotifier(initialCompleted: true),
          ),
        ],
        child: const SimpleFinancialPlannerApp(showSplash: false),
      ),
    );
    await tester.pumpAndSettle();

    // Tap menu baru "Pindah" di Menu Cepat Beranda
    expect(find.byKey(const Key('dashboard_quick_transfer_btn')), findsOneWidget);
    await tester.tap(find.byKey(const Key('dashboard_quick_transfer_btn')));
    await tester.pumpAndSettle();
    expect(find.text('Pindah Saldo'), findsOneWidget);

    // Input nominal Rp 250.000 & catatan lalu Pindahkan Saldo
    await tester.enterText(
      find.byKey(const Key('transfer_amount_input')),
      '250000',
    );
    await tester.enterText(
      find.byKey(const Key('transfer_desc_input')),
      'Isi GoPay Mingguan',
    );
    await tester.pump();
    await tester.ensureVisible(find.byKey(const Key('transfer_submit_btn')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('transfer_submit_btn')));
    await tester.pumpAndSettle();

    // Verifikasi saldo kedua dompet terupdate & TIDAK masuk transaksi pengeluaran/pemasukan
    final balances = await repo.getPaymentMethodBalances();
    expect(
      balances.firstWhere((b) => b.paymentMethod.id == wallets.first.id).realBalance,
      750000,
    );
    expect(
      balances.firstWhere((b) => b.paymentMethod.id == gopayId).realBalance,
      250000,
    );
    expect((await testDb.select(testDb.transactions).get()).isEmpty, isTrue);

    // Verifikasi tampil di tab Aktivitas dengan chip Pindah Saldo & Uang Keluar tetap Rp 0
    await tester.tap(find.descendant(
      of: find.byType(ModernBottomNavBar),
      matching: find.text('Aktivitas'),
    ));
    await tester.pumpAndSettle();
    expect(find.text('Isi GoPay Mingguan'), findsOneWidget);
    expect(find.text('PINDAH SALDO'), findsOneWidget);
  });

  testWidgets(
      'Upgrade ke Pro menampilkan Harga Diskon + Harga Coret tanpa Bayar Seikhlasnya, tampil QRIS in-app & aktivasi Pro',
      (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final testDb = AppDatabase.forTesting(NativeDatabase.memory());
    addTearDown(() => testDb.close());

    final wmsConfig = ProPricingConfig.tryParse({
      'enabled': true,
      'currency': 'IDR',
      'price_idr': 125000,
      'discounted_price_idr': 99500,
      'flash_sale_enabled': false,
      'promo_note': 'Sekali bayar seumur hidup • Tanpa langganan bulanan.',
      'checkout_url': 'https://lynk.id/daysheet/fimo-pro',
    });

    String? receivedInput;
    int? checkoutAmount;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          databaseProvider.overrideWithValue(testDb),
          updateCheckProvider.overrideWith((ref) async => null),
          promoAdsProvider.overrideWith(
            (ref) async => const AdsFeedResult(isOnline: false, items: []),
          ),
          onboardingCompletedProvider.overrideWith(
            (ref) => OnboardingCompletedNotifier(initialCompleted: true),
          ),
          proPricingConfigProvider.overrideWith((ref) async => wmsConfig),
          proPaymentMethodsProvider.overrideWith(
            (ref) async => ProPaymentMethodOption.defaults,
          ),
          proCheckoutActionProvider.overrideWithValue(
            ({
              required String installId,
              required ProPricingConfig config,
              String? email,
              int? amountIdr,
              String? displayName,
              String paymentMethod = 'SQ',
            }) async {
              checkoutAmount = amountIdr;
              return ProCheckoutResult(
                ok: true,
                mode: 'api',
                checkoutUrl: 'https://lynk.id/checkout/payme?token=mock',
                orderRef: 'FIMO-ORD-TEST1',
                orderId: 'lynk-order-123',
                qrString:
                    '00020101021226610014ID.LINKAJA.WWW01189360091100210304',
                paymentMethod: paymentMethod,
                total: amountIdr ?? 99500,
                grandTotal: (amountIdr ?? 99500) + 343,
                expiresAt: DateTime(2026, 12, 20, 12, 0),
              );
            },
          ),
          proVerifyActionProvider.overrideWithValue(
            ({required String installId, String? emailOrCode}) async {
              receivedInput = emailOrCode;
              return ProVerifyResult(
                active: true,
                license: ProLicenseRecord(
                  licenseCode: 'FIMO-LYNK-2026',
                  email: 'dandi@daysheet.id',
                  paidAmount: 99500,
                  activatedAt: DateTime(2026, 12, 19),
                ),
                message: 'Lisensi fimo Pro aktif seumur hidup!',
              );
            },
          ),
        ],
        child: const SimpleFinancialPlannerApp(showSplash: false),
      ),
    );
    await tester.pumpAndSettle();

    // Pindah ke tab Profil -> klik tombol Upgrade ke Pro
    await tester.tap(find.descendant(
      of: find.byType(ModernBottomNavBar),
      matching: find.text('Profil'),
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('settings_upgrade_pro_btn')));
    await tester.pumpAndSettle();

    // Cek Harga Diskon (Rp 99.500) + Harga Coret (Rp 125.000) + Hemat 20% dan TIDAK ADA Bayar Seikhlasnya
    expect(find.byKey(const Key('pro_pricing_highlight_box')), findsOneWidget);
    expect(find.byKey(const Key('pro_effective_price_text')), findsOneWidget);
    expect(find.text('Rp 99.500'), findsOneWidget);
    expect(find.byKey(const Key('pro_strike_price_text')), findsOneWidget);
    expect(find.text('Rp 125.000'), findsOneWidget);
    expect(find.text('Hemat 20%'), findsOneWidget);
    expect(find.textContaining('Seikhlasnya'), findsNothing);
    expect(find.byKey(const Key('pro_flash_sale_banner')), findsNothing);

    // Masukkan email pembeli & klik Bayar Sekarang -> QRIS langsung muncul di dalam APK!
    await tester.ensureVisible(
      find.byKey(const Key('pro_checkout_email_input')),
    );
    await tester.enterText(
      find.byKey(const Key('pro_checkout_email_input')),
      'dandi@daysheet.id',
    );
    await tester.pump();
    await tester.ensureVisible(find.byKey(const Key('pro_upgrade_cta_btn')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('pro_upgrade_cta_btn')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(checkoutAmount, 99500);
    expect(find.byKey(const Key('pro_inapp_payment_card')), findsOneWidget);
    expect(find.byKey(const Key('pro_qris_matrix')), findsOneWidget);
    expect(find.textContaining('Rp 99.843'), findsOneWidget);

    // Klik Cek Status Bayar langsung dari kartu QRIS -> langsung aktif fimo Pro & matikan polling!
    await tester.ensureVisible(
      find.byKey(const Key('pro_inapp_check_status_btn')),
    );
    await tester.pump(const Duration(milliseconds: 200));
    await tester.tap(find.byKey(const Key('pro_inapp_check_status_btn')));
    await tester.pumpAndSettle();

    expect(receivedInput, 'dandi@daysheet.id');
    expect(find.text('STATUS: PRO AKTIF'), findsOneWidget);
    expect(find.textContaining('FIMO-LYNK-2026'), findsOneWidget);
    expect(find.byKey(const Key('pro_copy_license_code_btn')), findsOneWidget);
    expect(find.byKey(const Key('pro_save_license_file_btn')), findsOneWidget);
    expect(find.textContaining('dandi@daysheet.id'), findsOneWidget);
  });

  testWidgets(
      'Flash Sale aktif menampilkan countdown & harga coret, sedangkan Flash Sale habis otomatis kembali ke harga asli tanpa coret',
      (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final testDb = AppDatabase.forTesting(NativeDatabase.memory());
    addTearDown(() => testDb.close());

    final now = DateTime.now();
    final activeFlash = ProPricingConfig(
      enabled: true,
      currency: 'IDR',
      priceIdr: 125000,
      discountedPriceIdr: 99500,
      flashSaleEnabled: true,
      flashSaleStartAt: now.subtract(const Duration(minutes: 10)),
      flashSaleEndAt: now.add(const Duration(hours: 2)),
      flashSaleLabel: 'Flash Sale End:',
      checkoutUrl: 'https://lynk.id/daysheet/fimo-pro',
      supportUrl: 'https://daysheet.id',
      isFromServer: true,
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          databaseProvider.overrideWithValue(testDb),
          updateCheckProvider.overrideWith((ref) async => null),
          promoAdsProvider.overrideWith(
            (ref) async => const AdsFeedResult(isOnline: false, items: []),
          ),
          onboardingCompletedProvider.overrideWith(
            (ref) => OnboardingCompletedNotifier(initialCompleted: true),
          ),
          proPricingConfigProvider.overrideWith((ref) async => activeFlash),
          proPaymentMethodsProvider.overrideWith(
            (ref) async => ProPaymentMethodOption.defaults,
          ),
        ],
        child: const SimpleFinancialPlannerApp(showSplash: false),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.descendant(
      of: find.byType(ModernBottomNavBar),
      matching: find.text('Profil'),
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('settings_upgrade_pro_btn')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump(const Duration(milliseconds: 200));

    // Flash Sale aktif -> countdown muncul + harga diskon Rp 99.500 + coret Rp 125.000
    expect(find.byKey(const Key('pro_flash_sale_banner')), findsOneWidget);
    expect(find.text('Flash Sale End:'), findsOneWidget);
    expect(find.text('Rp 99.500'), findsOneWidget);
    expect(find.byKey(const Key('pro_strike_price_text')), findsOneWidget);
    expect(find.text('Rp 125.000'), findsOneWidget);

    // Tutup sheet agar timer Flash Sale dibersihkan rapi
    Navigator.of(tester.element(find.byKey(const Key('pro_flash_sale_banner'))))
        .pop();
    await tester.pumpAndSettle();

    // Sekarang uji kondisi Flash Sale SUDAH HABIS -> kembali ke harga asli Rp 125.000 TANPA coret & countdown
    final expiredFlash = ProPricingConfig(
      enabled: true,
      currency: 'IDR',
      priceIdr: 125000,
      discountedPriceIdr: 99500,
      flashSaleEnabled: true,
      flashSaleStartAt: now.subtract(const Duration(hours: 3)),
      flashSaleEndAt: now.subtract(const Duration(minutes: 5)),
      flashSaleLabel: 'Flash Sale End:',
      checkoutUrl: 'https://lynk.id/daysheet/fimo-pro',
      supportUrl: 'https://daysheet.id',
      isFromServer: true,
    );

    await tester.pumpWidget(
      ProviderScope(
        key: const ValueKey('expired_flash_scope'),
        overrides: [
          databaseProvider.overrideWithValue(testDb),
          updateCheckProvider.overrideWith((ref) async => null),
          promoAdsProvider.overrideWith(
            (ref) async => const AdsFeedResult(isOnline: false, items: []),
          ),
          onboardingCompletedProvider.overrideWith(
            (ref) => OnboardingCompletedNotifier(initialCompleted: true),
          ),
          proPricingConfigProvider.overrideWith((ref) async => expiredFlash),
          proPaymentMethodsProvider.overrideWith(
            (ref) async => ProPaymentMethodOption.defaults,
          ),
        ],
        child: const SimpleFinancialPlannerApp(showSplash: false),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.descendant(
      of: find.byType(ModernBottomNavBar),
      matching: find.text('Profil'),
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('settings_upgrade_pro_btn')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('pro_flash_sale_banner')), findsNothing);
    expect(find.byKey(const Key('pro_strike_price_text')), findsNothing);
    expect(find.text('Rp 125.000'), findsOneWidget);
    expect(find.text('Rp 99.500'), findsNothing);

    // Cek panel pemulihan kode lisensi (khusus Kode Lisensi, menolak email!) & tombol Lupa Kode
    await tester.ensureVisible(
      find.byKey(const Key('pro_activation_toggle_btn')),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('pro_activation_toggle_btn')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('pro_activation_panel')), findsOneWidget);
    expect(find.byKey(const Key('pro_forgot_license_btn')), findsOneWidget);

    await tester.ensureVisible(find.byKey(const Key('pro_activation_input')));
    await tester.enterText(
      find.byKey(const Key('pro_activation_input')),
      'oranglain@gmail.com',
    );
    await tester.pump();
    await tester.ensureVisible(find.byKey(const Key('pro_verify_btn')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('pro_verify_btn')));
    await tester.pumpAndSettle();
    expect(find.textContaining('FIMO-XXXX-XXXX'), findsWidgets);
  });

  testWidgets(
      'UI/UX upgrades: anchored dropdown, Ocean Mint/Neon Wave themes, eye toggle wallet-only, Activity FAB auto-close, clean Pro table & WhatsApp group',
      (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    AppColors.setPalette(AppThemePalette.oceanMint);
    addTearDown(() => AppColors.setPalette(AppThemePalette.oceanMint));

    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final testDb = AppDatabase.forTesting(NativeDatabase.memory());
    addTearDown(() => testDb.close());

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          databaseProvider.overrideWithValue(testDb),
          updateCheckProvider.overrideWith((ref) async => null),
          promoAdsProvider.overrideWith(
            (ref) async => const AdsFeedResult(isOnline: false, items: []),
          ),
          onboardingCompletedProvider.overrideWith(
            (ref) => OnboardingCompletedNotifier(initialCompleted: true),
          ),
          proPricingConfigProvider.overrideWith(
            (ref) async => ProPricingConfig.fallback(),
          ),
          proPaymentMethodsProvider.overrideWith(
            (ref) async => ProPaymentMethodOption.defaults,
          ),
        ],
        child: const SimpleFinancialPlannerApp(showSplash: false),
      ),
    );
    await tester.pumpAndSettle();

    // 1. Eye toggle hides ONLY wallet card balances; Uang Masuk / Uang Keluar remain visible
    await tester.tap(find.text('Saldo'));
    await tester.pumpAndSettle();
    expect(find.text('Rp ••••••'), findsNothing);
    expect(find.text('Rp 0'), findsWidgets);
    // Toggle back to visible
    await tester.tap(find.text('Saldo'));
    await tester.pumpAndSettle();

    // 2. Activity (+) FAB opens and auto-closes when switching away to Beranda & returning
    await tester.tap(find.descendant(
      of: find.byType(ModernBottomNavBar),
      matching: find.text('Aktivitas'),
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('tx_mini_fab_toggle')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('tx_fab_open')), findsOneWidget);

    await tester.tap(find.descendant(
      of: find.byType(ModernBottomNavBar),
      matching: find.text('Beranda'),
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.descendant(
      of: find.byType(ModernBottomNavBar),
      matching: find.text('Aktivitas'),
    ));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('tx_fab_open')), findsNothing);

    // 3. Profile/Settings: No star icon, Ocean Mint & Neon Wave theme switching, WhatsApp community link
    await tester.tap(find.descendant(
      of: find.byType(ModernBottomNavBar),
      matching: find.text('Profil'),
    ));
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.auto_awesome_rounded), findsNothing);

    final settingsList = find.byType(Scrollable).first;
    await tester.scrollUntilVisible(
      find.byKey(const Key('settings_theme_palette_dropdown')),
      260,
      scrollable: settingsList,
    );
    await tester.pumpAndSettle();
    expect(find.text('Tema Aplikasi'), findsOneWidget);
    expect(find.text('Mode Tema'), findsOneWidget);
    expect(find.text('Ocean Mint'), findsOneWidget);
    final oceanSavingColor = AppColors.saving;
    final oceanPrimaryColor = AppColors.primary;

    await tester.tap(find.byKey(const Key('settings_theme_palette_dropdown')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Neon Wave').last);
    await tester.pumpAndSettle();
    expect(AppColors.isNeonWave, isTrue);
    expect(AppColors.primary, isNot(oceanPrimaryColor));
    expect(AppColors.saving, isNot(oceanSavingColor));

    await tester.scrollUntilVisible(
      find.byKey(const Key('settings_whatsapp_group_tile')),
      260,
      scrollable: settingsList,
    );
    await tester.pumpAndSettle();
    final waTitle = tester.widget<Text>(find.text('Gabung Grup Komunitas'));
    final updateTitle = tester.widget<Text>(find.text('Cek Pembaruan Versi'));
    expect(waTitle.style?.fontSize, updateTitle.style?.fontSize);
    expect(waTitle.style?.fontWeight, updateTitle.style?.fontWeight);

    // 4. Pro comparison table has NO feature icons and shows Free vs Pro columns cleanly
    await tester.scrollUntilVisible(
      find.byKey(const Key('settings_upgrade_pro_btn')),
      -300,
      scrollable: settingsList,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('settings_upgrade_pro_btn')));
    await tester.pumpAndSettle();
    final proTable = find.byKey(const Key('pro_comparison_table'));
    expect(proTable, findsOneWidget);
    expect(
      find.descendant(of: proTable, matching: find.byType(Icon)),
      findsNothing,
    );

    // Tutup Pro sheet lalu uji Reset Awal dari tema Neon Wave -> harus kembali 100% ke Ocean Mint & Onboarding tanpa gradasi logo
    await tester.ensureVisible(find.text('Nanti Saja'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Nanti Saja'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.byKey(const Key('settings_reset_all_data_btn')),
      220,
      scrollable: settingsList,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('settings_reset_all_data_btn')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('confirm_reset_all_data_btn')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    expect(AppColors.isNeonWave, isFalse);
    expect(find.byKey(const Key('onboarding_brand_logo')), findsOneWidget);
    expect(find.byType(ShaderMask), findsNothing);
    final brandLogo = tester.widget<Image>(
      find.byKey(const Key('onboarding_brand_logo')),
    );
    expect(brandLogo.color, const Color(0xFF0FA378));

    // 5. FimoDropdownField opens centered modern modal with BackdropFilter blur
    String? selectedVal = 'A';
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(palette: AppThemePalette.neonWave),
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: 240,
              child: StatefulBuilder(
                builder: (ctx, setLocal) => FimoDropdownField<String>(
                  key: const Key('test_anchored_dropdown'),
                  decoration: const InputDecoration(labelText: 'Pilih Tema'),
                  value: selectedVal,
                  items: const [
                    DropdownMenuItem(value: 'A', child: Text('Pilihan Alpha')),
                    DropdownMenuItem(value: 'B', child: Text('Pilihan Beta')),
                  ],
                  onChanged: (v) => setLocal(() => selectedVal = v),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('test_anchored_dropdown')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('fimo_dropdown_modal')), findsOneWidget);
    expect(
      find.byKey(const Key('fimo_dropdown_blur_backdrop')),
      findsOneWidget,
    );
    final optionFinder = find.text('Pilihan Beta');
    expect(optionFinder, findsOneWidget);
    await tester.tap(optionFinder);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('fimo_dropdown_modal')), findsNothing);
    expect(selectedVal, 'B');
  });

  testWidgets(
      'App Tour prompts after onboarding (can skip) and guides user hands-on through wallets, activity, income, saving & bank statement without dark scrim',
      (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    AppColors.setPalette(AppThemePalette.oceanMint);
    addTearDown(() => AppColors.setPalette(AppThemePalette.oceanMint));

    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final testDb = AppDatabase.forTesting(NativeDatabase.memory());
    addTearDown(() => testDb.close());

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          databaseProvider.overrideWithValue(testDb),
          updateCheckProvider.overrideWith((ref) async => null),
          promoAdsProvider.overrideWith(
            (ref) async => const AdsFeedResult(isOnline: false, items: []),
          ),
          onboardingCompletedProvider.overrideWith(
            (ref) => OnboardingCompletedNotifier(initialCompleted: false),
          ),
        ],
        child: const SimpleFinancialPlannerApp(showSplash: false),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    // Lewati Onboarding -> ajakan Tour Aplikasi muncul & bisa di-skip
    await tester.tap(find.byKey(const Key('onboarding_slides_skip_btn')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('app_tour_prompt_card')), findsOneWidget);
    await tester.tap(find.byKey(const Key('tour_prompt_skip_btn')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('app_tour_prompt_card')), findsNothing);

    // Buka Profil -> jalankan Tour Praktik Langsung dari Pengaturan
    await tester.tap(find.descendant(
      of: find.byType(ModernBottomNavBar),
      matching: find.text('Profil'),
    ));
    await tester.pumpAndSettle();
    final settingsList = find.byType(Scrollable).first;
    await tester.scrollUntilVisible(
      find.byKey(const Key('settings_start_tour_tile')),
      260,
      scrollable: settingsList,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('settings_start_tour_tile')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    // Langkah 1: Arahkan tap tab Profil (layar terang & bisa langsung di-tap!)
    expect(find.byKey(const Key('app_tour_step_card_open_profile')), findsOneWidget);
    // Tap di LUAR sorotan (misal tab Anggaran) WAJIB diblokir agar tidak salah pencet!
    final anggaranNavCenter = tester.getCenter(find.descendant(
      of: find.byType(ModernBottomNavBar),
      matching: find.text('Anggaran'),
    ));
    await tester.tapAt(anggaranNavCenter);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));
    expect(find.byKey(const Key('app_tour_step_card_open_profile')), findsOneWidget);
    expect(find.text('Dompet'), findsOneWidget); // Tetap di Beranda, tidak pindah ke Anggaran!

    // Tap di DALAM sorotan (tab Profil) WAJIB tembus & lanjut ke Langkah 2!
    await tester.tap(find.descendant(
      of: find.byType(ModernBottomNavBar),
      matching: find.text('Profil'),
    ));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));

    // Langkah 2: Otomatis lanjut -> arahkan tap Kelola Dompet Keuangan
    expect(
      find.byKey(const Key('app_tour_step_card_open_manage_wallets')),
      findsOneWidget,
    );
    await tester.tap(find.text('Kelola Dompet Keuangan'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    // Langkah 3: Masuk halaman Dompet -> arahkan tap Tambah Kartu
    expect(find.byKey(const Key('app_tour_step_card_add_wallet')), findsOneWidget);
    await tester.tap(find.byKey(const Key('wallets_add_fab')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    // Langkah 4: Desain Kartu -> Uji tombol Kembali menutup Wallet Form & halaman Dompet dengan bersih!
    expect(
      find.byKey(const Key('app_tour_step_card_wallet_design')),
      findsOneWidget,
    );
    await tester.tap(find.byKey(const Key('tour_step_prev_btn')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byKey(const Key('app_tour_step_card_add_wallet')), findsOneWidget);
    expect(find.byKey(FimoTourKeys.walletNameField), findsNothing);

    await tester.tap(find.byKey(const Key('tour_step_prev_btn')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(
      find.byKey(const Key('app_tour_step_card_open_manage_wallets')),
      findsOneWidget,
    );

    // Masuk lagi ke Kelola Dompet -> Tambah Kartu -> Desain Kartu -> Nama Dompet
    await tester.pump(const Duration(milliseconds: 250));
    await tester.tap(find.byKey(FimoTourKeys.manageWalletsTile));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byKey(const Key('app_tour_step_card_add_wallet')), findsOneWidget);
    await tester.tap(find.byKey(const Key('wallets_add_fab')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(
      find.byKey(const Key('app_tour_step_card_wallet_design')),
      findsOneWidget,
    );
    await tester.tap(find.byKey(const Key('tour_step_next_btn')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pump(const Duration(milliseconds: 250));
    expect(
      find.byKey(const Key('app_tour_step_card_wallet_name')),
      findsOneWidget,
    );
    await tester.enterText(
      find.byKey(FimoTourKeys.walletNameField),
      'Dompet Tour BCA',
    );
    await tester.pump();
    expect(find.text('Dompet Tour BCA'), findsWidgets);

    // Langkah 6: Nominal Saldo Awal -> 7: Tanggal Awal -> Uji DatePicker otomatis menyembunyikan Tour!
    await tester.tap(find.byKey(const Key('tour_step_next_btn')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(
      find.byKey(const Key('app_tour_step_card_wallet_balance')),
      findsOneWidget,
    );
    await tester.tap(find.byKey(const Key('tour_step_next_btn')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(
      find.byKey(const Key('app_tour_step_card_wallet_date')),
      findsOneWidget,
    );
    await tester.ensureVisible(find.byKey(FimoTourKeys.walletDateField));
    await tester.pump();
    await tester.tap(find.byKey(FimoTourKeys.walletDateField));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    // Saat DatePicker terbuka, overlay Tour WAJIB sembunyi agar tidak menimpa kalender!
    expect(find.byType(DatePickerDialog), findsOneWidget);
    expect(
      find.byKey(const Key('app_tour_step_card_wallet_date')),
      findsNothing,
    );
    // Tutup DatePicker -> Tour otomatis muncul lagi di Langkah 7!
    fimoRootNavigatorKey.currentState?.pop();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(
      find.byKey(const Key('app_tour_step_card_wallet_date')),
      findsOneWidget,
    );

    // Langkah 8: Klik tombol NYATA "Simpan Kartu" -> WAJIB TIDAK LAYAR HITAM & langsung ke Langkah 9 (Aktivitas)!
    await tester.tap(find.byKey(const Key('tour_step_next_btn')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(
      find.byKey(const Key('app_tour_step_card_wallet_save')),
      findsOneWidget,
    );
    await tester.tap(find.byKey(FimoTourKeys.walletSaveBtn));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.byType(ModernBottomNavBar), findsOneWidget);

    // Langkah 9: Arahkan tap tab Aktivitas -> tap tab Aktivitas langsung!
    expect(
      find.byKey(const Key('app_tour_step_card_open_activity_income')),
      findsOneWidget,
    );
    await tester.tap(find.descendant(
      of: find.byType(ModernBottomNavBar),
      matching: find.text('Aktivitas'),
    ));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));

    // Langkah 10: Arahkan tap tombol (+) di Aktivitas -> tap tombol (+) langsung!
    expect(
      find.byKey(const Key('app_tour_step_card_tap_activity_fab')),
      findsOneWidget,
    );
    await tester.tap(find.byKey(const Key('tx_mini_fab_toggle')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));

    // Langkah 11: Muncul Pemasukan / Pengeluaran / Pindah Saldo -> tap Pemasukan langsung!
    expect(
      find.byKey(const Key('app_tour_step_card_tap_income_pill')),
      findsOneWidget,
    );
    await tester.tap(find.byKey(FimoTourKeys.activityIncomePill));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    // Uji Kembali dari Form Pemasukan -> menutup form & membuka kembali pill Pemasukan!
    expect(
      find.byKey(const Key('app_tour_step_card_fill_income_amount')),
      findsOneWidget,
    );
    await tester.tap(find.byKey(const Key('tour_step_prev_btn')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(
      find.byKey(const Key('app_tour_step_card_tap_income_pill')),
      findsOneWidget,
    );
    expect(find.byKey(FimoTourKeys.txAmountField), findsNothing);
    // Buka lagi Form Pemasukan via tap pill Pemasukan
    await tester.tap(find.byKey(FimoTourKeys.activityIncomePill));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    // Langkah 12–16: Form Pemasukan lengkap field-per-field: Nominal -> Kategori (cek dropdown) -> Deskripsi -> Dompet -> Simpan Transaksi NYATA!
    expect(
      find.byKey(const Key('app_tour_step_card_fill_income_amount')),
      findsOneWidget,
    );
    await tester.enterText(find.byKey(FimoTourKeys.txAmountField), '250000');
    await tester.pump();
    await tester.tap(find.byKey(const Key('tour_step_next_btn')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(
      find.byKey(const Key('app_tour_step_card_fill_income_category')),
      findsOneWidget,
    );
    // Tombol Kembali & Lanjut WAJIB menyatu di dalam kartu keterangan (bukan melompat atas-bawah)
    expect(
      find.descendant(
        of: find.byKey(const Key('app_tour_step_card_fill_income_category')),
        matching: find.byKey(const Key('tour_step_prev_btn')),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byKey(const Key('app_tour_step_card_fill_income_category')),
        matching: find.byKey(const Key('tour_step_next_btn')),
      ),
      findsOneWidget,
    );
    // Tap dropdown Kategori -> modal blur terbuka & overlay Tour otomatis sembunyi sementara!
    await tester.tap(find.byKey(FimoTourKeys.txCategoryField));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));
    expect(find.byKey(const Key('fimo_dropdown_modal')), findsOneWidget);
    expect(
      find.byKey(const Key('fimo_dropdown_blur_backdrop')),
      findsOneWidget,
    );
    expect(
      find.byKey(const Key('app_tour_step_card_fill_income_category')),
      findsNothing,
    );
    await tester.tap(find.text('Gaji').last);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));
    expect(find.byKey(const Key('fimo_dropdown_modal')), findsNothing);
    expect(
      find.byKey(const Key('app_tour_step_card_fill_income_category')),
      findsOneWidget,
    );
    await tester.tap(find.byKey(const Key('tour_step_next_btn')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(
      find.byKey(const Key('app_tour_step_card_fill_income_desc')),
      findsOneWidget,
    );
    await tester.enterText(find.byKey(FimoTourKeys.txDescField), 'Gaji Tour');
    await tester.pump();
    await tester.tap(find.byKey(const Key('tour_step_next_btn')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(
      find.byKey(const Key('app_tour_step_card_fill_income_wallet')),
      findsOneWidget,
    );
    await tester.tap(find.byKey(const Key('tour_step_next_btn')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(
      find.byKey(const Key('app_tour_step_card_fill_income_save')),
      findsOneWidget,
    );
    // Tap tombol NYATA Simpan Transaksi -> TIDAK LAYAR HITAM & langsung ke Langkah 17 (Anggaran)!
    await tester.ensureVisible(find.byKey(FimoTourKeys.txSaveBtn));
    await tester.pump();
    await tester.tap(find.byKey(FimoTourKeys.txSaveBtn));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.byType(ModernBottomNavBar), findsOneWidget);

    // Langkah 11: Arahkan tap tab Anggaran -> tap Anggaran langsung!
    expect(
      find.byKey(const Key('app_tour_step_card_open_budget')),
      findsOneWidget,
    );
    await tester.tap(find.descendant(
      of: find.byType(ModernBottomNavBar),
      matching: find.text('Anggaran'),
    ));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));

    // Langkah 12: Sorot tombol + Tambah Anggaran Kebutuhan -> tap Lanjut ke Tabungan
    expect(
      find.byKey(const Key('app_tour_step_card_add_budget_needs')),
      findsOneWidget,
    );
    await tester.tap(find.byKey(const Key('tour_step_next_btn')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    // Langkah 13: Arahkan tap Tabungan di Menu Cepat -> tap Tabungan langsung!
    expect(find.byKey(const Key('app_tour_step_card_open_saving')), findsOneWidget);
    await tester.tap(find.byKey(const Key('dashboard_quick_saving_btn')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    // Langkah 20: Masuk halaman Saving -> Buat Target Tabungan NYATA -> otomatis lanjut ke Langkah 21 (Setor Tabungan)!
    expect(
      find.byKey(const Key('app_tour_step_card_create_saving_goal')),
      findsOneWidget,
    );
    await tester.tap(find.byKey(const Key('saving_add_goal_appbar_btn')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    // Dialog Buat Target terbuka -> overlay Tour otomatis sembunyi!
    expect(
      find.byKey(const Key('app_tour_step_card_create_saving_goal')),
      findsNothing,
    );
    await tester.enterText(find.byType(TextFormField).at(0), 'Dana Darurat');
    await tester.enterText(find.byType(TextFormField).at(1), '1000000');
    await tester.pump();
    await tester.tap(find.text('Simpan'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 450));

    // Otomatis maju ke Langkah 21: Setor Tabungan!
    expect(
      find.byKey(const Key('app_tour_step_card_deposit_saving')),
      findsOneWidget,
    );
    await tester.tap(find.byKey(const Key('tour_step_next_btn')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 450));

    // Langkah 22: Aktivitas -> sorot HANYA tombol (+) bulat -> tap (+)
    expect(
      find.byKey(const Key('app_tour_step_card_tap_activity_fab_expense')),
      findsOneWidget,
    );
    await tester.tap(find.byKey(const Key('tx_mini_fab_toggle')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));

    // Langkah 23: Sorot HANYA tombol merah Pengeluaran -> tap Pengeluaran!
    expect(
      find.byKey(const Key('app_tour_step_card_tap_expense_pill')),
      findsOneWidget,
    );
    await tester.tap(find.byKey(FimoTourKeys.activityExpensePill));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    // Langkah 24–28: Form Pengeluaran lengkap field-per-field: Nominal -> Kategori -> Deskripsi -> Dompet -> Simpan Transaksi NYATA!
    expect(
      find.byKey(const Key('app_tour_step_card_fill_expense_amount')),
      findsOneWidget,
    );
    await tester.enterText(find.byKey(FimoTourKeys.txAmountField), '10000');
    await tester.pump();
    await tester.tap(find.byKey(const Key('tour_step_next_btn')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(
      find.byKey(const Key('app_tour_step_card_fill_expense_category')),
      findsOneWidget,
    );
    await tester.tap(find.byKey(const Key('tour_step_next_btn')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(
      find.byKey(const Key('app_tour_step_card_fill_expense_desc')),
      findsOneWidget,
    );
    await tester.enterText(find.byKey(FimoTourKeys.txDescField), 'Kuota Tour');
    await tester.pump();
    await tester.tap(find.byKey(const Key('tour_step_next_btn')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(
      find.byKey(const Key('app_tour_step_card_fill_expense_wallet')),
      findsOneWidget,
    );
    await tester.tap(find.byKey(const Key('tour_step_next_btn')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(
      find.byKey(const Key('app_tour_step_card_fill_expense_save')),
      findsOneWidget,
    );
    await tester.ensureVisible(find.byKey(FimoTourKeys.txSaveBtn));
    await tester.pump();
    await tester.tap(find.byKey(FimoTourKeys.txSaveBtn));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    // Langkah 29 (TERAKHIR): Otomatis pindah ke tab Anggaran untuk melihat progres anggaran terpotong realtime -> tap Selesai!
    expect(
      find.byKey(const Key('app_tour_step_card_check_budget_result')),
      findsOneWidget,
    );
    await tester.tap(find.byKey(const Key('tour_step_next_btn')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    // Muncul layar animasi Selamat Datang terlebih dahulu sebelum masuk ke Beranda!
    expect(find.byKey(const Key('app_tour_welcome_card')), findsOneWidget);
    expect(find.textContaining('Selamat Datang'), findsOneWidget);
    // Tunggu animasi selesai otomatis (atau bisa klik Masuk ke Beranda) -> otomatis masuk Beranda!
    await tester.pump(const Duration(milliseconds: 2600));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('app_tour_welcome_card')), findsNothing);
    expect(
      find.byKey(const Key('app_tour_step_card_check_budget_result')),
      findsNothing,
    );
    expect(find.text('Dompet'), findsOneWidget);

    // Mini-Tour Kontekstual Otomatis: Pertama kali buka Rek. Koran setelah Tour Utama -> muncul panduan 1x!
    await tester.tap(find.byKey(const Key('dashboard_quick_statement_btn')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(
      find.byKey(const Key('app_tour_step_card_mini_statement_guide')),
      findsOneWidget,
    );
    await tester.tap(find.byKey(const Key('tour_step_next_btn')));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const Key('app_tour_step_card_mini_statement_guide')),
      findsNothing,
    );

    // Keluar & buka Rek. Koran lagi ke-2 kalinya -> TIDAK muncul lagi karena sudah dilihat!
    fimoRootNavigatorKey.currentState?.pop();
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('dashboard_quick_statement_btn')));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const Key('app_tour_step_card_mini_statement_guide')),
      findsNothing,
    );
  });

  testWidgets(
      'Back button from Profil, Anggaran, & Aktivitas returns to Beranda; Back on Beranda shows double-back exit warning',
      (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final testDb = AppDatabase.forTesting(NativeDatabase.memory());
    addTearDown(() => testDb.close());

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          databaseProvider.overrideWithValue(testDb),
          updateCheckProvider.overrideWith((ref) async => null),
          promoAdsProvider.overrideWith(
            (ref) async => const AdsFeedResult(isOnline: false, items: []),
          ),
          onboardingCompletedProvider.overrideWith(
            (ref) => OnboardingCompletedNotifier(initialCompleted: true),
          ),
        ],
        child: const SimpleFinancialPlannerApp(showSplash: false),
      ),
    );
    await tester.pumpAndSettle();

    // Pindah ke Profil -> tekan Back -> wajib kembali ke Beranda!
    await tester.tap(find.descendant(
      of: find.byType(ModernBottomNavBar),
      matching: find.text('Profil'),
    ));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('settings_plan_card')), findsOneWidget);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Dompet'), findsOneWidget);

    // Pindah ke Anggaran -> tekan Back -> kembali ke Beranda!
    await tester.tap(find.descendant(
      of: find.byType(ModernBottomNavBar),
      matching: find.text('Anggaran'),
    ));
    await tester.pumpAndSettle();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Dompet'), findsOneWidget);

    // Pindah ke Aktivitas -> tekan Back -> kembali ke Beranda!
    await tester.tap(find.descendant(
      of: find.byType(ModernBottomNavBar),
      matching: find.text('Aktivitas'),
    ));
    await tester.pumpAndSettle();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Dompet'), findsOneWidget);

    // Di Beranda tekan Back 1x -> muncul warning "Ketuk 2 kali untuk keluar aplikasi"
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('double_back_exit_snackbar')), findsOneWidget);
    expect(find.text('Ketuk 2 kali untuk keluar aplikasi'), findsOneWidget);

    // Cek layar privasi hijau Recent Apps:
    // - inactive (screenshot / panel notif) -> TIDAK muncul
    // - hidden (pindah aplikasi / Recent Apps, sebelum paused membekukan frame) -> MUNCUL layar hijau fimo by daysheet
    // - resumed (balik ke apk) -> langsung hilang lagi
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await tester.pump();
    expect(find.byKey(const Key('fimo_recents_privacy_shield')), findsNothing);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    await tester.pump();
    expect(
      find.byKey(const Key('fimo_recents_privacy_shield')),
      findsOneWidget,
    );

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    expect(find.byKey(const Key('fimo_recents_privacy_shield')), findsNothing);
  });

  testWidgets(
      'ProUpgradeSheet tidak pernah berkedip Rp 99.000 saat memuat harga server & Pengaturan Posisi Menubar menggeser kapsul bawah',
      (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final testDb = AppDatabase.forTesting(NativeDatabase.memory());
    addTearDown(() => testDb.close());
    final priceCompleter = Completer<ProPricingConfig>();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          databaseProvider.overrideWithValue(testDb),
          updateCheckProvider.overrideWith((ref) async => null),
          promoAdsProvider.overrideWith(
            (ref) async => const AdsFeedResult(isOnline: false, items: []),
          ),
          onboardingCompletedProvider.overrideWith(
            (ref) => OnboardingCompletedNotifier(initialCompleted: true),
          ),
          proPricingConfigProvider.overrideWith(
            (ref) => priceCompleter.future,
          ),
          proPaymentMethodsProvider.overrideWith(
            (ref) async {
              await priceCompleter.future;
              return ProPaymentMethodOption.defaults;
            },
          ),
        ],
        child: const SimpleFinancialPlannerApp(showSplash: false),
      ),
    );
    await tester.pumpAndSettle();

    // 1. Pindah ke Profil & buka Upgrade ke Pro saat harga server masih loading
    await tester.tap(find.descendant(
      of: find.byType(ModernBottomNavBar),
      matching: find.text('Profil'),
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('settings_upgrade_pro_btn')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    // WAJIB TIDAK berkedip Rp 99.000 / Rp 125.000 / Hemat 21%! Harus tampil indikator loading
    expect(find.byKey(const Key('pro_price_loading_indicator')), findsOneWidget);
    expect(find.text('Rp 99.000'), findsNothing);
    expect(find.text('Rp 125.000'), findsNothing);
    expect(find.text('Hemat 21%'), findsNothing);
    expect(find.text('Memuat Harga...'), findsOneWidget);

    // Selesaikan respons server (Rp 29.800 / coret Rp 35.000) -> langsung tampil akurat!
    priceCompleter.complete(
      ProPricingConfig.tryParse({
        'enabled': true,
        'currency': 'IDR',
        'price_idr': 35000,
        'discounted_price_idr': 29800,
        'flash_sale_enabled': false,
        'checkout_url': 'https://lynk.id/daysheet/fimo-pro',
      }),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('pro_price_loading_indicator')), findsNothing);
    expect(find.text('Rp 29.800'), findsOneWidget);
    expect(find.text('Rp 35.000'), findsOneWidget);
    expect(find.text('Hemat 15%'), findsOneWidget);
    expect(find.text('Rp 99.000'), findsNothing);

    // Tutup sheet Upgrade ke Pro
    Navigator.of(tester.element(find.byKey(const Key('pro_upgrade_sheet_header'))))
        .pop();
    await tester.pumpAndSettle();

    // 2. Uji Pengaturan Posisi Menubar Bawah: tarik langsung atas-bawah + kunci posisi aman gestur
    final settingsScrollable = find
        .descendant(
          of: find.byKey(const PageStorageKey<String>('settings_list_scroll')),
          matching: find.byType(Scrollable),
        )
        .first;
    await tester.scrollUntilVisible(
      find.byKey(const Key('settings_navbar_reposition_btn')),
      240,
      scrollable: settingsScrollable,
    );
    await tester.pumpAndSettle();

    final standardY =
        tester.getTopLeft(find.byKey(const Key('modern_bottom_nav_capsule'))).dy;

    // Mode normal (terkunci): drag vertikal di kapsul TIDAK boleh menggeser menubar (aman untuk gestur layar penuh)
    await tester.drag(
      find.byKey(const Key('modern_bottom_nav_capsule')),
      const Offset(0, -36),
    );
    await tester.pumpAndSettle();
    expect(
      tester.getTopLeft(find.byKey(const Key('modern_bottom_nav_capsule'))).dy,
      closeTo(standardY, 0.5),
    );

    // Aktifkan mode Geser Langsung Atas-Bawah
    await tester.tap(find.byKey(const Key('settings_navbar_reposition_btn')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('navbar_reposition_toolbar')), findsOneWidget);

    // Tarik kapsul ke atas 32px -> kapsul ikut naik (Y berkurang)
    await tester.drag(
      find.byKey(const Key('navbar_reposition_drag_surface')),
      const Offset(0, -32),
    );
    await tester.pumpAndSettle();
    final draggedUpY =
        tester.getTopLeft(find.byKey(const Key('modern_bottom_nav_capsule'))).dy;
    expect(draggedUpY, lessThan(standardY - 15));

    // Tarik kapsul jauh ke bawah -> benar-benar bisa sampai mentok bawah layar (4dp dari tepi bawah 844)
    await tester.drag(
      find.byKey(const Key('navbar_reposition_drag_surface')),
      const Offset(0, 120),
    );
    await tester.pumpAndSettle();
    final bottomEdgeY = tester
        .getBottomLeft(find.byKey(const Key('modern_bottom_nav_capsule')))
        .dy;
    expect(bottomEdgeY, greaterThanOrEqualTo(838.0));

    // Tekan Simpan -> toolbar hilang & posisi mentok bawah terkunci
    await tester.tap(find.byKey(const Key('navbar_reposition_save_btn')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('navbar_reposition_toolbar')), findsNothing);
    expect(
      tester
          .getBottomLeft(find.byKey(const Key('modern_bottom_nav_capsule')))
          .dy,
      closeTo(bottomEdgeY, 1.5),
    );

    // Tekan Reset -> kembali ke posisi standar (+10 dp)
    await tester.tap(find.byKey(const Key('settings_navbar_reset_btn')));
    await tester.pumpAndSettle();
    expect(
      tester.getTopLeft(find.byKey(const Key('modern_bottom_nav_capsule'))).dy,
      closeTo(standardY, 1.5),
    );
  });

  testWidgets(
      'CategoryRankingBarChart (Pengeluaran Terboros) menampilkan 7 label kategori miring dengan ellipsis tanpa bertumpuk',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final names = [
      'Orang Tua',
      'Personal',
      'Makan & Minum',
      'Listrik',
      'Transportasi',
      'Nongkrong',
      'Biaya Admin Bank',
    ];
    final amounts = [800000, 250000, 250000, 200000, 68400, 25000, 20000];
    final total = amounts.reduce((a, b) => a + b);
    final items = List.generate(
      names.length,
      (i) => CategoryAmountTotal(
        category: Category(
          id: i + 1,
          name: names[i],
          type: 'expense',
          expenseSubType: 'needs',
          iconName: 'favorite',
          colorHex: 0xFF2563EB,
          isActive: true,
          createdAt: DateTime(2026, 12, 1),
        ),
        amount: amounts[i],
        percentage: (amounts[i] / total) * 100,
      ),
    );

    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              padding: const EdgeInsets.all(14),
              child: CategoryRankingBarChart(
                title: 'Pengeluaran Terboros',
                subtitle: 'Diurutkan dari terbesar hingga terkecil',
                items: items,
                emptyMessage: 'Kosong',
                defaultBarColor: AppColors.expense,
                showExpenseSubBadge: true,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Semua 7 label sumbu-X ter-render dengan overflow ellipsis dan Transform.rotate miring
    for (var i = 0; i < names.length; i++) {
      final labelFinder = find.byKey(ValueKey<String>('category_bar_x_label_$i'));
      expect(labelFinder, findsOneWidget);
      final textWidget = tester.widget<Text>(labelFinder);
      expect(textWidget.overflow, TextOverflow.ellipsis);
      expect(
        find.ancestor(of: labelFinder, matching: find.byType(Transform)),
        findsWidgets,
      );
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'iOS edition renders unified fimo design (same capsule nav bar & layout as Android) across all tabs in Light & Dark without overflow',
      (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(393, 852); // iPhone 15 Pro dimensions
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final testDb = AppDatabase.forTesting(NativeDatabase.memory());
    addTearDown(() => testDb.close());

    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    addTearDown(() {
      debugDefaultTargetPlatformOverride = null;
    });

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          databaseProvider.overrideWithValue(testDb),
          updateCheckProvider.overrideWith((ref) async => null),
          promoAdsProvider.overrideWith(
            (ref) async => const AdsFeedResult(isOnline: false, items: []),
          ),
          onboardingCompletedProvider.overrideWith(
            (ref) => OnboardingCompletedNotifier(initialCompleted: true),
          ),
        ],
        child: const SimpleFinancialPlannerApp(showSplash: false),
      ),
    );
    await tester.pumpAndSettle();

    // 1. iOS memakai tampilan seragam fimo (ModernBottomNavBar & tema identik Android)
    expect(find.byType(ModernBottomNavBar), findsOneWidget);
    expect(find.byKey(const Key('modern_bottom_nav_capsule')), findsOneWidget);

    // 2. Pindah ke Aktivitas & Anggaran -> render mulus tanpa overflow
    await tester.tap(find.descendant(
      of: find.byType(ModernBottomNavBar),
      matching: find.text('Aktivitas'),
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.descendant(
      of: find.byType(ModernBottomNavBar),
      matching: find.text('Anggaran'),
    ));
    await tester.pumpAndSettle();

    // 3. Pindah ke Profil -> tanpa badge iOS terpisah & tetap support Gelap/Terang
    await tester.tap(find.descendant(
      of: find.byType(ModernBottomNavBar),
      matching: find.text('Profil'),
    ));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('settings_ios_edition_badge')), findsNothing);

    final settingsScrollable = find
        .descendant(
          of: find.byKey(const PageStorageKey<String>('settings_list_scroll')),
          matching: find.byType(Scrollable),
        )
        .first;
    await tester.scrollUntilVisible(
      find.text('Gelap'),
      240,
      scrollable: settingsScrollable,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Gelap'));
    await tester.pumpAndSettle();
    expect(find.byType(ModernBottomNavBar), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'PrivacyShieldGuard suppresses green shield while picking & circular Profile Photo Cropper pans, zooms and exports 512x512 PNG',
      (WidgetTester tester) async {
    // 1. Verifikasi PrivacyShieldGuard menyembunyikan layar hijau selama picker terbuka
    expect(PrivacyShieldGuard.isSuppressed, isFalse);
    await tester.runAsync(() async {
      await PrivacyShieldGuard.runWithoutShield(() async {
        expect(PrivacyShieldGuard.isSuppressed, isTrue);
      });
    });
    expect(PrivacyShieldGuard.isSuppressed, isFalse);

    // 2. Siapkan gambar uji PNG 320x200
    final sample = img_pkg.Image(width: 320, height: 200);
    img_pkg.fill(sample, color: img_pkg.ColorRgba8(16, 185, 129, 255));
    final sampleBytes = Uint8List.fromList(img_pkg.encodePng(sample));

    Uint8List? croppedResult;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(
          body: Builder(
            builder: (ctx) => Center(
              child: FilledButton(
                key: const Key('open_cropper_test_btn'),
                onPressed: () async {
                  croppedResult = await showProfilePhotoCropper(
                    ctx,
                    imageBytes: sampleBytes,
                    strings: const AppStrings(AppLanguage.id),
                  );
                },
                child: const Text('Buka Cropper'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('open_cropper_test_btn')));
    await tester.pump();
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 220)),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('profile_photo_cropper_page')), findsOneWidget);
    expect(
      find.byKey(const Key('profile_cropper_gesture_area')),
      findsOneWidget,
    );

    // Geser foto + zoom dengan slider + tekan Potong & Gunakan
    await tester.drag(
      find.byKey(const Key('profile_cropper_gesture_area')),
      const Offset(40, -25),
    );
    await tester.pump();

    final sliderFinder = find.byKey(const Key('profile_cropper_zoom_slider'));
    await tester.tapAt(tester.getCenter(sliderFinder));
    await tester.pump();

    await tester.tap(find.byKey(const Key('profile_cropper_confirm_btn')));
    await tester.pump();
    await tester.runAsync(() async {
      for (var i = 0; i < 40 && croppedResult == null; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 100));
      }
    });
    await tester.pumpAndSettle();

    expect(croppedResult, isNotNull);
    final decoded = img_pkg.decodePng(croppedResult!);
    expect(decoded, isNotNull);
    expect(decoded!.width, 512);
    expect(decoded.height, 512);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'Tapping profile photo opens WhatsApp-style full-screen viewer with top-right Pencil edit sheet and delete confirmation',
      (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(393, 852);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final testDb = AppDatabase.forTesting(NativeDatabase.memory());
    addTearDown(() => testDb.close());

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          databaseProvider.overrideWithValue(testDb),
          updateCheckProvider.overrideWith((ref) async => null),
          promoAdsProvider.overrideWith(
            (ref) async => const AdsFeedResult(isOnline: false, items: []),
          ),
          onboardingCompletedProvider.overrideWith(
            (ref) => OnboardingCompletedNotifier(initialCompleted: true),
          ),
        ],
        child: const SimpleFinancialPlannerApp(showSplash: false),
      ),
    );
    await tester.pumpAndSettle();

    // 1. Pindah ke tab Profil -> buka Edit Profil & Avatar
    await tester.tap(find.descendant(
      of: find.byType(ModernBottomNavBar),
      matching: find.text('Profil'),
    ));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('profile_avatar_edit_btn')));
    await tester.pumpAndSettle();
    expect(find.text('Edit Profil & Avatar'), findsOneWidget);

    // 2. Pilih preset avatar "Kasual" lalu ketuk foto profil bulat -> buka Full-Screen Viewer
    await tester.tap(find.text('Kasual'));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('profile_avatar_tap_target')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('profile_photo_viewer_page')), findsOneWidget);
    expect(find.text('Foto profil'), findsOneWidget);
    expect(find.byKey(const Key('profile_viewer_edit_btn')), findsOneWidget);

    // 3. Ketuk ikon Pensil di kanan atas -> buka sheet aksi ala WA (Galeri & ikon Hapus)
    await tester.tap(find.byKey(const Key('profile_viewer_edit_btn')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('profile_photo_source_sheet')), findsOneWidget);
    expect(find.byKey(const Key('profile_source_gallery_btn')), findsOneWidget);
    expect(find.byKey(const Key('profile_photo_delete_btn')), findsOneWidget);

    // 4. Ketuk ikon Hapus -> konfirmasi "Hapus foto profil?" -> viewer menutup bersih
    await tester.tap(find.byKey(const Key('profile_photo_delete_btn')));
    await tester.pumpAndSettle();
    expect(find.text('Hapus foto profil?'), findsOneWidget);

    await tester.tap(find.byKey(const Key('profile_delete_confirm_btn')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('profile_photo_viewer_page')), findsNothing);
    expect(find.text('Edit Profil & Avatar'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'Export PDF/Excel buttons match size identically & English mode translates Activity empty state and Budget + Add cleanly',
      (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({'fimo_app_language_v1': 'en'});
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final testDb = AppDatabase.forTesting(NativeDatabase.memory());
    addTearDown(() => testDb.close());

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          databaseProvider.overrideWithValue(testDb),
          updateCheckProvider.overrideWith((ref) async => null),
          promoAdsProvider.overrideWith(
            (ref) async => const AdsFeedResult(isOnline: false, items: []),
          ),
          onboardingCompletedProvider.overrideWith(
            (ref) => OnboardingCompletedNotifier(initialCompleted: true),
          ),
        ],
        child: const SimpleFinancialPlannerApp(showSplash: false),
      ),
    );
    await tester.pumpAndSettle();

    // 1. Tab Profile -> pastikan tombol Export Excel & Export PDF ukurannya identik
    await tester.tap(find.descendant(
      of: find.byType(ModernBottomNavBar),
      matching: find.text('Profile'),
    ));
    await tester.pumpAndSettle();

    final settingsScrollable = find
        .descendant(
          of: find.byKey(const PageStorageKey<String>('settings_list_scroll')),
          matching: find.byType(Scrollable),
        )
        .first;
    await tester.scrollUntilVisible(
      find.byKey(const Key('settings_export_excel_btn')),
      220,
      scrollable: settingsScrollable,
    );
    await tester.pumpAndSettle();

    final excelSize = tester.getSize(
      find.byKey(const Key('settings_export_excel_btn')),
    );
    final pdfSize = tester.getSize(
      find.byKey(const Key('settings_export_pdf_btn')),
    );
    expect(excelSize.height, closeTo(pdfSize.height, 0.5));
    expect(excelSize.width, closeTo(pdfSize.width, 0.5));

    // 2. Tab Activity posisi kosong -> 100% English (MON..SUN, Show All, No records, Add Income/Expense)
    await tester.tap(find.descendant(
      of: find.byType(ModernBottomNavBar),
      matching: find.text('Activity'),
    ));
    await tester.pumpAndSettle();

    expect(find.text('MON'), findsOneWidget);
    expect(find.text('SEN'), findsNothing);
    expect(find.text('Show All'), findsOneWidget);
    expect(find.text('Tampilkan Semua'), findsNothing);

    final txScrollable = find
        .descendant(
          of: find.byKey(const PageStorageKey<String>('transactions_list_scroll')),
          matching: find.byType(Scrollable),
        )
        .first;
    await tester.scrollUntilVisible(
      find.byKey(const Key('activity_empty_state_card')),
      200,
      scrollable: txScrollable,
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('No records on'), findsOneWidget);
    expect(find.textContaining('Belum ada catatan'), findsNothing);
    expect(find.text('Add Income'), findsOneWidget);
    expect(find.text('Add Expense'), findsOneWidget);

    // 3. Tab Budget -> tombol + Add (bukan + Tambah) & label of Rp
    await tester.tap(find.descendant(
      of: find.byType(ModernBottomNavBar),
      matching: find.text('Budget'),
    ));
    await tester.pumpAndSettle();

    final budgetScrollable = find
        .descendant(
          of: find.byKey(const PageStorageKey<String>('budget_list_scroll')),
          matching: find.byType(Scrollable),
        )
        .first;
    await tester.scrollUntilVisible(
      find.byKey(FimoTourKeys.budgetAddNeedsBtn),
      200,
      scrollable: budgetScrollable,
    );
    await tester.pumpAndSettle();

    expect(
      find.descendant(
        of: find.byKey(FimoTourKeys.budgetAddNeedsBtn),
        matching: find.text('Add'),
      ),
      findsOneWidget,
    );
    expect(find.text('Tambah'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'Skeleton screens render cleanly during loading and AnimatedCurrencyText updates balance instantly without rolling counter',
      (WidgetTester tester) async {
    // 1. Uji Skeleton widgets pada mode terang & gelap tanpa exception
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: const Scaffold(
          body: SingleChildScrollView(
            child: Column(
              children: [
                DashboardWalletSkeleton(),
                SizedBox(height: 12),
                DashboardSummarySkeleton(),
                SizedBox(height: 12),
                BudgetSkeleton(),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 250));
    expect(find.byKey(const Key('dashboard_wallet_skeleton')), findsOneWidget);
    expect(find.byKey(const Key('dashboard_summary_skeleton')), findsOneWidget);
    expect(find.byKey(const Key('budget_skeleton')), findsOneWidget);

    // 2. Uji AnimatedCurrencyText langsung menampilkan Rp 2.500.000 tanpa efek count,
    //    langsung terupdate saat nominal berubah, serta mendukung mode sembunyi (masked)
    final amountNotifier = ValueNotifier<int>(2500000);
    final maskNotifier = ValueNotifier<bool>(false);
    addTearDown(amountNotifier.dispose);
    addTearDown(maskNotifier.dispose);

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(
          body: Center(
            child: ValueListenableBuilder<int>(
              valueListenable: amountNotifier,
              builder: (_, amt, _) => ValueListenableBuilder<bool>(
                valueListenable: maskNotifier,
                builder: (_, masked, _) => AnimatedCurrencyText(
                  key: const Key('test_currency_counter'),
                  amount: amt,
                  masked: masked,
                ),
              ),
            ),
          ),
        ),
      ),
    );

    // Langsung tampil Rp 2.500.000 pada frame pertama (tanpa efek count/bergulir)
    expect(find.text('Rp 2.500.000'), findsOneWidget);

    // Saat nominal berubah (mis. ada pengeluaran/pemasukan) langsung berubah instan
    amountNotifier.value = 1750000;
    await tester.pump();
    expect(find.text('Rp 1.750.000'), findsOneWidget);

    // Mode sembunyi -> tampil Rp •••••••
    maskNotifier.value = true;
    await tester.pump();
    expect(find.text('Rp •••••••'), findsOneWidget);

    // Buka mata kembali -> langsung tampil Rp 1.750.000 tanpa efek count
    maskNotifier.value = false;
    await tester.pump();
    expect(find.text('Rp 1.750.000'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'Factory Reset saves 7-day Undo snapshot that restores all SQLite data, profile & Pro plan, while Permanent Delete leaves zero Undo trace',
      (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final testDb = AppDatabase.forTesting(NativeDatabase.memory());
    addTearDown(() => testDb.close());
    final repo = FinanceRepository(testDb);

    // 1. Seed data nyata user: dompet custom, transaksi, target saving
    final pmId = await repo.createPaymentMethod(
      name: 'Dompet BCA Undo',
      cardType: 'Debit',
      initialBalance: 2000000,
      initialBalanceDate: DateTime(2026, 12, 1),
    );
    final incCats = await repo.getCategories(type: 'income');
    await repo.addTransaction(
      type: 'income',
      date: DateTime(2026, 12, 15),
      categoryId: incCats.first.id,
      amount: 5000000,
      description: 'Gaji Undo Test',
      paymentMethodId: pmId,
    );
    await repo.createSavingGoal(name: 'Dana Darurat Undo', targetAmount: 10000000);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          databaseProvider.overrideWithValue(testDb),
          updateCheckProvider.overrideWith((ref) async => null),
          promoAdsProvider.overrideWith(
            (ref) async => const AdsFeedResult(isOnline: false, items: []),
          ),
          onboardingCompletedProvider.overrideWith(
            (ref) => OnboardingCompletedNotifier(initialCompleted: true),
          ),
          appPlanProvider.overrideWith(
            (ref) => AppPlanNotifier(initialTier: AppPlanTier.pro),
          ),
        ],
        child: const SimpleFinancialPlannerApp(showSplash: false),
      ),
    );
    await tester.pumpAndSettle();

    // Set nama profil custom + persist Pro plan ke SharedPreferences
    final container = ProviderScope.containerOf(
      tester.element(find.byType(ModernBottomNavBar)),
    );
    await container
        .read(userProfileProvider.notifier)
        .updateProfile(displayName: 'Dandi Undo');
    await container.read(appPlanProvider.notifier).setPlanTier(AppPlanTier.pro);
    await tester.pumpAndSettle();

    // 2. Masuk ke Profil -> Hapus Data Aplikasi (Reset Awal) mode aman (default Undo 7 hari)
    await tester.tap(find.descendant(
      of: find.byType(ModernBottomNavBar),
      matching: find.text('Profil'),
    ));
    await tester.pumpAndSettle();

    final settingsScrollable = find
        .descendant(
          of: find.byKey(const PageStorageKey<String>('settings_list_scroll')),
          matching: find.byType(Scrollable),
        )
        .first;
    await tester.scrollUntilVisible(
      find.byKey(const Key('settings_reset_all_data_btn')),
      260,
      scrollable: settingsScrollable,
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('settings_reset_all_data_btn')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('reset_permanent_checkbox')), findsOneWidget);
    await tester.tap(find.byKey(const Key('confirm_reset_all_data_btn')));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump(const Duration(milliseconds: 3600));
    await tester.pump(const Duration(milliseconds: 300));

    // Verifikasi data benar-benar terhapus & banner Undo muncul di Onboarding!
    expect(find.byType(OnboardingScreen), findsOneWidget);
    expect(find.byKey(const Key('onboarding_undo_reset_banner')), findsOneWidget);
    expect((await repo.getSavingGoals()).isEmpty, isTrue);
    expect((await repo.getPaymentMethods()).length, 1);

    // 3. Klik Undo -> Konfirmasi Pulihkan Sekarang -> Seluruh data & profil & Pro kembali 100%!
    await tester.tap(find.byKey(const Key('onboarding_undo_reset_btn')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('confirm_undo_reset_btn')), findsOneWidget);
    await tester.tap(find.byKey(const Key('confirm_undo_reset_btn')));
    await tester.pumpAndSettle();

    expect(find.byType(OnboardingScreen), findsNothing);
    expect(find.byType(ModernBottomNavBar), findsOneWidget);
    expect(
      (await repo.getPaymentMethods()).any((m) => m.name == 'Dompet BCA Undo'),
      isTrue,
    );
    expect(
      (await repo.getSavingGoals()).any((g) => g.name == 'Dana Darurat Undo'),
      isTrue,
    );
    expect(
      (await testDb.select(testDb.transactions).get())
          .any((t) => t.description == 'Gaji Undo Test'),
      isTrue,
    );
    expect(container.read(userProfileProvider).displayName, 'Dandi Undo');
    expect(container.read(appPlanProvider), AppPlanTier.pro);
    expect(await ResetUndoService.loadAvailableMeta(), isNull);

    // 4. Uji Reset Permanen (centang checkbox Hapus permanen) -> TIDAK ada banner Undo!
    await tester.tap(find.descendant(
      of: find.byType(ModernBottomNavBar),
      matching: find.text('Profil'),
    ));
    await tester.pumpAndSettle();

    final settingsScrollable2 = find
        .descendant(
          of: find.byKey(const PageStorageKey<String>('settings_list_scroll')),
          matching: find.byType(Scrollable),
        )
        .first;
    await tester.scrollUntilVisible(
      find.byKey(const Key('settings_reset_all_data_btn')),
      260,
      scrollable: settingsScrollable2,
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('settings_reset_all_data_btn')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('reset_permanent_checkbox')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('confirm_reset_all_data_btn')));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump(const Duration(milliseconds: 3600));
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.byType(OnboardingScreen), findsOneWidget);
    expect(find.byKey(const Key('onboarding_undo_reset_banner')), findsNothing);
    expect(await ResetUndoService.loadAvailableMeta(), isNull);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'Wallet drag-reorder & Default Wallet marker propagate across Kelola Dompet, TransactionFormSheet, WalletTransferSheet & Reset Undo',
      (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    final testDb = AppDatabase.forTesting(NativeDatabase.memory());
    addTearDown(() => testDb.close());
    final repo = FinanceRepository(testDb);
    final now = DateTime.now();

    final initialMethods = await repo.getPaymentMethods();
    final cashId = initialMethods.first.id;
    final mandiriId = await repo.createPaymentMethod(
      name: 'Mandiri',
      initialBalance: 8750307,
      initialBalanceDate: now,
      cardStyle: 'mandiri_navy',
      cardType: 'Debit',
    );
    final shopeeId = await repo.createPaymentMethod(
      name: 'Shopeepay',
      initialBalance: 500000,
      initialBalanceDate: now,
      cardStyle: 'seabank_coral',
      cardType: 'E-Wallet',
    );

    final container = ProviderContainer(
      overrides: [
        databaseProvider.overrideWithValue(testDb),
        updateCheckProvider.overrideWith((ref) async => null),
        promoAdsProvider.overrideWith(
          (ref) async => const AdsFeedResult(isOnline: false, items: []),
        ),
        onboardingCompletedProvider.overrideWith(
          (ref) => OnboardingCompletedNotifier(initialCompleted: true),
        ),
      ],
    );
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const SimpleFinancialPlannerApp(showSplash: false),
      ),
    );
    await tester.pumpAndSettle();

    // 1. Buka Profil -> Kelola Dompet Keuangan
    await tester.tap(find.descendant(
      of: find.byType(ModernBottomNavBar),
      matching: find.text('Profil'),
    ));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Kelola Dompet Keuangan'));
    await tester.pumpAndSettle();

    // Default awal mengikuti kartu #1 (Dompet Tunai)
    expect(find.byKey(const Key('wallets_active_default_badge')), findsOneWidget);
    expect(find.text('Default Input: Dompet Tunai'), findsOneWidget);
    expect(find.byKey(Key('wallet_default_badge_$cashId')), findsOneWidget);
    expect(find.byKey(Key('wallet_set_default_btn_$mandiriId')), findsOneWidget);

    // 2. Drag langsung pada kartu Mandiri (0ms tanpa nahan lama, langsung klik & geser naik melewati Dompet Tunai)
    final mandiriCard = find.byKey(ValueKey('wallet_card_item_$mandiriId'));
    final cashCard = find.byKey(ValueKey('wallet_card_item_$cashId'));
    expect(mandiriCard, findsOneWidget);
    expect(cashCard, findsOneWidget);
    // Pastikan tidak ada teks "Default" di dalam PaymentBankCard (desain kartu tetap bersih)
    expect(
      find.descendant(
        of: find.byType(PaymentBankCard),
        matching: find.text('Default'),
      ),
      findsNothing,
    );
    final startPos = tester.getCenter(mandiriCard);
    final targetPos = Offset(startPos.dx, tester.getTopLeft(cashCard).dy + 20);
    final dragGesture = await tester.startGesture(startPos);
    const steps = 12;
    for (var i = 1; i <= steps; i++) {
      final pos = Offset.lerp(startPos, targetPos, i / steps)!;
      await dragGesture.moveTo(pos);
      await tester.pump(const Duration(milliseconds: 24));
    }
    await dragGesture.up();
    await tester.pumpAndSettle();

    final reorderedBalances =
        await container.read(paymentMethodBalancesProvider.future);
    expect(
      reorderedBalances.map((b) => b.paymentMethod.id).toList(),
      [mandiriId, cashId, shopeeId],
    );
    // Karena belum ada bank yang dikunci default, geser Mandiri ke #1 otomatis menjadikannya Default Input
    expect(find.text('Default Input: Mandiri'), findsOneWidget);
    expect(find.byKey(Key('wallet_default_badge_$mandiriId')), findsOneWidget);

    // Pastikan tap biasa pada kartu TETAP membuka form Edit Dompet Keuangan
    await tester.tap(find.descendant(
      of: find.byKey(ValueKey('wallet_card_item_$mandiriId')),
      matching: find.byType(PaymentBankCard),
    ));
    await tester.pumpAndSettle();
    expect(find.text('Edit Dompet Keuangan'), findsOneWidget);
    await tester.tap(find.byIcon(Icons.close_rounded).last);
    await tester.pumpAndSettle();

    // 3. Tandai Shopeepay (#3) secara eksplisit sebagai Dompet Default (scroll via area ringkasan atas)
    final setShopeeDefaultBtn =
        find.byKey(Key('wallet_set_default_btn_$shopeeId'));
    final summaryCardArea = find.byKey(const Key('wallets_active_default_badge'));
    if (tester.widgetList(setShopeeDefaultBtn).isEmpty) {
      await tester.drag(summaryCardArea, const Offset(0, -260));
      await tester.pumpAndSettle();
    }
    await tester.ensureVisible(setShopeeDefaultBtn);
    await tester.pumpAndSettle();
    await tester.tap(setShopeeDefaultBtn);
    await tester.pumpAndSettle();

    expect(container.read(defaultWalletIdProvider), shopeeId);
    expect(find.byKey(Key('wallet_default_badge_$shopeeId')), findsOneWidget);
    // Scroll balik ke atas -> ringkasan menunjukkan Default Input: Shopeepay
    final scrollableState =
        tester.state<ScrollableState>(find.byType(Scrollable).first);
    scrollableState.position.jumpTo(0);
    await tester.pumpAndSettle();
    expect(find.text('Default Input: Shopeepay'), findsOneWidget);

    // 4. Verifikasi TransactionFormSheet (Pemasukan & Pengeluaran) otomatis memilih Shopeepay
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: AppTheme.light(),
          home: Scaffold(
            body: TransactionFormSheet(
              key: const ValueKey('tx_form_income_default_check'),
              initialType: 'income',
              initialDate: now,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Tujuan Dompet'), findsOneWidget);
    expect(
      find.textContaining('Shopeepay (Default • Saldo:'),
      findsOneWidget,
    );

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: AppTheme.light(),
          home: Scaffold(
            body: TransactionFormSheet(
              key: const ValueKey('tx_form_expense_default_check'),
              initialType: 'expense',
              initialDate: now,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Sumber Dompet'), findsOneWidget);
    expect(
      find.textContaining('Shopeepay (Default • Saldo:'),
      findsOneWidget,
    );

    // 5. Verifikasi WalletTransferSheet otomatis memilih Shopeepay (Asal) -> Mandiri (Tujuan #1 di urutan)
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: AppTheme.light(),
          home: Scaffold(
            body: WalletTransferSheet(initialDate: now),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(
      find.textContaining('Shopeepay (Default • Bebas:'),
      findsOneWidget,
    );
    expect(
      find.textContaining('Mandiri (Saldo:'),
      findsOneWidget,
    );

    // 6. Verifikasi fallback saat dompet default dihapus -> kembali ke urutan #1 (Mandiri)
    expect(
      resolveDefaultWalletId([mandiriId, cashId], shopeeId),
      mandiriId,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'Option 1 2-stage payout: Hitung sebagai Penghasilan toggle on Income & Transfer, Penghasilan vs Semua Uang Masuk switcher, Selection Total & Tabungan filter',
      (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    final testDb = AppDatabase.forTesting(NativeDatabase.memory());
    addTearDown(() => testDb.close());
    final repo = FinanceRepository(testDb);
    final now = DateTime.now();

    final danaId = await repo.createPaymentMethod(
      name: 'DANA',
      initialBalance: 1500000,
      initialBalanceDate: now,
      cardStyle: 'dana_azure',
      cardType: 'E-Wallet',
    );
    final mandiriId = await repo.createPaymentMethod(
      name: 'Mandiri',
      initialBalance: 0,
      initialBalanceDate: now,
      cardStyle: 'mandiri_navy',
      cardType: 'Debit',
    );
    final endorseCatId = await repo.createCategory(
      name: 'Endorse',
      type: 'income',
      iconName: 'business',
      colorHex: 0xFF10B981,
    );
    final gajiCats = await repo.getCategories(type: 'income');
    final gajiCatId = gajiCats.firstWhere((c) => c.name == 'Gaji').id;

    final container = ProviderContainer(
      overrides: [
        databaseProvider.overrideWithValue(testDb),
        updateCheckProvider.overrideWith((ref) async => null),
        promoAdsProvider.overrideWith(
          (ref) async => const AdsFeedResult(isOnline: false, items: []),
        ),
        onboardingCompletedProvider.overrideWith(
          (ref) => OnboardingCompletedNotifier(initialCompleted: true),
        ),
      ],
    );
    addTearDown(container.dispose);

    // 1. Tahap 1 (Dompet Penampungan): Input "WD affiliate tiktok" +Rp 50.088 ke DANA via UI dengan saklar "Hitung sebagai Penghasilan?" OFF
    await container
        .read(defaultWalletIdProvider.notifier)
        .setDefaultWalletId(danaId);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          key: const ValueKey('stage1_income_app'),
          theme: AppTheme.light(),
          home: Scaffold(
            body: TransactionFormSheet(
              initialType: 'income',
              initialDate: now,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('tx_income_subtype_pill')), findsOneWidget);
    expect(find.text('Jenis Pemasukan'), findsOneWidget);
    expect(find.text('Penghasilan'), findsOneWidget);
    expect(find.text('Pendapatan'), findsOneWidget);

    await tester.tap(find.text('Pendapatan'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(FimoTourKeys.txAmountField), '50088');
    await tester.enterText(
      find.byKey(FimoTourKeys.txDescField),
      'WD affiliate tiktok',
    );
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.byKey(FimoTourKeys.txSaveBtn));
    await tester.tap(find.byKey(FimoTourKeys.txSaveBtn));
    await tester.pumpAndSettle();

    // Tambahkan 2 pemasukan gajian biasa (default countAsIncome = true) ke Mandiri
    await repo.addTransaction(
      type: 'income',
      date: now,
      description: 'Gajian Lynkid',
      categoryId: gajiCatId,
      amount: 4325670,
      paymentMethodId: mandiriId,
    );
    await repo.addTransaction(
      type: 'income',
      date: now,
      description: 'Gajian desember',
      categoryId: gajiCatId,
      amount: 126000,
      paymentMethodId: mandiriId,
    );

    // 2. Tahap 2 (Cairkan Gajian dari DANA -> Mandiri): Buka WalletTransferSheet & aktifkan "Catat Pemasukan" untuk Gajian Endorse Rp 250.000
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          key: const ValueKey('stage2_transfer_app'),
          theme: AppTheme.light(),
          home: Scaffold(
            body: WalletTransferSheet(
              initialDate: now,
              initialFromMethodId: danaId,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Hanya Pindah'), findsOneWidget);
    expect(find.text('Catat Penghasilan'), findsOneWidget);
    expect(find.text('Kategori Pemasukan'), findsNothing);

    await tester.tap(find.text('Catat Penghasilan'));
    await tester.pumpAndSettle();
    expect(find.text('Kategori Pemasukan'), findsOneWidget);

    await tester.tap(find.byType(FimoDropdownField<int>).first);
    await tester.pumpAndSettle();
    final modalScroll = find.descendant(
      of: find.byKey(const Key('fimo_dropdown_modal')),
      matching: find.byType(Scrollable),
    );
    await tester.scrollUntilVisible(
      find.text('Endorse'),
      120,
      scrollable: modalScroll.first,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Endorse').last);
    await tester.pumpAndSettle();

    await tester.tap(find.byType(FimoDropdownField<int>).last);
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('Mandiri (Saldo:').last);
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byKey(const Key('transfer_amount_input')),
      '250000',
    );
    await tester.enterText(
      find.byKey(const Key('transfer_desc_input')),
      'Gajian Endorse',
    );
    await tester.pumpAndSettle();

    final submitBtn = find.byKey(const Key('transfer_submit_btn'));
    await tester.ensureVisible(submitBtn);
    await tester.tap(submitBtn);
    await tester.pumpAndSettle();

    // Tambahkan 2 transfer gajian lainnya + 1 transfer "Hanya Pindah" + 1 setoran Tabungan
    await repo.addWalletTransfer(
      date: now,
      fromPaymentMethodId: danaId,
      toPaymentMethodId: mandiriId,
      amount: 820000,
      description: 'Gajian custom',
      incomeCategoryId: gajiCatId,
    );
    await repo.addWalletTransfer(
      date: now,
      fromPaymentMethodId: danaId,
      toPaymentMethodId: mandiriId,
      amount: 50000,
      description: 'Gajian Affiliate Tiktok',
      incomeCategoryId: gajiCatId,
    );
    await repo.addWalletTransfer(
      date: now,
      fromPaymentMethodId: mandiriId,
      toPaymentMethodId: danaId,
      amount: 100000,
      description: 'Top up biasa',
    );
    final goalId = await repo.createSavingGoal(
      name: 'Dana Darurat',
      targetAmount: 5000000,
    );
    await repo.addSavingEntry(
      date: now,
      description: 'Nabung Bulanan',
      savingGoalId: goalId,
      amount: 300000,
      paymentMethodId: mandiriId,
    );

    // 3. Verifikasi saldo semua dompet 100% akurat (TIDAK dobel):
    //    DANA    = 1.500.000 + 50.088 - (250.000 + 820.000 + 50.000) + 100.000 = 530.088
    //    Mandiri = 0 + 4.325.670 + 126.000 + (250.000 + 820.000 + 50.000) - 100.000 = 5.471.670
    final balances = await repo.getPaymentMethodBalances();
    expect(
      balances.firstWhere((b) => b.paymentMethod.id == danaId).realBalance,
      530088,
    );
    expect(
      balances.firstWhere((b) => b.paymentMethod.id == mandiriId).realBalance,
      5471670,
    );

    // 4. Verifikasi Total Penghasilan = tepat Rp 5.571.670 (4.325.670 + 126.000 + 820.000 + 50.000 + 250.000)
    //    tanpa WD affiliate tiktok (50.088) dan tanpa Top up biasa (100.000)!
    final dash = await repo.getDashboardSummary(
      DashboardFilter(
        timeMode: DashboardTimeFilterMode.monthYear,
        selectedYear: now.year,
        selectedMonth: now.month,
        startDate: DateTime(now.year, now.month, 1),
        endDate: DateTime(now.year, now.month + 1, 0),
      ),
    );
    expect(dash.totalIncome, 5571670);
    expect(dash.totalExpense, 0);
    expect(
      dash.incomeByCategoryDesc.any(
        (c) => c.category.id == endorseCatId && c.amount == 250000,
      ),
      isTrue,
    );

    final budget = await repo.getBudgetPeriodSummary(
      periodType: 'monthly',
      year: now.year,
      month: now.month,
    );
    expect(budget.maxIncomeCeiling, 5571670);
    // Realita setoran Tabungan (Nabung Bulanan Rp 300.000) otomatis tampil,
    // sementara Total Dialokasikan tetap murni alokasi niat (0 karena belum dianggarkan).
    expect(budget.savingDeposited, 300000);
    expect(budget.savingAllocated, 0);
    expect(budget.totalAllocated, 0);
    expect(budget.unallocatedIncome, 5571670);

    final danaStatement = await repo.getMonthlyBankStatement(
      year: now.year,
      month: now.month,
      paymentMethodId: danaId,
    );
    expect(
      danaStatement.lines.any(
        (e) =>
            e.credit == 50088 &&
            e.categoryOrType.contains('Pendapatan'),
      ),
      isTrue,
    );

    // 5. Verifikasi layar Aktivitas:
    //    - Kotak Penghasilan atas menampilkan tepat Rp 5.571.670 + caption "Semua masuk: Rp 4.501.758"
    //    - Tap kartu Penghasilan menukar tampilan ke "Semua Pemasukan" Rp 4.501.758
    //    - Filter chip "Pendapatan" menampilkan WD affiliate tiktok bertanda PENDAPATAN
    //    - Filter chip "Penghasilan" menampilkan tepat 5 item gajian (Total Terpilih = Rp 5.571.670)
    //    - Chip filter "Tabungan" menampilkan Nabung Bulanan
    container.read(dataRevisionProvider.notifier).state++;
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const SimpleFinancialPlannerApp(showSplash: false),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.descendant(
      of: find.byType(ModernBottomNavBar),
      matching: find.text('Aktivitas'),
    ));
    await tester.pumpAndSettle();

    expect(find.text('Rp 5.571.670'), findsOneWidget);

    // iPhone Smart Stack kartu kanan: Penghasilan (Rp 5.571.670) -> Pendapatan (Rp 50.088) -> Semua Masuk (Rp 4.501.758) -> Penghasilan
    await tester.tap(find.byKey(const Key('activity_income_mode_toggle')));
    await tester.pumpAndSettle();
    expect(find.text('Rp 50.088'), findsOneWidget);

    await tester.tap(find.byKey(const Key('activity_income_mode_toggle')));
    await tester.pumpAndSettle();
    expect(find.text('Semua Masuk'), findsOneWidget);
    expect(find.text('Rp 4.501.758'), findsOneWidget);

    // Swipe atas (flick) -> kembali ke Penghasilan (Rp 5.571.670)
    await tester.fling(
      find.byKey(const Key('activity_income_mode_toggle')),
      const Offset(0, -70),
      600,
    );
    await tester.pumpAndSettle();
    expect(find.text('Rp 5.571.670'), findsOneWidget);

    // iPhone Smart Stack kartu kiri: Pengeluaran -> Kebutuhan -> Keinginan -> Pengeluaran
    await tester.tap(find.byKey(const Key('activity_expense_stack_card')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('activity_expense_stack_card')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('activity_expense_stack_card')));
    await tester.pumpAndSettle();

    // Geser/tap tanggal lain yang kosong di bulan yang sama -> daftar harian kosong, NAMUN kartu KPI bulanan TETAP Rp 5.571.670 (tidak jadi Rp 0!)
    final otherDay = now.day == 1 ? 2 : 1;
    await tester.tap(find.text('$otherDay').first);
    await tester.pumpAndSettle();
    expect(find.text('Rp 5.571.670'), findsOneWidget);
    expect(find.byKey(const Key('activity_empty_state_card')), findsOneWidget);
    // Kembalikan ke tanggal hari ini untuk lanjut uji filter chip & mode Pilih
    await tester.tap(find.text('${now.day}').first);
    await tester.pumpAndSettle();

    // Tap filter pill "Pendapatan" -> hanya WD affiliate bertanda PENDAPATAN
    final otherIncomeFilterPill = find.text('Pendapatan').last;
    await tester.ensureVisible(otherIncomeFilterPill);
    await tester.tap(otherIncomeFilterPill);
    await tester.pumpAndSettle();
    expect(find.text('WD affiliate tiktok'), findsOneWidget);
    expect(find.text('PENDAPATAN'), findsOneWidget);
    expect(find.text('Gajian Lynkid'), findsNothing);

    // Tap filter pill "Penghasilan" -> 5 item gajian (termasuk Gajian Endorse bertanda PENGHASILAN • Endorse)
    final earningsFilterPill = find.text('Penghasilan').last;
    await tester.ensureVisible(earningsFilterPill);
    await tester.tap(earningsFilterPill);
    await tester.pumpAndSettle();

    expect(find.text('WD affiliate tiktok'), findsNothing);
    expect(find.text('PENGHASILAN'), findsWidgets);
    expect(find.text('Top up biasa'), findsNothing);
    expect(Formatters.dateSlashFromIso('2027-01-01'), '01/01/2027');
    expect(find.textContaining(Formatters.dateSlash(now)), findsWidgets);

    // Mode Pilih pada filter "Penghasilan": "Pilih" -> "Pilih Semua" -> Total Terpilih (5 item) = Rp 5.571.670!
    await tester.tap(find.text('Pilih'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Pilih Semua'));
    await tester.pumpAndSettle();
    expect(
      find.descendant(
        of: find.byKey(const Key('selection_total_amount_bar')),
        matching: find.text('Rp 5.571.670'),
      ),
      findsOneWidget,
    );
    expect(find.text('Total Terpilih (5 item)'), findsOneWidget);
    await tester.tap(find.byTooltip('Keluar mode pilih'));
    await tester.pumpAndSettle();

    // Gulir sedikit ke bawah untuk memastikan transfer Gajian Endorse tampil dengan badge PENGHASILAN • Endorse
    final txListScroll =
        find.byKey(const PageStorageKey<String>('transactions_list_scroll'));
    await tester.drag(txListScroll, const Offset(0, -320));
    await tester.pumpAndSettle();
    expect(find.textContaining('PENGHASILAN • Endorse'), findsOneWidget);
    await tester.drag(txListScroll, const Offset(0, 320));
    await tester.pumpAndSettle();

    // Tap chip filter "Tabungan" di sebelah Keinginan -> menampilkan Nabung Bulanan
    final savingFilterPill = find.text('Tabungan').last;
    await tester.ensureVisible(savingFilterPill);
    await tester.tap(savingFilterPill);
    await tester.pumpAndSettle();
    expect(find.text('Nabung Bulanan'), findsOneWidget);
    expect(find.text('SETOR TABUNGAN'), findsOneWidget);
    expect(find.text('Gajian Lynkid'), findsNothing);

    // Tap tombol menu titik tiga modern (FimoActionMenuButton) -> muncul popover Edit & Hapus berikon rapi
    await tester.tap(find.byIcon(Icons.more_vert_rounded).first);
    await tester.pumpAndSettle();
    expect(find.text('Edit'), findsOneWidget);
    expect(find.text('Hapus'), findsOneWidget);
    expect(find.byIcon(Icons.edit_rounded), findsOneWidget);
    expect(find.byIcon(Icons.delete_outline_rounded), findsOneWidget);
    await tester.tapAt(const Offset(16, 16));
    await tester.pumpAndSettle();
    expect(find.text('Edit'), findsNothing);

    // Cek kontekstual empty state & tombol + Tambah: filter "Kebutuhan" (kosong) hanya tampilkan Input Pengeluaran (bukan Input Pemasukan)
    final needsFilterPill = find.text('Kebutuhan').last;
    await tester.ensureVisible(needsFilterPill);
    await tester.tap(needsFilterPill);
    await tester.pumpAndSettle();
    expect(find.text('Input Pengeluaran'), findsOneWidget);
    expect(find.text('Input Pemasukan'), findsNothing);

    // Cek tombol + Tambah pada filter "Pindah Saldo" langsung membuka sheet Pindah Saldo (bukan Pengeluaran!)
    final transferFilterPill = find.text('Pindah Saldo').last;
    await tester.ensureVisible(transferFilterPill);
    await tester.tap(transferFilterPill);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tambah'));
    await tester.pumpAndSettle();
    expect(find.text('Hanya Pindah'), findsOneWidget);
    expect(find.text('Catat Penghasilan'), findsOneWidget);
    await tester.tap(find.byIcon(Icons.close_rounded).last);
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'Budget screen treats Tabungan allocation as pure planner (like Needs & Wants) while auto-displaying actual Savings deposits',
      (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      'fimo_clear_legacy_budgets_v1': true,
    });
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    final testDb = AppDatabase.forTesting(NativeDatabase.memory());
    addTearDown(() => testDb.close());
    final repo = FinanceRepository(testDb);
    final now = DateTime.now();

    final walletId = await repo.createPaymentMethod(
      name: 'Mandiri',
      initialBalance: 0,
      initialBalanceDate: now,
      cardStyle: 'mandiri_navy',
      cardType: 'Debit',
    );
    final gajiCatId =
        (await repo.getCategories(type: 'income')).first.id;
    final needsCatId =
        (await repo.getCategories(type: 'expense', expenseSubType: 'needs'))
            .first
            .id;
    final wantsCatId =
        (await repo.getCategories(type: 'expense', expenseSubType: 'wants'))
            .first
            .id;

    // Penghasilan Rp 5.571.670
    await repo.addTransaction(
      type: 'income',
      date: now,
      description: 'Total Gajian',
      categoryId: gajiCatId,
      amount: 5571670,
      paymentMethodId: walletId,
    );
    // Alokasi Kebutuhan Rp 467.000 + Keinginan Rp 3.200.000 = Rp 3.667.000 (Tabungan belum dialokasikan = 0)
    await repo.saveBudgetAllocations(
      periodType: 'monthly',
      year: now.year,
      month: now.month,
      categoryAllocations: {
        needsCatId: 467000,
        wantsCatId: 3200000,
      },
    );
    // Realita setor Tabungan bulan ini: 500k + 500k + 900k = Rp 1.900.000
    final goalId = await repo.createSavingGoal(
      name: 'Dana Darurat',
      targetAmount: 10000000,
    );
    await repo.addSavingEntry(
      date: now,
      description: 'Nabung 1',
      savingGoalId: goalId,
      amount: 500000,
      paymentMethodId: walletId,
    );
    await repo.addSavingEntry(
      date: now,
      description: 'Nabung 2',
      savingGoalId: goalId,
      amount: 500000,
      paymentMethodId: walletId,
    );
    await repo.addSavingEntry(
      date: now,
      description: 'Nabung 3',
      savingGoalId: goalId,
      amount: 900000,
      paymentMethodId: walletId,
    );

    final container = ProviderContainer(
      overrides: [
        databaseProvider.overrideWithValue(testDb),
        updateCheckProvider.overrideWith((ref) async => null),
        promoAdsProvider.overrideWith(
          (ref) async => const AdsFeedResult(isOnline: false, items: []),
        ),
        onboardingCompletedProvider.overrideWith(
          (ref) => OnboardingCompletedNotifier(initialCompleted: true),
        ),
      ],
    );
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const SimpleFinancialPlannerApp(showSplash: false),
      ),
    );
    await tester.pumpAndSettle();

    // Pindah ke tab Anggaran
    await tester.tap(find.descendant(
      of: find.byType(ModernBottomNavBar),
      matching: find.text('Anggaran'),
    ));
    await tester.pumpAndSettle();

    // 1. Sebelum alokasi tabungan diisi:
    //    - Total Dialokasikan murni dari alokasi niat (Needs + Wants + 0) = Rp 3.667.000
    //    - Sisa Alokasi = Rp 1.904.670 (tidak otomatis dicampur realita setor!)
    //    - Kartu Tabungan menampilkan realita Rp 1.900.000 dari Rp 0
    expect(find.text('Rp 5.571.670'), findsOneWidget);
    expect(find.text('Rp 3.667.000'), findsOneWidget);
    expect(find.text('Rp 1.904.670'), findsOneWidget);
    expect(find.byKey(const Key('budget_saving_info_card')), findsOneWidget);
    expect(find.text('Rp 1.900.000'), findsOneWidget);
    expect(find.text('dari Rp 0'), findsOneWidget);
    expect(find.text('Belum dianggarkan • Realita Rp 1.900.000'), findsOneWidget);
    expect(find.text('Dana Darurat • Rp 1.900.000'), findsOneWidget);

    // 2. User mengatur alokasi niat Tabungan = Rp 1.900.000 (murni info/planner, 0 mutasi saldo!)
    await tester.tap(find.byKey(const Key('budget_edit_saving_plan_btn')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('budget_saving_plan_input')),
      '1900000',
    );
    await tester.tap(find.byKey(const Key('budget_saving_plan_save_btn')));
    await tester.pumpAndSettle();

    // Total Dialokasikan = 467k + 3.200k + 1.900k = Rp 5.567.000, Sisa Alokasi = Rp 4.670
    expect(find.text('Rp 5.567.000'), findsOneWidget);
    expect(find.text('Rp 4.670'), findsOneWidget);
    expect(find.text('dari Rp 1.900.000'), findsOneWidget);
    expect(find.text('Tercapai sesuai rencana (100%)'), findsOneWidget);
    expect((await testDb.select(testDb.savingEntries).get()).length, 3);

    // 3. Jika user ubah niat nabung jadi Rp 1.904.000 -> Kurang Rp 4.000 dari rencana
    await tester.tap(find.byKey(const Key('budget_edit_saving_plan_btn')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('budget_saving_plan_input')),
      '1904000',
    );
    await tester.tap(find.byKey(const Key('budget_saving_plan_save_btn')));
    await tester.pumpAndSettle();

    expect(find.text('dari Rp 1.904.000'), findsOneWidget);
    expect(find.text('Kurang: Rp 4.000 dari rencana'), findsOneWidget);
    expect(find.text('Rp 5.571.000'), findsOneWidget);
    expect(find.text('Rp 670'), findsOneWidget);

    // 4. Realita menabung tetap bebas dilakukan di Tabungan (contoh setor +Rp 104.000 -> total Rp 2.004.000):
    //    - Total Dialokasikan & Sisa Alokasi TIDAK berubah (murni niat Rp 5.571.000 & Rp 670)
    //    - Kartu Tabungan otomatis menampilkan realita Rp 2.004.000 -> "Lebih dari rencana: +Rp 100.000"
    await repo.addSavingEntry(
      date: now,
      description: 'Nabung Bonus',
      savingGoalId: goalId,
      amount: 104000,
      paymentMethodId: walletId,
    );
    container.read(dataRevisionProvider.notifier).state++;
    await tester.pumpAndSettle();

    expect(find.text('Rp 2.004.000'), findsOneWidget);
    expect(find.text('Lebih dari rencana: +Rp 100.000'), findsOneWidget);
    expect(find.text('Rp 5.571.000'), findsOneWidget);
    expect(find.text('Rp 670'), findsOneWidget);

    expect(tester.takeException(), isNull);
  });
}
