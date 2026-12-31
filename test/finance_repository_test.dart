import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:simple_financial_planner/core/utils/formatters.dart';
import 'package:simple_financial_planner/data/database/app_database.dart';
import 'package:simple_financial_planner/data/models/finance_models.dart';
import 'package:simple_financial_planner/data/repositories/finance_repository.dart';
import 'package:simple_financial_planner/services/export_service.dart';

void main() {
  late AppDatabase db;
  late FinanceRepository repo;

  setUpAll(() async {
    await initializeDateFormatting('id_ID', null);
  });

  setUp(() async {
    db = AppDatabase.forTesting(NativeDatabase.memory());
    repo = FinanceRepository(db);
  });

  tearDown(() async {
    await db.close();
  });

  test('Saldo awal, tanggal acuan, saving earmarking, split method & pemakaian via expenses', () async {
    // 1. Tambah 2 payment method: BCA (saldo awal 10jt per 2026-12-01) & Mandiri (saldo awal 5jt per 2026-12-01)
    final bcaId = await repo.createPaymentMethod(
      name: 'BCA',
      initialBalance: 10000000,
      initialBalanceDate: DateTime(2026, 12, 1),
    );
    final mandiriId = await repo.createPaymentMethod(
      name: 'Mandiri',
      initialBalance: 5000000,
      initialBalanceDate: DateTime(2026, 12, 1),
    );

    final incomeCats = await repo.getCategories(type: 'income');
    final needsCats =
        await repo.getCategories(type: 'expense', expenseSubType: 'needs');
    final gajiId = incomeCats.first.id;
    final makanId = needsCats.first.id;

    // Transaksi SEBELUM tanggal saldo awal tidak boleh mempengaruhi saldo berjalan
    await repo.addTransaction(
      type: 'income',
      date: DateTime(2026, 11, 25),
      description: 'Income lama sebelum saldo awal',
      categoryId: gajiId,
      amount: 999999,
      paymentMethodId: bcaId,
    );

    // Transaksi SETELAH/PADA tanggal saldo awal
    await repo.addTransaction(
      type: 'income',
      date: DateTime(2026, 12, 2),
      description: 'Gaji Desember',
      categoryId: gajiId,
      amount: 5000000,
      paymentMethodId: bcaId,
    );

    // 2. Buat target saving "Nikah" target 50jt, lalu nabung split di BCA (3jt) & Mandiri (2jt)
    final nikahGoalId = await repo.createSavingGoal(
      name: 'Nikah',
      targetAmount: 50000000,
    );
    await repo.addSavingEntry(
      date: DateTime(2026, 12, 3),
      description: 'Tabung nikah dari BCA',
      savingGoalId: nikahGoalId,
      amount: 3000000,
      paymentMethodId: bcaId,
    );
    await repo.addSavingEntry(
      date: DateTime(2026, 12, 4),
      description: 'Tabung nikah dari Mandiri',
      savingGoalId: nikahGoalId,
      amount: 2000000,
      paymentMethodId: mandiriId,
    );

    // Verifikasi: Saving TIDAK memotong saldo real!
    var balances = await repo.getPaymentMethodBalances();
    final bcaBeforeSpend =
        balances.firstWhere((b) => b.paymentMethod.id == bcaId);
    final mandiriBeforeSpend =
        balances.firstWhere((b) => b.paymentMethod.id == mandiriId);

    expect(bcaBeforeSpend.realBalance, 15000000); // 10jt + 5jt (income lama diabaikan)
    expect(bcaBeforeSpend.totalSavingAllocated, 3000000);
    expect(bcaBeforeSpend.freeBalance, 12000000);

    expect(mandiriBeforeSpend.realBalance, 5000000);
    expect(mandiriBeforeSpend.totalSavingAllocated, 2000000);
    expect(mandiriBeforeSpend.freeBalance, 3000000);

    // Verifikasi split target Nikah di BCA & Mandiri dan sisa targetnya
    var goalSummaries = await repo.getSavingGoalSummaries();
    final nikahSummary =
        goalSummaries.firstWhere((g) => g.goal.id == nikahGoalId);
    expect(nikahSummary.currentSaved, 5000000);
    expect(nikahSummary.remainingTarget, 45000000);
    expect(nikahSummary.methodSplits.length, 2);
    expect(
      nikahSummary.methodSplits
          .firstWhere((s) => s.paymentMethod.id == bcaId)
          .amount,
      3000000,
    );
    expect(
      nikahSummary.methodSplits
          .firstWhere((s) => s.paymentMethod.id == mandiriId)
          .amount,
      2000000,
    );

    // 3. Validasi tidak boleh pakai saving melebihi saldo saving di method tsb
    expect(
      () => repo.addTransaction(
        type: 'expense',
        date: DateTime(2026, 12, 5),
        description: 'DP Gedung melebihi saldo saving',
        categoryId: makanId,
        amount: 4000000,
        paymentMethodId: bcaId,
        savingGoalId: nikahGoalId,
      ),
      throwsA(isA<FinanceValidationException>()),
    );

    // 4. Pakai saldo saving Nikah di BCA Rp 1jt melalui Expenses
    await repo.addTransaction(
      type: 'expense',
      date: DateTime(2026, 12, 5),
      description: 'DP Catering Nikah',
      categoryId: makanId,
      amount: 1000000,
      paymentMethodId: bcaId,
      savingGoalId: nikahGoalId,
    );

    balances = await repo.getPaymentMethodBalances();
    final bcaAfterSpend =
        balances.firstWhere((b) => b.paymentMethod.id == bcaId);
    expect(bcaAfterSpend.realBalance, 14000000); // 15jt - 1jt
    expect(bcaAfterSpend.totalSavingAllocated, 2000000); // 3jt - 1jt
    expect(bcaAfterSpend.freeBalance, 12000000); // saldo bebas tidak terganggu!

    goalSummaries = await repo.getSavingGoalSummaries();
    final nikahAfter =
        goalSummaries.firstWhere((g) => g.goal.id == nikahGoalId);
    expect(nikahAfter.currentSaved, 4000000);
    expect(nikahAfter.totalUsed, 1000000);
    expect(nikahAfter.remainingTarget, 46000000);
  });

  test('Budget bulanan & tahunan berdasarkan filter semua vs kategori income tertentu', () async {
    final pms = await repo.getPaymentMethods();
    final pmId = pms.first.id;
    final incomeCats = await repo.getCategories(type: 'income');
    final gajiCat = incomeCats.firstWhere((c) => c.name == 'Gaji');
    final bonusCat = incomeCats.firstWhere((c) => c.name == 'Bonus');

    final needsCats =
        await repo.getCategories(type: 'expense', expenseSubType: 'needs');
    final wantsCats =
        await repo.getCategories(type: 'expense', expenseSubType: 'wants');

    // Input 2 income di Des 2026: Gaji 8jt, Bonus 2jt
    await repo.addTransaction(
      type: 'income',
      date: DateTime(2026, 12, 1),
      description: 'Gaji Pokok',
      categoryId: gajiCat.id,
      amount: 8000000,
      paymentMethodId: pmId,
    );
    await repo.addTransaction(
      type: 'income',
      date: DateTime(2026, 12, 10),
      description: 'Bonus Akhir Tahun',
      categoryId: bonusCat.id,
      amount: 2000000,
      paymentMethodId: pmId,
    );

    // Default: semua income = 10jt
    var monthlyBudget = await repo.getBudgetPeriodSummary(
      periodType: 'monthly',
      year: 2026,
      month: 12,
    );
    expect(monthlyBudget.maxIncomeCeiling, 10000000);

    // Filter hanya kategori Gaji -> plafon jadi 8jt
    await repo.saveBudgetIncomeFilter(
      periodType: 'monthly',
      year: 2026,
      month: 12,
      incomeFilterMode: 'selected',
      selectedIncomeCategoryIds: {gajiCat.id},
    );
    await repo.saveBudgetAllocations(
      periodType: 'monthly',
      year: 2026,
      month: 12,
      categoryAllocations: {
        needsCats.first.id: 3000000,
        wantsCats.first.id: 1000000,
      },
    );

    monthlyBudget = await repo.getBudgetPeriodSummary(
      periodType: 'monthly',
      year: 2026,
      month: 12,
    );
    expect(monthlyBudget.maxIncomeCeiling, 8000000);
    expect(monthlyBudget.totalAllocated, 4000000);
    expect(monthlyBudget.unallocatedIncome, 4000000);
    expect(monthlyBudget.needsAllocated, 3000000);
    expect(monthlyBudget.wantsAllocated, 1000000);

    // Tahunan (2026) tetap independen (default semua income = 10jt)
    final yearlyBudget = await repo.getBudgetPeriodSummary(
      periodType: 'yearly',
      year: 2026,
    );
    expect(yearlyBudget.maxIncomeCeiling, 10000000);
  });

  test('Dashboard ranking terbesar->terkecil, search deskripsi, 3 mode filter & cap 10 aktivitas', () async {
    final pmId = (await repo.getPaymentMethods()).first.id;
    final incomeCats = await repo.getCategories(type: 'income');
    final needsCats =
        await repo.getCategories(type: 'expense', expenseSubType: 'needs');
    final wantsCats =
        await repo.getCategories(type: 'expense', expenseSubType: 'wants');

    // Buat 12 transaksi di Des 2026 untuk tes cap 10 aktivitas terbaru & ranking
    await repo.addTransaction(
      type: 'income',
      date: DateTime(2026, 12, 1),
      description: 'Gaji Kantor',
      categoryId: incomeCats[0].id,
      amount: 9000000,
      paymentMethodId: pmId,
    );
    await repo.addTransaction(
      type: 'income',
      date: DateTime(2026, 12, 2),
      description: 'Proyek Web Freelance',
      categoryId: incomeCats[1].id,
      amount: 3000000,
      paymentMethodId: pmId,
    );

    for (var i = 1; i <= 10; i++) {
      await repo.addTransaction(
        type: 'expense',
        date: DateTime(2026, 12, i + 2),
        description: i == 5 ? 'Beli Kopi Spesial' : 'Pengeluaran rutin $i',
        categoryId: i <= 6 ? needsCats[0].id : wantsCats[0].id,
        amount: i <= 6 ? 200000 : 100000,
        paymentMethodId: pmId,
      );
    }

    final filterMonth = DashboardFilter(
      timeMode: DashboardTimeFilterMode.monthYear,
      startDate: DateTime(2026, 12, 1),
      endDate: DateTime(2026, 12, 31),
      selectedYear: 2026,
      selectedMonth: 12,
    );

    final summary = await repo.getDashboardSummary(filterMonth, recentLimit: 10);
    expect(summary.totalIncome, 12000000);
    expect(summary.totalExpense, 1600000); // 6*200rb + 4*100rb
    expect(summary.recentActivities.length, 10); // max default 10
    // Ranking pengeluaran terbesar -> terkecil
    expect(summary.expenseByCategoryDesc.first.category.id, needsCats[0].id);
    expect(summary.expenseByCategoryDesc.first.amount, 1200000);
    expect(summary.expenseByCategoryDesc.last.amount, 400000);
    // Ranking pemasukan terbesar -> terkecil
    expect(summary.incomeByCategoryDesc.first.amount, 9000000);
    expect(summary.incomeByCategoryDesc.last.amount, 3000000);

    // Search berdasarkan deskripsi
    final searchSummary = await repo.getDashboardSummary(
      filterMonth.copyWith(searchQuery: 'Kopi'),
    );
    expect(searchSummary.totalExpense, 200000);
    expect(searchSummary.recentActivities.length, 1);
    expect(searchSummary.recentActivities.first.description, 'Beli Kopi Spesial');

    // Verifikasi Export Excel & PDF offline menghasilkan file valid
    final exportService = ExportService(repo);
    final excelBytes = await exportService.buildExcelBytes(
      startDate: DateTime(2026, 12, 1),
      endDate: DateTime(2026, 12, 31),
    );
    expect(excelBytes.length, greaterThan(100));
    expect(String.fromCharCodes(excelBytes.take(2)), 'PK'); // ZIP/.xlsx header

    final pdfBytes = await exportService.buildPdfBytes(
      startDate: DateTime(2026, 12, 1),
      endDate: DateTime(2026, 12, 31),
    );
    expect(pdfBytes.length, greaterThan(100));
    expect(String.fromCharCodes(pdfBytes.take(4)), '%PDF');
  });

  test('Saving deskripsi opsional dan Withdraw multiple payment method', () async {
    final bcaId = await repo.createPaymentMethod(
      name: 'BCA',
      initialBalance: 10000000,
      initialBalanceDate: DateTime(2026, 12, 1),
    );
    final mandiriId = await repo.createPaymentMethod(
      name: 'Mandiri',
      initialBalance: 5000000,
      initialBalanceDate: DateTime(2026, 12, 1),
    );

    final nikahId = await repo.createSavingGoal(
      name: 'Nikah',
      targetAmount: 50000000,
    );

    // Deskripsi dikosongkan (optional) harus berhasil & diberi default rapi
    await repo.addSavingEntry(
      date: DateTime(2026, 12, 5),
      description: '',
      savingGoalId: nikahId,
      amount: 2000000,
      paymentMethodId: bcaId,
    );
    await repo.addSavingEntry(
      date: DateTime(2026, 12, 6),
      description: null,
      savingGoalId: nikahId,
      amount: 1000000,
      paymentMethodId: mandiriId,
    );

    // Validasi over-withdraw pada salah satu payment method
    expect(
      () => repo.addSavingWithdraws(
        date: DateTime(2026, 12, 7),
        savingGoalId: nikahId,
        splits: [
          SavingWithdrawSplitInput(paymentMethodId: bcaId, amount: 500000),
          SavingWithdrawSplitInput(paymentMethodId: mandiriId, amount: 1500000),
        ],
      ),
      throwsA(isA<FinanceValidationException>()),
    );

    // 1) Withdraw uang keluar (default deductsRealBalance = true) dari multiple method:
    //    600rb dari BCA + 400rb dari Mandiri tanpa deskripsi dan tanpa Needs/Wants
    await repo.addSavingWithdraws(
      date: DateTime(2026, 12, 7),
      description: '',
      savingGoalId: nikahId,
      splits: [
        SavingWithdrawSplitInput(paymentMethodId: bcaId, amount: 600000),
        SavingWithdrawSplitInput(paymentMethodId: mandiriId, amount: 400000),
      ],
    );

    var balances = await repo.getPaymentMethodBalances();
    var bca = balances.firstWhere((b) => b.paymentMethod.id == bcaId);
    var mandiri = balances.firstWhere((b) => b.paymentMethod.id == mandiriId);

    // Saldo real BERKURANG, alokasi saving BERKURANG, saldo bebas TETAP!
    expect(bca.realBalance, 9400000); // 10jt - 600rb
    expect(bca.totalSavingAllocated, 1400000); // 2jt - 600rb
    expect(bca.freeBalance, 8000000); // tetap 8jt

    expect(mandiri.realBalance, 4600000); // 5jt - 400rb
    expect(mandiri.totalSavingAllocated, 600000); // 1jt - 400rb
    expect(mandiri.freeBalance, 4000000); // tetap 4jt

    // Dashboard menghitung withdraw uang keluar sebagai pengeluaran tanpa Needs/Wants
    final dash = await repo.getDashboardSummary(
      DashboardFilter(
        timeMode: DashboardTimeFilterMode.monthYear,
        startDate: DateTime(2026, 12, 1),
        endDate: DateTime(2026, 12, 31),
        selectedYear: 2026,
        selectedMonth: 12,
      ),
    );
    expect(dash.totalExpense, 1000000);
    expect(dash.totalSavingWithdrawExpense, 1000000);
    expect(dash.expenseByCategoryDesc.first.category.expenseSubType, 'saving');
    expect(dash.expenseByCategoryDesc.first.amount, 1000000);

    // 2) Withdraw mode "Kembalikan ke Saldo Bebas" (deductsRealBalance = false): 200rb dari BCA
    await repo.addSavingWithdraws(
      date: DateTime(2026, 12, 8),
      description: 'Batal sebagian',
      savingGoalId: nikahId,
      splits: [
        SavingWithdrawSplitInput(paymentMethodId: bcaId, amount: 200000),
      ],
      deductsRealBalance: false,
    );

    balances = await repo.getPaymentMethodBalances();
    bca = balances.firstWhere((b) => b.paymentMethod.id == bcaId);
    expect(bca.realBalance, 9400000); // saldo real tidak berubah
    expect(bca.totalSavingAllocated, 1200000); // turun 200rb
    expect(bca.freeBalance, 8200000); // naik 200rb ke saldo bebas

    // 3) Withdraw mode "Pindah ke Saldo Bebas di Payment Method Lain" (BCA -> Kas Utama): 500rb
    final cashId = await repo.createPaymentMethod(
      name: 'Kas Utama',
      initialBalance: 0,
      initialBalanceDate: DateTime(2026, 12, 1),
    );
    await repo.addSavingWithdraws(
      date: DateTime(2026, 12, 9),
      description: 'Tarik saving ke kas pertama',
      savingGoalId: nikahId,
      splits: [
        SavingWithdrawSplitInput(paymentMethodId: bcaId, amount: 500000),
      ],
      deductsRealBalance: false,
      destinationPaymentMethodId: cashId,
    );

    balances = await repo.getPaymentMethodBalances();
    bca = balances.firstWhere((b) => b.paymentMethod.id == bcaId);
    final cash = balances.firstWhere((b) => b.paymentMethod.id == cashId);
    expect(bca.realBalance, 8900000); // 9,4jt - 500rb pindah ke Cash
    expect(bca.totalSavingAllocated, 700000); // 1,2jt - 500rb
    expect(bca.freeBalance, 8200000); // saldo bebas BCA tetap
    expect(cash.realBalance, 500000); // 0 + 500rb masuk ke Cash
    expect(cash.freeBalance, 500000); // langsung jadi saldo bebas di Cash

    // Dashboard tidak bertambah pengeluaran/pemasukan karena hanya pindah ke saldo bebas
    final dashAfterTransfer = await repo.getDashboardSummary(
      DashboardFilter(
        timeMode: DashboardTimeFilterMode.monthYear,
        startDate: DateTime(2026, 12, 1),
        endDate: DateTime(2026, 12, 31),
        selectedYear: 2026,
        selectedMonth: 12,
      ),
    );
    expect(dashAfterTransfer.totalExpense, 1000000);
    expect(dashAfterTransfer.totalIncome, 0);

    final nikah = (await repo.getSavingGoalSummaries())
        .firstWhere((g) => g.goal.id == nikahId);
    expect(nikah.totalDeposited, 3000000);
    expect(nikah.totalWithdrawn, 1700000);
    expect(nikah.currentSaved, 1300000);
    expect(nikah.remainingTarget, 48700000);
    expect(nikah.methodSplits.length, 2);

    final entries = await repo.getSavingEntryViewItems(savingGoalId: nikahId);
    expect(entries.where((e) => e.entry.entryType == 'withdraw').length, 4);
    expect(
      entries
          .firstWhere((e) => e.destinationPaymentMethod?.id == cashId)
          .destinationPaymentMethod
          ?.id,
      cashId,
    );
  });

  test('Pindah saldo saving antar kartu, tabel Savings Information realtime, filter saving dashboard & Rekening Koran bulanan', () async {
    final bcaId = await repo.createPaymentMethod(
      name: 'BCA',
      initialBalance: 5000000,
      initialBalanceDate: DateTime(2026, 11, 1),
    );
    final mandiriId = await repo.createPaymentMethod(
      name: 'Mandiri',
      initialBalance: 1000000,
      initialBalanceDate: DateTime(2026, 11, 1),
    );

    final incomeCat = (await repo.getCategories(type: 'income')).first;
    final expenseCat =
        (await repo.getCategories(type: 'expense', expenseSubType: 'needs'))
            .first;

    // November 2026 di BCA: +3jt (income), -1jt (expense) -> Saldo akhir Nov = 5 + 3 - 1 = 7jt
    await repo.addTransaction(
      type: 'income',
      date: DateTime(2026, 11, 5),
      description: 'Gaji Nov',
      categoryId: incomeCat.id,
      amount: 3000000,
      paymentMethodId: bcaId,
    );
    await repo.addTransaction(
      type: 'expense',
      date: DateTime(2026, 11, 20),
      description: 'Belanja Nov',
      categoryId: expenseCat.id,
      amount: 1000000,
      paymentMethodId: bcaId,
    );

    // Desember 2026: Target Nikah setor 2jt di BCA, WD keluar 200rb di BCA, lalu pindah saving 800rb dari BCA -> Mandiri
    final nikahId = await repo.createSavingGoal(
      name: 'Nikah',
      targetAmount: 50000000,
    );
    await repo.addSavingEntry(
      date: DateTime(2026, 12, 2),
      description: 'Setor Nikah Des',
      savingGoalId: nikahId,
      amount: 2000000,
      paymentMethodId: bcaId,
    );
    await repo.addSavingWithdraws(
      date: DateTime(2026, 12, 5),
      description: 'WD DP Foto',
      savingGoalId: nikahId,
      splits: [
        SavingWithdrawSplitInput(paymentMethodId: bcaId, amount: 200000),
      ],
      deductsRealBalance: true,
    );
    await repo.transferSavingBetweenMethods(
      date: DateTime(2026, 12, 8),
      description: 'Pindah sebagian saving ke Mandiri',
      savingGoalId: nikahId,
      fromPaymentMethodId: bcaId,
      toPaymentMethodId: mandiriId,
      amount: 800000,
      moveRealBalance: true,
    );

    // 1) Verifikasi Dashboard total saving sesuai filter Desember 2026
    final dashDes = await repo.getDashboardSummary(
      DashboardFilter(
        timeMode: DashboardTimeFilterMode.monthYear,
        startDate: DateTime(2026, 12, 1),
        endDate: DateTime(2026, 12, 31),
        selectedYear: 2026,
        selectedMonth: 12,
      ),
    );
    expect(dashDes.periodSavingDeposited, 2000000);
    expect(dashDes.periodSavingOut, 200000);
    expect(dashDes.periodNetSaving, 1800000);

    // 2) Verifikasi Tabel Realtime Savings Information per Payment Method
    final tableRows = await repo.getRealtimeSavingsByPaymentMethod();
    final bcaRow = tableRows.firstWhere((r) => r.paymentMethod.id == bcaId);
    final mandiriRow =
        tableRows.firstWhere((r) => r.paymentMethod.id == mandiriId);

    // BCA: Total Savings = 2jt - 800rb (transfer out) = 1.2jt, Withdraw = 200rb, Sisa = 1jt
    expect(bcaRow.totalSavings, 1200000);
    expect(bcaRow.totalWithdraw, 200000);
    expect(bcaRow.remainingSavings, 1000000);
    // Mandiri: Total Savings = 800rb (transfer in), Withdraw = 0, Sisa = 800rb
    expect(mandiriRow.totalSavings, 800000);
    expect(mandiriRow.totalWithdraw, 0);
    expect(mandiriRow.remainingSavings, 800000);

    // 3) Verifikasi Rekening Koran Bulanan BCA Desember 2026
    final bcaStmt = await repo.getMonthlyBankStatement(
      year: 2026,
      month: 12,
      paymentMethodId: bcaId,
    );
    expect(bcaStmt.openingBalance, 7000000); // Saldo sebelumnya dari akhir Nov!
    expect(bcaStmt.totalCredit, 0);
    expect(bcaStmt.totalDebit, 1000000); // 200rb WD keluar + 800rb transfer keluar ke Mandiri
    expect(bcaStmt.closingBalance, 6000000); // 7jt - 1jt
    expect(bcaStmt.lines.length, 2);
    expect(bcaStmt.lines[0].debit, 200000);
    expect(bcaStmt.lines[0].runningBalance, 6800000);
    expect(bcaStmt.lines[1].debit, 800000);
    expect(bcaStmt.lines[1].runningBalance, 6000000);

    // Mandiri Desember 2026: Saldo sebelumnya 1jt, kredit masuk 800rb -> sisa 1.8jt
    final mandiriStmt = await repo.getMonthlyBankStatement(
      year: 2026,
      month: 12,
      paymentMethodId: mandiriId,
    );
    expect(mandiriStmt.openingBalance, 1000000);
    expect(mandiriStmt.totalCredit, 800000);
    expect(mandiriStmt.totalDebit, 0);
    expect(mandiriStmt.closingBalance, 1800000);

    // 4) Verifikasi Export PDF & Excel Rekening Koran valid
    final export = ExportService(repo);
    final stmtPdf = await export.buildBankStatementPdfBytes(
      year: 2026,
      month: 12,
      paymentMethodId: bcaId,
    );
    expect(String.fromCharCodes(stmtPdf.take(4)), '%PDF');

    final stmtXlsx = await export.buildBankStatementExcelBytes(
      year: 2026,
      month: 12,
      paymentMethodId: bcaId,
    );
    expect(String.fromCharCodes(stmtXlsx.take(2)), 'PK');

    // 5) Verifikasi helper Terbilang Rupiah Bahasa Indonesia
    expect(Formatters.terbilangRupiah(0), 'Nol Rupiah');
    expect(Formatters.terbilangRupiah(1000), 'Seribu Rupiah');
    expect(Formatters.terbilangRupiah(11500), 'Sebelas Ribu Lima Ratus Rupiah');
    expect(Formatters.terbilangRupiah(7500000), 'Tujuh Juta Lima Ratus Ribu Rupiah');
    expect(Formatters.terbilangRupiah(-250000), 'Minus Dua Ratus Lima Puluh Ribu Rupiah');
  });

  test('Validasi ketat pengeluaran tidak boleh melebihi saldo real maupun saldo bebas (anti minus)', () async {
    final bcaId = await repo.createPaymentMethod(
      name: 'BCA',
      initialBalance: 1000000,
      initialBalanceDate: DateTime(2026, 12, 1),
    );
    final needsCat =
        (await repo.getCategories(type: 'expense', expenseSubType: 'needs'))
            .first;

    // 1. Pengeluaran melebihi saldo real (1.5jt > 1jt) HARUS ditolak & saldo tidak berubah!
    await expectLater(
      repo.addTransaction(
        type: 'expense',
        date: DateTime(2026, 12, 10),
        description: 'Beli HP melebihi saldo',
        categoryId: needsCat.id,
        amount: 1500000,
        paymentMethodId: bcaId,
      ),
      throwsA(
        isA<FinanceValidationException>().having(
          (e) => e.message,
          'message',
          contains('tidak mencukupi'),
        ),
      ),
    );
    var bca = (await repo.getPaymentMethodBalances())
        .firstWhere((b) => b.paymentMethod.id == bcaId);
    expect(bca.realBalance, 1000000);

    // 2. Alokasikan 600rb ke Saving -> saldo bebas tinggal 400rb, saldo real 1jt
    final goalId = await repo.createSavingGoal(
      name: 'Dana Darurat',
      targetAmount: 5000000,
    );
    await repo.addSavingEntry(
      date: DateTime(2026, 12, 11),
      description: 'Sisihkan saving',
      savingGoalId: goalId,
      amount: 600000,
      paymentMethodId: bcaId,
    );

    // Pengeluaran biasa 500rb (> saldo bebas 400rb) tanpa "Pakai Saldo Saving" HARUS ditolak!
    await expectLater(
      repo.addTransaction(
        type: 'expense',
        date: DateTime(2026, 12, 12),
        description: 'Belanja melebihi saldo bebas',
        categoryId: needsCat.id,
        amount: 500000,
        paymentMethodId: bcaId,
      ),
      throwsA(
        isA<FinanceValidationException>().having(
          (e) => e.message,
          'message',
          contains('Saldo bebas'),
        ),
      ),
    );

    // Pengeluaran biasa 300rb (<= saldo bebas 400rb) HARUS berhasil -> sisa bebas 100rb, real 700rb
    final txId = await repo.addTransaction(
      type: 'expense',
      date: DateTime(2026, 12, 12),
      description: 'Makan & belanja',
      categoryId: needsCat.id,
      amount: 300000,
      paymentMethodId: bcaId,
    );
    bca = (await repo.getPaymentMethodBalances())
        .firstWhere((b) => b.paymentMethod.id == bcaId);
    expect(bca.realBalance, 700000);
    expect(bca.freeBalance, 100000);

    // 3. Edit pengeluaran 300rb -> 400rb (pas saldo bebas awal 400rb) HARUS berhasil!
    await repo.updateTransaction(
      id: txId,
      type: 'expense',
      date: DateTime(2026, 12, 12),
      description: 'Makan & belanja (revisi)',
      categoryId: needsCat.id,
      amount: 400000,
      paymentMethodId: bcaId,
    );
    // Edit ke 450rb (> 400rb) HARUS ditolak!
    await expectLater(
      repo.updateTransaction(
        id: txId,
        type: 'expense',
        date: DateTime(2026, 12, 12),
        description: 'Makan & belanja (over)',
        categoryId: needsCat.id,
        amount: 450000,
        paymentMethodId: bcaId,
      ),
      throwsA(isA<FinanceValidationException>()),
    );

    // 4. Batch Scan Struk Pecah Item melebihi sisa saldo bebas (0) -> ditolak atomik, 0 item tersimpan!
    await expectLater(
      repo.addExpenseBatch(
        date: DateTime(2026, 12, 13),
        paymentMethodId: bcaId,
        items: [
          (description: 'Item A', categoryId: needsCat.id, amount: 50000),
          (description: 'Item B', categoryId: needsCat.id, amount: 50000),
        ],
      ),
      throwsA(isA<FinanceValidationException>()),
    );
    bca = (await repo.getPaymentMethodBalances())
        .firstWhere((b) => b.paymentMethod.id == bcaId);
    expect(bca.realBalance, 600000);
    expect(bca.freeBalance, 0);
  });

  test('addTransactionsBatch menyimpan multi pemasukan & pengeluaran atomik serta rollback penuh jika saldo kurang', () async {
    final walletId = await repo.createPaymentMethod(
      name: 'Dompet Utama',
      initialBalance: 1000000,
      initialBalanceDate: DateTime(2026, 12, 1),
    );
    final incomeCats = await repo.getCategories(type: 'income');
    final needsCats =
        await repo.getCategories(type: 'expense', expenseSubType: 'needs');
    final wantsCats =
        await repo.getCategories(type: 'expense', expenseSubType: 'wants');

    // 1. Batch valid: 2 pemasukan + 2 pengeluaran -> semua 4 tersimpan sekaligus
    final ids = await repo.addTransactionsBatch([
      BatchTransactionInput(
        type: 'income',
        date: DateTime(2026, 12, 2),
        description: 'Gaji Part 1',
        categoryId: incomeCats.first.id,
        amount: 500000,
        paymentMethodId: walletId,
      ),
      BatchTransactionInput(
        type: 'income',
        date: DateTime(2026, 12, 2),
        description: 'Bonus Proyek',
        categoryId: incomeCats.last.id,
        amount: 300000,
        paymentMethodId: walletId,
      ),
      BatchTransactionInput(
        type: 'expense',
        date: DateTime(2026, 12, 3),
        description: 'Belanja Dapur',
        categoryId: needsCats.first.id,
        amount: 400000,
        paymentMethodId: walletId,
      ),
      BatchTransactionInput(
        type: 'expense',
        date: DateTime(2026, 12, 3),
        description: 'Kopi & Snack',
        categoryId: wantsCats.first.id,
        amount: 100000,
        paymentMethodId: walletId,
      ),
    ]);
    expect(ids.length, 4);

    // Saldo: 1.000.000 + 500.000 + 300.000 - 400.000 - 100.000 = 1.300.000
    var wallet = (await repo.getPaymentMethodBalances())
        .firstWhere((b) => b.paymentMethod.id == walletId);
    expect(wallet.realBalance, 1300000);

    // 2. Batch pengeluaran akumulatif (800rb + 600rb = 1.4jt > 1.3jt) -> HARUS ditolak & 0 item tersimpan (rollback!)
    await expectLater(
      repo.addTransactionsBatch([
        BatchTransactionInput(
          type: 'expense',
          date: DateTime(2026, 12, 4),
          description: 'Belanja Besar A',
          categoryId: needsCats.first.id,
          amount: 800000,
          paymentMethodId: walletId,
        ),
        BatchTransactionInput(
          type: 'expense',
          date: DateTime(2026, 12, 4),
          description: 'Belanja Besar B',
          categoryId: wantsCats.first.id,
          amount: 600000,
          paymentMethodId: walletId,
        ),
      ]),
      throwsA(isA<FinanceValidationException>()),
    );

    final allTxs = await db.select(db.transactions).get();
    expect(allTxs.length, 4); // tetap 4, Belanja Besar A ikut di-rollback!
    wallet = (await repo.getPaymentMethodBalances())
        .firstWhere((b) => b.paymentMethod.id == walletId);
    expect(wallet.realBalance, 1300000);
  });

  test('Pindah Saldo antar dompet memindahkan saldo tanpa masuk Pengeluaran/Pemasukan & muncul di Rekening Koran', () async {
    final bcaId = await repo.createPaymentMethod(
      name: 'BCA',
      initialBalance: 1000000,
      initialBalanceDate: DateTime(2026, 12, 1),
    );
    final gopayId = await repo.createPaymentMethod(
      name: 'GoPay',
      initialBalance: 200000,
      initialBalanceDate: DateTime(2026, 12, 1),
    );

    // Anti-minus: pindah melebihi saldo bebas BCA -> ditolak!
    await expectLater(
      repo.addWalletTransfer(
        date: DateTime(2026, 12, 5),
        fromPaymentMethodId: bcaId,
        toPaymentMethodId: gopayId,
        amount: 1500000,
      ),
      throwsA(isA<FinanceValidationException>()),
    );

    // Pindah Rp 300.000 dari BCA -> GoPay
    final trId = await repo.addWalletTransfer(
      date: DateTime(2026, 12, 5),
      fromPaymentMethodId: bcaId,
      toPaymentMethodId: gopayId,
      amount: 300000,
      description: 'Top up GoPay',
    );

    var balances = await repo.getPaymentMethodBalances();
    expect(
      balances.firstWhere((b) => b.paymentMethod.id == bcaId).realBalance,
      700000,
    );
    expect(
      balances.firstWhere((b) => b.paymentMethod.id == gopayId).realBalance,
      500000,
    );

    // Dashboard: TIDAK masuk totalExpense maupun totalIncome!
    final summary = await repo.getDashboardSummary(
      DashboardFilter(
        timeMode: DashboardTimeFilterMode.monthYear,
        startDate: DateTime(2026, 12, 1),
        endDate: DateTime(2026, 12, 31),
        selectedYear: 2026,
        selectedMonth: 12,
      ),
    );
    expect(summary.totalExpense, 0);
    expect(summary.totalIncome, 0);
    expect(summary.netCashflow, 0);
    expect(
      summary.recentActivities.any(
        (a) =>
            a.activityType == ActivityType.walletTransfer &&
            a.description == 'Top up GoPay',
      ),
      isTrue,
    );

    // Rekening Koran: Debit di BCA, Kredit di GoPay
    final bcaStmt = await repo.getMonthlyBankStatement(
      year: 2026,
      month: 12,
      paymentMethodId: bcaId,
    );
    expect(bcaStmt.totalDebit, 300000);
    expect(bcaStmt.closingBalance, 700000);

    final gopayStmt = await repo.getMonthlyBankStatement(
      year: 2026,
      month: 12,
      paymentMethodId: gopayId,
    );
    expect(gopayStmt.totalCredit, 300000);
    expect(gopayStmt.closingBalance, 500000);

    // Edit & Hapus mengembalikan saldo secara akurat
    await repo.updateWalletTransfer(
      id: trId,
      date: DateTime(2026, 12, 5),
      fromPaymentMethodId: bcaId,
      toPaymentMethodId: gopayId,
      amount: 400000,
      description: 'Top up GoPay Revisi',
    );
    balances = await repo.getPaymentMethodBalances();
    expect(
      balances.firstWhere((b) => b.paymentMethod.id == bcaId).realBalance,
      600000,
    );
    expect(
      balances.firstWhere((b) => b.paymentMethod.id == gopayId).realBalance,
      600000,
    );

    await repo.deleteWalletTransfer(trId);
    balances = await repo.getPaymentMethodBalances();
    expect(
      balances.firstWhere((b) => b.paymentMethod.id == bcaId).realBalance,
      1000000,
    );
    expect(
      balances.firstWhere((b) => b.paymentMethod.id == gopayId).realBalance,
      200000,
    );
  });

  test('Memajukan Tanggal Acuan Saldo Awal dari Des 2026 ke 1 Jan 2027 otomatis carry-over saldo (tidak jadi 0) & menjaga Rekening Koran Des 2026 + Jan 2027', () async {
    final bcaId = await repo.createPaymentMethod(
      name: 'BCA',
      initialBalance: 0,
      initialBalanceDate: DateTime(2026, 12, 15),
    );
    final danaId = await repo.createPaymentMethod(
      name: 'DANA',
      initialBalance: 500000,
      initialBalanceDate: DateTime(2026, 12, 15),
    );

    final incomeCat = (await repo.getCategories(type: 'income')).first;
    final needsCat =
        (await repo.getCategories(type: 'expense', expenseSubType: 'needs'))
            .first;

    // Input transaksi di Desember 2026
    await repo.addTransaction(
      type: 'income',
      date: DateTime(2026, 12, 20),
      description: 'Gaji Des',
      categoryId: incomeCat.id,
      amount: 5000000,
      paymentMethodId: bcaId,
    );
    await repo.addTransaction(
      type: 'expense',
      date: DateTime(2026, 12, 25),
      description: 'Belanja Des',
      categoryId: needsCat.id,
      amount: 1200000,
      paymentMethodId: bcaId,
    );
    await repo.addWalletTransfer(
      date: DateTime(2026, 12, 28),
      fromPaymentMethodId: bcaId,
      toPaymentMethodId: danaId,
      amount: 300000,
      description: 'Top up DANA',
    );
    // Alokasi saving 1jt di BCA pada Desember 2026
    final goalId = await repo.createSavingGoal(
      name: 'Dana Darurat',
      targetAmount: 10000000,
    );
    await repo.addSavingEntry(
      date: DateTime(2026, 12, 29),
      description: 'Nabung Des',
      savingGoalId: goalId,
      amount: 1000000,
      paymentMethodId: bcaId,
    );
    // Transaksi di Januari 2027 (setelah tanggal baru)
    await repo.addTransaction(
      type: 'expense',
      date: DateTime(2027, 1, 2),
      description: 'Kopi Jan',
      categoryId: needsCat.id,
      amount: 50000,
      paymentMethodId: bcaId,
    );

    // Sebelum ubah tanggal:
    // BCA = 0 + 5.000.000 - 1.200.000 - 300.000 - 50.000 = 3.450.000 (saving 1.000.000, bebas 2.450.000)
    // DANA = 500.000 + 300.000 = 800.000
    var balances = await repo.getPaymentMethodBalances();
    var bcaBefore = balances.firstWhere((b) => b.paymentMethod.id == bcaId);
    var danaBefore = balances.firstWhere((b) => b.paymentMethod.id == danaId);
    expect(bcaBefore.realBalance, 3450000);
    expect(bcaBefore.totalSavingAllocated, 1000000);
    expect(bcaBefore.freeBalance, 2450000);
    expect(danaBefore.realBalance, 800000);

    // Cek proyeksi UI saat user pilih 1 Jan 2027
    final projBca = await repo.getWalletDateProjection(
      paymentMethodId: bcaId,
      candidateInitialDate: DateTime(2027, 1, 1),
    );
    expect(projBca, isNotNull);
    expect(projBca!.isAdvancingDate, isTrue);
    expect(projBca.carriedDelta, 3500000); // 5jt - 1.2jt - 300rb
    expect(projBca.carriedOpeningBalance, 3500000);
    expect(projBca.netOnOrAfterCandidate, -50000);
    expect(projBca.totalSavingAllocated, 1000000);
    expect(projBca.beforeCandidateCount, 3);
    expect(projBca.earliestMovementDateIso, '2026-12-20');

    // User mengubah Tanggal Acuan Saldo Awal BCA & DANA ke 1 Januari 2027 tanpa ubah nominal Saldo Awal
    await repo.updatePaymentMethod(
      id: bcaId,
      name: 'BCA',
      initialBalance: 0,
      initialBalanceDate: DateTime(2027, 1, 1),
      iconName: 'bank',
      colorHex: 0xFF0F766E,
    );
    await repo.updatePaymentMethod(
      id: danaId,
      name: 'DANA',
      initialBalance: 500000,
      initialBalanceDate: DateTime(2027, 1, 1),
      iconName: 'ewallet',
      colorHex: 0xFF0EA5E9,
    );

    // Verifikasi: Saldo TIDAK anjlok jadi 0, tetap persis sama!
    balances = await repo.getPaymentMethodBalances();
    final bcaAfter = balances.firstWhere((b) => b.paymentMethod.id == bcaId);
    final danaAfter = balances.firstWhere((b) => b.paymentMethod.id == danaId);
    expect(bcaAfter.paymentMethod.initialBalanceDate, '2027-01-01');
    expect(bcaAfter.paymentMethod.initialBalance, 3500000);
    expect(bcaAfter.realBalance, 3450000);
    expect(bcaAfter.totalSavingAllocated, 1000000);
    expect(bcaAfter.freeBalance, 2450000);

    expect(danaAfter.paymentMethod.initialBalanceDate, '2027-01-01');
    expect(danaAfter.paymentMethod.initialBalance, 800000);
    expect(danaAfter.realBalance, 800000);

    // Verifikasi Rekening Koran Januari 2027: Saldo Sebelumnya 3.500.000, Debit 50.000, Sisa 3.450.000
    final janStmt = await repo.getMonthlyBankStatement(
      year: 2027,
      month: 1,
      paymentMethodId: bcaId,
    );
    expect(janStmt.openingBalance, 3500000);
    expect(janStmt.totalDebit, 50000);
    expect(janStmt.closingBalance, 3450000);

    // Verifikasi Rekening Koran Desember 2026: histori tetap utuh & TIDAK kosong/Rp 0!
    final decStmt = await repo.getMonthlyBankStatement(
      year: 2026,
      month: 12,
      paymentMethodId: bcaId,
    );
    expect(decStmt.openingBalance, 0);
    expect(decStmt.totalCredit, 5000000);
    expect(decStmt.totalDebit, 1500000); // 1.2jt + 300rb transfer
    expect(decStmt.closingBalance, 3500000);
    expect(decStmt.lines.length, 3);

    // Verifikasi jika user sebelumnya terlanjur reset manual ke 0 pada 1 Jan 2027 lalu memundurkan tanggal ke 15 Des 2026:
    await repo.updatePaymentMethod(
      id: bcaId,
      name: 'BCA',
      initialBalance: 0,
      initialBalanceDate: DateTime(2027, 1, 1),
      iconName: 'bank',
      colorHex: 0xFF0F766E,
      carryOverBalanceOnDateAdvance: false,
    );
    await repo.updatePaymentMethod(
      id: bcaId,
      name: 'BCA',
      initialBalance: 0,
      initialBalanceDate: DateTime(2026, 12, 15),
      iconName: 'bank',
      colorHex: 0xFF0F766E,
    );
    balances = await repo.getPaymentMethodBalances();
    expect(
      balances.firstWhere((b) => b.paymentMethod.id == bcaId).realBalance,
      3450000,
    );
  });
}
