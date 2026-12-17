import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:simple_financial_planner/data/database/app_database.dart';
import 'package:simple_financial_planner/data/models/finance_models.dart';
import 'package:simple_financial_planner/data/repositories/finance_repository.dart';
import 'package:sqlite3/sqlite3.dart' as sql;

/// Generator file SQLite siap-impor berisi data contoh realistis untuk pengguna fimo by daysheet.
void main() {
  test('Generate populated fimo_contoh_data_lengkap.sqlite backup file',
      () async {
    await initializeDateFormatting('id_ID', null);

    final releaseOut = File('release/fimo_contoh_data_lengkap.sqlite');
    final docsOut = File('docs/fimo_contoh_data_lengkap.sqlite');
    final workingFile = File('build/sample_seed_work.sqlite');
    for (final f in [workingFile, File('${workingFile.path}-wal'), File('${workingFile.path}-shm')]) {
      if (await f.exists()) await f.delete();
    }
    await releaseOut.parent.create(recursive: true);
    await docsOut.parent.create(recursive: true);
    await workingFile.parent.create(recursive: true);

    final db = AppDatabase.forTesting(NativeDatabase(workingFile));
    final repo = FinanceRepository(db);

    try {
      // 1. Sesuaikan dompet awal & tambahkan 3 dompet lain agar multi-kartu lengkap
      final existingMethods = await repo.getPaymentMethods();
      final cashMethod = existingMethods.first;
      await repo.updatePaymentMethod(
        id: cashMethod.id,
        name: 'Dompet Tunai',
        initialBalance: 850000,
        initialBalanceDate: DateTime(2026, 11, 1),
        iconName: 'cash',
        colorHex: 0xFF10B981,
        cardStyle: 'cash_matte',
        cardType: 'Tunai',
      );

      final bcaId = await repo.createPaymentMethod(
        name: 'BCA Utama',
        initialBalance: 12500000,
        initialBalanceDate: DateTime(2026, 11, 1),
        iconName: 'card',
        colorHex: 0xFF1E64B5,
        cardStyle: 'bca_royal',
        cardType: 'Debit',
      );

      final mandiriId = await repo.createPaymentMethod(
        name: 'Mandiri Tabungan',
        initialBalance: 18000000,
        initialBalanceDate: DateTime(2026, 11, 1),
        iconName: 'savings',
        colorHex: 0xFF0C244D,
        cardStyle: 'mandiri_navy',
        cardType: 'Tabungan',
      );

      final gopayId = await repo.createPaymentMethod(
        name: 'GoPay Harian',
        initialBalance: 1450000,
        initialBalanceDate: DateTime(2026, 11, 1),
        iconName: 'ewallet',
        colorHex: 0xFF0088B8,
        cardStyle: 'gopay_sky',
        cardType: 'E-Wallet',
      );

      final cats = await repo.getCategories();
      int catId(String name) => cats.firstWhere((c) => c.name == name).id;

      // 2. Transaksi Bulan November 2026 (membentuk Saldo Sebelumnya yang realistis)
      await repo.addTransaction(
        type: 'income',
        date: DateTime(2026, 11, 25),
        description: 'Gaji Bulanan November',
        categoryId: catId('Gaji'),
        amount: 9500000,
        paymentMethodId: bcaId,
      );
      await repo.addTransaction(
        type: 'expense',
        date: DateTime(2026, 11, 27),
        description: 'Bayar Kos & Internet November',
        categoryId: catId('Kostan'),
        amount: 1950000,
        paymentMethodId: bcaId,
      );
      await repo.addTransaction(
        type: 'expense',
        date: DateTime(2026, 11, 29),
        description: 'Belanja Bulanan Supermarket',
        categoryId: catId('Makan & Minum'),
        amount: 780000,
        paymentMethodId: gopayId,
      );

      // 3. Target Saving + Setoran Multi-Dompet + Transfer + Withdraw contoh
      final goalDaruratId = await repo.createSavingGoal(
        name: 'Dana Darurat',
        targetAmount: 30000000,
        notes: 'Target 6x pengeluaran wajib bulanan',
        colorHex: 0xFF0D9488,
      );
      final goalNikahId = await repo.createSavingGoal(
        name: 'Tabungan Nikah',
        targetAmount: 50000000,
        notes: 'Dana akad, gedung & katering',
        colorHex: 0xFF0284C7,
      );
      final goalLiburanId = await repo.createSavingGoal(
        name: 'Liburan Akhir Tahun',
        targetAmount: 8000000,
        notes: 'Tiket & akomodasi keluarga',
        colorHex: 0xFFF59E0B,
      );

      await repo.addSavingEntry(
        date: DateTime(2026, 11, 26),
        description: 'Sisihan Dana Darurat November',
        savingGoalId: goalDaruratId,
        amount: 6000000,
        paymentMethodId: mandiriId,
      );
      await repo.addSavingEntry(
        date: DateTime(2026, 11, 28),
        description: 'Tabungan Nikah Split Mandiri',
        savingGoalId: goalNikahId,
        amount: 4500000,
        paymentMethodId: mandiriId,
      );

      // 4. Transaksi Lengkap Desember 2026 (agar Beranda, Aktivitas & Rekening Koran langsung ramai)
      await repo.addTransaction(
        type: 'income',
        date: DateTime(2026, 12, 1),
        description: 'Gaji Pokok & Tunjangan Desember',
        categoryId: catId('Gaji'),
        amount: 10500000,
        paymentMethodId: bcaId,
      );
      await repo.addTransaction(
        type: 'income',
        date: DateTime(2026, 12, 5),
        description: 'Proyek Desain UI Dashboard',
        categoryId: catId('Freelance'),
        amount: 3250000,
        paymentMethodId: bcaId,
      );
      await repo.addTransaction(
        type: 'income',
        date: DateTime(2026, 12, 10),
        description: 'Bonus Kinerja Akhir Tahun',
        categoryId: catId('Bonus'),
        amount: 2000000,
        paymentMethodId: mandiriId,
      );
      await repo.addTransaction(
        type: 'income',
        date: DateTime(2026, 12, 12),
        description: 'Dividen Reksadana Pasar Uang',
        categoryId: catId('Investasi'),
        amount: 450000,
        paymentMethodId: mandiriId,
      );

      // Pengeluaran Needs
      await repo.addTransaction(
        type: 'expense',
        date: DateTime(2026, 12, 2),
        description: 'Bayar Sewa Kos & Kebersihan',
        categoryId: catId('Kostan'),
        amount: 1850000,
        paymentMethodId: bcaId,
      );
      await repo.addTransaction(
        type: 'expense',
        date: DateTime(2026, 12, 3),
        description: 'Token Listrik & WiFi Rumah',
        categoryId: catId('Listrik'),
        amount: 520000,
        paymentMethodId: bcaId,
      );
      await repo.addTransaction(
        type: 'expense',
        date: DateTime(2026, 12, 6),
        description: 'Paket Data Internet Bulanan',
        categoryId: catId('Kuota'),
        amount: 150000,
        paymentMethodId: gopayId,
      );
      await repo.addTransaction(
        type: 'expense',
        date: DateTime(2026, 12, 8),
        description: 'Belanja Bahan Masakan Mingguan',
        categoryId: catId('Makan & Minum'),
        amount: 640000,
        paymentMethodId: cashMethod.id,
      );
      await repo.addTransaction(
        type: 'expense',
        date: DateTime(2026, 12, 11),
        description: 'Bensin Motor & Parkir Kantor',
        categoryId: catId('Transportasi'),
        amount: 280000,
        paymentMethodId: gopayId,
      );
      await repo.addTransaction(
        type: 'expense',
        date: DateTime(2026, 12, 14),
        description: 'Vitamin & Cek Kesehatan Rutin',
        categoryId: catId('Kesehatan'),
        amount: 340000,
        paymentMethodId: bcaId,
      );

      // Pengeluaran Wants
      await repo.addTransaction(
        type: 'expense',
        date: DateTime(2026, 12, 7),
        description: 'Kopi Susu & Kerja di Kafe',
        categoryId: catId('Nongkrong & Kopi'),
        amount: 185000,
        paymentMethodId: gopayId,
      );
      await repo.addTransaction(
        type: 'expense',
        date: DateTime(2026, 12, 9),
        description: 'Tiket Bioskop & Makan Malam',
        categoryId: catId('Hiburan & Nonton'),
        amount: 265000,
        paymentMethodId: bcaId,
      );
      await repo.addTransaction(
        type: 'expense',
        date: DateTime(2026, 12, 13),
        description: 'Beli Sepatu Lari & Kaus Olahraga',
        categoryId: catId('Belanja Pribadi'),
        amount: 720000,
        paymentMethodId: bcaId,
      );
      await repo.addTransaction(
        type: 'expense',
        date: DateTime(2026, 12, 16),
        description: 'Jajan Camilan & Minuman Dingin',
        categoryId: catId('Nongkrong & Kopi'),
        amount: 95000,
        paymentMethodId: cashMethod.id,
      );

      // Setoran & Aktivitas Saving Desember 2026
      await repo.addSavingEntry(
        date: DateTime(2026, 12, 4),
        description: 'Setor Dana Darurat Desember',
        savingGoalId: goalDaruratId,
        amount: 2500000,
        paymentMethodId: bcaId,
      );
      await repo.addSavingEntry(
        date: DateTime(2026, 12, 10),
        description: 'Setor Tabungan Nikah dari Bonus',
        savingGoalId: goalNikahId,
        amount: 2000000,
        paymentMethodId: mandiriId,
      );
      await repo.addSavingEntry(
        date: DateTime(2026, 12, 12),
        description: 'Nabung Liburan Akhir Tahun',
        savingGoalId: goalLiburanId,
        amount: 1500000,
        paymentMethodId: bcaId,
      );
      // Booking hotel pakai Saldo Saving Liburan
      await repo.addTransaction(
        type: 'expense',
        date: DateTime(2026, 12, 15),
        description: 'DP Booking Penginapan Liburan',
        categoryId: catId('Liburan & Travel'),
        amount: 650000,
        paymentMethodId: bcaId,
        savingGoalId: goalLiburanId,
      );

      // 5. Budget Desember 2026 realistis agar Chart Rencana vs Realisasi langsung terisi
      await repo.saveBudgetIncomeFilter(
        periodType: 'monthly',
        year: 2026,
        month: 12,
        incomeFilterMode: 'all',
        selectedIncomeCategoryIds: const {},
      );
      await repo.saveBudgetAllocations(
        periodType: 'monthly',
        year: 2026,
        month: 12,
        categoryAllocations: {
          catId('Kostan'): 1900000,
          catId('Listrik'): 600000,
          catId('Kuota'): 200000,
          catId('Makan & Minum'): 1500000,
          catId('Transportasi'): 500000,
          catId('Kesehatan'): 400000,
          catId('Nongkrong & Kopi'): 400000,
          catId('Hiburan & Nonton'): 350000,
          catId('Belanja Pribadi'): 600000, // sengaja sedikit over budget untuk demo indikator!
        },
      );

      // 6. Ekspor snapshot single-file bersih memakai VACUUM INTO
      await db.exportBackupTo(releaseOut.path);
      await db.exportBackupTo(docsOut.path);

      // Verifikasi langsung via DashboardSummary & SQLite PRAGMA quick_check
      final dash = await repo.getDashboardSummary(
        DashboardFilter(
          timeMode: DashboardTimeFilterMode.monthYear,
          startDate: DateTime(2026, 12, 1),
          endDate: DateTime(2026, 12, 31),
          selectedYear: 2026,
          selectedMonth: 12,
        ),
      );
      expect(dash.totalIncome, 16200000);
      expect(dash.totalNeedsExpense, 3780000);
      expect(dash.totalWantsExpense, 1915000);
      expect(dash.recentActivities.length, 10);
    } finally {
      await db.close();
    }

    // Pastikan validasi struktur BackupService terpenuhi
    final checkDb = sql.sqlite3.open(releaseOut.path, mode: sql.OpenMode.readOnly);
    try {
      final qc = checkDb.select('PRAGMA quick_check(1)');
      expect(qc.first.values.first.toString().toLowerCase(), 'ok');
      final uv = checkDb.select('PRAGMA user_version');
      expect(uv.first.values.first, 6);
      final tables = checkDb
          .select("SELECT name FROM sqlite_master WHERE type='table'")
          .map((r) => r['name'] as String)
          .toSet();
      expect(
        tables.containsAll([
          'payment_methods',
          'categories',
          'saving_goals',
          'transactions',
          'saving_entries',
          'budgets',
        ]),
        isTrue,
      );
    } finally {
      checkDb.close();
      for (final f in [workingFile, File('${workingFile.path}-wal'), File('${workingFile.path}-shm')]) {
        if (await f.exists()) await f.delete();
      }
    }
  });
}
