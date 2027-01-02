import '../database/app_database.dart';

enum DashboardTimeFilterMode { dateRange, monthYear, yearOnly }

enum ActivityType {
  income,
  expense,
  saving,
  savingWithdraw,
  savingTransfer,
  walletTransfer,
}

class DashboardFilter {
  const DashboardFilter({
    required this.timeMode,
    required this.startDate,
    required this.endDate,
    required this.selectedYear,
    required this.selectedMonth,
    this.selectedIncomeCategoryIds = const {},
    this.selectedExpenseCategoryIds = const {},
    this.expenseSubTypeFilter,
    this.searchQuery = '',
  });

  factory DashboardFilter.initial() {
    final now = DateTime.now();
    final start = DateTime(now.year, now.month, 1);
    final end = DateTime(now.year, now.month + 1, 0);
    return DashboardFilter(
      timeMode: DashboardTimeFilterMode.monthYear,
      startDate: start,
      endDate: end,
      selectedYear: now.year,
      selectedMonth: now.month,
    );
  }

  final DashboardTimeFilterMode timeMode;
  final DateTime startDate;
  final DateTime endDate;
  final int selectedYear;
  final int selectedMonth;
  final Set<int> selectedIncomeCategoryIds;
  final Set<int> selectedExpenseCategoryIds;
  /// null = semua, 'needs', atau 'wants'
  final String? expenseSubTypeFilter;
  final String searchQuery;

  DateTime get effectiveStartDate {
    switch (timeMode) {
      case DashboardTimeFilterMode.dateRange:
        return DateTime(startDate.year, startDate.month, startDate.day);
      case DashboardTimeFilterMode.monthYear:
        return DateTime(selectedYear, selectedMonth, 1);
      case DashboardTimeFilterMode.yearOnly:
        return DateTime(selectedYear, 1, 1);
    }
  }

  DateTime get effectiveEndDate {
    switch (timeMode) {
      case DashboardTimeFilterMode.dateRange:
        return DateTime(endDate.year, endDate.month, endDate.day);
      case DashboardTimeFilterMode.monthYear:
        return DateTime(selectedYear, selectedMonth + 1, 0);
      case DashboardTimeFilterMode.yearOnly:
        return DateTime(selectedYear, 12, 31);
    }
  }

  bool get hasCategoryOrSearchFilter =>
      selectedIncomeCategoryIds.isNotEmpty ||
      selectedExpenseCategoryIds.isNotEmpty ||
      expenseSubTypeFilter != null ||
      searchQuery.trim().isNotEmpty;

  DashboardFilter copyWith({
    DashboardTimeFilterMode? timeMode,
    DateTime? startDate,
    DateTime? endDate,
    int? selectedYear,
    int? selectedMonth,
    Set<int>? selectedIncomeCategoryIds,
    Set<int>? selectedExpenseCategoryIds,
    String? Function()? expenseSubTypeFilter,
    String? searchQuery,
  }) {
    return DashboardFilter(
      timeMode: timeMode ?? this.timeMode,
      startDate: startDate ?? this.startDate,
      endDate: endDate ?? this.endDate,
      selectedYear: selectedYear ?? this.selectedYear,
      selectedMonth: selectedMonth ?? this.selectedMonth,
      selectedIncomeCategoryIds:
          selectedIncomeCategoryIds ?? this.selectedIncomeCategoryIds,
      selectedExpenseCategoryIds:
          selectedExpenseCategoryIds ?? this.selectedExpenseCategoryIds,
      expenseSubTypeFilter: expenseSubTypeFilter != null
          ? expenseSubTypeFilter()
          : this.expenseSubTypeFilter,
      searchQuery: searchQuery ?? this.searchQuery,
    );
  }
}

class SavingGoalAllocationInMethod {
  const SavingGoalAllocationInMethod({
    required this.goal,
    required this.amount,
  });

  final SavingGoal goal;
  final int amount;
}

