import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:simple_financial_planner/app.dart';
import 'package:simple_financial_planner/core/widgets/fimo_logo_loader.dart';
import 'package:simple_financial_planner/core/widgets/fimo_splash_overlay.dart';
import 'package:simple_financial_planner/core/widgets/modern_bottom_nav_bar.dart';
import 'package:simple_financial_planner/core/widgets/payment_bank_card.dart';
import 'package:simple_financial_planner/core/widgets/stacked_bank_card_deck.dart';
import 'package:simple_financial_planner/data/database/app_database.dart';
import 'package:simple_financial_planner/data/repositories/finance_repository.dart';
import 'package:simple_financial_planner/features/dashboard/widgets/planned_actual_bar_chart.dart';
import 'package:simple_financial_planner/providers/app_providers.dart';

void main() {
  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await initializeDateFormatting('id_ID', null);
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

    // Scroll turun untuk verifikasi Chart Planned vs Actual
    await tester.dragFrom(const Offset(180, 620), const Offset(0, -520));
    await tester.pumpAndSettle();
    await tester.dragFrom(const Offset(180, 620), const Offset(0, -480));
    await tester.pumpAndSettle();
    expect(find.byType(PlannedActualBarChart), findsOneWidget);
    expect(find.text('Kebutuhan, Keinginan & Tabungan'), findsOneWidget);
    expect(find.text('Rencana'), findsOneWidget);
    expect(find.text('Realisasi'), findsOneWidget);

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

    // Tab Pindai Struk di kapsul bawah + uji Contoh Struk (hanya preview: TANPA Simpan Pengeluaran, Batal, & Tambah Item Lain)
    await tester.tap(find.descendant(
      of: find.byType(ModernBottomNavBar),
      matching: find.text('Pindai Struk'),
    ));
    await tester.pumpAndSettle();
    expect(find.text('Bawaan (Luring)'), findsOneWidget);
    expect(find.text('AI Visi'), findsOneWidget);
    expect(find.text('Kamera'), findsOneWidget);
    expect(find.text('Galeri'), findsOneWidget);
    await tester.tap(find.text('Coba Contoh Struk'));
    await tester.pumpAndSettle();
    expect(find.text('INDOMARET SUDIRMAN 2'), findsOneWidget);
    expect(find.text('Simpan Pengeluaran'), findsNothing);
    expect(find.text('Batal'), findsNothing);
    await tester.dragFrom(const Offset(180, 500), const Offset(0, -320));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Pecah Item (5)'));
    await tester.pumpAndSettle();
    expect(find.text('Tambah Item Lain'), findsNothing);
    expect(find.text('Batal'), findsNothing);
    // Scroll naik & tutup pratinjau contoh struk via ikon X kecil
    await tester.dragFrom(const Offset(180, 220), const Offset(0, 380));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Tutup contoh'));
    await tester.pumpAndSettle();
    expect(find.text('INDOMARET SUDIRMAN 2'), findsNothing);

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
          effectiveLowEndModeProvider.overrideWithValue(true),
        ],
        child: const SimpleFinancialPlannerApp(),
      ),
    );
    await tester.pumpAndSettle();

    // Pastikan tidak ada BackdropFilter GPU blur berat di kapsul bar
    expect(find.byType(BackdropFilter), findsNothing);

    // Kunjungi seluruh 5 tab di layar sempit 320px tanpa satu pun RenderFlex overflow
    for (final label in ['Aktivitas', 'Pindai Struk', 'Anggaran', 'Profil', 'Beranda']) {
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
        ],
        child: const SimpleFinancialPlannerApp(),
      ),
    );
    await tester.pumpAndSettle();

    final navRect = tester.getRect(find.byType(ModernBottomNavBar));
    final capsuleCenterY = navRect.top + 29.0;

    // 1. Geser horizontal dari Beranda ke Anggaran: saat jari masih menempel, halaman BELUM berubah!
    final gesture = await tester.startGesture(Offset(55, capsuleCenterY));
    await gesture.moveTo(Offset(140, capsuleCenterY));
    await tester.pump(const Duration(milliseconds: 80));
    await gesture.moveTo(Offset(250, capsuleCenterY));
    await tester.pump(const Duration(milliseconds: 80));
    // Halaman masih di Beranda (Total Nilai Penghasilan dari Anggaran belum muncul)
    expect(find.text('Total Nilai Penghasilan'), findsNothing);
    expect(find.text('Dompet'), findsOneWidget);

    // Angkat jari di posisi Anggaran -> BARU pindah ke halaman Anggaran!
    await gesture.up();
    await tester.pumpAndSettle();
    expect(find.text('Total Nilai Penghasilan'), findsOneWidget);

    // 2. Geser horizontal lalu tarik ke atas (simulasi swipe Recent Apps) -> BATAL, tetap di Anggaran!
    final abortGesture = await tester.startGesture(Offset(250, capsuleCenterY));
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
        ],
        child: const SimpleFinancialPlannerApp(showSplash: true),
      ),
    );

    await tester.pump(const Duration(milliseconds: 200));
    expect(find.byType(FimoSplashOverlay), findsOneWidget);
    expect(find.bySemanticsLabel('Splash fimo by daysheet'), findsOneWidget);

    await tester.pumpAndSettle();
    expect(find.byType(FimoSplashOverlay), findsNothing);
    expect(find.text('Dompet'), findsOneWidget);

    // Uji FimoActionPulseToast terpasang & FimoLogoLoader me-render logotype gede-kecil
    expect(find.byType(FimoActionPulseToast), findsOneWidget);

    // Trigger perubahan data (dataRevisionProvider) -> animasi pulse logotype bersih tanpa kotak/teks muncul lalu selesai halus
    final container = ProviderScope.containerOf(
      tester.element(find.text('Dompet')),
    );
    container.read(dataRevisionProvider.notifier).state++;
    await tester.pump(const Duration(milliseconds: 180));
    expect(find.byType(FimoActionPulseToast), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(FimoActionPulseToast),
        matching: find.byType(ScaleTransition),
      ),
      findsOneWidget,
    );
    await tester.pumpAndSettle();

    // Uji layar privasi Recent Apps saat app masuk inactive -> tertutup layar hijau fimo, resumed -> terbuka kembali
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await tester.pump();
    expect(find.bySemanticsLabel('fimo privacy shield'), findsOneWidget);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    expect(find.bySemanticsLabel('fimo privacy shield'), findsNothing);
  });
}
