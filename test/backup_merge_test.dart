import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:simple_financial_planner/data/database/app_database.dart';
import 'package:simple_financial_planner/data/repositories/finance_repository.dart';
import 'package:simple_financial_planner/services/backup_service_io.dart';

void main() {
  test(
      'BackupService.mergeSqliteFile mempertahankan data lama, menggabungkan file dummy Okt-Des 2026 tanpa bentrok ID, & bebas duplikat saat merge 2x',
      () async {
    await initializeDateFormatting('id_ID', null);

    final dummyFile = File('docs/fimo_dummy_realistis_okt_des_2026.sqlite');
    final hasLocalDummy = await dummyFile.exists();
    late File sourceFile;
    if (hasLocalDummy) {
      sourceFile = dummyFile;
    } else {
      // Pada runner CI (GitHub Actions) file dummy lokal tidak di-commit -> buat fixture SQLite sementara
      final dir = await Directory.systemTemp.createTemp('fimo_merge_ci_');
      addTearDown(() async {
        if (await dir.exists()) {
          await dir.delete(recursive: true);
        }
      });
      sourceFile = File('${dir.path}/fixture_source.sqlite');
      final srcDb = AppDatabase.forTesting(NativeDatabase(sourceFile));
      final srcRepo = FinanceRepository(srcDb);
      final srcWalletId = await srcRepo.createPaymentMethod(
        name: 'BCA Utama',
        initialBalance: 2500000,
        initialBalanceDate: DateTime(2026, 10, 1),
      );
      final srcCats = await srcRepo.getCategories();
      final srcGajiId = srcCats.firstWhere((c) => c.name == 'Gaji').id;
      final srcMakanId =
          srcCats.firstWhere((c) => c.name == 'Makan & Minum').id;
      await srcRepo.addTransaction(
        type: 'income',
        date: DateTime(2026, 12, 10),
        description: 'Gaji Fixture CI',
        categoryId: srcGajiId,
        amount: 5000000,
        paymentMethodId: srcWalletId,
      );
      await srcRepo.addTransaction(
        type: 'expense',
        date: DateTime(2026, 12, 11),
        description: 'Makan Fixture CI',
        categoryId: srcMakanId,
        amount: 55000,
        paymentMethodId: srcWalletId,
      );
      final srcGoalId = await srcRepo.createSavingGoal(
        name: 'Dana Darurat',
        targetAmount: 10000000,
      );
      await srcRepo.addSavingEntry(
        date: DateTime(2026, 12, 12),
        description: 'Setor Fixture CI',
        savingGoalId: srcGoalId,
        amount: 500000,
        paymentMethodId: srcWalletId,
      );
      await srcDb.close();
    }

    final targetDb = AppDatabase.forTesting(NativeDatabase.memory());
    addTearDown(() => targetDb.close());
    final repo = FinanceRepository(targetDb);

    // 1. Isi data pribadi lama di targetDb
    final myWalletId = await repo.createPaymentMethod(
      name: 'Bank Pribadi Asli',
      initialBalance: 5000000,
      initialBalanceDate: DateTime(2026, 10, 1),
    );
    final cats = await repo.getCategories();
    final gajiId = cats.firstWhere((c) => c.name == 'Gaji').id;
    final makanId = cats.firstWhere((c) => c.name == 'Makan & Minum').id;

    await repo.addTransaction(
      type: 'income',
      date: DateTime(2026, 12, 20),
      description: 'Gaji Pribadi Asli Jangan Hilang',
      categoryId: gajiId,
      amount: 7500000,
      paymentMethodId: myWalletId,
    );
    await repo.addTransaction(
      type: 'expense',
      date: DateTime(2026, 12, 20),
      description: 'Makan Pribadi Asli Jangan Hilang',
      categoryId: makanId,
      amount: 45000,
      paymentMethodId: myWalletId,
    );
    final myGoalId = await repo.createSavingGoal(
      name: 'Tabungan Pribadi Asli',
      targetAmount: 15000000,
    );
    await repo.addSavingEntry(
      date: DateTime(2026, 12, 20),
      description: 'Setor Pribadi Asli',
      savingGoalId: myGoalId,
      amount: 1000000,
      paymentMethodId: myWalletId,
    );

    // 2. Jalankan MERGE pertama kali dari sourceFile (dummy lokal atau fixture CI)
    final firstMerge = await BackupService.mergeSqliteFile(targetDb, sourceFile);
    expect(firstMerge.restored, isTrue);
    if (hasLocalDummy) {
      expect(firstMerge.addedWallets, 3);
      expect(firstMerge.addedSavingGoals, 4);
      expect(firstMerge.addedTransactions, 600);
      expect(firstMerge.addedSavingEntries, 75);
      expect(firstMerge.addedWalletTransfers, 30);
      expect(firstMerge.addedBudgets, 3);
    } else {
      expect(firstMerge.addedWallets, 1);
      expect(firstMerge.addedSavingGoals, 1);
      expect(firstMerge.addedTransactions, 2);
      expect(firstMerge.addedSavingEntries, 1);
    }

    // Pastikan data lama 100% masih ada & utuh!
    final allWallets = await repo.getPaymentMethods();
    expect(allWallets.any((w) => w.name == 'Bank Pribadi Asli'), isTrue);
    expect(allWallets.any((w) => w.name == 'BCA Utama'), isTrue);
    if (hasLocalDummy) {
      expect(allWallets.any((w) => w.name == 'Mandiri Tabungan'), isTrue);
      expect(allWallets.any((w) => w.name == 'GoPay Harian'), isTrue);
    }

    final expectedTxCount = hasLocalDummy ? 602 : 4;
    final allTx = await targetDb.select(targetDb.transactions).get();
    expect(allTx.length, expectedTxCount);
    expect(
      allTx.any((t) => t.description == 'Gaji Pribadi Asli Jangan Hilang'),
      isTrue,
    );
    expect(
      allTx.any((t) => t.description == 'Makan Pribadi Asli Jangan Hilang'),
      isTrue,
    );

    final allGoals = await repo.getSavingGoals();
    expect(allGoals.any((g) => g.name == 'Tabungan Pribadi Asli'), isTrue);
    expect(allGoals.any((g) => g.name == 'Dana Darurat'), isTrue);

    final allSavs = await targetDb.select(targetDb.savingEntries).get();
    expect(allSavs.length, hasLocalDummy ? 76 : 2);

    if (hasLocalDummy) {
      final allTransfers = await targetDb.select(targetDb.walletTransfers).get();
      expect(allTransfers.length, 30);
    }

    // 3. Jalankan MERGE kedua kali dengan file yang sama -> WAJIB 0 duplikat!
    final secondMerge =
        await BackupService.mergeSqliteFile(targetDb, sourceFile);
    expect(secondMerge.restored, isTrue);
    expect(secondMerge.addedWallets, 0);
    expect(secondMerge.addedSavingGoals, 0);
    expect(secondMerge.addedTransactions, 0);
    expect(secondMerge.addedSavingEntries, 0);
    expect(secondMerge.addedWalletTransfers, 0);
    expect(secondMerge.addedBudgets, 0);
    expect(
      (await targetDb.select(targetDb.transactions).get()).length,
      expectedTxCount,
    );
  });
}