class PaymentMethodBalanceSummary {
  const PaymentMethodBalanceSummary({
    required this.paymentMethod,
    required this.realBalance,
    required this.totalSavingAllocated,
    required this.freeBalance,
    required this.savingBreakdowns,
  });

  final PaymentMethod paymentMethod;
  /// Saldo fisik / riil saat ini (TIDAK dipotong setoran saving, HANYA dipotong expense)
  final int realBalance;
  /// Total alokasi dana saving yang tersimpan di payment method ini
  final int totalSavingAllocated;
  /// Saldo bebas (realBalance - totalSavingAllocated)
  final int freeBalance;
  /// Rincian target saving apa saja yang ada di payment method ini
  final List<SavingGoalAllocationInMethod> savingBreakdowns;
}

/// Proyeksi saldo dompet saat pengguna mengubah Tanggal Acuan Saldo Awal
/// (mis. berganti bulan/tahun dari Desember 2026 ke 1 Januari 2027).
class WalletDateProjection {
  const WalletDateProjection({
    required this.oldInitialBalance,
    required this.oldInitialBalanceDate,
    required this.candidateDateIso,
    required this.carriedOpeningBalance,
    required this.carriedDelta,
    required this.netOnOrAfterCandidate,
    required this.currentRealBalance,
    required this.totalSavingAllocated,
    required this.beforeCandidateCount,
    required this.beforeCandidateNet,
    this.earliestMovementDateIso,
  });

  final int oldInitialBalance;
  final String oldInitialBalanceDate;
  final String candidateDateIso;
  /// Saldo awal yang disarankan pada [candidateDateIso] agar saldo berjalan tidak hilang/jadi 0.
  final int carriedOpeningBalance;
  /// Selisih bersih mutasi pada rentang [oldInitialBalanceDate, candidateDateIso) saat tanggal dimajukan.
  final int carriedDelta;
  /// Total bersih mutasi pada/setelah [candidateDateIso] (date >= candidateDateIso).
  final int netOnOrAfterCandidate;
  /// Saldo berjalan dompet saat ini sebelum perubahan disimpan.
  final int currentRealBalance;
  /// Total alokasi tabungan aktif pada dompet ini.
  final int totalSavingAllocated;
  /// Jumlah mutasi yang berada sebelum [candidateDateIso] (date < candidateDateIso).
  final int beforeCandidateCount;
  /// Selisih bersih seluruh mutasi sebelum [candidateDateIso].
  final int beforeCandidateNet;
  /// Tanggal ISO mutasi paling awal pada dompet ini (untuk pemulihan cepat tanggal acuan).
  final String? earliestMovementDateIso;

  bool get isAdvancingDate =>
      candidateDateIso.compareTo(oldInitialBalanceDate) > 0;
}

class SavingMethodSplit {
  const SavingMethodSplit({
    required this.paymentMethod,
    required this.amount,
  });

  final PaymentMethod paymentMethod;
  final int amount;
}

class SavingGoalSummary {
  const SavingGoalSummary({
    required this.goal,
    required this.totalDeposited,
    required this.totalWithdrawn,
    required this.totalUsed,
    required this.currentSaved,
    required this.remainingTarget,
    required this.progress,
    required this.methodSplits,
  });

  final SavingGoal goal;
  final int totalDeposited;
  final int totalWithdrawn;
  final int totalUsed;
  final int currentSaved;
  final int remainingTarget;
  final double progress;
  /// Breakdown penyimpanan target ini di berbagai payment method (split A, B, dst)
  final List<SavingMethodSplit> methodSplits;

  bool get isCompleted => currentSaved >= goal.targetAmount && goal.targetAmount > 0;
}

class SavingWithdrawSplitInput {
  const SavingWithdrawSplitInput({
    required this.paymentMethodId,
    required this.amount,
  });

  final int paymentMethodId;
  final int amount;
}

