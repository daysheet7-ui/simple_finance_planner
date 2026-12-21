/// Mode pemulihan database `.sqlite`:
/// - [replace]: menimpa seluruh database saat ini dengan file backup.
/// - [merge]: mempertahankan seluruh data saat ini lalu menambahkan/menggabungkan
///   dompet, kategori, transaksi, tabungan, pindah saldo, dan anggaran dari file `.sqlite`.
enum RestoreDatabaseMode {
  replace,
  merge,
}

class RestoreDatabaseResult {
  const RestoreDatabaseResult({
    required this.restored,
    required this.mode,
    this.addedWallets = 0,
    this.addedCategories = 0,
    this.addedSavingGoals = 0,
    this.addedTransactions = 0,
    this.addedSavingEntries = 0,
    this.addedWalletTransfers = 0,
    this.addedBudgets = 0,
  });

  static const cancelledReplace = RestoreDatabaseResult(
    restored: false,
    mode: RestoreDatabaseMode.replace,
  );

  static const cancelledMerge = RestoreDatabaseResult(
    restored: false,
    mode: RestoreDatabaseMode.merge,
  );

  final bool restored;
  final RestoreDatabaseMode mode;
  final int addedWallets;
  final int addedCategories;
  final int addedSavingGoals;
  final int addedTransactions;
  final int addedSavingEntries;
  final int addedWalletTransfers;
  final int addedBudgets;

  int get totalAddedRecords =>
      addedTransactions + addedSavingEntries + addedWalletTransfers;
}
