import 'dart:io';

import 'package:drift/drift.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqlite3/sqlite3.dart';

import '../core/utils/formatters.dart';
import '../data/database/app_database.dart';
import '../data/database/connection/connection_native.dart';
import '../providers/app_providers.dart';
import 'backup_models.dart';
import 'local_file_saver.dart';
import 'privacy_shield_guard.dart';

class BackupService {
  BackupService._();

  static const int _minSqliteBytes = 4096;
  static const int _maxSqliteBytes = 250 * 1024 * 1024; // 250 MB batas aman

  static const _requiredTables = {
    'payment_methods',
    'categories',
    'saving_goals',
    'transactions',
    'saving_entries',
    'budgets',
  };

  static Future<SavedLocalFile> backupDatabase(AppDatabase db) async {
    final tempDir = await getTemporaryDirectory();
    await _cleanupOldTempBackups(tempDir);

    final now = DateTime.now();
    final stamp = Formatters.isoDate(now);
    final hh = now.hour.toString().padLeft(2, '0');
    final mm = now.minute.toString().padLeft(2, '0');
    final filename = 'fimo_backup_${stamp}_$hh$mm.sqlite';
    final tempBackupPath = p.join(tempDir.path, filename);

    await db.exportBackupTo(tempBackupPath);
    final bytes = await File(tempBackupPath).readAsBytes();
    try {
      await File(tempBackupPath).delete();
    } catch (_) {}

    return saveFileToAppFolder(
      bytes: bytes,
      fileName: filename,
      mimeType: 'application/octet-stream',
      subFolder: 'Backup',
      notificationTitle: 'Cadangan Data Selesai Disimpan',
    );
  }

  static Future<void> _cleanupOldTempBackups(Directory tempDir) async {
    try {
      await for (final entity in tempDir.list(followLinks: false)) {
        if (entity is File) {
          final base = p.basename(entity.path);
          if (base.startsWith('SimpleFinancialPlanner_Backup_') &&
              base.endsWith('.sqlite')) {
            await entity.delete();
          }
        }
      }
    } catch (_) {
      // Abaikan jika file temp sedang dikunci OS
    }
  }

  static Future<RestoreDatabaseResult> restoreDatabase(
    WidgetRef ref, {
    RestoreDatabaseMode mode = RestoreDatabaseMode.replace,
  }) async {
    final result = await PrivacyShieldGuard.runWithoutShield(
      () => FilePicker.platform.pickFiles(
        type: FileType.any,
        withData: false,
      ),
    );
    if (result == null || result.files.isEmpty) {
      return mode == RestoreDatabaseMode.merge
          ? RestoreDatabaseResult.cancelledMerge
          : RestoreDatabaseResult.cancelledReplace;
    }
    final pickedPath = result.files.single.path;
    if (pickedPath == null) {
      throw Exception('Lokasi file backup tidak dapat dibaca.');
    }

    final sourceFile = File(pickedPath);
    if (!await sourceFile.exists()) {
      throw Exception('File backup tidak ditemukan.');
    }

    await _validateSqliteBackupFile(sourceFile);

    if (mode == RestoreDatabaseMode.merge) {
      final currentDb = ref.read(databaseProvider);
      final mergeResult = await mergeSqliteFile(currentDb, sourceFile);
      notifyDataChanged(
        ref,
        message: ref.read(appStringsProvider).tr(
              'Berhasil menggabungkan +${mergeResult.addedTransactions} transaksi, +${mergeResult.addedSavingEntries} tabungan & +${mergeResult.addedWalletTransfers} pindah saldo (data lama tetap aman)',
              'Merged +${mergeResult.addedTransactions} transactions, +${mergeResult.addedSavingEntries} savings & +${mergeResult.addedWalletTransfers} transfers (existing data preserved)',
            ),
      );
      return mergeResult;
    }

    final targetFile = await getDatabaseFile();
    final rollbackFile = File('${targetFile.path}.bak');
    final stagingFile = File('${targetFile.path}.tmp');
    final walFile = File('${targetFile.path}-wal');
    final shmFile = File('${targetFile.path}-shm');

    // Siapkan file staging terlebih dahulu sebelum menutup DB aktif
    if (await stagingFile.exists()) await stagingFile.delete();
    await sourceFile.copy(stagingFile.path);

    final currentDb = ref.read(databaseProvider);
    await currentDb.close();

    var hadOriginal = false;
    try {
      if (await targetFile.exists()) {
        hadOriginal = true;
        if (await rollbackFile.exists()) await rollbackFile.delete();
        await targetFile.copy(rollbackFile.path);
      }
      if (await walFile.exists()) await walFile.delete();
      if (await shmFile.exists()) await shmFile.delete();

      if (await targetFile.exists()) {
        await targetFile.delete();
      }
      await stagingFile.rename(targetFile.path);

      if (await rollbackFile.exists()) {
        await rollbackFile.delete();
      }
    } catch (e) {
      // Atomic rollback: kembalikan database asli jika proses salin gagal
      try {
        if (hadOriginal && await rollbackFile.exists()) {
          if (await targetFile.exists()) await targetFile.delete();
          await rollbackFile.rename(targetFile.path);
        }
        if (await stagingFile.exists()) await stagingFile.delete();
      } catch (_) {}
      ref.invalidate(databaseProvider);
      notifyDataChanged(ref, silent: true);
      throw Exception('Gagal memulihkan database (data lama tetap aman): $e');
    }

    ref.invalidate(databaseProvider);
    notifyDataChanged(
      ref,
      message: ref.read(appStringsProvider).tr(
            'Database berhasil dipulihkan! Seluruh data telah diperbarui',
            'Database restored! All data has been updated',
          ),
    );
    return const RestoreDatabaseResult(
      restored: true,
      mode: RestoreDatabaseMode.replace,
    );
  }

