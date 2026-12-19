import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:simple_financial_planner/app.dart';
import 'package:simple_financial_planner/core/config/app_config.dart';
import 'package:simple_financial_planner/core/l10n/app_strings.dart';
import 'package:simple_financial_planner/core/utils/formatters.dart';
import 'package:simple_financial_planner/core/widgets/fimo_logo_loader.dart';
import 'package:simple_financial_planner/core/widgets/fimo_splash_overlay.dart';
import 'package:simple_financial_planner/core/widgets/modern_bottom_nav_bar.dart';
import 'package:simple_financial_planner/core/widgets/payment_bank_card.dart';
import 'package:simple_financial_planner/core/widgets/stacked_bank_card_deck.dart';
import 'package:simple_financial_planner/data/database/app_database.dart';
import 'package:simple_financial_planner/data/repositories/finance_repository.dart';
import 'package:simple_financial_planner/features/ads/ads_notifications_screen.dart';
import 'package:simple_financial_planner/features/ads/promo_banner_carousel.dart';
import 'package:simple_financial_planner/features/dashboard/widgets/planned_actual_bar_chart.dart';
import 'package:simple_financial_planner/features/onboarding/onboarding_screen.dart';
import 'package:simple_financial_planner/features/statement/bank_statement_screen.dart';
import 'package:simple_financial_planner/providers/ads_providers.dart';
import 'package:simple_financial_planner/providers/app_providers.dart';
import 'package:simple_financial_planner/services/ads_service.dart';
import 'package:simple_financial_planner/services/export_service.dart';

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

    // Buka Edit Profil & pilih salah satu dari 3 avatar cepat
    await tester.tap(find.text('Ubah Foto'));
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

    // 3. Uji toggle bahasa ID -> EN -> ID secara instan & pastikan Slide 2 adalah slide terakhir (tanpa Lewati)
    await tester.tap(find.byKey(const Key('onboarding_lang_toggle')));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('All wallets, one screen.'), findsOneWidget);
    expect(find.text('Start'), findsOneWidget);
    await tester.tap(find.byKey(const Key('onboarding_lang_toggle')));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Mulai'), findsOneWidget);
    await tester.drag(find.byType(PageView), const Offset(-320, 0));
    await tester.pump(const Duration(milliseconds: 450));
    expect(find.text('Data aman di HP, ekspor rekap mudah.'), findsOneWidget);
    expect(
      find.text(
        'Bisa digunakan meski tanpa koneksi internet. Mau simpan arsip? Cukup unduh PDF atau Excel.',
      ),
      findsOneWidget,
    );
    expect(find.text('Mulai Sekarang'), findsOneWidget);
    expect(find.byKey(const Key('onboarding_slides_skip_btn')), findsNothing);
    expect(find.textContaining('struk'), findsNothing);
    expect(find.textContaining('Struk'), findsNothing);

    // 4. Klik Mulai Sekarang -> masuk Tahap 2 (Input Nama) dengan headline baru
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
}