class TransactionViewItem {
  const TransactionViewItem({
    required this.transaction,
    required this.category,
    required this.paymentMethod,
    this.savingGoal,
  });

  final Transaction transaction;
  final Category category;
  final PaymentMethod paymentMethod;
  final SavingGoal? savingGoal;
}

class SavingEntryViewItem {
  const SavingEntryViewItem({
    required this.entry,
    required this.goal,
    required this.paymentMethod,
    this.destinationPaymentMethod,
  });

  final SavingEntry entry;
  final SavingGoal goal;
  final PaymentMethod paymentMethod;
  /// Terisi jika withdraw memindahkan saldo saving ke payment method tujuan lain
  final PaymentMethod? destinationPaymentMethod;
}

/// View item untuk riwayat Pindah Saldo antar Dompet.
/// Jika [incomeCategory] terisi, pindah saldo ini juga tercatat sebagai Pemasukan.
class WalletTransferViewItem {
  const WalletTransferViewItem({
    required this.transfer,
    required this.fromMethod,
    required this.toMethod,
    this.incomeCategory,
  });

  final WalletTransfer transfer;
  final PaymentMethod fromMethod;
  final PaymentMethod toMethod;
  final Category? incomeCategory;

  bool get countsAsIncome => incomeCategory != null;
}

class ActivityFeedItem {
  const ActivityFeedItem({
    required this.id,
    required this.activityType,
    required this.date,
    required this.description,
    required this.categoryOrGoalName,
    required this.paymentMethodName,
    required this.amount,
    required this.colorHex,
    required this.iconName,
    required this.createdAt,
    this.expenseSubType,
    this.usedSavingGoalName,
    this.countsAsIncome = false,
    this.isNonIncomeCashIn = false,
  });

  final int id;
  final ActivityType activityType;
  final String date;
  final String description;
  final String categoryOrGoalName;
  final String paymentMethodName;
  final int amount;
  final int colorHex;
  final String iconName;
  final DateTime createdAt;
  final String? expenseSubType;
  final String? usedSavingGoalName;
  final bool countsAsIncome;
  final bool isNonIncomeCashIn;
}

class CategoryAmountTotal {
  const CategoryAmountTotal({
    required this.category,
    required this.amount,
    required this.percentage,
  });

  final Category category;
  final int amount;
  final double percentage;
}

class DashboardSummary {
  const DashboardSummary({
    required this.totalIncome,
    required this.totalExpense,
    required this.totalNeedsExpense,
    required this.totalWantsExpense,
    required this.totalSavingWithdrawExpense,
    required this.periodSavingDeposited,
    required this.periodSavingOut,
    required this.netCashflow,
    required this.expenseByCategoryDesc,
    required this.incomeByCategoryDesc,
    required this.recentActivities,
    this.plannedNeeds = 0,
    this.plannedWants = 0,
    this.plannedSavings = 0,
  });

  final int totalIncome;
  final int totalExpense;
  final int totalNeedsExpense;
  final int totalWantsExpense;
  final int totalSavingWithdrawExpense;
  /// Total setoran saving pada rentang filter dashboard
  final int periodSavingDeposited;
  /// Total withdraw saving + pemakaian saving via expenses pada rentang filter dashboard
  final int periodSavingOut;
  /// Total rencana alokasi Needs, Wants, & Savings (Sisa Plafon) dari budget periode filter
  final int plannedNeeds;
  final int plannedWants;
  final int plannedSavings;
  /// Net saving pada rentang filter (setoran - keluar/withdraw)
  int get periodNetSaving => periodSavingDeposited - periodSavingOut;
  final int netCashflow;
  /// Diurutkan dari pengeluaran terbesar hingga terkecil
  final List<CategoryAmountTotal> expenseByCategoryDesc;
  /// Diurutkan dari pendapatan terbesar hingga terkecil
  final List<CategoryAmountTotal> incomeByCategoryDesc;
  /// Maksimal default 10 aktivitas terbaru
  final List<ActivityFeedItem> recentActivities;
}