  /// Menggabungkan isi file backup `.sqlite` ke dalam [targetDb] secara atomik
  /// TANPA menghapus data yang sudah ada sebelumnya, lengkap dengan remapping ID
  /// relasi dan pencegahan duplikasi bila file yang sama diimpor dua kali.
  static Future<RestoreDatabaseResult> mergeSqliteFile(
    AppDatabase targetDb,
    File sourceFile,
  ) async {
    await _validateSqliteBackupFile(sourceFile);

    final sourceDb = sqlite3.open(sourceFile.path, mode: OpenMode.readOnly);
    try {
      final sourceTables = sourceDb
          .select("SELECT name FROM sqlite_master WHERE type = 'table'")
          .map((r) => (r['name'] as String).toLowerCase())
          .toSet();

      Set<String> colsOf(String table) {
        if (!sourceTables.contains(table)) return const {};
        return sourceDb
            .select('PRAGMA table_info($table)')
            .map((r) => (r['name'] as String).toLowerCase())
            .toSet();
      }

      int? asInt(Row r, String col, Set<String> cols) {
        if (!cols.contains(col)) return null;
        final v = r[col];
        if (v == null) return null;
        if (v is int) return v;
        if (v is num) return v.toInt();
        return int.tryParse(v.toString());
      }

      String? asStr(Row r, String col, Set<String> cols) {
        if (!cols.contains(col)) return null;
        final v = r[col];
        return v?.toString();
      }

      bool asBool(Row r, String col, Set<String> cols, {bool fallback = true}) {
        if (!cols.contains(col)) return fallback;
        final v = r[col];
        if (v == null) return fallback;
        if (v is bool) return v;
        if (v is num) return v != 0;
        final s = v.toString().toLowerCase();
        return s == '1' || s == 'true';
      }

      var addedWallets = 0;
      var addedCategories = 0;
      var addedSavingGoals = 0;
      var addedTransactions = 0;
      var addedSavingEntries = 0;
      var addedWalletTransfers = 0;
      var addedBudgets = 0;

      await targetDb.transaction(() async {
        // 1. Gabungkan Payment Methods (cocokkan berdasarkan nama)
        final existingPms = await targetDb.select(targetDb.paymentMethods).get();
        final existingPmByName = <String, PaymentMethod>{
          for (final pm in existingPms) pm.name.trim().toLowerCase(): pm,
        };
        final existingTxPmIds =
            (await targetDb.select(targetDb.transactions).get())
                .map((e) => e.paymentMethodId)
                .toSet();
        final existingSavPmIds =
            (await targetDb.select(targetDb.savingEntries).get())
                .map((e) => e.paymentMethodId)
                .toSet();
        final existingTrfPmIds =
            (await targetDb.select(targetDb.walletTransfers).get())
                .expand((e) => [e.fromPaymentMethodId, e.toPaymentMethodId])
                .toSet();

        final pmCols = colsOf('payment_methods');
        final pmIdMap = <int, int>{};
        for (final row in sourceDb.select('SELECT * FROM payment_methods')) {
          final oldId = asInt(row, 'id', pmCols);
          final name = (asStr(row, 'name', pmCols) ?? '').trim();
          if (oldId == null || name.isEmpty) continue;
          final key = name.toLowerCase();
          final existing = existingPmByName[key];
          final srcInitBal = asInt(row, 'initial_balance', pmCols) ?? 0;
          final srcInitDate =
              asStr(row, 'initial_balance_date', pmCols) ??
                  Formatters.isoDate(DateTime.now());
          if (existing != null) {
            pmIdMap[oldId] = existing.id;
            // Jika dompet bawaan masih benar-benar kosong (saldo 0 & belum punya aktivitas)
            // sedangkan file impor membawa saldo awal, ikut isi saldo awal agar tidak minus.
            final isUnusedEmpty = existing.initialBalance == 0 &&
                !existingTxPmIds.contains(existing.id) &&
                !existingSavPmIds.contains(existing.id) &&
                !existingTrfPmIds.contains(existing.id);
            if (isUnusedEmpty && srcInitBal > 0) {
              await (targetDb.update(targetDb.paymentMethods)
                    ..where((t) => t.id.equals(existing.id)))
                  .write(
                PaymentMethodsCompanion(
                  initialBalance: Value(srcInitBal),
                  initialBalanceDate: Value(srcInitDate),
                ),
              );
            }
          } else {
            final newId = await targetDb.into(targetDb.paymentMethods).insert(
                  PaymentMethodsCompanion.insert(
                    name: name,
                    initialBalance: Value(srcInitBal),
                    initialBalanceDate: srcInitDate,
                    iconName: Value(asStr(row, 'icon_name', pmCols) ?? 'wallet'),
                    colorHex:
                        Value(asInt(row, 'color_hex', pmCols) ?? 0xFF0F766E),
                    cardStyle:
                        Value(asStr(row, 'card_style', pmCols) ?? 'blu_wave'),
                    cardType: Value(asStr(row, 'card_type', pmCols) ?? 'Debit'),
                    customImagePath: Value(
                      asStr(row, 'custom_image_path', pmCols),
                    ),
                    cardTopLabel: Value(asStr(row, 'card_top_label', pmCols)),
                    cardBadgeLabel:
                        Value(asStr(row, 'card_badge_label', pmCols)),
                    customDesignName:
                        Value(asStr(row, 'custom_design_name', pmCols)),
                    isActive: Value(asBool(row, 'is_active', pmCols)),
                  ),
                );
            pmIdMap[oldId] = newId;
            addedWallets++;
          }
        }

        // 2. Gabungkan Categories (cocokkan berdasarkan type + nama)
        final existingCats = await targetDb.select(targetDb.categories).get();
        final existingCatByKey = <String, Category>{
          for (final c in existingCats)
            '${c.type.toLowerCase()}|${c.name.trim().toLowerCase()}': c,
        };
        final catCols = colsOf('categories');
        final catIdMap = <int, int>{};
        for (final row in sourceDb.select('SELECT * FROM categories')) {
          final oldId = asInt(row, 'id', catCols);
          final name = (asStr(row, 'name', catCols) ?? '').trim();
          final type = (asStr(row, 'type', catCols) ?? '').trim().toLowerCase();
          if (oldId == null || name.isEmpty || type.isEmpty) continue;
          final key = '$type|${name.toLowerCase()}';
          final existing = existingCatByKey[key];
          if (existing != null) {
            catIdMap[oldId] = existing.id;
          } else {
            final newId = await targetDb.into(targetDb.categories).insert(
                  CategoriesCompanion.insert(
                    name: name,
                    type: type,
                    expenseSubType:
                        Value(asStr(row, 'expense_sub_type', catCols)),
                    iconName:
                        Value(asStr(row, 'icon_name', catCols) ?? 'category'),
                    colorHex:
                        Value(asInt(row, 'color_hex', catCols) ?? 0xFF2563EB),
                    isActive: Value(asBool(row, 'is_active', catCols)),
                  ),
                );
            catIdMap[oldId] = newId;
            addedCategories++;
          }
        }

        // 3. Gabungkan Saving Goals (cocokkan berdasarkan nama)
        final existingGoals = await targetDb.select(targetDb.savingGoals).get();
        final existingGoalByName = <String, SavingGoal>{
          for (final g in existingGoals) g.name.trim().toLowerCase(): g,
        };
        final goalCols = colsOf('saving_goals');
        final goalIdMap = <int, int>{};
        for (final row in sourceDb.select('SELECT * FROM saving_goals')) {
          final oldId = asInt(row, 'id', goalCols);
          final name = (asStr(row, 'name', goalCols) ?? '').trim();
          if (oldId == null || name.isEmpty) continue;
          final key = name.toLowerCase();
          final existing = existingGoalByName[key];
          if (existing != null) {
            goalIdMap[oldId] = existing.id;
          } else {
            final newId = await targetDb.into(targetDb.savingGoals).insert(
                  SavingGoalsCompanion.insert(
                    name: name,
                    targetAmount: asInt(row, 'target_amount', goalCols) ?? 0,
                    notes: Value(asStr(row, 'notes', goalCols)),
                    colorHex:
                        Value(asInt(row, 'color_hex', goalCols) ?? 0xFF7C3AED),
                    isActive: Value(asBool(row, 'is_active', goalCols)),
                  ),
                );
            goalIdMap[oldId] = newId;
            addedSavingGoals++;
          }
        }

        // 4. Gabungkan Transactions (dengan deduplikasi multiset anti-impor ganda)
        final existingTxs = await targetDb.select(targetDb.transactions).get();
        final existingTxCounts = <String, int>{};
        for (final tx in existingTxs) {
          final sig =
              '${tx.type}|${tx.date}|${tx.description.trim()}|${tx.categoryId}|${tx.amount}|${tx.paymentMethodId}|${tx.savingGoalId ?? ''}|${tx.countAsIncome}';
          existingTxCounts[sig] = (existingTxCounts[sig] ?? 0) + 1;
        }
        final txCols = colsOf('transactions');
        final hasCountAsIncomeCol = txCols.contains('count_as_income');
        for (final row in sourceDb.select('SELECT * FROM transactions')) {
          final type = (asStr(row, 'type', txCols) ?? '').trim();
          final date = (asStr(row, 'date', txCols) ?? '').trim();
          final desc = (asStr(row, 'description', txCols) ?? '').trim();
          final oldCatId = asInt(row, 'category_id', txCols);
          final amount = asInt(row, 'amount', txCols) ?? 0;
          final oldPmId = asInt(row, 'payment_method_id', txCols);
          final oldGoalId = asInt(row, 'saving_goal_id', txCols);
          final countAsInc = type == 'income' && hasCountAsIncomeCol
              ? asBool(row, 'count_as_income', txCols)
              : true;

          final newCatId = oldCatId != null ? catIdMap[oldCatId] : null;
          final newPmId = oldPmId != null ? pmIdMap[oldPmId] : null;
          final newGoalId = oldGoalId != null ? goalIdMap[oldGoalId] : null;
          if (type.isEmpty ||
              date.isEmpty ||
              amount <= 0 ||
              newCatId == null ||
              newPmId == null) {
            continue;
          }

          final sig =
              '$type|$date|$desc|$newCatId|$amount|$newPmId|${newGoalId ?? ''}|$countAsInc';
          final dupLeft = existingTxCounts[sig] ?? 0;
          if (dupLeft > 0) {
            existingTxCounts[sig] = dupLeft - 1;
            continue;
          }

          await targetDb.into(targetDb.transactions).insert(
                TransactionsCompanion.insert(
                  type: type,
                  date: date,
                  description: desc,
                  categoryId: newCatId,
                  amount: amount,
                  paymentMethodId: newPmId,
                  savingGoalId: Value(newGoalId),
                  countAsIncome: Value(countAsInc),
                ),
              );
          addedTransactions++;
        }

        // 5. Gabungkan Saving Entries (dengan deduplikasi multiset)
        final existingSavs =
            await targetDb.select(targetDb.savingEntries).get();
        final existingSavCounts = <String, int>{};
        for (final s in existingSavs) {
          final sig =
              '${s.date}|${s.description.trim()}|${s.savingGoalId}|${s.amount}|${s.paymentMethodId}|${s.entryType}|${s.deductsRealBalance}|${s.destinationPaymentMethodId ?? ''}';
          existingSavCounts[sig] = (existingSavCounts[sig] ?? 0) + 1;
        }
        final savCols = colsOf('saving_entries');
        for (final row in sourceDb.select('SELECT * FROM saving_entries')) {
          final date = (asStr(row, 'date', savCols) ?? '').trim();
          final desc = (asStr(row, 'description', savCols) ?? '').trim();
          final oldGoalId = asInt(row, 'saving_goal_id', savCols);
          final amount = asInt(row, 'amount', savCols) ?? 0;
          final oldPmId = asInt(row, 'payment_method_id', savCols);
          final entryType =
              (asStr(row, 'entry_type', savCols) ?? 'deposit').trim();
          final deducts = asBool(
            row,
            'deducts_real_balance',
            savCols,
            fallback: true,
          );
          final oldDestPmId =
              asInt(row, 'destination_payment_method_id', savCols);

          final newGoalId = oldGoalId != null ? goalIdMap[oldGoalId] : null;
          final newPmId = oldPmId != null ? pmIdMap[oldPmId] : null;
          final newDestPmId =
              oldDestPmId != null ? pmIdMap[oldDestPmId] : null;
          if (date.isEmpty ||
              amount <= 0 ||
              newGoalId == null ||
              newPmId == null) {
            continue;
          }

          final sig =
              '$date|$desc|$newGoalId|$amount|$newPmId|$entryType|$deducts|${newDestPmId ?? ''}';
          final dupLeft = existingSavCounts[sig] ?? 0;
          if (dupLeft > 0) {
            existingSavCounts[sig] = dupLeft - 1;
            continue;
          }

          await targetDb.into(targetDb.savingEntries).insert(
                SavingEntriesCompanion.insert(
                  date: date,
                  description: desc,
                  savingGoalId: newGoalId,
                  amount: amount,
                  paymentMethodId: newPmId,
                  entryType: Value(entryType),
                  deductsRealBalance: Value(deducts),
                  destinationPaymentMethodId: Value(newDestPmId),
                ),
              );
          addedSavingEntries++;
        }

        // 6. Gabungkan Wallet Transfers (jika tabel tersedia di file backup v7+)
        if (sourceTables.contains('wallet_transfers')) {
          final existingTrfs =
              await targetDb.select(targetDb.walletTransfers).get();
          final existingTrfCounts = <String, int>{};
          for (final tr in existingTrfs) {
            final sig =
                '${tr.date}|${tr.description.trim()}|${tr.fromPaymentMethodId}|${tr.toPaymentMethodId}|${tr.amount}|${tr.incomeCategoryId ?? ''}';
            existingTrfCounts[sig] = (existingTrfCounts[sig] ?? 0) + 1;
          }
          final trfCols = colsOf('wallet_transfers');
          for (final row in sourceDb.select('SELECT * FROM wallet_transfers')) {
            final date = (asStr(row, 'date', trfCols) ?? '').trim();
            final desc = (asStr(row, 'description', trfCols) ?? '').trim();
            final oldFrom = asInt(row, 'from_payment_method_id', trfCols);
            final oldTo = asInt(row, 'to_payment_method_id', trfCols);
            final oldIncomeCatId = asInt(row, 'income_category_id', trfCols);
            final amount = asInt(row, 'amount', trfCols) ?? 0;
            final newFrom = oldFrom != null ? pmIdMap[oldFrom] : null;
            final newTo = oldTo != null ? pmIdMap[oldTo] : null;
            final newIncomeCatId =
                oldIncomeCatId != null ? catIdMap[oldIncomeCatId] : null;
            if (date.isEmpty ||
                amount <= 0 ||
                newFrom == null ||
                newTo == null ||
                newFrom == newTo) {
              continue;
            }

            final sig =
                '$date|$desc|$newFrom|$newTo|$amount|${newIncomeCatId ?? ''}';
            final dupLeft = existingTrfCounts[sig] ?? 0;
            if (dupLeft > 0) {
              existingTrfCounts[sig] = dupLeft - 1;
              continue;
            }

            await targetDb.into(targetDb.walletTransfers).insert(
                  WalletTransfersCompanion.insert(
                    date: date,
                    description: desc,
                    fromPaymentMethodId: newFrom,
                    toPaymentMethodId: newTo,
                    amount: amount,
                    incomeCategoryId: Value(newIncomeCatId),
                  ),
                );
            addedWalletTransfers++;
          }
        }

        // 7. Gabungkan Budgets, Budget Income Categories & Budget Allocations
        final existingBudgets = await targetDb.select(targetDb.budgets).get();
        final existingBudgetByPeriod = <String, Budget>{
          for (final b in existingBudgets)
            '${b.periodType}|${b.year}|${b.month ?? ''}': b,
        };
        final budgetCols = colsOf('budgets');
        final budgetIdMap = <int, int>{};
        for (final row in sourceDb.select('SELECT * FROM budgets')) {
          final oldId = asInt(row, 'id', budgetCols);
          final periodType =
              (asStr(row, 'period_type', budgetCols) ?? 'monthly').trim();
          final year = asInt(row, 'year', budgetCols);
          final month = asInt(row, 'month', budgetCols);
          final filterMode =
              (asStr(row, 'income_filter_mode', budgetCols) ?? 'all').trim();
          final plannedSaving =
              asInt(row, 'planned_saving_amount', budgetCols) ?? 0;
          if (oldId == null || year == null) continue;
          final key = '$periodType|$year|${month ?? ''}';
          final existing = existingBudgetByPeriod[key];
          if (existing != null) {
            budgetIdMap[oldId] = existing.id;
            if (existing.plannedSavingAmount == 0 && plannedSaving > 0) {
              await (targetDb.update(targetDb.budgets)
                    ..where((t) => t.id.equals(existing.id)))
                  .write(
                BudgetsCompanion(
                  plannedSavingAmount: Value(plannedSaving),
                ),
              );
            }
          } else {
            final newId = await targetDb.into(targetDb.budgets).insert(
                  BudgetsCompanion.insert(
                    periodType: periodType,
                    year: year,
                    month: Value(month),
                    incomeFilterMode: Value(filterMode),
                    plannedSavingAmount: Value(plannedSaving),
                  ),
                );
            budgetIdMap[oldId] = newId;
            addedBudgets++;
          }
        }

        if (sourceTables.contains('budget_income_categories')) {
          final bicCols = colsOf('budget_income_categories');
          for (final row
              in sourceDb.select('SELECT * FROM budget_income_categories')) {
            final oldB = asInt(row, 'budget_id', bicCols);
            final oldC = asInt(row, 'category_id', bicCols);
            final newB = oldB != null ? budgetIdMap[oldB] : null;
            final newC = oldC != null ? catIdMap[oldC] : null;
            if (newB == null || newC == null) continue;
            await targetDb.into(targetDb.budgetIncomeCategories).insert(
                  BudgetIncomeCategoriesCompanion.insert(
                    budgetId: newB,
                    categoryId: newC,
                  ),
                  mode: InsertMode.insertOrIgnore,
                );
          }
        }

        if (sourceTables.contains('budget_allocations')) {
          final existingAllocs =
              await targetDb.select(targetDb.budgetAllocations).get();
          final existingAllocMap = <String, BudgetAllocation>{
            for (final a in existingAllocs) '${a.budgetId}|${a.categoryId}': a,
          };
          final allocCols = colsOf('budget_allocations');
          for (final row
              in sourceDb.select('SELECT * FROM budget_allocations')) {
            final oldB = asInt(row, 'budget_id', allocCols);
            final oldC = asInt(row, 'category_id', allocCols);
            final amt = asInt(row, 'allocated_amount', allocCols) ?? 0;
            final newB = oldB != null ? budgetIdMap[oldB] : null;
            final newC = oldC != null ? catIdMap[oldC] : null;
            if (newB == null || newC == null || amt <= 0) continue;

            final key = '$newB|$newC';
            final existing = existingAllocMap[key];
            if (existing == null) {
              await targetDb.into(targetDb.budgetAllocations).insert(
                    BudgetAllocationsCompanion.insert(
                      budgetId: newB,
                      categoryId: newC,
                      allocatedAmount: Value(amt),
                    ),
                  );
            } else if (existing.allocatedAmount <= 0) {
              await (targetDb.update(targetDb.budgetAllocations)
                    ..where((t) => t.id.equals(existing.id)))
                  .write(BudgetAllocationsCompanion(allocatedAmount: Value(amt)));
            }
          }
        }
      });

      return RestoreDatabaseResult(
        restored: true,
        mode: RestoreDatabaseMode.merge,
        addedWallets: addedWallets,
        addedCategories: addedCategories,
        addedSavingGoals: addedSavingGoals,
        addedTransactions: addedTransactions,
        addedSavingEntries: addedSavingEntries,
        addedWalletTransfers: addedWalletTransfers,
        addedBudgets: addedBudgets,
      );
    } finally {
      sourceDb.close();
    }
  }

