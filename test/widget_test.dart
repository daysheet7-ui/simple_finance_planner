import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:simple_financial_planner/app.dart';
import 'package:simple_financial_planner/core/config/app_config.dart';
import 'package:simple_financial_planner/core/config/app_plan.dart';
import 'package:simple_financial_planner/core/l10n/app_strings.dart';
import 'package:simple_financial_planner/core/utils/formatters.dart';
import 'package:simple_financial_planner/core/widgets/fimo_logo_loader.dart';
import 'package:simple_financial_planner/core/widgets/fimo_splash_overlay.dart';
import 'package:simple_financial_planner/core/widgets/modern_bottom_nav_bar.dart';
import 'package:simple_financial_planner/core/widgets/payment_bank_card.dart';
import 'package:simple_financial_planner/core/widgets/sliding_pill_control.dart';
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

    // 2. Tab Profil: tampil status FREE & tombol Upgrade Pro
    await tester.tap(find.descendant(
      of: find.byType(ModernBottomNavBar),
      matching: find.text('Profil'),
    ));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('profile_plan_status_badge')), findsOneWidget);
    expect(find.byKey(const Key('settings_plan_card')), findsOneWidget);
    expect(find.text('Status: Free'), findsOneWidget);
    expect(find.byKey(const Key('settings_upgrade_pro_btn')), findsOneWidget);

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
    await tester.tap(find.text('Ubah Foto'));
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
    expect(find.text('Status: fimo Pro'), findsOneWidget);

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
}
