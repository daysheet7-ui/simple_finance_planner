import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:simple_financial_planner/app.dart';
import 'package:simple_financial_planner/core/widgets/liquid_glass_nav_bar.dart';
import 'package:simple_financial_planner/core/widgets/stacked_bank_card_deck.dart';
import 'package:simple_financial_planner/data/database/app_database.dart';
import 'package:simple_financial_planner/features/dashboard/widgets/planned_actual_bar_chart.dart';
import 'package:simple_financial_planner/providers/app_providers.dart';

void main() {
  setUpAll(() async {
    await initializeDateFormatting('id_ID', null);
  });

  testWidgets(
      'Phone layout (360x800) renders Livin-styled screens & draggable Liquid Glass pill without overflow',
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

    // Cek elemen utama Beranda bergaya Livin' + Stacked Deck + Liquid Glass floating pill
    expect(find.text('Rekening'), findsOneWidget);
    expect(find.text('Menu Cepat'), findsOneWidget);
    expect(find.byType(StackedBankCardDeck), findsOneWidget);
    expect(find.byType(LiquidGlassNavBar), findsOneWidget);

    // Test swipe vertikal ke atas pada StackedBankCardDeck (ganti kartu bertumpuk)
    final deckRect = tester.getRect(find.byType(StackedBankCardDeck));
    await tester.dragFrom(
      Offset(deckRect.center.dx, deckRect.bottom - 30),
      const Offset(0, -110),
    );
    await tester.pumpAndSettle();

    // Scroll turun dari area Menu Cepat (di bawah deck kartu) untuk verifikasi Chart Planned vs Actual
    await tester.dragFrom(const Offset(180, 620), const Offset(0, -520));
    await tester.pumpAndSettle();
    await tester.dragFrom(const Offset(180, 620), const Offset(0, -480));
    await tester.pumpAndSettle();
    expect(find.byType(PlannedActualBarChart), findsOneWidget);
    expect(find.text('Needs, Wants & Savings'), findsOneWidget);
    expect(find.text('Planned'), findsOneWidget);
    expect(find.text('Actual'), findsOneWidget);

    // Scroll kembali ke paling atas
    await tester.dragFrom(const Offset(180, 200), const Offset(0, 600));
    await tester.pumpAndSettle();
    await tester.dragFrom(const Offset(180, 200), const Offset(0, 600));
    await tester.pumpAndSettle();

    // Buka layar "Atur Rekening di Beranda" lalu kembali
    await tester.tap(find.text('Atur'));
    await tester.pumpAndSettle();
    expect(find.text('Atur Rekening di Beranda'), findsOneWidget);
    expect(find.text('Tampilkan Saldo'), findsOneWidget);
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();

    // Buka layar "Scan Struk" lalu uji mode contoh struk & pecah item tanpa overflow
    await tester.tap(find.text('Scan Struk'));
    await tester.pumpAndSettle();
    expect(find.text('Scan Struk Offline'), findsOneWidget);
    await tester.tap(find.text('Coba Contoh Struk'));
    await tester.pumpAndSettle();
    expect(find.text('INDOMARET SUDIRMAN 2'), findsOneWidget);
    await tester.dragFrom(const Offset(180, 500), const Offset(0, -320));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Pecah Item (5)'));
    await tester.pumpAndSettle();
    expect(find.text('Tambah Item Lain'), findsOneWidget);
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();

    // Test Mode 1: Tap semua tab pada Liquid Glass Pill
    for (final label in ['Aktivitas', 'Saving', 'Budget', 'Pengaturan', 'Beranda']) {
      await tester.tap(find.descendant(
        of: find.byType(LiquidGlassNavBar),
        matching: find.text(label),
      ));
      await tester.pumpAndSettle();
    }

    // Test Mode 2: Geser (horizontal drag) melintasi Liquid Glass Pill dari Beranda ke tengah (Saving)
    final pillRect = tester.getRect(find.byType(LiquidGlassNavBar));
    final start = Offset(pillRect.left + 32, pillRect.center.dy);
    final gesture = await tester.startGesture(start);
    await tester.pump(const Duration(milliseconds: 80));
    await gesture.moveTo(Offset(pillRect.center.dx, pillRect.center.dy));
    await tester.pump(const Duration(milliseconds: 120));
    await gesture.up();
    await tester.pumpAndSettle();

    expect(find.text('Saving & Target'), findsOneWidget);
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

    // Pastikan mode hemat mem-bypass BackdropFilter GPU blur berat
    expect(
      find.descendant(
        of: find.byType(LiquidGlassNavBar),
        matching: find.byType(BackdropFilter),
      ),
      findsNothing,
    );

    // Kunjungi seluruh 5 tab di layar sempit 320px tanpa satu pun RenderFlex overflow
    for (final label in ['Aktivitas', 'Saving', 'Budget', 'Pengaturan', 'Beranda']) {
      await tester.tap(find.descendant(
        of: find.byType(LiquidGlassNavBar),
        matching: find.text(label),
      ));
      await tester.pumpAndSettle();
    }
  });
}