/// Baris tabel realtime "Savings Information" per Payment Method di Dashboard
class PaymentMethodSavingInfoRow {
  const PaymentMethodSavingInfoRow({
    required this.paymentMethod,
    required this.totalSavings,
    required this.totalWithdraw,
    required this.remainingSavings,
  });

  final PaymentMethod paymentMethod;
  /// Total dana saving yang dialokasikan/dipindahkan ke payment method ini
  final int totalSavings;
  /// Total dana saving yang di-withdraw atau dipakai via expenses di payment method ini
  final int totalWithdraw;
  /// Sisa saldo saving realtime di payment method ini (totalSavings - totalWithdraw)
  final int remainingSavings;
}

/// Satu baris mutasi pada Rekening Koran bulanan (ala bank/ATM)
class BankStatementLine {
  const BankStatementLine({
    required this.date,
    required this.description,
    required this.categoryOrType,
    required this.paymentMethodName,
    required this.debit,
    required this.credit,
    required this.runningBalance,
  });

  final String date;
  final String description;
  final String categoryOrType;
  final String paymentMethodName;
  /// Nominal keluar (0 jika kredit)
  final int debit;
  /// Nominal masuk (0 jika debit)
  final int credit;
  /// Sisa saldo setelah baris mutasi ini
  final int runningBalance;
}

/// Laporan Rekening Koran per bulan (per Payment Method atau Semua Rekening)
class BankStatementReport {
  const BankStatementReport({
    required this.year,
    required this.month,
    required this.paymentMethod,
    required this.openingBalance,
    required this.totalDebit,
    required this.totalCredit,
    required this.closingBalance,
    required this.currentSavingAllocated,
    required this.lines,
  });

  final int year;
  final int month;
  /// null = Gabungan Semua Rekening
  final PaymentMethod? paymentMethod;
  /// Saldo sebelumnya (awal bulan sebelum mutasi bulan ini)
  final int openingBalance;
  final int totalDebit;
  final int totalCredit;
  /// Sisa saldo akhir bulan (= openingBalance + totalCredit - totalDebit)
  final int closingBalance;
  /// Info alokasi saving realtime di rekening ini
  final int currentSavingAllocated;
  final List<BankStatementLine> lines;

  String get accountLabel =>
      paymentMethod != null ? paymentMethod!.name : 'Semua Dompet (Gabungan)';

  String localizedAccountLabel({required bool isEn}) => paymentMethod != null
      ? paymentMethod!.name
      : (isEn ? 'All Wallets (Combined)' : 'Semua Dompet (Gabungan)');
}

class BudgetCategoryProgress {
  const BudgetCategoryProgress({
    required this.category,
    required this.allocatedAmount,
    required this.spentAmount,
  });

  final Category category;
  final int allocatedAmount;
  final int spentAmount;

  int get remaining => allocatedAmount - spentAmount;
  double get ratio =>
      allocatedAmount > 0 ? (spentAmount / allocatedAmount) : (spentAmount > 0 ? 1.0 : 0.0);
  bool get isOverBudget => allocatedAmount > 0 && spentAmount > allocatedAmount;
}

class BudgetSavingGoalBreakdown {
  const BudgetSavingGoalBreakdown({
    required this.goal,
    required this.amount,
    required this.depositCount,
  });

  final SavingGoal goal;
  final int amount;
  final int depositCount;
}

class BudgetPeriodSummary {
  const BudgetPeriodSummary({
    required this.budgetId,
    required this.periodType,
    required this.year,
    required this.month,
    required this.incomeFilterMode,
    required this.selectedIncomeCategoryIds,
    required this.maxIncomeCeiling,
    required this.totalAllocated,
    required this.totalSpent,
    required this.needsAllocated,
    required this.needsSpent,
    required this.wantsAllocated,
    required this.wantsSpent,
    required this.categoryProgresses,
    this.savingPlannedAmount = 0,
    this.savingDeposited = 0,
    this.savingDepositCount = 0,
    this.savingGoalBreakdowns = const [],
  });

