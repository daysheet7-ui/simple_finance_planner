import 'package:drift/drift.dart';

import '../../core/utils/formatters.dart';
import '../database/app_database.dart';
import '../models/finance_models.dart';

class FinanceValidationException implements Exception {
  const FinanceValidationException(this.message);
  final String message;

  @override
  String toString() => message;
}

class FinanceRepository {
  FinanceRepository(this.db);

  final AppDatabase db;

  // ===========================================================================
  // PAYMENT METHODS
  // ===========================================================================

  Future<List<PaymentMethod>> getPaymentMethods({bool includeInactive = false}) {
    final query = db.select(db.paymentMethods);
    if (!includeInactive) {
      query.where((t) => t.isActive.equals(true));
    }
    query.orderBy([(t) => OrderingTerm.asc(t.id)]);
    return query.get();
  }

  Future<int> createPaymentMethod({
    required String name,
    required int initialBalance,
    required DateTime initialBalanceDate,
    String iconName = 'wallet',
    int colorHex = 0xFF0F766E,
    String cardStyle = 'blu_wave',
    String cardType = 'Debit',
    String? customImagePath,
    String? cardTopLabel,
    String? cardBadgeLabel,
    String? customDesignName,
  }) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty) {
      throw const FinanceValidationException(
          'Nama dompet keuangan wajib diisi.');
    }
    String? cleanOptional(String? v) {
      if (v == null) return null;
      final t = v.trim();
      return t.isEmpty ? null : t;
    }

    return db.into(db.paymentMethods).insert(
          PaymentMethodsCompanion.insert(
            name: trimmed,
            initialBalance: Value(initialBalance),
            initialBalanceDate: Formatters.isoDate(initialBalanceDate),
            iconName: Value(iconName),
            colorHex: Value(colorHex),
            cardStyle: Value(cardStyle),
            cardType: Value(cardType.trim().isEmpty ? 'Debit' : cardType.trim()),
            customImagePath: Value(customImagePath),
            cardTopLabel: Value(cleanOptional(cardTopLabel)),
            cardBadgeLabel: Value(cleanOptional(cardBadgeLabel)),
            customDesignName: Value(cleanOptional(customDesignName)),
          ),
        );
  }

  Future<void> updatePaymentMethod({
    required int id,
    required String name,
    required int initialBalance,
    required DateTime initialBalanceDate,
    required String iconName,
    required int colorHex,
    String? cardStyle,
    String? cardType,
    String? customImagePath,
    bool clearCustomImage = false,
    String? cardTopLabel,
    bool clearCardTopLabel = false,
    String? cardBadgeLabel,
    bool clearCardBadgeLabel = false,
    String? customDesignName,
    bool clearCustomDesignName = false,
    bool carryOverBalanceOnDateAdvance = true,
  }) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty) {
      throw const FinanceValidationException(
          'Nama dompet keuangan wajib diisi.');
    }
    String? cleanOptional(String? v) {
      if (v == null) return null;
      final t = v.trim();
      return t.isEmpty ? null : t;
    }

    final cleanTop = cleanOptional(cardTopLabel);
    final cleanBadge = cleanOptional(cardBadgeLabel);
    final cleanDesignName = cleanOptional(customDesignName);
    final newDateIso = Formatters.isoDate(initialBalanceDate);

    // Jika pengguna memajukan Tanggal Acuan Saldo Awal (mis. Des 2026 -> 1 Jan 2027)
    // tanpa mengubah angka Saldo Awal secara manual, bawa otomatis saldo bersih dari
    // rentang [tanggalLama, tanggalBaru) ke Saldo Awal baru agar saldo tidak anjlok jadi 0.
    var effectiveInitialBalance = initialBalance;
    if (carryOverBalanceOnDateAdvance) {
      final existing = await (db.select(db.paymentMethods)
            ..where((t) => t.id.equals(id)))
          .getSingleOrNull();
      if (existing != null &&
          newDateIso.compareTo(existing.initialBalanceDate) > 0 &&
          initialBalance == existing.initialBalance) {
        final carried = await getPaymentMethodMovementSummary(
          id,
          startDateIso: existing.initialBalanceDate,
          endDateExclusiveIso: newDateIso,
        );
        effectiveInitialBalance = existing.initialBalance + carried.netDelta;
      }
    }

    await (db.update(db.paymentMethods)..where((t) => t.id.equals(id))).write(
      PaymentMethodsCompanion(
        name: Value(trimmed),
        initialBalance: Value(effectiveInitialBalance),
        initialBalanceDate: Value(newDateIso),
        iconName: Value(iconName),
        colorHex: Value(colorHex),
        cardStyle: cardStyle != null ? Value(cardStyle) : const Value.absent(),
        cardType: cardType != null
            ? Value(cardType.trim().isEmpty ? 'Debit' : cardType.trim())
            : const Value.absent(),
        customImagePath: clearCustomImage
            ? const Value(null)
            : (customImagePath != null
                ? Value(customImagePath)
                : const Value.absent()),
        cardTopLabel: clearCardTopLabel
            ? const Value(null)
            : (cardTopLabel != null ? Value(cleanTop) : const Value.absent()),
        cardBadgeLabel: clearCardBadgeLabel
            ? const Value(null)
            : (cardBadgeLabel != null
                ? Value(cleanBadge)
                : const Value.absent()),
        customDesignName: clearCustomDesignName
            ? const Value(null)
            : (customDesignName != null
                ? Value(cleanDesignName)
                : const Value.absent()),
      ),
    );
  }

  /// Menghitung selisih bersih mutasi saldo real pada 1 dompet dalam rentang tanggal:
  /// - [startDateIso] (inklusif: date >= startDateIso)
  /// - [endDateExclusiveIso] (eksklusif: date < endDateExclusiveIso)
  Future<({int netDelta, int movementCount, String? earliestDateIso})>
      getPaymentMethodMovementSummary(
    int paymentMethodId, {
    String? startDateIso,
    String? endDateExclusiveIso,
  }) async {
    final batch = await Future.wait<dynamic>([
      (db.select(db.transactions)
            ..where((t) => t.paymentMethodId.equals(paymentMethodId)))
          .get(),
      (db.select(db.walletTransfers)
            ..where((t) =>
                t.fromPaymentMethodId.equals(paymentMethodId) |
                t.toPaymentMethodId.equals(paymentMethodId)))
          .get(),
      (db.select(db.savingEntries)
            ..where((t) =>
                t.paymentMethodId.equals(paymentMethodId) |
                t.destinationPaymentMethodId.equals(paymentMethodId)))
          .get(),
    ]);
    final allTx = batch[0] as List<Transaction>;
    final allTransfers = batch[1] as List<WalletTransfer>;
    final allSavingEntries = batch[2] as List<SavingEntry>;

    bool inWindow(String dateIso) {
      if (startDateIso != null && dateIso.compareTo(startDateIso) < 0) {
        return false;
      }
      if (endDateExclusiveIso != null &&
          dateIso.compareTo(endDateExclusiveIso) >= 0) {
        return false;
      }
      return true;
    }

    var netDelta = 0;
    var count = 0;
    String? earliest;

    void record(String dateIso, int delta) {
      netDelta += delta;
      count++;
      if (earliest == null || dateIso.compareTo(earliest!) < 0) {
        earliest = dateIso;
      }
    }

    for (final tx in allTx) {
      if (!inWindow(tx.date)) continue;
      record(tx.date, tx.type == 'income' ? tx.amount : -tx.amount);
    }

    for (final tr in allTransfers) {
      if (!inWindow(tr.date)) continue;
      var delta = 0;
      if (tr.fromPaymentMethodId == paymentMethodId) delta -= tr.amount;
      if (tr.toPaymentMethodId == paymentMethodId) delta += tr.amount;
      if (delta != 0) record(tr.date, delta);
    }

    for (final entry in allSavingEntries) {
      if (!inWindow(entry.date)) continue;
      var delta = 0;
      if (entry.entryType == 'withdraw') {
        final isTransferToOther = !entry.deductsRealBalance &&
            entry.destinationPaymentMethodId != null &&
            entry.destinationPaymentMethodId != entry.paymentMethodId;
        if (entry.paymentMethodId == paymentMethodId &&
            (entry.deductsRealBalance || isTransferToOther)) {
          delta -= entry.amount;
        }
        if (isTransferToOther &&
            entry.destinationPaymentMethodId == paymentMethodId) {
          delta += entry.amount;
        }
      } else if (entry.entryType == 'transfer' && entry.deductsRealBalance) {
        if (entry.paymentMethodId == paymentMethodId) delta -= entry.amount;
        if (entry.destinationPaymentMethodId == paymentMethodId) {
          delta += entry.amount;
        }
      }
      if (delta != 0) record(entry.date, delta);
    }

    return (netDelta: netDelta, movementCount: count, earliestDateIso: earliest);
  }

  /// Menghitung proyeksi saldo & mutasi dompet untuk form Edit Dompet ketika
  /// pengguna mengubah Tanggal Acuan Saldo Awal (termasuk deteksi mutasi lama yang terlewati).
  Future<WalletDateProjection?> getWalletDateProjection({
    required int paymentMethodId,
    required DateTime candidateInitialDate,
  }) async {
    final pm = await (db.select(db.paymentMethods)
          ..where((t) => t.id.equals(paymentMethodId)))
        .getSingleOrNull();
    if (pm == null) return null;

    final candIso = Formatters.isoDate(candidateInitialDate);
    final oldIso = pm.initialBalanceDate;
    final isAdvancing = candIso.compareTo(oldIso) > 0;

    final batch = await Future.wait<dynamic>([
      _computeSingleMethodBalance(pm),
      getPaymentMethodMovementSummary(
        paymentMethodId,
        startDateIso: candIso,
      ),
      getPaymentMethodMovementSummary(
        paymentMethodId,
        endDateExclusiveIso: candIso,
      ),
      if (isAdvancing)
        getPaymentMethodMovementSummary(
          paymentMethodId,
          startDateIso: oldIso,
          endDateExclusiveIso: candIso,
        )
      else
        Future<({int netDelta, int movementCount, String? earliestDateIso})>.value(
          (netDelta: 0, movementCount: 0, earliestDateIso: null),
        ),
    ]);

    final currentBal = batch[0] as PaymentMethodBalanceSummary;
    final onOrAfter =
        batch[1] as ({int netDelta, int movementCount, String? earliestDateIso});
    final beforeCand =
        batch[2] as ({int netDelta, int movementCount, String? earliestDateIso});
    final betweenOldAndCand =
        batch[3] as ({int netDelta, int movementCount, String? earliestDateIso});

    final carriedDelta = isAdvancing ? betweenOldAndCand.netDelta : 0;
    final carriedOpening = pm.initialBalance + carriedDelta;

    return WalletDateProjection(
      oldInitialBalance: pm.initialBalance,
      oldInitialBalanceDate: oldIso,
      candidateDateIso: candIso,
      carriedOpeningBalance: carriedOpening,
      carriedDelta: carriedDelta,
      netOnOrAfterCandidate: onOrAfter.netDelta,
      currentRealBalance: currentBal.realBalance,
      totalSavingAllocated: currentBal.totalSavingAllocated,
      beforeCandidateCount: beforeCand.movementCount,
      beforeCandidateNet: beforeCand.netDelta,
      earliestMovementDateIso: beforeCand.earliestDateIso,
    );
  }

  Future<void> deleteOrArchivePaymentMethod(int id) async {
    final txCount = await (db.select(db.transactions)
          ..where((t) => t.paymentMethodId.equals(id)))
        .get();
    final savingCount = await (db.select(db.savingEntries)
          ..where((t) =>
              t.paymentMethodId.equals(id) |
              t.destinationPaymentMethodId.equals(id)))
        .get();

    if (txCount.isEmpty && savingCount.isEmpty) {
      await (db.delete(db.paymentMethods)..where((t) => t.id.equals(id))).go();
    } else {
      await (db.update(db.paymentMethods)..where((t) => t.id.equals(id)))
          .write(const PaymentMethodsCompanion(isActive: Value(false)));
    }
  }

  // ===========================================================================
  // CATEGORIES (INCOME, NEEDS, WANTS)
  // ===========================================================================

  Future<List<Category>> getCategories({
    String? type,
    String? expenseSubType,
    bool includeInactive = false,
  }) {
    final query = db.select(db.categories);
    if (!includeInactive) {
      query.where((t) => t.isActive.equals(true));
    }
    if (type != null) {
      query.where((t) => t.type.equals(type));
    }
    if (expenseSubType != null) {
      query.where((t) => t.expenseSubType.equals(expenseSubType));
    }
    query.orderBy([(t) => OrderingTerm.asc(t.name)]);
    return query.get();
  }

  Future<int> createCategory({
    required String name,
    required String type,
    String? expenseSubType,
    String iconName = 'category',
    int colorHex = 0xFF2563EB,
  }) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty) {
      throw const FinanceValidationException('Nama kategori wajib diisi.');
    }
    if (type == 'expense' &&
        expenseSubType != 'needs' &&
        expenseSubType != 'wants') {
      throw const FinanceValidationException(
          'Sub kategori expense harus Needs atau Wants.');
    }
    return db.into(db.categories).insert(
          CategoriesCompanion.insert(
            name: trimmed,
            type: type,
            expenseSubType: Value(type == 'expense' ? expenseSubType : null),
            iconName: Value(iconName),
            colorHex: Value(colorHex),
          ),
        );
  }

  Future<void> updateCategory({
    required int id,
    required String name,
    required String iconName,
    required int colorHex,
    String? expenseSubType,
  }) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty) {
      throw const FinanceValidationException('Nama kategori wajib diisi.');
    }
    await (db.update(db.categories)..where((t) => t.id.equals(id))).write(
      CategoriesCompanion(
        name: Value(trimmed),
        iconName: Value(iconName),
        colorHex: Value(colorHex),
        expenseSubType: expenseSubType != null
            ? Value(expenseSubType)
            : const Value.absent(),
      ),
    );
  }

  Future<void> deleteOrArchiveCategory(int id) async {
    final txUsed = await (db.select(db.transactions)
          ..where((t) => t.categoryId.equals(id)))
        .get();
    final budgetAllocUsed = await (db.select(db.budgetAllocations)
          ..where((t) => t.categoryId.equals(id)))
        .get();
    final budgetIncUsed = await (db.select(db.budgetIncomeCategories)
          ..where((t) => t.categoryId.equals(id)))
        .get();
    final transferIncUsed = await (db.select(db.walletTransfers)
          ..where((t) => t.incomeCategoryId.equals(id)))
        .get();

    if (txUsed.isEmpty &&
        budgetAllocUsed.isEmpty &&
        budgetIncUsed.isEmpty &&
        transferIncUsed.isEmpty) {
      await (db.delete(db.categories)..where((t) => t.id.equals(id))).go();
    } else {
      await (db.update(db.categories)..where((t) => t.id.equals(id)))
          .write(const CategoriesCompanion(isActive: Value(false)));
    }
  }

  // ===========================================================================
  // SAVING GOALS & ENTRIES
  // ===========================================================================

  Future<List<SavingGoal>> getSavingGoals({bool includeInactive = false}) {
    final query = db.select(db.savingGoals);
    if (!includeInactive) {
      query.where((t) => t.isActive.equals(true));
    }
    query.orderBy([(t) => OrderingTerm.desc(t.createdAt)]);
    return query.get();
  }

  Future<int> createSavingGoal({
    required String name,
    required int targetAmount,
    String? notes,
    int colorHex = 0xFF7C3AED,
  }) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty) {
      throw const FinanceValidationException('Nama target saving wajib diisi.');
    }
    if (targetAmount <= 0) {
      throw const FinanceValidationException('Nominal target harus lebih dari 0.');
    }
    return db.into(db.savingGoals).insert(
          SavingGoalsCompanion.insert(
            name: trimmed,
            targetAmount: targetAmount,
            notes: Value(notes?.trim().isEmpty == true ? null : notes?.trim()),
            colorHex: Value(colorHex),
          ),
        );
  }

  Future<void> updateSavingGoal({
    required int id,
    required String name,
    required int targetAmount,
    String? notes,
    required int colorHex,
  }) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty) {
      throw const FinanceValidationException('Nama target saving wajib diisi.');
    }
    if (targetAmount <= 0) {
      throw const FinanceValidationException('Nominal target harus lebih dari 0.');
    }
    await (db.update(db.savingGoals)..where((t) => t.id.equals(id))).write(
      SavingGoalsCompanion(
        name: Value(trimmed),
        targetAmount: Value(targetAmount),
        notes: Value(notes?.trim().isEmpty == true ? null : notes?.trim()),
        colorHex: Value(colorHex),
      ),
    );
  }

  Future<void> deleteOrArchiveSavingGoal(int id) async {
    final entries = await (db.select(db.savingEntries)
          ..where((t) => t.savingGoalId.equals(id)))
        .get();
    final usedTx = await (db.select(db.transactions)
          ..where((t) => t.savingGoalId.equals(id)))
        .get();

    if (entries.isEmpty && usedTx.isEmpty) {
      await (db.delete(db.savingGoals)..where((t) => t.id.equals(id))).go();
    } else {
      await (db.update(db.savingGoals)..where((t) => t.id.equals(id)))
          .write(const SavingGoalsCompanion(isActive: Value(false)));
    }
  }

  /// Menghitung saldo saving tersedia untuk target [savingGoalId] di [paymentMethodId].
  Future<int> getAvailableSavingForGoalInMethod({
    required int paymentMethodId,
    required int savingGoalId,
    int? excludeTransactionId,
    int? excludeSavingEntryId,
  }) async {
    final entries = await (db.select(db.savingEntries)
          ..where((t) =>
              t.savingGoalId.equals(savingGoalId) &
              (t.paymentMethodId.equals(paymentMethodId) |
                  t.destinationPaymentMethodId.equals(paymentMethodId))))
        .get();

    var netEntries = 0;
    for (final e in entries) {
      if (e.id == excludeSavingEntryId) continue;
      if (e.entryType == 'transfer') {
        if (e.paymentMethodId == paymentMethodId) {
          netEntries -= e.amount;
        }
        if (e.destinationPaymentMethodId == paymentMethodId) {
          netEntries += e.amount;
        }
      } else if (e.paymentMethodId == paymentMethodId) {
        if (e.entryType == 'withdraw') {
          netEntries -= e.amount;
        } else {
          netEntries += e.amount;
        }
      }
    }

    final expenses = await (db.select(db.transactions)
          ..where((t) =>
              t.type.equals('expense') &
              t.paymentMethodId.equals(paymentMethodId) &
              t.savingGoalId.equals(savingGoalId)))
        .get();

    final used = expenses
        .where((tx) => tx.id != excludeTransactionId)
        .fold<int>(0, (sum, tx) => sum + tx.amount);

    return netEntries - used;
  }

  /// Mengembalikan daftar target saving yang memiliki saldo > 0 pada payment method tertentu.
  /// Dioptimalkan menjadi 1 batch paralel (3 query) + agregasi tunggal O(N), menghilangkan N+1 query saat membuka form transaksi!
  Future<List<SavingGoalAllocationInMethod>> getAvailableSavingGoalsForMethod(
    int paymentMethodId, {
    int? excludeTransactionId,
  }) async {
    final resultsFuture = await Future.wait<dynamic>([
      getSavingGoals(includeInactive: true),
      (db.select(db.savingEntries)
            ..where((t) =>
                t.paymentMethodId.equals(paymentMethodId) |
                t.destinationPaymentMethodId.equals(paymentMethodId)))
          .get(),
      (db.select(db.transactions)
            ..where((t) =>
                t.type.equals('expense') &
                t.paymentMethodId.equals(paymentMethodId) &
                t.savingGoalId.isNotNull()))
          .get(),
    ]);

    final goals = resultsFuture[0] as List<SavingGoal>;
    final entries = resultsFuture[1] as List<SavingEntry>;
    final expenses = resultsFuture[2] as List<Transaction>;

    final netByGoal = <int, int>{};
    for (final e in entries) {
      if (e.entryType == 'transfer') {
        if (e.paymentMethodId == paymentMethodId) {
          netByGoal[e.savingGoalId] =
              (netByGoal[e.savingGoalId] ?? 0) - e.amount;
        }
        if (e.destinationPaymentMethodId == paymentMethodId) {
          netByGoal[e.savingGoalId] =
              (netByGoal[e.savingGoalId] ?? 0) + e.amount;
        }
      } else if (e.paymentMethodId == paymentMethodId) {
        final delta = e.entryType == 'withdraw' ? -e.amount : e.amount;
        netByGoal[e.savingGoalId] = (netByGoal[e.savingGoalId] ?? 0) + delta;
      }
    }

    for (final tx in expenses) {
      if (tx.id == excludeTransactionId) continue;
      final gid = tx.savingGoalId;
      if (gid == null) continue;
      netByGoal[gid] = (netByGoal[gid] ?? 0) - tx.amount;
    }

    final results = <SavingGoalAllocationInMethod>[];
    for (final goal in goals) {
      final avail = netByGoal[goal.id] ?? 0;
      if (avail > 0) {
        results.add(SavingGoalAllocationInMethod(goal: goal, amount: avail));
      }
    }
    return results;
  }

  Future<int> addSavingEntry({
    required DateTime date,
    String? description,
    required int savingGoalId,
    required int amount,
    required int paymentMethodId,
    String entryType = 'deposit',
  }) async {
    if (amount <= 0) {
      throw const FinanceValidationException('Nominal saving harus lebih dari 0.');
    }
    if (entryType == 'withdraw') {
      await addSavingWithdraws(
        date: date,
        description: description,
        savingGoalId: savingGoalId,
        splits: [
          SavingWithdrawSplitInput(
            paymentMethodId: paymentMethodId,
            amount: amount,
          ),
        ],
      );
      return 0;
    }
    final cleanDesc = description?.trim() ?? '';
    return db.into(db.savingEntries).insert(
          SavingEntriesCompanion.insert(
            date: Formatters.isoDate(date),
            description: cleanDesc.isEmpty ? 'Setoran Saving' : cleanDesc,
            savingGoalId: savingGoalId,
            amount: amount,
            paymentMethodId: paymentMethodId,
            entryType: const Value('deposit'),
          ),
        );
  }

  /// Withdraw saving dari 1 atau beberapa payment method sekaligus secara atomik.
  /// - Mode 1 ([deductsRealBalance] = true): uang keluar (potong saldo real & saldo saving,
  ///   otomatis masuk pengeluaran dari saving tanpa perlu Needs/Wants).
  /// - Mode 2 ([deductsRealBalance] = false): kembalikan/pindahkan ke saldo bebas.
  ///   Jika [destinationPaymentMethodId] == null (atau sama dg sumber), dana kembali ke saldo bebas
  ///   pada payment method asal. Jika berbeda, saldo real dipindahkan dari sumber ke tujuan (transfer).
  Future<void> addSavingWithdraws({
    required DateTime date,
    String? description,
    required int savingGoalId,
    required List<SavingWithdrawSplitInput> splits,
    bool deductsRealBalance = true,
    int? destinationPaymentMethodId,
  }) async {
    if (splits.isEmpty) {
      throw const FinanceValidationException(
          'Pilih minimal 1 dompet keuangan untuk withdraw.');
    }

    // Gabungkan jika ada paymentMethodId yang sama
    final merged = <int, int>{};
    for (final s in splits) {
      if (s.amount <= 0) {
        throw const FinanceValidationException(
            'Nominal withdraw harus lebih dari 0.');
      }
      merged[s.paymentMethodId] = (merged[s.paymentMethodId] ?? 0) + s.amount;
    }

    final goal = await (db.select(db.savingGoals)
          ..where((t) => t.id.equals(savingGoalId)))
        .getSingle();

    final methods = {
      for (final m in await getPaymentMethods(includeInactive: true)) m.id: m,
    };

    // Validasi kecukupan saldo saving & saldo real di tiap payment method sebelum menyimpan
    final dateIsoCheck = Formatters.isoDate(date);
    for (final kv in merged.entries) {
      final avail = await getAvailableSavingForGoalInMethod(
        paymentMethodId: kv.key,
        savingGoalId: savingGoalId,
      );
      final pm = methods[kv.key];
      final pmName = pm?.name ?? 'Dompet Keuangan';
      if (kv.value > avail) {
        throw FinanceValidationException(
          'Saldo saving "${goal.name}" di $pmName hanya tersedia ${Formatters.rupiah(avail)}.',
        );
      }
      final isTransferToOther = !deductsRealBalance &&
          destinationPaymentMethodId != null &&
          destinationPaymentMethodId != kv.key;
      if (pm != null &&
          (deductsRealBalance || isTransferToOther) &&
          dateIsoCheck.compareTo(pm.initialBalanceDate) >= 0) {
        final bal = await _computeSingleMethodBalance(pm);
        if (kv.value > bal.realBalance) {
          throw FinanceValidationException(
            'Saldo real $pmName tidak mencukupi (tersedia ${Formatters.rupiah(bal.realBalance)}, dibutuhkan ${Formatters.rupiah(kv.value)}).',
          );
        }
      }
    }

    final cleanDesc = description?.trim() ?? '';
    final destName = destinationPaymentMethodId != null
        ? methods[destinationPaymentMethodId]?.name
        : null;
    final defaultDesc = deductsRealBalance
        ? 'Withdraw Saving'
        : (destName != null
            ? 'Pindah Saving ke $destName'
            : 'Kembalikan ke Saldo Bebas');
    final finalDesc = cleanDesc.isEmpty ? defaultDesc : cleanDesc;
    final dateIso = Formatters.isoDate(date);

    await db.transaction(() async {
      for (final kv in merged.entries) {
        final effectiveDest = (!deductsRealBalance &&
                destinationPaymentMethodId != null &&
                destinationPaymentMethodId != kv.key)
            ? destinationPaymentMethodId
            : null;
        await db.into(db.savingEntries).insert(
              SavingEntriesCompanion.insert(
                date: dateIso,
                description: finalDesc,
                savingGoalId: savingGoalId,
                amount: kv.value,
                paymentMethodId: kv.key,
                entryType: const Value('withdraw'),
                deductsRealBalance: Value(deductsRealBalance),
                destinationPaymentMethodId: Value(effectiveDest),
              ),
            );
      }
    });
  }

  /// Memindahkan saldo saving suatu target dari 1 Payment Method ke Payment Method lain.
  /// - [moveRealBalance] = true (default): memindahkan alokasi saving SEKALIGUS saldo real
  ///   antar payment method (seperti transfer rekening tabungan BCA -> Mandiri).
  /// - [moveRealBalance] = false: hanya memindahkan alokasi catatan saving tanpa memindahkan saldo real.
  Future<int> transferSavingBetweenMethods({
    required DateTime date,
    String? description,
    required int savingGoalId,
    required int fromPaymentMethodId,
    required int toPaymentMethodId,
    required int amount,
    bool moveRealBalance = true,
  }) async {
    if (amount <= 0) {
      throw const FinanceValidationException(
          'Nominal pindah saving harus lebih dari 0.');
    }
    if (fromPaymentMethodId == toPaymentMethodId) {
      throw const FinanceValidationException(
          'Dompet keuangan asal dan tujuan tidak boleh sama.');
    }

    final avail = await getAvailableSavingForGoalInMethod(
      paymentMethodId: fromPaymentMethodId,
      savingGoalId: savingGoalId,
    );
    if (amount > avail) {
      final goal = await (db.select(db.savingGoals)
            ..where((t) => t.id.equals(savingGoalId)))
          .getSingle();
      final fromPm = await (db.select(db.paymentMethods)
            ..where((t) => t.id.equals(fromPaymentMethodId)))
          .getSingle();
      throw FinanceValidationException(
        'Saldo saving "${goal.name}" di ${fromPm.name} hanya tersedia ${Formatters.rupiah(avail)}.',
      );
    }

    final fromPm = await (db.select(db.paymentMethods)
          ..where((t) => t.id.equals(fromPaymentMethodId)))
        .getSingle();
    final toPm = await (db.select(db.paymentMethods)
          ..where((t) => t.id.equals(toPaymentMethodId)))
        .getSingle();

    final cleanDesc = description?.trim() ?? '';
    final finalDesc = cleanDesc.isEmpty
        ? 'Pindah Saving ${fromPm.name} → ${toPm.name}'
        : cleanDesc;

    return db.into(db.savingEntries).insert(
          SavingEntriesCompanion.insert(
            date: Formatters.isoDate(date),
            description: finalDesc,
            savingGoalId: savingGoalId,
            amount: amount,
            paymentMethodId: fromPaymentMethodId,
            entryType: const Value('transfer'),
            deductsRealBalance: Value(moveRealBalance),
            destinationPaymentMethodId: Value(toPaymentMethodId),
          ),
        );
  }

  Future<void> updateSavingEntry({
    required int id,
    required DateTime date,
    String? description,
    required int savingGoalId,
    required int amount,
    required int paymentMethodId,
  }) async {
    if (amount <= 0) {
      throw const FinanceValidationException('Nominal saving harus lebih dari 0.');
    }

    final existing = await (db.select(db.savingEntries)
          ..where((t) => t.id.equals(id)))
        .getSingle();

    final isWithdraw = existing.entryType == 'withdraw';

    if (!isWithdraw) {
      final remainingWithoutOld = await getAvailableSavingForGoalInMethod(
        paymentMethodId: existing.paymentMethodId,
        savingGoalId: existing.savingGoalId,
        excludeSavingEntryId: id,
      );
      final sameBucket = existing.paymentMethodId == paymentMethodId &&
          existing.savingGoalId == savingGoalId;
      final projectedOldBucket =
          sameBucket ? remainingWithoutOld + amount : remainingWithoutOld;
      if (projectedOldBucket < 0) {
        throw const FinanceValidationException(
            'Tidak bisa mengubah setoran ini karena sebagian saldo saving sudah dipakai atau ditarik.');
      }
    } else {
      final availTarget = await getAvailableSavingForGoalInMethod(
        paymentMethodId: paymentMethodId,
        savingGoalId: savingGoalId,
        excludeSavingEntryId: id,
      );
      if (amount > availTarget) {
        throw FinanceValidationException(
          'Nominal withdraw melebihi saldo saving tersedia (${Formatters.rupiah(availTarget)}).',
        );
      }
    }

    final cleanDesc = description?.trim() ?? '';
    await (db.update(db.savingEntries)..where((t) => t.id.equals(id))).write(
      SavingEntriesCompanion(
        date: Value(Formatters.isoDate(date)),
        description: Value(
          cleanDesc.isEmpty
              ? (isWithdraw ? 'Withdraw Saving' : 'Setoran Saving')
              : cleanDesc,
        ),
        savingGoalId: Value(savingGoalId),
        amount: Value(amount),
        paymentMethodId: Value(paymentMethodId),
      ),
    );
  }

  Future<void> deleteSavingEntry(int id) async {
    final existing = await (db.select(db.savingEntries)
          ..where((t) => t.id.equals(id)))
        .getSingle();

    if (existing.entryType == 'transfer' &&
        existing.destinationPaymentMethodId != null) {
      final remainingDest = await getAvailableSavingForGoalInMethod(
        paymentMethodId: existing.destinationPaymentMethodId!,
        savingGoalId: existing.savingGoalId,
        excludeSavingEntryId: id,
      );
      if (remainingDest < 0) {
        throw const FinanceValidationException(
            'Tidak bisa menghapus pindah saving ini karena dana di rekening tujuan sudah terpakai atau ditarik.');
      }
    } else if (existing.entryType != 'withdraw') {
      final remainingWithoutThis = await getAvailableSavingForGoalInMethod(
        paymentMethodId: existing.paymentMethodId,
        savingGoalId: existing.savingGoalId,
        excludeSavingEntryId: id,
      );
      if (remainingWithoutThis < 0) {
        throw const FinanceValidationException(
            'Tidak bisa menghapus setoran ini karena dananya sudah terpakai atau ditarik.');
      }
    }

    await (db.delete(db.savingEntries)..where((t) => t.id.equals(id))).go();
  }

  Future<List<SavingEntryViewItem>> getSavingEntryViewItems({
    int? savingGoalId,
    String? startDateIso,
    String? endDateIso,
    Map<int, SavingGoal>? preloadedGoals,
    Map<int, PaymentMethod>? preloadedMethods,
  }) async {
    final query = db.select(db.savingEntries);
    if (savingGoalId != null) {
      query.where((t) => t.savingGoalId.equals(savingGoalId));
    }
    if (startDateIso != null) {
      query.where((t) => t.date.isBiggerOrEqualValue(startDateIso));
    }
    if (endDateIso != null) {
      query.where((t) => t.date.isSmallerOrEqualValue(endDateIso));
    }
    query.orderBy([
      (t) => OrderingTerm.desc(t.date),
      (t) => OrderingTerm.desc(t.id),
    ]);

    late final List<SavingEntry> entries;
    late final Map<int, SavingGoal> goals;
    late final Map<int, PaymentMethod> methods;
    if (preloadedGoals != null && preloadedMethods != null) {
      entries = await query.get();
      goals = preloadedGoals;
      methods = preloadedMethods;
    } else {
      final batch = await Future.wait<dynamic>([
        query.get(),
        preloadedGoals != null
            ? Future<Map<int, SavingGoal>>.value(preloadedGoals)
            : getSavingGoals(includeInactive: true).then(
                (l) => <int, SavingGoal>{for (final g in l) g.id: g},
              ),
        preloadedMethods != null
            ? Future<Map<int, PaymentMethod>>.value(preloadedMethods)
            : getPaymentMethods(includeInactive: true).then(
                (l) => <int, PaymentMethod>{for (final m in l) m.id: m},
              ),
      ]);
      entries = batch[0] as List<SavingEntry>;
      goals = batch[1] as Map<int, SavingGoal>;
      methods = batch[2] as Map<int, PaymentMethod>;
    }

    return entries
        .where((e) =>
            goals.containsKey(e.savingGoalId) &&
            methods.containsKey(e.paymentMethodId))
        .map(
          (e) => SavingEntryViewItem(
            entry: e,
            goal: goals[e.savingGoalId]!,
            paymentMethod: methods[e.paymentMethodId]!,
            destinationPaymentMethod: e.destinationPaymentMethodId != null
                ? methods[e.destinationPaymentMethodId!]
                : null,
          ),
        )
        .toList();
  }

  Future<SavingEntryViewItem?> getSavingEntryViewItemById(int id) async {
    final entry = await (db.select(db.savingEntries)
          ..where((t) => t.id.equals(id)))
        .getSingleOrNull();
    if (entry == null) return null;

    final goal = await (db.select(db.savingGoals)
          ..where((t) => t.id.equals(entry.savingGoalId)))
        .getSingleOrNull();
    final pm = await (db.select(db.paymentMethods)
          ..where((t) => t.id.equals(entry.paymentMethodId)))
        .getSingleOrNull();
    if (goal == null || pm == null) return null;

    PaymentMethod? destPm;
    if (entry.destinationPaymentMethodId != null) {
      destPm = await (db.select(db.paymentMethods)
            ..where((t) => t.id.equals(entry.destinationPaymentMethodId!)))
          .getSingleOrNull();
    }

    return SavingEntryViewItem(
      entry: entry,
      goal: goal,
      paymentMethod: pm,
      destinationPaymentMethod: destPm,
    );
  }

  // ===========================================================================
  // TRANSACTIONS (INCOME & EXPENSES)
  // ===========================================================================

  /// Validasi kecukupan saldo payment method sebelum menyimpan pengeluaran
  /// agar saldo rekening tidak pernah minus dan alokasi saving tidak terpotong tanpa izin.
  Future<void> _validateExpenseBalance({
    required int paymentMethodId,
    required DateTime date,
    required int amount,
    int? savingGoalId,
    int? excludeTransactionId,
  }) async {
    final pm = await (db.select(db.paymentMethods)
          ..where((t) => t.id.equals(paymentMethodId)))
        .getSingle();

    final dateIso = Formatters.isoDate(date);
    // Transaksi historis sebelum tanggal acuan saldo awal tidak memotong saldo berjalan
    if (dateIso.compareTo(pm.initialBalanceDate) < 0) {
      return;
    }

    final balance = await _computeSingleMethodBalance(
      pm,
      excludeTransactionId: excludeTransactionId,
    );

    if (amount > balance.realBalance) {
      final shortfall = amount - balance.realBalance;
      throw FinanceValidationException(
        'Saldo ${pm.name} tidak mencukupi!\n\n'
        'Saldo tersedia: ${Formatters.rupiah(balance.realBalance)}\n'
        'Pengeluaran: ${Formatters.rupiah(amount)}\n'
        'Kurang: ${Formatters.rupiah(shortfall)}\n\n'
        'Pilih metode pembayaran lain atau tambah saldo/pemasukan terlebih dahulu.',
      );
    }

    if (savingGoalId == null && amount > balance.freeBalance) {
      final shortfallFree = amount - balance.freeBalance;
      throw FinanceValidationException(
        'Saldo bebas di ${pm.name} tidak mencukupi!\n\n'
        'Saldo bebas: ${Formatters.rupiah(balance.freeBalance)}\n'
        'Saldo saving terkunci: ${Formatters.rupiah(balance.totalSavingAllocated)}\n'
        'Pengeluaran: ${Formatters.rupiah(amount)} (kurang ${Formatters.rupiah(shortfallFree)})\n\n'
        'Aktifkan opsi "Pakai Saldo Saving?" jika ingin memakai dana tabungan, atau pilih metode pembayaran lain.',
      );
    }
  }

  /// Menghitung saldo real, alokasi saving, dan saldo bebas untuk 1 payment method
  /// (mendukung excludeTransactionId / excludeTransferId untuk validasi saat edit).
  Future<PaymentMethodBalanceSummary> _computeSingleMethodBalance(
    PaymentMethod pm, {
    int? excludeTransactionId,
    int? excludeTransferId,
  }) async {
    final allTx = await (db.select(db.transactions)
          ..where((t) => t.paymentMethodId.equals(pm.id)))
        .get();
    final allSavingEntries = await (db.select(db.savingEntries)
          ..where((t) =>
              t.paymentMethodId.equals(pm.id) |
              t.destinationPaymentMethodId.equals(pm.id)))
        .get();
    final allTransfers = await (db.select(db.walletTransfers)
          ..where((t) =>
              t.fromPaymentMethodId.equals(pm.id) |
              t.toPaymentMethodId.equals(pm.id)))
        .get();

    var realBalance = pm.initialBalance;
    for (final tx in allTx) {
      if (excludeTransactionId != null && tx.id == excludeTransactionId) {
        continue;
      }
      if (tx.date.compareTo(pm.initialBalanceDate) < 0) continue;
      if (tx.type == 'income') {
        realBalance += tx.amount;
      } else {
        realBalance -= tx.amount;
      }
    }

    for (final tr in allTransfers) {
      if (excludeTransferId != null && tr.id == excludeTransferId) continue;
      if (tr.date.compareTo(pm.initialBalanceDate) < 0) continue;
      if (tr.fromPaymentMethodId == pm.id) {
        realBalance -= tr.amount;
      }
      if (tr.toPaymentMethodId == pm.id) {
        realBalance += tr.amount;
      }
    }

    for (final entry in allSavingEntries) {
      if (entry.date.compareTo(pm.initialBalanceDate) < 0) continue;
      if (entry.entryType == 'withdraw') {
        final isTransferToOther = !entry.deductsRealBalance &&
            entry.destinationPaymentMethodId != null &&
            entry.destinationPaymentMethodId != entry.paymentMethodId;
        if (entry.paymentMethodId == pm.id &&
            (entry.deductsRealBalance || isTransferToOther)) {
          realBalance -= entry.amount;
        }
        if (isTransferToOther && entry.destinationPaymentMethodId == pm.id) {
          realBalance += entry.amount;
        }
      } else if (entry.entryType == 'transfer' && entry.deductsRealBalance) {
        if (entry.paymentMethodId == pm.id) {
          realBalance -= entry.amount;
        }
        if (entry.destinationPaymentMethodId == pm.id) {
          realBalance += entry.amount;
        }
      }
    }

    final savingMap = <int, int>{};
    for (final entry in allSavingEntries) {
      if (entry.entryType == 'transfer') {
        if (entry.paymentMethodId == pm.id) {
          savingMap[entry.savingGoalId] =
              (savingMap[entry.savingGoalId] ?? 0) - entry.amount;
        }
        if (entry.destinationPaymentMethodId == pm.id) {
          savingMap[entry.savingGoalId] =
              (savingMap[entry.savingGoalId] ?? 0) + entry.amount;
        }
      } else if (entry.paymentMethodId == pm.id) {
        final delta =
            entry.entryType == 'withdraw' ? -entry.amount : entry.amount;
        savingMap[entry.savingGoalId] =
            (savingMap[entry.savingGoalId] ?? 0) + delta;
      }
    }
    for (final tx in allTx) {
      if (excludeTransactionId != null && tx.id == excludeTransactionId) {
        continue;
      }
      if (tx.type != 'expense' || tx.savingGoalId == null) continue;
      savingMap[tx.savingGoalId!] =
          (savingMap[tx.savingGoalId!] ?? 0) - tx.amount;
    }

    var totalSaving = 0;
    for (final v in savingMap.values) {
      if (v > 0) totalSaving += v;
    }

    return PaymentMethodBalanceSummary(
      paymentMethod: pm,
      realBalance: realBalance,
      totalSavingAllocated: totalSaving,
      freeBalance: realBalance - totalSaving,
      savingBreakdowns: const [],
    );
  }

  /// Menyimpan banyak pengeluaran sekaligus secara atomik (dipakai oleh Scan Struk mode Pecah Item).
  /// Jika total keseluruhan melebihi saldo yang tersedia, TIDAK ADA satupun item yang tersimpan.
  Future<void> addExpenseBatch({
    required DateTime date,
    required int paymentMethodId,
    required List<({String description, int categoryId, int amount})> items,
  }) async {
    if (items.isEmpty) {
      throw const FinanceValidationException(
        'Minimal 1 item pengeluaran wajib dipilih.',
      );
    }
    var totalAmount = 0;
    for (final item in items) {
      if (item.amount <= 0) {
        throw const FinanceValidationException(
          'Nominal setiap item pengeluaran harus lebih dari 0.',
        );
      }
      totalAmount += item.amount;
    }

    await _validateExpenseBalance(
      paymentMethodId: paymentMethodId,
      date: date,
      amount: totalAmount,
    );

    final cats = {
      for (final c in await getCategories(type: 'expense', includeInactive: true))
        c.id: c,
    };
    for (final item in items) {
      if (!cats.containsKey(item.categoryId)) {
        throw const FinanceValidationException(
          'Tipe kategori tidak sesuai dengan transaksi pengeluaran.',
        );
      }
    }

    final dateIso = Formatters.isoDate(date);
    await db.transaction(() async {
      for (final item in items) {
        final cat = cats[item.categoryId]!;
        await db.into(db.transactions).insert(
              TransactionsCompanion.insert(
                type: 'expense',
                date: dateIso,
                description: item.description.trim().isEmpty
                    ? cat.name
                    : item.description.trim(),
                categoryId: item.categoryId,
                amount: item.amount,
                paymentMethodId: paymentMethodId,
                savingGoalId: const Value(null),
              ),
            );
      }
    });
  }

  Future<int> addTransaction({
    required String type,
    required DateTime date,
    required String description,
    required int categoryId,
    required int amount,
    required int paymentMethodId,
    int? savingGoalId,
    bool countAsIncome = true,
  }) async {
    if (amount <= 0) {
      throw const FinanceValidationException('Nominal transaksi harus lebih dari 0.');
    }
    final cat = await (db.select(db.categories)
          ..where((t) => t.id.equals(categoryId)))
        .getSingle();
    if (cat.type != type) {
      throw const FinanceValidationException('Tipe kategori tidak sesuai dengan transaksi.');
    }

    final effectiveSavingGoalId = type == 'expense' ? savingGoalId : null;
    final effectiveCountAsIncome = type == 'income' ? countAsIncome : true;
    if (effectiveSavingGoalId != null) {
      final avail = await getAvailableSavingForGoalInMethod(
        paymentMethodId: paymentMethodId,
        savingGoalId: effectiveSavingGoalId,
      );
      if (amount > avail) {
        final goal = await (db.select(db.savingGoals)
              ..where((t) => t.id.equals(effectiveSavingGoalId)))
            .getSingle();
        final pm = await (db.select(db.paymentMethods)
              ..where((t) => t.id.equals(paymentMethodId)))
            .getSingle();
        throw FinanceValidationException(
          'Saldo saving "${goal.name}" di ${pm.name} hanya tersedia ${Formatters.rupiah(avail)}.',
        );
      }
    }

    if (type == 'expense') {
      await _validateExpenseBalance(
        paymentMethodId: paymentMethodId,
        date: date,
        amount: amount,
        savingGoalId: effectiveSavingGoalId,
      );
    }

    return db.into(db.transactions).insert(
          TransactionsCompanion.insert(
            type: type,
            date: Formatters.isoDate(date),
            description:
                description.trim().isEmpty ? cat.name : description.trim(),
            categoryId: categoryId,
            amount: amount,
            paymentMethodId: paymentMethodId,
            savingGoalId: Value(effectiveSavingGoalId),
            countAsIncome: Value(effectiveCountAsIncome),
          ),
        );
  }

  /// Menyimpan banyak transaksi (pemasukan dan/atau pengeluaran) sekaligus secara atomik.
  /// Jika ada 1 item yang tidak valid atau total pengeluaran melebihi saldo,
  /// seluruh batch otomatis dibatalkan (rollback) sehingga 0 transaksi tersimpan.
  Future<List<int>> addTransactionsBatch(
    List<BatchTransactionInput> items,
  ) async {
    if (items.isEmpty) {
      throw const FinanceValidationException(
        'Minimal 1 transaksi wajib diisi.',
      );
    }

    return db.transaction(() async {
      final insertedIds = <int>[];
      // Proses pemasukan terlebih dahulu agar jika satu batch berisi pemasukan &
      // pengeluaran pada dompet yang sama, saldo mencerminkan dana masuk tersebut.
      final ordered = <BatchTransactionInput>[
        ...items.where((e) => e.type == 'income'),
        ...items.where((e) => e.type != 'income'),
      ];

      for (final item in ordered) {
        final id = await addTransaction(
          type: item.type,
          date: item.date,
          description: item.description,
          categoryId: item.categoryId,
          amount: item.amount,
          paymentMethodId: item.paymentMethodId,
          savingGoalId: item.savingGoalId,
          countAsIncome: item.countAsIncome,
        );
        insertedIds.add(id);
      }
      return insertedIds;
    });
  }

  Future<void> updateTransaction({
    required int id,
    required String type,
    required DateTime date,
    required String description,
    required int categoryId,
    required int amount,
    required int paymentMethodId,
    int? savingGoalId,
    bool countAsIncome = true,
  }) async {
    if (amount <= 0) {
      throw const FinanceValidationException('Nominal transaksi harus lebih dari 0.');
    }
    final cat = await (db.select(db.categories)
          ..where((t) => t.id.equals(categoryId)))
        .getSingle();
    if (cat.type != type) {
      throw const FinanceValidationException('Tipe kategori tidak sesuai dengan transaksi.');
    }

    final effectiveSavingGoalId = type == 'expense' ? savingGoalId : null;
    final effectiveCountAsIncome = type == 'income' ? countAsIncome : true;
    if (effectiveSavingGoalId != null) {
      final avail = await getAvailableSavingForGoalInMethod(
        paymentMethodId: paymentMethodId,
        savingGoalId: effectiveSavingGoalId,
        excludeTransactionId: id,
      );
      if (amount > avail) {
        final goal = await (db.select(db.savingGoals)
              ..where((t) => t.id.equals(effectiveSavingGoalId)))
            .getSingle();
        final pm = await (db.select(db.paymentMethods)
              ..where((t) => t.id.equals(paymentMethodId)))
            .getSingle();
        throw FinanceValidationException(
          'Saldo saving "${goal.name}" di ${pm.name} hanya tersedia ${Formatters.rupiah(avail)}.',
        );
      }
    }

    if (type == 'expense') {
      await _validateExpenseBalance(
        paymentMethodId: paymentMethodId,
        date: date,
        amount: amount,
        savingGoalId: effectiveSavingGoalId,
        excludeTransactionId: id,
      );
    }

    await (db.update(db.transactions)..where((t) => t.id.equals(id))).write(
      TransactionsCompanion(
        type: Value(type),
        date: Value(Formatters.isoDate(date)),
        description: Value(
          description.trim().isEmpty ? cat.name : description.trim(),
        ),
        categoryId: Value(categoryId),
        amount: Value(amount),
        paymentMethodId: Value(paymentMethodId),
        savingGoalId: Value(effectiveSavingGoalId),
        countAsIncome: Value(effectiveCountAsIncome),
      ),
    );
  }

  Future<void> deleteTransaction(int id) async {
    await (db.delete(db.transactions)..where((t) => t.id.equals(id))).go();
  }

  // ===========================================================================
  // WALLET TRANSFERS (PINDAH SALDO ANTAR DOMPET — TIDAK MASUK PENGELUARAN/PEMASUKAN)
  // ===========================================================================

  Future<void> _validateWalletTransfer({
    required DateTime date,
    required int fromPaymentMethodId,
    required int toPaymentMethodId,
    required int amount,
    int? excludeTransferId,
  }) async {
    if (amount <= 0) {
      throw const FinanceValidationException(
        'Nominal pindah saldo harus lebih dari 0.',
      );
    }
    if (fromPaymentMethodId == toPaymentMethodId) {
      throw const FinanceValidationException(
        'Dompet asal dan dompet tujuan tidak boleh sama.',
      );
    }
    final fromPm = await (db.select(db.paymentMethods)
          ..where((t) => t.id.equals(fromPaymentMethodId)))
        .getSingle();

    final dateIso = Formatters.isoDate(date);
    if (dateIso.compareTo(fromPm.initialBalanceDate) < 0) {
      return;
    }

    final bal = await _computeSingleMethodBalance(
      fromPm,
      excludeTransferId: excludeTransferId,
    );
    if (amount > bal.realBalance) {
      final shortfall = amount - bal.realBalance;
      throw FinanceValidationException(
        'Saldo ${fromPm.name} tidak mencukupi!\n\n'
        'Saldo tersedia: ${Formatters.rupiah(bal.realBalance)}\n'
        'Pindah saldo: ${Formatters.rupiah(amount)} (kurang ${Formatters.rupiah(shortfall)}).',
      );
    }
    if (amount > bal.freeBalance) {
      final shortfallFree = amount - bal.freeBalance;
      throw FinanceValidationException(
        'Saldo bebas di ${fromPm.name} hanya ${Formatters.rupiah(bal.freeBalance)} '
        '(kurang ${Formatters.rupiah(shortfallFree)}). '
        'Sisanya (${Formatters.rupiah(bal.totalSavingAllocated)}) terkunci di Tabungan — '
        'gunakan menu "Pindah Kartu" di halaman Tabungan untuk memindahkan saldo tabungan.',
      );
    }
  }

  Future<int> addWalletTransfer({
    required DateTime date,
    required int fromPaymentMethodId,
    required int toPaymentMethodId,
    required int amount,
    String description = '',
    int? incomeCategoryId,
  }) async {
    await _validateWalletTransfer(
      date: date,
      fromPaymentMethodId: fromPaymentMethodId,
      toPaymentMethodId: toPaymentMethodId,
      amount: amount,
    );
    if (incomeCategoryId != null) {
      final cat = await (db.select(db.categories)
            ..where((t) => t.id.equals(incomeCategoryId)))
          .getSingleOrNull();
      if (cat == null || cat.type != 'income') {
        throw const FinanceValidationException(
          'Kategori pemasukan tidak valid.',
        );
      }
    }
    final fromPm = await (db.select(db.paymentMethods)
          ..where((t) => t.id.equals(fromPaymentMethodId)))
        .getSingle();
    final toPm = await (db.select(db.paymentMethods)
          ..where((t) => t.id.equals(toPaymentMethodId)))
        .getSingle();
    final desc = description.trim().isEmpty
        ? 'Pindah Saldo: ${fromPm.name} → ${toPm.name}'
        : description.trim();
    return db.into(db.walletTransfers).insert(
          WalletTransfersCompanion.insert(
            date: Formatters.isoDate(date),
            description: desc,
            fromPaymentMethodId: fromPaymentMethodId,
            toPaymentMethodId: toPaymentMethodId,
            amount: amount,
            incomeCategoryId: Value(incomeCategoryId),
          ),
        );
  }

  Future<void> updateWalletTransfer({
    required int id,
    required DateTime date,
    required int fromPaymentMethodId,
    required int toPaymentMethodId,
    required int amount,
    String description = '',
    int? incomeCategoryId,
  }) async {
    await _validateWalletTransfer(
      date: date,
      fromPaymentMethodId: fromPaymentMethodId,
      toPaymentMethodId: toPaymentMethodId,
      amount: amount,
      excludeTransferId: id,
    );
    if (incomeCategoryId != null) {
      final cat = await (db.select(db.categories)
            ..where((t) => t.id.equals(incomeCategoryId)))
          .getSingleOrNull();
      if (cat == null || cat.type != 'income') {
        throw const FinanceValidationException(
          'Kategori pemasukan tidak valid.',
        );
      }
    }
    final fromPm = await (db.select(db.paymentMethods)
          ..where((t) => t.id.equals(fromPaymentMethodId)))
        .getSingle();
    final toPm = await (db.select(db.paymentMethods)
          ..where((t) => t.id.equals(toPaymentMethodId)))
        .getSingle();
    final desc = description.trim().isEmpty
        ? 'Pindah Saldo: ${fromPm.name} → ${toPm.name}'
        : description.trim();
    await (db.update(db.walletTransfers)..where((t) => t.id.equals(id))).write(
      WalletTransfersCompanion(
        date: Value(Formatters.isoDate(date)),
        description: Value(desc),
        fromPaymentMethodId: Value(fromPaymentMethodId),
        toPaymentMethodId: Value(toPaymentMethodId),
        amount: Value(amount),
        incomeCategoryId: Value(incomeCategoryId),
      ),
    );
  }

  Future<void> deleteWalletTransfer(int id) async {
    await (db.delete(db.walletTransfers)..where((t) => t.id.equals(id))).go();
  }

  Future<List<WalletTransferViewItem>> getWalletTransferViewItems({
    String? startDateIso,
    String? endDateIso,
    String? searchQuery,
    Map<int, PaymentMethod>? preloadedMethods,
    Map<int, Category>? preloadedCategories,
  }) async {
    final query = db.select(db.walletTransfers);
    if (startDateIso != null) {
      query.where((t) => t.date.isBiggerOrEqualValue(startDateIso));
    }
    if (endDateIso != null) {
      query.where((t) => t.date.isSmallerOrEqualValue(endDateIso));
    }
    query.orderBy([
      (t) => OrderingTerm.desc(t.date),
      (t) => OrderingTerm.desc(t.id),
    ]);

    late final List<WalletTransfer> rows;
    late final Map<int, PaymentMethod> methods;
    late final Map<int, Category> incomeCats;
    if (preloadedMethods != null && preloadedCategories != null) {
      rows = await query.get();
      methods = preloadedMethods;
      incomeCats = preloadedCategories;
    } else {
      final batch = await Future.wait<dynamic>([
        query.get(),
        preloadedMethods != null
            ? Future<Map<int, PaymentMethod>>.value(preloadedMethods)
            : getPaymentMethods(includeInactive: true).then(
                (l) => <int, PaymentMethod>{for (final m in l) m.id: m},
              ),
        preloadedCategories != null
            ? Future<Map<int, Category>>.value(preloadedCategories)
            : getCategories(type: 'income', includeInactive: true).then(
                (l) => <int, Category>{for (final c in l) c.id: c},
              ),
      ]);
      rows = batch[0] as List<WalletTransfer>;
      methods = batch[1] as Map<int, PaymentMethod>;
      incomeCats = batch[2] as Map<int, Category>;
    }
    final needle = searchQuery?.trim().toLowerCase() ?? '';

    return rows.where((tr) {
      final fromPm = methods[tr.fromPaymentMethodId];
      final toPm = methods[tr.toPaymentMethodId];
      if (fromPm == null || toPm == null) return false;
      final incCat =
          tr.incomeCategoryId != null ? incomeCats[tr.incomeCategoryId!] : null;
      if (needle.isNotEmpty &&
          !tr.description.toLowerCase().contains(needle) &&
          !fromPm.name.toLowerCase().contains(needle) &&
          !toPm.name.toLowerCase().contains(needle) &&
          !(incCat?.name.toLowerCase().contains(needle) ?? false)) {
        return false;
      }
      return true;
    }).map((tr) {
      return WalletTransferViewItem(
        transfer: tr,
        fromMethod: methods[tr.fromPaymentMethodId]!,
        toMethod: methods[tr.toPaymentMethodId]!,
        incomeCategory: tr.incomeCategoryId != null
            ? incomeCats[tr.incomeCategoryId!]
            : null,
      );
    }).toList();
  }

  Future<WalletTransferViewItem?> getWalletTransferViewItemById(int id) async {
    final tr = await (db.select(db.walletTransfers)
          ..where((t) => t.id.equals(id)))
        .getSingleOrNull();
    if (tr == null) return null;
    final fromPm = await (db.select(db.paymentMethods)
          ..where((t) => t.id.equals(tr.fromPaymentMethodId)))
        .getSingleOrNull();
    final toPm = await (db.select(db.paymentMethods)
          ..where((t) => t.id.equals(tr.toPaymentMethodId)))
        .getSingleOrNull();
    if (fromPm == null || toPm == null) return null;
    final incCat = tr.incomeCategoryId != null
        ? await (db.select(db.categories)
              ..where((t) => t.id.equals(tr.incomeCategoryId!)))
            .getSingleOrNull()
        : null;
    return WalletTransferViewItem(
      transfer: tr,
      fromMethod: fromPm,
      toMethod: toPm,
      incomeCategory: incCat,
    );
  }

  Future<List<TransactionViewItem>> getTransactionViewItems({
    String? type,
    String? expenseSubType,
    String? startDateIso,
    String? endDateIso,
    String? searchQuery,
    int? savingGoalId,
    Map<int, Category>? preloadedCategories,
    Map<int, PaymentMethod>? preloadedMethods,
    Map<int, SavingGoal>? preloadedGoals,
  }) async {
    final query = db.select(db.transactions);
    if (type != null) {
      query.where((t) => t.type.equals(type));
    }
    if (startDateIso != null) {
      query.where((t) => t.date.isBiggerOrEqualValue(startDateIso));
    }
    if (endDateIso != null) {
      query.where((t) => t.date.isSmallerOrEqualValue(endDateIso));
    }
    if (savingGoalId != null) {
      query.where((t) => t.savingGoalId.equals(savingGoalId));
    }
    query.orderBy([
      (t) => OrderingTerm.desc(t.date),
      (t) => OrderingTerm.desc(t.id),
    ]);

    late final List<Transaction> txs;
    late final Map<int, Category> cats;
    late final Map<int, PaymentMethod> methods;
    late final Map<int, SavingGoal> goals;
    if (preloadedCategories != null &&
        preloadedMethods != null &&
        preloadedGoals != null) {
      txs = await query.get();
      cats = preloadedCategories;
      methods = preloadedMethods;
      goals = preloadedGoals;
    } else {
      final batch = await Future.wait<dynamic>([
        query.get(),
        preloadedCategories != null
            ? Future<Map<int, Category>>.value(preloadedCategories)
            : getCategories(includeInactive: true).then(
                (l) => <int, Category>{for (final c in l) c.id: c},
              ),
        preloadedMethods != null
            ? Future<Map<int, PaymentMethod>>.value(preloadedMethods)
            : getPaymentMethods(includeInactive: true).then(
                (l) => <int, PaymentMethod>{for (final m in l) m.id: m},
              ),
        preloadedGoals != null
            ? Future<Map<int, SavingGoal>>.value(preloadedGoals)
            : getSavingGoals(includeInactive: true).then(
                (l) => <int, SavingGoal>{for (final g in l) g.id: g},
              ),
      ]);
      txs = batch[0] as List<Transaction>;
      cats = batch[1] as Map<int, Category>;
      methods = batch[2] as Map<int, PaymentMethod>;
      goals = batch[3] as Map<int, SavingGoal>;
    }

    final needle = searchQuery?.trim().toLowerCase() ?? '';

    return txs.where((tx) {
      final cat = cats[tx.categoryId];
      final pm = methods[tx.paymentMethodId];
      if (cat == null || pm == null) return false;
      if (expenseSubType != null && cat.expenseSubType != expenseSubType) {
        return false;
      }
      if (needle.isNotEmpty && !tx.description.toLowerCase().contains(needle)) {
        return false;
      }
      return true;
    }).map((tx) {
      return TransactionViewItem(
        transaction: tx,
        category: cats[tx.categoryId]!,
        paymentMethod: methods[tx.paymentMethodId]!,
        savingGoal: tx.savingGoalId != null ? goals[tx.savingGoalId!] : null,
      );
    }).toList();
  }

  Future<TransactionViewItem?> getTransactionViewItemById(int id) async {
    final tx = await (db.select(db.transactions)..where((t) => t.id.equals(id)))
        .getSingleOrNull();
    if (tx == null) return null;

    final cat = await (db.select(db.categories)
          ..where((t) => t.id.equals(tx.categoryId)))
        .getSingleOrNull();
    final pm = await (db.select(db.paymentMethods)
          ..where((t) => t.id.equals(tx.paymentMethodId)))
        .getSingleOrNull();
    if (cat == null || pm == null) return null;

    SavingGoal? goal;
    if (tx.savingGoalId != null) {
      goal = await (db.select(db.savingGoals)
            ..where((t) => t.id.equals(tx.savingGoalId!)))
          .getSingleOrNull();
    }

    return TransactionViewItem(
      transaction: tx,
      category: cat,
      paymentMethod: pm,
      savingGoal: goal,
    );
  }

  // ===========================================================================
  // REALTIME BALANCES & SAVING SUMMARIES
  // ===========================================================================

  Future<List<PaymentMethodBalanceSummary>> getPaymentMethodBalances({
    bool includeInactive = false,
  }) async {
    final batch = await Future.wait<dynamic>([
      getPaymentMethods(includeInactive: includeInactive),
      db.select(db.transactions).get(),
      db.select(db.savingEntries).get(),
      db.select(db.walletTransfers).get(),
      getSavingGoals(includeInactive: true),
    ]);
    final methods = batch[0] as List<PaymentMethod>;
    final allTx = batch[1] as List<Transaction>;
    final allSavingEntries = batch[2] as List<SavingEntry>;
    final allTransfers = batch[3] as List<WalletTransfer>;
    final goals = {
      for (final g in (batch[4] as List<SavingGoal>)) g.id: g,
    };

    // Single-pass O(M + N + T + S) — jauh lebih cepat dibanding nested loop O(M * N)
    final pmById = <int, PaymentMethod>{};
    final realBalByPm = <int, int>{};
    final savingByPm = <int, Map<int, int>>{};
    for (final pm in methods) {
      pmById[pm.id] = pm;
      realBalByPm[pm.id] = pm.initialBalance;
      savingByPm[pm.id] = <int, int>{};
    }

    for (final tx in allTx) {
      final pm = pmById[tx.paymentMethodId];
      if (pm == null) continue;
      if (tx.date.compareTo(pm.initialBalanceDate) >= 0) {
        if (tx.type == 'income') {
          realBalByPm[pm.id] = realBalByPm[pm.id]! + tx.amount;
        } else {
          realBalByPm[pm.id] = realBalByPm[pm.id]! - tx.amount;
        }
      }
      if (tx.type == 'expense' && tx.savingGoalId != null) {
        final sMap = savingByPm[pm.id]!;
        final gid = tx.savingGoalId!;
        sMap[gid] = (sMap[gid] ?? 0) - tx.amount;
      }
    }

    for (final tr in allTransfers) {
      final fromPm = pmById[tr.fromPaymentMethodId];
      if (fromPm != null &&
          tr.date.compareTo(fromPm.initialBalanceDate) >= 0) {
        realBalByPm[fromPm.id] = realBalByPm[fromPm.id]! - tr.amount;
      }
      final toPm = pmById[tr.toPaymentMethodId];
      if (toPm != null && tr.date.compareTo(toPm.initialBalanceDate) >= 0) {
        realBalByPm[toPm.id] = realBalByPm[toPm.id]! + tr.amount;
      }
    }

    for (final entry in allSavingEntries) {
      final srcPm = pmById[entry.paymentMethodId];
      final dstId = entry.destinationPaymentMethodId;
      final dstPm = dstId != null ? pmById[dstId] : null;

      if (entry.entryType == 'withdraw') {
        final isTransferToOther = !entry.deductsRealBalance &&
            dstId != null &&
            dstId != entry.paymentMethodId;

        if (srcPm != null) {
          if ((entry.deductsRealBalance || isTransferToOther) &&
              entry.date.compareTo(srcPm.initialBalanceDate) >= 0) {
            realBalByPm[srcPm.id] = realBalByPm[srcPm.id]! - entry.amount;
          }
          final sMap = savingByPm[srcPm.id]!;
          sMap[entry.savingGoalId] =
              (sMap[entry.savingGoalId] ?? 0) - entry.amount;
        }
        if (isTransferToOther &&
            dstPm != null &&
            entry.date.compareTo(dstPm.initialBalanceDate) >= 0) {
          realBalByPm[dstPm.id] = realBalByPm[dstPm.id]! + entry.amount;
        }
      } else if (entry.entryType == 'transfer') {
        if (srcPm != null) {
          if (entry.deductsRealBalance &&
              entry.date.compareTo(srcPm.initialBalanceDate) >= 0) {
            realBalByPm[srcPm.id] = realBalByPm[srcPm.id]! - entry.amount;
          }
          final sMap = savingByPm[srcPm.id]!;
          sMap[entry.savingGoalId] =
              (sMap[entry.savingGoalId] ?? 0) - entry.amount;
        }
        if (dstPm != null) {
          if (entry.deductsRealBalance &&
              entry.date.compareTo(dstPm.initialBalanceDate) >= 0) {
            realBalByPm[dstPm.id] = realBalByPm[dstPm.id]! + entry.amount;
          }
          final sMap = savingByPm[dstPm.id]!;
          sMap[entry.savingGoalId] =
              (sMap[entry.savingGoalId] ?? 0) + entry.amount;
        }
      } else if (srcPm != null) {
        final sMap = savingByPm[srcPm.id]!;
        sMap[entry.savingGoalId] =
            (sMap[entry.savingGoalId] ?? 0) + entry.amount;
      }
    }

    final summaries = <PaymentMethodBalanceSummary>[];
    for (final pm in methods) {
      final realBalance = realBalByPm[pm.id]!;
      final savingMap = savingByPm[pm.id]!;
      final breakdowns = <SavingGoalAllocationInMethod>[];
      var totalSaving = 0;
      for (final kv in savingMap.entries) {
        if (kv.value <= 0) continue;
        final goal = goals[kv.key];
        if (goal == null) continue;
        totalSaving += kv.value;
        breakdowns.add(
          SavingGoalAllocationInMethod(goal: goal, amount: kv.value),
        );
      }
      breakdowns.sort((a, b) => b.amount.compareTo(a.amount));

      summaries.add(
        PaymentMethodBalanceSummary(
          paymentMethod: pm,
          realBalance: realBalance,
          totalSavingAllocated: totalSaving,
          freeBalance: realBalance - totalSaving,
          savingBreakdowns: breakdowns,
        ),
      );
    }

    return summaries;
  }

  Future<List<SavingGoalSummary>> getSavingGoalSummaries({
    bool includeInactive = false,
  }) async {
    final batch = await Future.wait<dynamic>([
      getSavingGoals(includeInactive: includeInactive),
      db.select(db.savingEntries).get(),
      (db.select(db.transactions)
            ..where(
                (t) => t.type.equals('expense') & t.savingGoalId.isNotNull()))
          .get(),
      getPaymentMethods(includeInactive: true),
    ]);
    final goals = batch[0] as List<SavingGoal>;
    final allEntries = batch[1] as List<SavingEntry>;
    final allSavingExpenses = batch[2] as List<Transaction>;
    final methods = {
      for (final m in (batch[3] as List<PaymentMethod>)) m.id: m,
    };

    // Single-pass O(G + E + X)
    final depositedByGoal = <int, int>{};
    final withdrawnByGoal = <int, int>{};
    final usedByGoal = <int, int>{};
    final splitByGoal = <int, Map<int, int>>{
      for (final g in goals) g.id: <int, int>{},
    };

    for (final entry in allEntries) {
      final split = splitByGoal[entry.savingGoalId];
      if (split == null) continue;
      if (entry.entryType == 'transfer') {
        split[entry.paymentMethodId] =
            (split[entry.paymentMethodId] ?? 0) - entry.amount;
        if (entry.destinationPaymentMethodId != null) {
          split[entry.destinationPaymentMethodId!] =
              (split[entry.destinationPaymentMethodId!] ?? 0) + entry.amount;
        }
      } else if (entry.entryType == 'withdraw') {
        withdrawnByGoal[entry.savingGoalId] =
            (withdrawnByGoal[entry.savingGoalId] ?? 0) + entry.amount;
        split[entry.paymentMethodId] =
            (split[entry.paymentMethodId] ?? 0) - entry.amount;
      } else {
        depositedByGoal[entry.savingGoalId] =
            (depositedByGoal[entry.savingGoalId] ?? 0) + entry.amount;
        split[entry.paymentMethodId] =
            (split[entry.paymentMethodId] ?? 0) + entry.amount;
      }
    }

    for (final tx in allSavingExpenses) {
      final gid = tx.savingGoalId;
      if (gid == null) continue;
      final split = splitByGoal[gid];
      if (split == null) continue;
      usedByGoal[gid] = (usedByGoal[gid] ?? 0) + tx.amount;
      split[tx.paymentMethodId] =
          (split[tx.paymentMethodId] ?? 0) - tx.amount;
    }

    final results = <SavingGoalSummary>[];
    for (final goal in goals) {
      final totalDeposited = depositedByGoal[goal.id] ?? 0;
      final totalWithdrawn = withdrawnByGoal[goal.id] ?? 0;
      final totalUsed = usedByGoal[goal.id] ?? 0;
      final currentSaved = totalDeposited - totalWithdrawn - totalUsed;
      final remaining = goal.targetAmount > currentSaved
          ? goal.targetAmount - currentSaved
          : 0;
      final progress = goal.targetAmount > 0
          ? (currentSaved / goal.targetAmount).clamp(0.0, 1.0)
          : 0.0;

      final splits = <SavingMethodSplit>[];
      for (final kv in splitByGoal[goal.id]!.entries) {
        if (kv.value <= 0) continue;
        final pm = methods[kv.key];
        if (pm == null) continue;
        splits.add(SavingMethodSplit(paymentMethod: pm, amount: kv.value));
      }
      splits.sort((a, b) => b.amount.compareTo(a.amount));

      results.add(
        SavingGoalSummary(
          goal: goal,
          totalDeposited: totalDeposited,
          totalWithdrawn: totalWithdrawn,
          totalUsed: totalUsed,
          currentSaved: currentSaved,
          remainingTarget: remaining,
          progress: progress,
          methodSplits: splits,
        ),
      );
    }

    return results;
  }

  /// Tabel realtime "Savings Information" per Payment Method:
  /// Source | Total Savings | Withdraw | Sisa Savings
  Future<List<PaymentMethodSavingInfoRow>> getRealtimeSavingsByPaymentMethod() async {
    final batch = await Future.wait<dynamic>([
      getPaymentMethods(),
      db.select(db.savingEntries).get(),
      (db.select(db.transactions)
            ..where(
                (t) => t.type.equals('expense') & t.savingGoalId.isNotNull()))
          .get(),
    ]);
    final methods = batch[0] as List<PaymentMethod>;
    final allEntries = batch[1] as List<SavingEntry>;
    final allSavingExpenses = batch[2] as List<Transaction>;

    final totalSavByPm = <int, int>{};
    final totalWdByPm = <int, int>{};

    for (final entry in allEntries) {
      if (entry.entryType == 'transfer') {
        totalSavByPm[entry.paymentMethodId] =
            (totalSavByPm[entry.paymentMethodId] ?? 0) - entry.amount;
        if (entry.destinationPaymentMethodId != null) {
          final dst = entry.destinationPaymentMethodId!;
          totalSavByPm[dst] = (totalSavByPm[dst] ?? 0) + entry.amount;
        }
      } else if (entry.entryType == 'withdraw') {
        totalWdByPm[entry.paymentMethodId] =
            (totalWdByPm[entry.paymentMethodId] ?? 0) + entry.amount;
      } else {
        totalSavByPm[entry.paymentMethodId] =
            (totalSavByPm[entry.paymentMethodId] ?? 0) + entry.amount;
      }
    }

    for (final tx in allSavingExpenses) {
      totalWdByPm[tx.paymentMethodId] =
          (totalWdByPm[tx.paymentMethodId] ?? 0) + tx.amount;
    }

    return methods.map((pm) {
      final totalSavings = totalSavByPm[pm.id] ?? 0;
      final totalWithdraw = totalWdByPm[pm.id] ?? 0;
      return PaymentMethodSavingInfoRow(
        paymentMethod: pm,
        totalSavings: totalSavings,
        totalWithdraw: totalWithdraw,
        remainingSavings: totalSavings - totalWithdraw,
      );
    }).toList();
  }

  /// Menghasilkan Laporan Rekening Koran bulanan (ala bank/ATM):
  /// Saldo Sebelumnya, daftar mutasi kronologis (Tanggal, Keterangan, Debit, Kredit, Sisa Saldo),
  /// dan Saldo Akhir. Mendukung 1 Dompet spesifik atau Gabungan Semua Dompet (paymentMethodId == null).
  Future<BankStatementReport> getMonthlyBankStatement({
    required int year,
    required int month,
    int? paymentMethodId,
    bool isEn = false,
  }) {
    return getBankStatementForRange(
      startDate: DateTime(year, month, 1),
      endDate: DateTime(year, month + 1, 0),
      paymentMethodId: paymentMethodId,
      isEn: isEn,
    );
  }

  /// Menghasilkan Rekening Koran untuk rentang tanggal bebas (`startDate` s/d `endDate`).
  Future<BankStatementReport> getBankStatementForRange({
    required DateTime startDate,
    required DateTime endDate,
    int? paymentMethodId,
    bool isEn = false,
  }) async {
    final normalizedStart =
        startDate.isAfter(endDate) ? endDate : startDate;
    final normalizedEnd =
        startDate.isAfter(endDate) ? startDate : endDate;
    final year = normalizedStart.year;
    final month = normalizedStart.month;
    final monthStart = Formatters.isoDate(normalizedStart);
    final monthEnd = Formatters.isoDate(normalizedEnd);

    final allMethods = await getPaymentMethods(includeInactive: true);
    final activeMethods = allMethods.where((m) => m.isActive).toList();
    final targetMethods = paymentMethodId != null
        ? allMethods.where((m) => m.id == paymentMethodId).toList()
        : activeMethods;

    final methodMap = {for (final m in allMethods) m.id: m};
    final targetIds = targetMethods.map((m) => m.id).toSet();
    final selectedMethod =
        paymentMethodId != null ? methodMap[paymentMethodId] : null;

    final allTx = await db.select(db.transactions).get();
    final allSavingEntries = await db.select(db.savingEntries).get();
    final allTransfers = await db.select(db.walletTransfers).get();
    final catMap = {
      for (final c in await getCategories(includeInactive: true)) c.id: c,
    };
    final goalMap = {
      for (final g in await getSavingGoals(includeInactive: true)) g.id: g,
    };

    // 1. Hitung Saldo Sebelumnya (opening balance pada awal periode)
    // Jika tanggal acuan dompet sudah dimajukan melewati akhir periode laporan
    // (mis. tutup buku/geser ke 1 Jan 2027, lalu user melihat Rekening Koran Des 2026),
    // proyeksikan balik saldo pembuka periode tersebut agar histori bulan sebelumnya
    // tetap tampil utuh dan tidak kosong/Rp 0.
    var openingBalance = 0;
    final backProjectedPmIds = <int>{};
    final netUntilInitByPm = <int, int>{};
    final hasPeriodMovementByPm = <int, bool>{};

    for (final pm in targetMethods) {
      if (pm.initialBalanceDate.compareTo(monthEnd) <= 0) {
        openingBalance += pm.initialBalance;
      } else {
        backProjectedPmIds.add(pm.id);
        netUntilInitByPm[pm.id] = 0;
        hasPeriodMovementByPm[pm.id] = false;
      }
    }

    void trackBackProjection(int pmId, String dateIso, int delta) {
      if (!backProjectedPmIds.contains(pmId)) return;
      final pm = methodMap[pmId]!;
      if (dateIso.compareTo(monthStart) < 0 ||
          dateIso.compareTo(pm.initialBalanceDate) >= 0) {
        return;
      }
      netUntilInitByPm[pmId] = (netUntilInitByPm[pmId] ?? 0) + delta;
      if (dateIso.compareTo(monthEnd) <= 0) {
        hasPeriodMovementByPm[pmId] = true;
      }
    }

    if (backProjectedPmIds.isNotEmpty) {
      for (final tx in allTx) {
        trackBackProjection(
          tx.paymentMethodId,
          tx.date,
          tx.type == 'income' ? tx.amount : -tx.amount,
        );
      }
      for (final entry in allSavingEntries) {
        if (entry.entryType == 'withdraw') {
          final isTransferToOther = !entry.deductsRealBalance &&
              entry.destinationPaymentMethodId != null &&
              entry.destinationPaymentMethodId != entry.paymentMethodId;
          if (entry.deductsRealBalance || isTransferToOther) {
            trackBackProjection(entry.paymentMethodId, entry.date, -entry.amount);
          }
          if (isTransferToOther && entry.destinationPaymentMethodId != null) {
            trackBackProjection(
              entry.destinationPaymentMethodId!,
              entry.date,
              entry.amount,
            );
          }
        } else if (entry.entryType == 'transfer' && entry.deductsRealBalance) {
          trackBackProjection(entry.paymentMethodId, entry.date, -entry.amount);
          if (entry.destinationPaymentMethodId != null) {
            trackBackProjection(
              entry.destinationPaymentMethodId!,
              entry.date,
              entry.amount,
            );
          }
        }
      }
      for (final tr in allTransfers) {
        trackBackProjection(tr.fromPaymentMethodId, tr.date, -tr.amount);
        trackBackProjection(tr.toPaymentMethodId, tr.date, tr.amount);
      }

      // Aktifkan proyeksi balik hanya untuk dompet yang benar-benar punya mutasi di periode ini
      backProjectedPmIds.removeWhere(
        (id) => !(hasPeriodMovementByPm[id] ?? false),
      );
      for (final id in backProjectedPmIds) {
        final pm = methodMap[id]!;
        final projectedOpening = pm.initialBalance - (netUntilInitByPm[id] ?? 0);
        openingBalance += projectedOpening >= 0 ? projectedOpening : 0;
      }
    }

    bool includeMovementForPm(PaymentMethod pm, String dateIso) {
      if (backProjectedPmIds.contains(pm.id)) {
        return dateIso.compareTo(monthStart) >= 0 &&
            dateIso.compareTo(monthEnd) <= 0;
      }
      return dateIso.compareTo(pm.initialBalanceDate) >= 0;
    }

    // Kumpulkan mutasi pada bulan berjalan (kronologis)
    final rawMovements = <_RawStatementEvent>[];

    for (final tx in allTx) {
      if (!targetIds.contains(tx.paymentMethodId)) continue;
      final pm = methodMap[tx.paymentMethodId]!;
      if (!includeMovementForPm(pm, tx.date)) continue;

      if (tx.date.compareTo(monthStart) < 0) {
        if (tx.type == 'income') {
          openingBalance += tx.amount;
        } else {
          openingBalance -= tx.amount;
        }
      } else if (tx.date.compareTo(monthEnd) <= 0) {
        final catName = catMap[tx.categoryId]?.name ?? tx.type.toUpperCase();
        final savingTag =
            tx.savingGoalId != null && goalMap[tx.savingGoalId!] != null
                ? (isEn
                    ? ' [Savings: ${goalMap[tx.savingGoalId!]!.name}]'
                    : ' [Tabungan: ${goalMap[tx.savingGoalId!]!.name}]')
                : '';
        rawMovements.add(
          _RawStatementEvent(
            date: tx.date,
            createdAt: tx.createdAt,
            sortId: tx.id,
            description: '${tx.description}$savingTag',
            categoryOrType: tx.type == 'income'
                ? (tx.countAsIncome
                    ? (isEn
                        ? 'Earnings • $catName'
                        : 'Penghasilan • $catName')
                    : (isEn
                        ? 'Other Income • $catName'
                        : 'Pendapatan • $catName'))
                : (isEn ? 'Expense • $catName' : 'Pengeluaran • $catName'),
            paymentMethodName: pm.name,
            debit: tx.type == 'expense' ? tx.amount : 0,
            credit: tx.type == 'income' ? tx.amount : 0,
          ),
        );
      }
    }

    for (final entry in allSavingEntries) {
      final goalName =
          goalMap[entry.savingGoalId]?.name ?? (isEn ? 'Savings' : 'Tabungan');
      final srcPm = methodMap[entry.paymentMethodId];
      final dstPm = entry.destinationPaymentMethodId != null
          ? methodMap[entry.destinationPaymentMethodId!]
          : null;

      if (entry.entryType == 'withdraw') {
        final isTransferToOther = !entry.deductsRealBalance &&
            entry.destinationPaymentMethodId != null &&
            entry.destinationPaymentMethodId != entry.paymentMethodId;

        // Sisi keluar dari rekening sumber
        if (srcPm != null &&
            targetIds.contains(srcPm.id) &&
            (entry.deductsRealBalance || isTransferToOther) &&
            includeMovementForPm(srcPm, entry.date)) {
          if (entry.date.compareTo(monthStart) < 0) {
            openingBalance -= entry.amount;
          } else if (entry.date.compareTo(monthEnd) <= 0) {
            rawMovements.add(
              _RawStatementEvent(
                date: entry.date,
                createdAt: entry.createdAt,
                sortId: entry.id,
                description: isTransferToOther && dstPm != null
                    ? (isEn
                        ? '${entry.description} (to ${dstPm.name})'
                        : '${entry.description} (ke ${dstPm.name})')
                    : entry.description,
                categoryOrType: isTransferToOther
                    ? (isEn
                        ? 'Savings Transfer Out • $goalName'
                        : 'Transfer Tabungan Keluar • $goalName')
                    : (isEn
                        ? 'Savings Withdrawal • $goalName'
                        : 'Tarik Tabungan • $goalName'),
                paymentMethodName: srcPm.name,
                debit: entry.amount,
                credit: 0,
              ),
            );
          }
        }

        // Sisi masuk ke rekening tujuan (jika transfer ke saldo bebas rekening lain)
        if (isTransferToOther &&
            dstPm != null &&
            targetIds.contains(dstPm.id) &&
            includeMovementForPm(dstPm, entry.date)) {
          if (entry.date.compareTo(monthStart) < 0) {
            openingBalance += entry.amount;
          } else if (entry.date.compareTo(monthEnd) <= 0) {
            rawMovements.add(
              _RawStatementEvent(
                date: entry.date,
                createdAt: entry.createdAt,
                sortId: entry.id,
                description: srcPm != null
                    ? (isEn
                        ? '${entry.description} (from ${srcPm.name})'
                        : '${entry.description} (dari ${srcPm.name})')
                    : entry.description,
                categoryOrType: isEn
                    ? 'Savings Transfer In • $goalName'
                    : 'Transfer Tabungan Masuk • $goalName',
                paymentMethodName: dstPm.name,
                debit: 0,
                credit: entry.amount,
              ),
            );
          }
        }
      } else if (entry.entryType == 'transfer' && entry.deductsRealBalance) {
        // Pindah saving antar payment method yang juga memindahkan saldo real
        if (srcPm != null &&
            targetIds.contains(srcPm.id) &&
            includeMovementForPm(srcPm, entry.date)) {
          if (entry.date.compareTo(monthStart) < 0) {
            openingBalance -= entry.amount;
          } else if (entry.date.compareTo(monthEnd) <= 0) {
            rawMovements.add(
              _RawStatementEvent(
                date: entry.date,
                createdAt: entry.createdAt,
                sortId: entry.id,
                description: dstPm != null
                    ? (isEn
                        ? '${entry.description} (to ${dstPm.name})'
                        : '${entry.description} (ke ${dstPm.name})')
                    : entry.description,
                categoryOrType: isEn
                    ? 'Move Savings Out • $goalName'
                    : 'Pindah Tabungan Keluar • $goalName',
                paymentMethodName: srcPm.name,
                debit: entry.amount,
                credit: 0,
              ),
            );
          }
        }

        if (dstPm != null &&
            targetIds.contains(dstPm.id) &&
            includeMovementForPm(dstPm, entry.date)) {
          if (entry.date.compareTo(monthStart) < 0) {
            openingBalance += entry.amount;
          } else if (entry.date.compareTo(monthEnd) <= 0) {
            rawMovements.add(
              _RawStatementEvent(
                date: entry.date,
                createdAt: entry.createdAt,
                sortId: entry.id,
                description: srcPm != null
                    ? (isEn
                        ? '${entry.description} (from ${srcPm.name})'
                        : '${entry.description} (dari ${srcPm.name})')
                    : entry.description,
                categoryOrType: isEn
                    ? 'Move Savings In • $goalName'
                    : 'Pindah Tabungan Masuk • $goalName',
                paymentMethodName: dstPm.name,
                debit: 0,
                credit: entry.amount,
              ),
            );
          }
        }
      }
    }

    // Mutasi Pindah Saldo antar dompet (Debit di dompet asal, Kredit di dompet tujuan)
    for (final tr in allTransfers) {
      final srcPm = methodMap[tr.fromPaymentMethodId];
      final dstPm = methodMap[tr.toPaymentMethodId];

      if (srcPm != null &&
          targetIds.contains(srcPm.id) &&
          includeMovementForPm(srcPm, tr.date)) {
        if (tr.date.compareTo(monthStart) < 0) {
          openingBalance -= tr.amount;
        } else if (tr.date.compareTo(monthEnd) <= 0) {
          rawMovements.add(
            _RawStatementEvent(
              date: tr.date,
              createdAt: tr.createdAt,
              sortId: tr.id,
              description: dstPm != null
                  ? (isEn
                      ? '${tr.description} (to ${dstPm.name})'
                      : '${tr.description} (ke ${dstPm.name})')
                  : tr.description,
              categoryOrType:
                  isEn ? 'Wallet Transfer Out' : 'Pindah Saldo Keluar',
              paymentMethodName: srcPm.name,
              debit: tr.amount,
              credit: 0,
            ),
          );
        }
      }

      if (dstPm != null &&
          targetIds.contains(dstPm.id) &&
          includeMovementForPm(dstPm, tr.date)) {
        if (tr.date.compareTo(monthStart) < 0) {
          openingBalance += tr.amount;
        } else if (tr.date.compareTo(monthEnd) <= 0) {
          final incCat =
              tr.incomeCategoryId != null ? catMap[tr.incomeCategoryId!] : null;
          rawMovements.add(
            _RawStatementEvent(
              date: tr.date,
              createdAt: tr.createdAt,
              sortId: tr.id,
              description: srcPm != null
                  ? (isEn
                      ? '${tr.description} (from ${srcPm.name})'
                      : '${tr.description} (dari ${srcPm.name})')
                  : tr.description,
              categoryOrType: incCat != null
                  ? (isEn
                      ? 'Income • ${incCat.name} (Transfer)'
                      : 'Pemasukan • ${incCat.name} (Pindah Saldo)')
                  : (isEn ? 'Wallet Transfer In' : 'Pindah Saldo Masuk'),
              paymentMethodName: dstPm.name,
              debit: 0,
              credit: tr.amount,
            ),
          );
        }
      }
    }

    // Urutkan kronologis dari tanggal terlama ke terbaru (persis rekening koran bank)
    rawMovements.sort((a, b) {
      final d = a.date.compareTo(b.date);
      if (d != 0) return d;
      final c = a.createdAt.compareTo(b.createdAt);
      if (c != 0) return c;
      return a.sortId.compareTo(b.sortId);
    });

    var running = openingBalance;
    var totalDebit = 0;
    var totalCredit = 0;
    final lines = <BankStatementLine>[];

    for (final ev in rawMovements) {
      totalDebit += ev.debit;
      totalCredit += ev.credit;
      running = running + ev.credit - ev.debit;
      lines.add(
        BankStatementLine(
          date: ev.date,
          description: ev.description,
          categoryOrType: ev.categoryOrType,
          paymentMethodName: ev.paymentMethodName,
          debit: ev.debit,
          credit: ev.credit,
          runningBalance: running,
        ),
      );
    }

    // Hitung total saving realtime di rekening terpilih sebagai info tambahan
    final balances = await getPaymentMethodBalances(includeInactive: true);
    final currentSavingAllocated = balances
        .where((b) => targetIds.contains(b.paymentMethod.id))
        .fold<int>(0, (s, b) => s + b.totalSavingAllocated);

    return BankStatementReport(
      year: year,
      month: month,
      paymentMethod: selectedMethod,
      openingBalance: openingBalance,
      totalDebit: totalDebit,
      totalCredit: totalCredit,
      closingBalance: running,
      currentSavingAllocated: currentSavingAllocated,
      lines: lines,
    );
  }

  // ===========================================================================
  // DASHBOARD ANALYTICS & FILTERING
  // ===========================================================================

  Future<DashboardSummary> getDashboardSummary(
    DashboardFilter filter, {
    int recentLimit = 10,
  }) async {
    final startIso = Formatters.isoDate(filter.effectiveStartDate);
    final endIso = Formatters.isoDate(filter.effectiveEndDate);
    final needle = filter.searchQuery.trim().toLowerCase();

    final includeSavingInFeed = filter.selectedIncomeCategoryIds.isEmpty &&
        filter.selectedExpenseCategoryIds.isEmpty &&
        filter.expenseSubTypeFilter == null;

    // Muat tabel master (methods, categories, goals) 1x saja lalu bagikan ke semua query Dashboard
    final masterBatch = await Future.wait<dynamic>([
      getPaymentMethods(includeInactive: true),
      getCategories(includeInactive: true),
      getSavingGoals(includeInactive: true),
    ]);
    final sharedMethods = <int, PaymentMethod>{
      for (final m in (masterBatch[0] as List<PaymentMethod>)) m.id: m,
    };
    final sharedCats = <int, Category>{
      for (final c in (masterBatch[1] as List<Category>)) c.id: c,
    };
    final sharedGoals = <int, SavingGoal>{
      for (final g in (masterBatch[2] as List<SavingGoal>)) g.id: g,
    };

    // Jalankan seluruh query transaksi rentang periode secara PARALEL tanpa duplikasi tabel master
    final dashBatch = await Future.wait<dynamic>([
      getTransactionViewItems(
        startDateIso: startIso,
        endDateIso: endIso,
        preloadedCategories: sharedCats,
        preloadedMethods: sharedMethods,
        preloadedGoals: sharedGoals,
      ),
      getSavingEntryViewItems(
        startDateIso: startIso,
        endDateIso: endIso,
        preloadedGoals: sharedGoals,
        preloadedMethods: sharedMethods,
      ),
      getWalletTransferViewItems(
        startDateIso: startIso,
        endDateIso: endIso,
        searchQuery: needle.isEmpty ? null : needle,
        preloadedMethods: sharedMethods,
        preloadedCategories: sharedCats,
      ),
      _computePlannedTotalsForMonths(
        filter.effectiveStartDate,
        filter.effectiveEndDate,
        preloadedCategories: sharedCats,
      ),
    ]);

    final txItems = dashBatch[0] as List<TransactionViewItem>;
    final savingItems = dashBatch[1] as List<SavingEntryViewItem>;
    final periodTransfers = dashBatch[2] as List<WalletTransferViewItem>;
    final (plannedNeeds, plannedWants, plannedSavings) =
        dashBatch[3] as (int, int, int);

    var totalIncome = 0;
    var totalExpense = 0;
    var totalNeedsExpense = 0;
    var totalWantsExpense = 0;
    var totalSavingWithdrawExpense = 0;
    var periodSavingDeposited = 0;
    var periodSavingOut = 0;

    final expenseByCat = <int, int>{};
    final incomeByCat = <int, int>{};
    final catMap = <int, Category>{};

    final feed = <ActivityFeedItem>[];

    for (final item in txItems) {
      final tx = item.transaction;
      final cat = item.category;
      catMap[cat.id] = cat;

      if (needle.isNotEmpty && !tx.description.toLowerCase().contains(needle)) {
        continue;
      }

      if (tx.type == 'income') {
        if (filter.selectedIncomeCategoryIds.isNotEmpty &&
            !filter.selectedIncomeCategoryIds.contains(cat.id)) {
          continue;
        }
        if (tx.countAsIncome) {
          totalIncome += tx.amount;
          incomeByCat[cat.id] = (incomeByCat[cat.id] ?? 0) + tx.amount;
        }

        feed.add(
          ActivityFeedItem(
            id: tx.id,
            activityType: ActivityType.income,
            date: tx.date,
            description: tx.description,
            categoryOrGoalName: cat.name,
            paymentMethodName: item.paymentMethod.name,
            amount: tx.amount,
            colorHex: cat.colorHex,
            iconName: cat.iconName,
            createdAt: tx.createdAt,
            countsAsIncome: tx.countAsIncome,
            isNonIncomeCashIn: !tx.countAsIncome,
          ),
        );
      } else {
        if (filter.expenseSubTypeFilter != null &&
            cat.expenseSubType != filter.expenseSubTypeFilter) {
          continue;
        }
        if (filter.selectedExpenseCategoryIds.isNotEmpty &&
            !filter.selectedExpenseCategoryIds.contains(cat.id)) {
          continue;
        }
        totalExpense += tx.amount;
        if (tx.savingGoalId != null) {
          periodSavingOut += tx.amount;
        }
        if (cat.expenseSubType == 'needs') {
          totalNeedsExpense += tx.amount;
        } else if (cat.expenseSubType == 'wants') {
          totalWantsExpense += tx.amount;
        }
        expenseByCat[cat.id] = (expenseByCat[cat.id] ?? 0) + tx.amount;

        feed.add(
          ActivityFeedItem(
            id: tx.id,
            activityType: ActivityType.expense,
            date: tx.date,
            description: tx.description,
            categoryOrGoalName: cat.name,
            paymentMethodName: item.paymentMethod.name,
            amount: tx.amount,
            colorHex: cat.colorHex,
            iconName: cat.iconName,
            createdAt: tx.createdAt,
            expenseSubType: cat.expenseSubType,
            usedSavingGoalName: item.savingGoal?.name,
          ),
        );
      }
    }

    // Masukkan aktivitas saving & hitung withdraw uang keluar sebagai pengeluaran dari saldo saving
    final includeSavingWithdrawAsExpense =
        filter.selectedExpenseCategoryIds.isEmpty &&
            filter.expenseSubTypeFilter == null;

    for (final s in savingItems) {
      if (needle.isNotEmpty &&
          !s.entry.description.toLowerCase().contains(needle)) {
        continue;
      }
      final isWd = s.entry.entryType == 'withdraw';
      final isTransfer = s.entry.entryType == 'transfer';

      if (isWd) {
        periodSavingOut += s.entry.amount;
      } else if (!isTransfer) {
        periodSavingDeposited += s.entry.amount;
      }

      // Withdraw yang memotong saldo real dihitung sebagai pengeluaran dari saldo saving (tanpa Needs/Wants)
      if (isWd && s.entry.deductsRealBalance && includeSavingWithdrawAsExpense) {
        totalExpense += s.entry.amount;
        totalSavingWithdrawExpense += s.entry.amount;
        final syntheticCatId = -s.goal.id;
        catMap.putIfAbsent(
          syntheticCatId,
          () => Category(
            id: syntheticCatId,
            name: 'Saving: ${s.goal.name}',
            type: 'expense',
            expenseSubType: 'saving',
            iconName: 'savings',
            colorHex: s.goal.colorHex,
            isActive: true,
            createdAt: s.goal.createdAt,
          ),
        );
        expenseByCat[syntheticCatId] =
            (expenseByCat[syntheticCatId] ?? 0) + s.entry.amount;
      }

      if (includeSavingInFeed || (isWd && s.entry.deductsRealBalance && includeSavingWithdrawAsExpense)) {
        final pmLabel = s.destinationPaymentMethod != null
            ? '${s.paymentMethod.name} → ${s.destinationPaymentMethod!.name}'
            : s.paymentMethod.name;
        feed.add(
          ActivityFeedItem(
            id: s.entry.id,
            activityType: isTransfer
                ? ActivityType.savingTransfer
                : (isWd ? ActivityType.savingWithdraw : ActivityType.saving),
            date: s.entry.date,
            description: s.entry.description,
            categoryOrGoalName: s.goal.name,
            paymentMethodName: pmLabel,
            amount: s.entry.amount,
            colorHex: isTransfer
                ? 0xFF0EA5E9
                : (isWd
                    ? (s.entry.deductsRealBalance ? 0xFFE11D48 : 0xFF2563EB)
                    : s.goal.colorHex),
            iconName: 'savings',
            createdAt: s.entry.createdAt,
          ),
        );
      }
    }

    // Sertakan Pindah Saldo antar dompet:
    // - Jika ditandai sebagai Penghasilan/Pemasukan (`incomeCategory != null`),
    //   nominalnya ikut dihitung ke `totalIncome` & `incomeByCat` tanpa menggandakan saldo dompet!
    // - Jika Hanya Pindah (`incomeCategory == null`), tidak masuk Pemasukan maupun Pengeluaran.
    for (final tr in periodTransfers) {
      final incCat = tr.incomeCategory;
      if (incCat != null) {
        if (filter.selectedIncomeCategoryIds.isNotEmpty &&
            !filter.selectedIncomeCategoryIds.contains(incCat.id)) {
          continue;
        }
        catMap[incCat.id] = incCat;
        totalIncome += tr.transfer.amount;
        incomeByCat[incCat.id] =
            (incomeByCat[incCat.id] ?? 0) + tr.transfer.amount;
        if (filter.selectedExpenseCategoryIds.isEmpty &&
            filter.expenseSubTypeFilter == null) {
          feed.add(
            ActivityFeedItem(
              id: tr.transfer.id,
              activityType: ActivityType.walletTransfer,
              date: tr.transfer.date,
              description: tr.transfer.description,
              categoryOrGoalName: '${incCat.name} • Pindah Saldo',
              paymentMethodName: '${tr.fromMethod.name} → ${tr.toMethod.name}',
              amount: tr.transfer.amount,
              colorHex: incCat.colorHex,
              iconName: incCat.iconName,
              createdAt: tr.transfer.createdAt,
              countsAsIncome: true,
            ),
          );
        }
      } else if (includeSavingInFeed) {
        feed.add(
          ActivityFeedItem(
            id: tr.transfer.id,
            activityType: ActivityType.walletTransfer,
            date: tr.transfer.date,
            description: tr.transfer.description,
            categoryOrGoalName: 'Pindah Saldo',
            paymentMethodName: '${tr.fromMethod.name} → ${tr.toMethod.name}',
            amount: tr.transfer.amount,
            colorHex: 0xFF0284C7,
            iconName: 'transfer',
            createdAt: tr.transfer.createdAt,
          ),
        );
      }
    }

    // Urutkan kategori pengeluaran dari TERBESAR -> TERKECIL
    final expenseSorted = expenseByCat.entries
        .map(
          (e) => CategoryAmountTotal(
            category: catMap[e.key]!,
            amount: e.value,
            percentage: totalExpense > 0 ? (e.value / totalExpense) * 100 : 0,
          ),
        )
        .toList()
      ..sort((a, b) => b.amount.compareTo(a.amount));

    // Urutkan kategori pemasukan dari TERBESAR -> TERKECIL
    final incomeSorted = incomeByCat.entries
        .map(
          (e) => CategoryAmountTotal(
            category: catMap[e.key]!,
            amount: e.value,
            percentage: totalIncome > 0 ? (e.value / totalIncome) * 100 : 0,
          ),
        )
        .toList()
      ..sort((a, b) => b.amount.compareTo(a.amount));

    // Urutkan aktivitas terbaru berdasarkan tanggal terbaru (max default 10)
    feed.sort((a, b) {
      final dateCmp = b.date.compareTo(a.date);
      if (dateCmp != 0) return dateCmp;
      final createdCmp = b.createdAt.compareTo(a.createdAt);
      if (createdCmp != 0) return createdCmp;
      return b.id.compareTo(a.id);
    });

    return DashboardSummary(
      totalIncome: totalIncome,
      totalExpense: totalExpense,
      totalNeedsExpense: totalNeedsExpense,
      totalWantsExpense: totalWantsExpense,
      totalSavingWithdrawExpense: totalSavingWithdrawExpense,
      periodSavingDeposited: periodSavingDeposited,
      periodSavingOut: periodSavingOut,
      netCashflow: totalIncome - totalExpense,
      expenseByCategoryDesc: expenseSorted,
      incomeByCategoryDesc: incomeSorted,
      recentActivities: feed.take(recentLimit).toList(),
      plannedNeeds: plannedNeeds,
      plannedWants: plannedWants,
      plannedSavings: plannedSavings,
    );
  }

  // ===========================================================================
  // BUDGETING (MONTHLY & YEARLY)
  // ===========================================================================

  /// Menghitung akumulasi Planned Needs, Planned Wants, dan Planned Savings
  /// dalam rentang bulan secara batch (tanpa N+1 query per bulan).
  Future<(int, int, int)> _computePlannedTotalsForMonths(
    DateTime startD,
    DateTime endD, {
    Map<int, Category>? preloadedCategories,
  }) async {
    final months = <(int, int)>[];
    var cursor = DateTime(startD.year, startD.month, 1);
    final lastMonth = DateTime(endD.year, endD.month, 1);
    while (!cursor.isAfter(lastMonth) && months.length < 36) {
      months.add((cursor.year, cursor.month));
      cursor = DateTime(cursor.year, cursor.month + 1, 1);
    }
    if (months.isEmpty) return (0, 0, 0);

    final firstYear = months.first.$1;
    final lastYear = months.last.$1;

    final candidateBudgets = await (db.select(db.budgets)
          ..where((t) =>
              t.periodType.equals('monthly') &
              t.year.isBiggerOrEqualValue(firstYear) &
              t.year.isSmallerOrEqualValue(lastYear)))
        .get();

    if (candidateBudgets.isEmpty) return (0, 0, 0);

    final monthKeySet = {
      for (final (y, m) in months) '$y-${m.toString().padLeft(2, '0')}',
    };

    final budgetByMonthKey = <String, Budget>{};
    for (final b in candidateBudgets) {
      if (b.month == null) continue;
      final key = '${b.year}-${b.month!.toString().padLeft(2, '0')}';
      if (monthKeySet.contains(key)) {
        budgetByMonthKey[key] = b;
      }
    }
    if (budgetByMonthKey.isEmpty) return (0, 0, 0);

    final budgetIds = budgetByMonthKey.values.map((b) => b.id).toList();

    final hasAnyPlannedSaving =
        budgetByMonthKey.values.any((b) => b.plannedSavingAmount > 0);
    final allAllocs = await (db.select(db.budgetAllocations)
          ..where((t) => t.budgetId.isIn(budgetIds)))
        .get();
    if (allAllocs.isEmpty && !hasAnyPlannedSaving) return (0, 0, 0);

    final allIncFilters = await (db.select(db.budgetIncomeCategories)
          ..where((t) => t.budgetId.isIn(budgetIds)))
        .get();

    final expenseCatMap = preloadedCategories != null
        ? <int, Category>{
            for (final c in preloadedCategories.values)
              if (c.type == 'expense') c.id: c,
          }
        : <int, Category>{
            for (final c in await getCategories(
              type: 'expense',
              includeInactive: true,
            ))
              c.id: c,
          };

    final allocsByBudget = <int, List<BudgetAllocation>>{};
    for (final a in allAllocs) {
      if (a.allocatedAmount <= 0) continue;
      allocsByBudget.putIfAbsent(a.budgetId, () => []).add(a);
    }
    if (allocsByBudget.isEmpty && !hasAnyPlannedSaving) return (0, 0, 0);

    final incFilterByBudget = <int, Set<int>>{};
    for (final f in allIncFilters) {
      incFilterByBudget.putIfAbsent(f.budgetId, () => {}).add(f.categoryId);
    }

    final spanStartIso = Formatters.isoDate(
      DateTime(months.first.$1, months.first.$2, 1),
    );
    final spanEndIso = Formatters.isoDate(
      DateTime(months.last.$1, months.last.$2 + 1, 0),
    );
    final spanBatch = await Future.wait<dynamic>([
      (db.select(db.transactions)
            ..where((t) =>
                t.type.equals('income') &
                t.countAsIncome.equals(true) &
                t.date.isBiggerOrEqualValue(spanStartIso) &
                t.date.isSmallerOrEqualValue(spanEndIso)))
          .get(),
      (db.select(db.walletTransfers)
            ..where((t) =>
                t.incomeCategoryId.isNotNull() &
                t.date.isBiggerOrEqualValue(spanStartIso) &
                t.date.isSmallerOrEqualValue(spanEndIso)))
          .get(),
    ]);
    final spanIncomes = spanBatch[0] as List<Transaction>;
    final spanIncomeTransfers = spanBatch[1] as List<WalletTransfer>;

    final incomesByMonthKey = <String, List<(int categoryId, int amount)>>{};
    for (final inc in spanIncomes) {
      if (inc.date.length >= 7) {
        final key = inc.date.substring(0, 7);
        incomesByMonthKey
            .putIfAbsent(key, () => [])
            .add((inc.categoryId, inc.amount));
      }
    }
    for (final tr in spanIncomeTransfers) {
      final catId = tr.incomeCategoryId;
      if (catId != null && tr.date.length >= 7) {
        final key = tr.date.substring(0, 7);
        incomesByMonthKey.putIfAbsent(key, () => []).add((catId, tr.amount));
      }
    }

    var plannedNeeds = 0;
    var plannedWants = 0;
    var plannedSavings = 0;

    for (final (y, m) in months) {
      final key = '$y-${m.toString().padLeft(2, '0')}';
      final budget = budgetByMonthKey[key];
      if (budget == null) continue;

      final allocs = allocsByBudget[budget.id] ?? const <BudgetAllocation>[];
      if (allocs.isEmpty && budget.plannedSavingAmount <= 0) continue;

      var monthNeeds = 0;
      var monthWants = 0;
      var monthTotalAlloc = 0;
      for (final a in allocs) {
        final cat = expenseCatMap[a.categoryId];
        if (cat == null) continue;
        monthTotalAlloc += a.allocatedAmount;
        if (cat.expenseSubType == 'needs') {
          monthNeeds += a.allocatedAmount;
        } else {
          monthWants += a.allocatedAmount;
        }
      }

      plannedNeeds += monthNeeds;
      plannedWants += monthWants;

      if (budget.plannedSavingAmount > 0) {
        plannedSavings += budget.plannedSavingAmount;
      } else if (monthTotalAlloc > 0) {
        final monthIncomes =
            incomesByMonthKey[key] ?? const <(int, int)>[];
        final selectedIds = incFilterByBudget[budget.id] ?? const <int>{};
        var ceiling = 0;
        for (final (catId, amt) in monthIncomes) {
          if (budget.incomeFilterMode == 'all' ||
              selectedIds.contains(catId)) {
            ceiling += amt;
          }
        }
        if (ceiling > monthTotalAlloc) {
          plannedSavings += ceiling - monthTotalAlloc;
        }
      }
    }

    return (plannedNeeds, plannedWants, plannedSavings);
  }

  Future<Budget?> _findBudget(String periodType, int year, int? month) async {
    final query = db.select(db.budgets)
      ..where((t) => t.periodType.equals(periodType) & t.year.equals(year));
    if (periodType == 'monthly') {
      query.where((t) => t.month.equals(month!));
    } else {
      query.where((t) => t.month.isNull());
    }
    return query.getSingleOrNull();
  }

  Future<int> _ensureBudget({
    required String periodType,
    required int year,
    int? month,
  }) async {
    final existing = await _findBudget(periodType, year, month);
    if (existing != null) return existing.id;
    return db.into(db.budgets).insert(
          BudgetsCompanion.insert(
            periodType: periodType,
            year: year,
            month: Value(periodType == 'monthly' ? month : null),
          ),
        );
  }

  Future<BudgetPeriodSummary> getBudgetPeriodSummary({
    required String periodType,
    required int year,
    int? month,
  }) async {
    final startDate = periodType == 'monthly'
        ? DateTime(year, month!, 1)
        : DateTime(year, 1, 1);
    final endDate = periodType == 'monthly'
        ? DateTime(year, month! + 1, 0)
        : DateTime(year, 12, 31);

    final startIso = Formatters.isoDate(startDate);
    final endIso = Formatters.isoDate(endDate);

    final budgetInitBatch = await Future.wait<dynamic>([
      _findBudget(periodType, year, month),
      (db.select(db.transactions)
            ..where((t) =>
                t.date.isBiggerOrEqualValue(startIso) &
                t.date.isSmallerOrEqualValue(endIso)))
          .get(),
      getCategories(type: 'expense', includeInactive: true),
      (db.select(db.walletTransfers)
            ..where((t) =>
                t.incomeCategoryId.isNotNull() &
                t.date.isBiggerOrEqualValue(startIso) &
                t.date.isSmallerOrEqualValue(endIso)))
          .get(),
      (db.select(db.savingEntries)
            ..where((t) =>
                t.entryType.equals('deposit') &
                t.date.isBiggerOrEqualValue(startIso) &
                t.date.isSmallerOrEqualValue(endIso)))
          .get(),
      getSavingGoals(),
    ]);
    final budget = budgetInitBatch[0] as Budget?;
    final periodTxs = budgetInitBatch[1] as List<Transaction>;
    final allExpenseCats = budgetInitBatch[2] as List<Category>;
    final periodIncomeTransfers = budgetInitBatch[3] as List<WalletTransfer>;
    final periodSavingDeposits = budgetInitBatch[4] as List<SavingEntry>;
    final allSavingGoals = budgetInitBatch[5] as List<SavingGoal>;
    final incomeFilterMode = budget?.incomeFilterMode ?? 'all';

    final selectedIncomeIds = <int>{};
    final allocationMap = <int, int>{};

    if (budget != null) {
      final subBatch = await Future.wait<dynamic>([
        (db.select(db.budgetIncomeCategories)
              ..where((t) => t.budgetId.equals(budget.id)))
            .get(),
        (db.select(db.budgetAllocations)
              ..where((t) => t.budgetId.equals(budget.id)))
            .get(),
      ]);
      final incFilters = subBatch[0] as List<BudgetIncomeCategory>;
      final allocs = subBatch[1] as List<BudgetAllocation>;
      selectedIncomeIds.addAll(incFilters.map((e) => e.categoryId));
      for (final a in allocs) {
        allocationMap[a.categoryId] = a.allocatedAmount;
      }
    }

    // Hitung plafon penghasilan & realisasi pengeluaran dari 1 query rentang periode
    var maxIncomeCeiling = 0;
    final spentMap = <int, int>{};
    for (final tx in periodTxs) {
      if (tx.type == 'income') {
        if (!tx.countAsIncome) continue;
        if (incomeFilterMode == 'all' ||
            selectedIncomeIds.contains(tx.categoryId)) {
          maxIncomeCeiling += tx.amount;
        }
      } else {
        spentMap[tx.categoryId] = (spentMap[tx.categoryId] ?? 0) + tx.amount;
      }
    }
    for (final tr in periodIncomeTransfers) {
      final catId = tr.incomeCategoryId;
      if (catId == null) continue;
      if (incomeFilterMode == 'all' || selectedIncomeIds.contains(catId)) {
        maxIncomeCeiling += tr.amount;
      }
    }

    // Sertakan juga kategori non-aktif jika punya alokasi atau pengeluaran di periode ini
    final displayedCats = allExpenseCats.where((c) {
      if (c.isActive) return true;
      return (allocationMap[c.id] ?? 0) > 0 || (spentMap[c.id] ?? 0) > 0;
    }).toList();
    if (displayedCats.isEmpty) {
      displayedCats.addAll(allExpenseCats.where((c) => c.isActive));
    }

    var totalAllocated = 0;
    var totalSpent = 0;
    var needsAllocated = 0;
    var needsSpent = 0;
    var wantsAllocated = 0;
    var wantsSpent = 0;

    final progresses = <BudgetCategoryProgress>[];
    for (final cat in displayedCats) {
      final alloc = allocationMap[cat.id] ?? 0;
      final spent = spentMap[cat.id] ?? 0;
      totalAllocated += alloc;
      totalSpent += spent;
      if (cat.expenseSubType == 'needs') {
        needsAllocated += alloc;
        needsSpent += spent;
      } else {
        wantsAllocated += alloc;
        wantsSpent += spent;
      }
      progresses.add(
        BudgetCategoryProgress(
          category: cat,
          allocatedAmount: alloc,
          spentAmount: spent,
        ),
      );
    }

    final savingPlannedAmount = budget?.plannedSavingAmount ?? 0;
    var savingDeposited = 0;
    final savingByGoal = <int, int>{};
    final savingCountByGoal = <int, int>{};
    for (final dep in periodSavingDeposits) {
      savingDeposited += dep.amount;
      savingByGoal[dep.savingGoalId] =
          (savingByGoal[dep.savingGoalId] ?? 0) + dep.amount;
      savingCountByGoal[dep.savingGoalId] =
          (savingCountByGoal[dep.savingGoalId] ?? 0) + 1;
    }
    final goalMap = {for (final g in allSavingGoals) g.id: g};
    final savingGoalBreakdowns = savingByGoal.entries
        .where((e) => goalMap.containsKey(e.key) && e.value > 0)
        .map(
          (e) => BudgetSavingGoalBreakdown(
            goal: goalMap[e.key]!,
            amount: e.value,
            depositCount: savingCountByGoal[e.key] ?? 1,
          ),
        )
        .toList()
      ..sort((a, b) => b.amount.compareTo(a.amount));

    // Alokasi Tabungan bersifat murni rencana/niat (sama seperti Kebutuhan & Keinginan):
    // realisasi setor di Tabungan bebas dan hanya ditampilkan sebagai pembanding info.
    totalAllocated += savingPlannedAmount;

    return BudgetPeriodSummary(
      budgetId: budget?.id,
      periodType: periodType,
      year: year,
      month: periodType == 'monthly' ? month : null,
      incomeFilterMode: incomeFilterMode,
      selectedIncomeCategoryIds: selectedIncomeIds,
      maxIncomeCeiling: maxIncomeCeiling,
      totalAllocated: totalAllocated,
      totalSpent: totalSpent,
      needsAllocated: needsAllocated,
      needsSpent: needsSpent,
      wantsAllocated: wantsAllocated,
      wantsSpent: wantsSpent,
      savingPlannedAmount: savingPlannedAmount,
      savingDeposited: savingDeposited,
      savingDepositCount: periodSavingDeposits.length,
      savingGoalBreakdowns: savingGoalBreakdowns,
      categoryProgresses: progresses,
    );
  }

  Future<void> saveBudgetIncomeFilter({
    required String periodType,
    required int year,
    int? month,
    required String incomeFilterMode,
    required Set<int> selectedIncomeCategoryIds,
  }) async {
    await db.transaction(() async {
      final budgetId =
          await _ensureBudget(periodType: periodType, year: year, month: month);
      await (db.update(db.budgets)..where((t) => t.id.equals(budgetId))).write(
        BudgetsCompanion(incomeFilterMode: Value(incomeFilterMode)),
      );
      await (db.delete(db.budgetIncomeCategories)
            ..where((t) => t.budgetId.equals(budgetId)))
          .go();

      if (incomeFilterMode == 'selected') {
        for (final catId in selectedIncomeCategoryIds) {
          await db.into(db.budgetIncomeCategories).insert(
                BudgetIncomeCategoriesCompanion.insert(
                  budgetId: budgetId,
                  categoryId: catId,
                ),
              );
        }
      }
    });
  }

  Future<void> saveBudgetPlannedSaving({
    required String periodType,
    required int year,
    int? month,
    required int plannedSavingAmount,
  }) async {
    final safeAmount = plannedSavingAmount < 0 ? 0 : plannedSavingAmount;
    await db.transaction(() async {
      final budgetId =
          await _ensureBudget(periodType: periodType, year: year, month: month);
      await (db.update(db.budgets)..where((t) => t.id.equals(budgetId))).write(
        BudgetsCompanion(plannedSavingAmount: Value(safeAmount)),
      );
    });
  }

  Future<void> saveBudgetAllocations({
    required String periodType,
    required int year,
    int? month,
    required Map<int, int> categoryAllocations,
    int? plannedSavingAmount,
  }) async {
    await db.transaction(() async {
      final budgetId =
          await _ensureBudget(periodType: periodType, year: year, month: month);
      if (plannedSavingAmount != null) {
        final safeSaving = plannedSavingAmount < 0 ? 0 : plannedSavingAmount;
        await (db.update(db.budgets)..where((t) => t.id.equals(budgetId)))
            .write(
          BudgetsCompanion(plannedSavingAmount: Value(safeSaving)),
        );
      }
      for (final entry in categoryAllocations.entries) {
        final existing = await (db.select(db.budgetAllocations)
              ..where((t) =>
                  t.budgetId.equals(budgetId) &
                  t.categoryId.equals(entry.key)))
            .getSingleOrNull();
        if (existing != null) {
          await (db.update(db.budgetAllocations)
                ..where((t) => t.id.equals(existing.id)))
              .write(
            BudgetAllocationsCompanion(allocatedAmount: Value(entry.value)),
          );
        } else if (entry.value > 0) {
          await db.into(db.budgetAllocations).insert(
                BudgetAllocationsCompanion.insert(
                  budgetId: budgetId,
                  categoryId: entry.key,
                  allocatedAmount: Value(entry.value),
                ),
              );
        }
      }
    });
  }

  /// Menghapus seluruh alokasi budget (misal reset awal agar Needs & Wants benar-benar kosong)
  /// tanpa menyentuh transaksi, dompet, ataupun target saving.
  Future<void> clearAllBudgetAllocations() async {
    await db.delete(db.budgetAllocations).go();
  }

  /// Menghapus semua alokasi budget pada 1 sub-tipe ('needs' atau 'wants') untuk periode tertentu.
  Future<void> clearBudgetGroupAllocations({
    required String periodType,
    required int year,
    int? month,
    required String expenseSubType,
  }) async {
    final budget = await _findBudget(periodType, year, month);
    if (budget == null) return;
    final cats = await (db.select(db.categories)
          ..where((t) =>
              t.type.equals('expense') &
              t.expenseSubType.equals(expenseSubType)))
        .get();
    if (cats.isEmpty) return;
    final catIds = cats.map((c) => c.id).toList();
    await (db.delete(db.budgetAllocations)
          ..where((t) =>
              t.budgetId.equals(budget.id) & t.categoryId.isIn(catIds)))
        .go();
  }
}

class _RawStatementEvent {
  const _RawStatementEvent({
    required this.date,
    required this.createdAt,
    required this.sortId,
    required this.description,
    required this.categoryOrType,
    required this.paymentMethodName,
    required this.debit,
    required this.credit,
  });

  final String date;
  final DateTime createdAt;
  final int sortId;
  final String description;
  final String categoryOrType;
  final String paymentMethodName;
  final int debit;
  final int credit;
}