  static Future<void> _validateSqliteBackupFile(File file) async {
    final size = await file.length();
    if (size < _minSqliteBytes) {
      throw Exception('File backup terlalu kecil atau rusak.');
    }
    if (size > _maxSqliteBytes) {
      throw Exception('Ukuran file backup melebihi batas aman (250 MB).');
    }

    final raf = file.openSync(mode: FileMode.read);
    try {
      final header = raf.readSync(16);
      const expected = 'SQLite format 3\x00';
      if (header.length < 16 || String.fromCharCodes(header) != expected) {
        throw Exception(
          'File yang dipilih bukan file database SQLite yang valid.',
        );
      }
    } finally {
      raf.closeSync();
    }

    final testDb = sqlite3.open(file.path, mode: OpenMode.readOnly);
    try {
      // Cek integritas halaman SQLite agar file korup tidak merusak aplikasi
      final integrity = testDb.select('PRAGMA quick_check(1)');
      final status = integrity.isNotEmpty
          ? (integrity.first.values.first?.toString().toLowerCase() ?? '')
          : '';
      if (status != 'ok') {
        throw Exception('File database SQLite rusak atau korup ($status).');
      }

      final rows = testDb.select(
        "SELECT name FROM sqlite_master WHERE type = 'table'",
      );
      final existingTables = rows.map((r) => r['name'] as String).toSet();
      final missing = _requiredTables.difference(existingTables);
      if (missing.isNotEmpty) {
        throw Exception(
          'File backup tidak cocok dengan struktur Simple Financial Planner.',
        );
      }
    } finally {
      testDb.close();
    }
  }
}