  final int? budgetId;
  final String periodType;
  final int year;
  final int? month;
  final String incomeFilterMode;
  final Set<int> selectedIncomeCategoryIds;
  /// Plafon maksimal diambil dari total penghasilan sesuai filter kategori income
  final int maxIncomeCeiling;
  /// Total alokasi niat gabungan (Kebutuhan + Keinginan + Alokasi Tabungan)
  final int totalAllocated;
  final int totalSpent;
  final int needsAllocated;
  final int needsSpent;
  final int wantsAllocated;
  final int wantsSpent;
  /// Rencana alokasi tabungan (planner/informasi murni) yang diatur user untuk periode ini
  final int savingPlannedAmount;
  /// Realisasi setoran tabungan aktual yang otomatis ditarik dari aktivitas Tabungan pada periode ini
  final int savingDeposited;
  final int savingDepositCount;
  final List<BudgetSavingGoalBreakdown> savingGoalBreakdowns;
  final List<BudgetCategoryProgress> categoryProgresses;

  /// Alokasi niat tabungan murni (sama konsepnya dengan Kebutuhan & Keinginan:
  /// tidak pernah otomatis diisi oleh realisasi setoran).
  int get savingAllocated => savingPlannedAmount;
  bool get hasSavingPlan => savingPlannedAmount > 0;
  bool get isSavingTargetMet =>
      savingPlannedAmount > 0 && savingDeposited >= savingPlannedAmount;
  int get savingRemainingToPlan => savingPlannedAmount > savingDeposited
      ? (savingPlannedAmount - savingDeposited)
      : 0;
  int get savingExceedsPlanAmount => savingDeposited > savingPlannedAmount &&
          savingPlannedAmount > 0
      ? (savingDeposited - savingPlannedAmount)
      : 0;

  /// Total alokasi khusus pengeluaran (Kebutuhan + Keinginan)
  int get expenseAllocated => needsAllocated + wantsAllocated;
  int get unallocatedIncome => maxIncomeCeiling - totalAllocated;
  bool get isOverIncomeCeiling => totalAllocated > maxIncomeCeiling && maxIncomeCeiling > 0;
  int get remainingBudget => expenseAllocated - totalSpent;
  int get totalOverBudgetAmount =>
      totalSpent > expenseAllocated ? (totalSpent - expenseAllocated) : 0;
  bool get isTotalOverBudget => expenseAllocated > 0 && totalSpent > expenseAllocated;
  List<BudgetCategoryProgress> get overBudgetCategories =>
      categoryProgresses.where((c) => c.isOverBudget).toList();
  int get totalCategoryOverAmount => overBudgetCategories.fold<int>(
      0, (sum, c) => sum + (c.spentAmount - c.allocatedAmount));
  List<BudgetCategoryProgress> get needsProgresses => categoryProgresses
      .where((c) => c.category.expenseSubType == 'needs')
      .toList();
  List<BudgetCategoryProgress> get wantsProgresses => categoryProgresses
      .where((c) => c.category.expenseSubType == 'wants')
      .toList();
}

/// Model input untuk penyimpanan banyak transaksi sekaligus (pemasukan dan/atau pengeluaran).
class BatchTransactionInput {
  const BatchTransactionInput({
    required this.type,
    required this.date,
    required this.description,
    required this.categoryId,
    required this.amount,
    required this.paymentMethodId,
    this.savingGoalId,
    this.countAsIncome = true,
  });

  final String type;
  final DateTime date;
  final String description;
  final int categoryId;
  final int amount;
  final int paymentMethodId;
  final int? savingGoalId;
  final bool countAsIncome;
}
