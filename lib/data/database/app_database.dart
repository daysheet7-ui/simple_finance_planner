import 'package:drift/drift.dart';

import '../../core/utils/formatters.dart';
import 'connection/connection.dart';

part 'app_database.g.dart';

class PaymentMethods extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get name => text().withLength(min: 1, max: 80)();
  IntColumn get initialBalance => integer().withDefault(const Constant(0))();
  /// Format ISO YYYY-MM-DD sebagai tanggal acuan saldo awal.
  TextColumn get initialBalanceDate => text()();
  TextColumn get iconName => text().withDefault(const Constant('wallet'))();
  IntColumn get colorHex => integer().withDefault(const Constant(0xFF0F766E))();
  /// Template desain kartu rekening (misal: blu_wave, bca_royal, mandiri_navy, custom)
  TextColumn get cardStyle => text().withDefault(const Constant('blu_wave'))();
  /// Jenis rekening/kartu (misal: Debit, E-Wallet, Tunai, Tabungan, Kredit)
  TextColumn get cardType => text().withDefault(const Constant('Debit'))();
  /// Path lokal gambar custom kartu (opsional, dipilih dari galeri HP)
  TextColumn get customImagePath => text().nullable()();
  /// Label teks kustom di pojok kiri atas kartu (misal: MANDIRI, BCA, OVO)
  TextColumn get cardTopLabel => text().nullable()();
  /// Label/logo kustom di pojok kanan bawah kartu (misal: VISA, MASTERCARD, DEBIT, OVO, DANA)
  TextColumn get cardBadgeLabel => text().nullable()();
  /// Nama desain kartu kustom pilihan user saat memakai gambar galeri
  TextColumn get customDesignName => text().nullable()();
  BoolColumn get isActive => boolean().withDefault(const Constant(true))();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
}

class Categories extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get name => text().withLength(min: 1, max: 80)();
  /// 'income' atau 'expense'
  TextColumn get type => text()();
  /// 'needs' atau 'wants' untuk type='expense', null untuk type='income'
  TextColumn get expenseSubType => text().nullable()();
  TextColumn get iconName => text().withDefault(const Constant('category'))();
  IntColumn get colorHex => integer().withDefault(const Constant(0xFF2563EB))();
  BoolColumn get isActive => boolean().withDefault(const Constant(true))();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
}

class SavingGoals extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get name => text().withLength(min: 1, max: 100)();
  IntColumn get targetAmount => integer()();
  TextColumn get notes => text().nullable()();
  IntColumn get colorHex => integer().withDefault(const Constant(0xFF7C3AED))();
  BoolColumn get isActive => boolean().withDefault(const Constant(true))();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
}

class Transactions extends Table {
  IntColumn get id => integer().autoIncrement()();
  /// 'income' atau 'expense'
  TextColumn get type => text()();
  /// Format ISO YYYY-MM-DD
  TextColumn get date => text()();
  TextColumn get description => text()();
  IntColumn get categoryId => integer().references(Categories, #id)();
  IntColumn get amount => integer()();
  IntColumn get paymentMethodId => integer().references(PaymentMethods, #id)();
  /// Opsional: diisi saat transaksi expense memakai saldo saving dari target tertentu
  IntColumn get savingGoalId =>
      integer().nullable().references(SavingGoals, #id)();
  /// Khusus transaksi type='income': true (default) = dihitung sebagai Penghasilan
  /// ke kotak Total Pemasukan, laporan Beranda, & plafon Anggaran.
  /// false = hanya menambah saldo dompet (uang penampungan/omzet sementara, refund, titipan).
  BoolColumn get countAsIncome =>
      boolean().withDefault(const Constant(true))();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
}

class SavingEntries extends Table {
  IntColumn get id => integer().autoIncrement()();
  /// Format ISO YYYY-MM-DD
  TextColumn get date => text()();
  TextColumn get description => text()();
  IntColumn get savingGoalId => integer().references(SavingGoals, #id)();
  IntColumn get amount => integer()();
  IntColumn get paymentMethodId => integer().references(PaymentMethods, #id)();
  /// 'deposit' (setor nabung) atau 'withdraw' (tarik dana saving)
  TextColumn get entryType =>
      text().withDefault(const Constant('deposit'))();
  /// Khusus withdraw: true = uang keluar (potong saldo real & masuk pengeluaran),
  /// false = kembalikan/pindahkan alokasi saving ke saldo bebas
  BoolColumn get deductsRealBalance =>
      boolean().withDefault(const Constant(true))();
  /// Opsional (khusus withdraw ke saldo bebas): jika diisi dan berbeda dari paymentMethodId,
  /// saldo real dipindahkan dari paymentMethodId ke destinationPaymentMethodId sebagai saldo bebas.
  IntColumn get destinationPaymentMethodId =>
      integer().nullable().references(PaymentMethods, #id)();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
}

/// Pindah saldo antar dompet (transfer internal):
/// Memotong saldo bebas dompet asal dan menambah saldo bebas dompet tujuan.
/// Jika [incomeCategoryId] null: hanya pindah saldo (tidak masuk Pemasukan/Pengeluaran).
/// Jika [incomeCategoryId] terisi: sekaligus dihitung sebagai Penghasilan / Pemasukan
/// pada kategori pemasukan terpilih tanpa menggandakan saldo dompet tujuan.
class WalletTransfers extends Table {
  IntColumn get id => integer().autoIncrement()();
  /// Format ISO YYYY-MM-DD
  TextColumn get date => text()();
  TextColumn get description => text()();
  IntColumn get fromPaymentMethodId =>
      integer().references(PaymentMethods, #id)();
  IntColumn get toPaymentMethodId =>
      integer().references(PaymentMethods, #id)();
  IntColumn get amount => integer()();
  /// Opsional: kategori pemasukan jika pindah saldo sekaligus dicatat sebagai Pemasukan.
  IntColumn get incomeCategoryId =>
      integer().nullable().references(Categories, #id)();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
}

class Budgets extends Table {
  IntColumn get id => integer().autoIncrement()();
  /// 'monthly' atau 'yearly'
  TextColumn get periodType => text()();
  IntColumn get year => integer()();
  /// 1..12 untuk monthly, null untuk yearly
  IntColumn get month => integer().nullable()();
  /// 'all' atau 'selected'
  TextColumn get incomeFilterMode =>
      text().withDefault(const Constant('all'))();
  /// Rencana alokasi tabungan (planner) pada periode ini (0 = belum direncanakan, ikuti realisasi)
  IntColumn get plannedSavingAmount =>
      integer().withDefault(const Constant(0))();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
}

class BudgetIncomeCategories extends Table {
  IntColumn get budgetId =>
      integer().references(Budgets, #id, onDelete: KeyAction.cascade)();
  IntColumn get categoryId => integer().references(Categories, #id)();

  @override
  Set<Column<Object>> get primaryKey => {budgetId, categoryId};
}

class BudgetAllocations extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get budgetId =>
      integer().references(Budgets, #id, onDelete: KeyAction.cascade)();
  IntColumn get categoryId => integer().references(Categories, #id)();
  IntColumn get allocatedAmount => integer().withDefault(const Constant(0))();

  @override
  List<Set<Column<Object>>> get uniqueKeys => [
        {budgetId, categoryId},
      ];
}

@DriftDatabase(
  tables: [
    PaymentMethods,
    Categories,
    SavingGoals,
    Transactions,
    SavingEntries,
    WalletTransfers,
    Budgets,
    BudgetIncomeCategories,
    BudgetAllocations,
  ],
)
class AppDatabase extends _$AppDatabase {
  AppDatabase() : super(openAppDatabaseConnection());

  AppDatabase.forTesting(super.e);

  /// Tingkatkan angka ini setiap ada perubahan skema, dan tambahkan migrasi
  /// NON-DESTRUKTIF di onUpgrade agar data lama user tidak pernah hilang saat update APK.
  @override
  int get schemaVersion => 10;

  @override
  MigrationStrategy get migration => MigrationStrategy(
        onCreate: (Migrator m) async {
          await m.createAll();
          await _seedInitialData();
        },
        onUpgrade: (Migrator m, int from, int to) async {
          if (from < 2) {
            await m.addColumn(savingEntries, savingEntries.entryType);
          }
          if (from < 3) {
            await m.addColumn(savingEntries, savingEntries.deductsRealBalance);
          }
          if (from < 4) {
            await m.addColumn(paymentMethods, paymentMethods.cardStyle);
            await m.addColumn(paymentMethods, paymentMethods.cardType);
            await m.addColumn(paymentMethods, paymentMethods.customImagePath);
          }
          if (from < 5) {
            await m.addColumn(
              savingEntries,
              savingEntries.destinationPaymentMethodId,
            );
          }
          if (from < 6) {
            await m.addColumn(paymentMethods, paymentMethods.cardTopLabel);
            await m.addColumn(paymentMethods, paymentMethods.cardBadgeLabel);
            await m.addColumn(paymentMethods, paymentMethods.customDesignName);
          }
          if (from < 7) {
            await m.createTable(walletTransfers);
          }
          if (from < 8) {
            await m.addColumn(walletTransfers, walletTransfers.incomeCategoryId);
          }
          if (from < 9) {
            await m.addColumn(transactions, transactions.countAsIncome);
          }
          if (from < 10) {
            await m.addColumn(budgets, budgets.plannedSavingAmount);
          }
          // DILARANG keras melakukan drop/delete tabel saat upgrade!
        },
        beforeOpen: (details) async {
          await customStatement('PRAGMA foreign_keys = ON');
          try {
            await customStatement('PRAGMA journal_mode = WAL');
            await customStatement('PRAGMA synchronous = NORMAL');
            await customStatement('PRAGMA temp_store = MEMORY');
            await customStatement('PRAGMA cache_size = -4000');
          } catch (_) {
            // Aman untuk environment SQLite WASM / in-memory yang tidak mendukung semua PRAGMA file
          }
          await _ensurePerformanceIndexes();
        },
      );

  /// Membuat indeks non-destruktif agar filter tanggal, saldo rekening,
  /// mutasi rekening koran, dan dashboard tetap instan meskipun ribuan transaksi.
  Future<void> _ensurePerformanceIndexes() async {
    const statements = [
      'CREATE INDEX IF NOT EXISTS idx_transactions_date ON transactions(date)',
      'CREATE INDEX IF NOT EXISTS idx_transactions_type_date ON transactions(type, date)',
      'CREATE INDEX IF NOT EXISTS idx_transactions_pm_date ON transactions(payment_method_id, date)',
      'CREATE INDEX IF NOT EXISTS idx_transactions_cat ON transactions(category_id)',
      'CREATE INDEX IF NOT EXISTS idx_transactions_goal ON transactions(saving_goal_id)',
      'CREATE INDEX IF NOT EXISTS idx_saving_entries_date ON saving_entries(date)',
      'CREATE INDEX IF NOT EXISTS idx_saving_entries_goal ON saving_entries(saving_goal_id)',
      'CREATE INDEX IF NOT EXISTS idx_saving_entries_pm ON saving_entries(payment_method_id)',
      'CREATE INDEX IF NOT EXISTS idx_wallet_transfers_date ON wallet_transfers(date)',
      'CREATE INDEX IF NOT EXISTS idx_wallet_transfers_from ON wallet_transfers(from_payment_method_id)',
      'CREATE INDEX IF NOT EXISTS idx_wallet_transfers_to ON wallet_transfers(to_payment_method_id)',
      'CREATE INDEX IF NOT EXISTS idx_wallet_transfers_inc_cat ON wallet_transfers(income_category_id)',
      'CREATE INDEX IF NOT EXISTS idx_budgets_period ON budgets(period_type, year, month)',
    ];
    for (final sql in statements) {
      await customStatement(sql);
    }
  }

  Future<void> _seedInitialData() async {
    final today = Formatters.isoDate(DateTime.now());

    // Default Payment Method awal
    await into(paymentMethods).insert(
      PaymentMethodsCompanion.insert(
        name: 'Dompet Tunai',
        initialBalance: const Value(0),
        initialBalanceDate: today,
        iconName: const Value('cash'),
        colorHex: const Value(0xFF10B981),
        cardStyle: const Value('cash_matte'),
        cardType: const Value('Tunai'),
      ),
    );

    // Default Kategori Income
    final defaultIncomes = [
      ('Gaji', 'work', 0xFF10B981),
      ('Bonus', 'gift', 0xFF0F766E),
      ('Freelance', 'business', 0xFF06B6D4),
      ('Investasi', 'trending', 0xFF2563EB),
      ('Lainnya', 'wallet', 0xFF64748B),
    ];
    for (final item in defaultIncomes) {
      await into(categories).insert(
        CategoriesCompanion.insert(
          name: item.$1,
          type: 'income',
          iconName: Value(item.$2),
          colorHex: Value(item.$3),
        ),
      );
    }

    // Default Kategori Expenses - Needs (5 kategori inti agar selaras batas Free maks. 5)
    final defaultNeeds = [
      ('Makan & Minum', 'food', 0xFF0D9488),
      ('Transportasi', 'transport', 0xFF0EA5E9),
      ('Kostan', 'home', 0xFF10B981),
      ('Kuota & Listrik', 'bolt', 0xFFF59E0B),
      ('Kesehatan', 'health', 0xFFEF4444),
    ];
    for (final item in defaultNeeds) {
      await into(categories).insert(
        CategoriesCompanion.insert(
          name: item.$1,
          type: 'expense',
          expenseSubType: const Value('needs'),
          iconName: Value(item.$2),
          colorHex: Value(item.$3),
        ),
      );
    }

    // Default Kategori Expenses - Wants
    final defaultWants = [
      ('Nongkrong & Kopi', 'coffee', 0xFFF59E0B),
      ('Hiburan & Nonton', 'movie', 0xFFEC4899),
      ('Belanja Pribadi', 'shopping', 0xFFD97706),
      ('Liburan & Travel', 'flight', 0xFF8B5CF6),
      ('Hobi & Game', 'game', 0xFFEF4444),
    ];
    for (final item in defaultWants) {
      await into(categories).insert(
        CategoriesCompanion.insert(
          name: item.$1,
          type: 'expense',
          expenseSubType: const Value('wants'),
          iconName: Value(item.$2),
          colorHex: Value(item.$3),
        ),
      );
    }
  }

  /// Membuat snapshot single-file SQLite yang konsisten (aman untuk WAL mode).
  Future<void> exportBackupTo(String destinationPath) async {
    await deleteFileIfExists(destinationPath);
    final escaped = destinationPath.replaceAll("'", "''");
    await customStatement("VACUUM INTO '$escaped'");
  }

  /// Menghapus seluruh data pengguna secara bersih lalu mengisi ulang data awal
  /// (digunakan oleh fitur Hapus Semua Data & Reset Aplikasi tanpa perlu uninstall APK).
  Future<void> resetAllDataToFresh() async {
    await transaction(() async {
      await delete(budgetAllocations).go();
      await delete(budgetIncomeCategories).go();
      await delete(budgets).go();
      await delete(savingEntries).go();
      await delete(walletTransfers).go();
      await delete(transactions).go();
      await delete(savingGoals).go();
      await delete(categories).go();
      await delete(paymentMethods).go();
      await _seedInitialData();
    });
  }

  /// Mengambil snapshot utuh seluruh 9 tabel SQLite (beserta ID asli) untuk fitur Undo Reset Data.
  Future<Map<String, dynamic>> exportAllTablesSnapshot() async {
    final pmRows = await select(paymentMethods).get();
    final catRows = await select(categories).get();
    final goalRows = await select(savingGoals).get();
    final txRows = await select(transactions).get();
    final savRows = await select(savingEntries).get();
    final trRows = await select(walletTransfers).get();
    final budRows = await select(budgets).get();
    final budIncRows = await select(budgetIncomeCategories).get();
    final budAllocRows = await select(budgetAllocations).get();

    return <String, dynamic>{
      'schema_version': schemaVersion,
      'payment_methods': pmRows.map((e) => e.toJson()).toList(),
      'categories': catRows.map((e) => e.toJson()).toList(),
      'saving_goals': goalRows.map((e) => e.toJson()).toList(),
      'transactions': txRows.map((e) => e.toJson()).toList(),
      'saving_entries': savRows.map((e) => e.toJson()).toList(),
      'wallet_transfers': trRows.map((e) => e.toJson()).toList(),
      'budgets': budRows.map((e) => e.toJson()).toList(),
      'budget_income_categories': budIncRows.map((e) => e.toJson()).toList(),
      'budget_allocations': budAllocRows.map((e) => e.toJson()).toList(),
    };
  }

  /// Memulihkan seluruh 9 tabel SQLite secara atomik beserta ID & relasi aslinya dari snapshot Undo.
  Future<void> restoreAllTablesSnapshot(Map<String, dynamic> snapshot) async {
    List<Map<String, dynamic>> readList(String key) {
      final raw = snapshot[key];
      if (raw is! List) return const [];
      return raw
          .whereType<Map>()
          .map((m) => Map<String, dynamic>.from(m))
          .toList();
    }

    final pmRows = readList('payment_methods')
        .map((j) => PaymentMethod.fromJson(j).toCompanion(false))
        .toList();
    final catRows = readList('categories')
        .map((j) => Category.fromJson(j).toCompanion(false))
        .toList();
    final goalRows = readList('saving_goals')
        .map((j) => SavingGoal.fromJson(j).toCompanion(false))
        .toList();
    final txRows = readList('transactions').map((j) {
      j.putIfAbsent('countAsIncome', () => true);
      return Transaction.fromJson(j).toCompanion(false);
    }).toList();
    final savRows = readList('saving_entries')
        .map((j) => SavingEntry.fromJson(j).toCompanion(false))
        .toList();
    final trRows = readList('wallet_transfers')
        .map((j) => WalletTransfer.fromJson(j).toCompanion(false))
        .toList();
    final budRows = readList('budgets').map((j) {
      j.putIfAbsent('plannedSavingAmount', () => 0);
      return Budget.fromJson(j).toCompanion(false);
    }).toList();
    final budIncRows = readList('budget_income_categories')
        .map((j) => BudgetIncomeCategory.fromJson(j).toCompanion(false))
        .toList();
    final budAllocRows = readList('budget_allocations')
        .map((j) => BudgetAllocation.fromJson(j).toCompanion(false))
        .toList();

    await transaction(() async {
      await delete(budgetAllocations).go();
      await delete(budgetIncomeCategories).go();
      await delete(budgets).go();
      await delete(savingEntries).go();
      await delete(walletTransfers).go();
      await delete(transactions).go();
      await delete(savingGoals).go();
      await delete(categories).go();
      await delete(paymentMethods).go();

      await batch((b) {
        if (pmRows.isNotEmpty) b.insertAll(paymentMethods, pmRows);
        if (catRows.isNotEmpty) b.insertAll(categories, catRows);
        if (goalRows.isNotEmpty) b.insertAll(savingGoals, goalRows);
        if (txRows.isNotEmpty) b.insertAll(transactions, txRows);
        if (savRows.isNotEmpty) b.insertAll(savingEntries, savRows);
        if (trRows.isNotEmpty) b.insertAll(walletTransfers, trRows);
        if (budRows.isNotEmpty) b.insertAll(budgets, budRows);
        if (budIncRows.isNotEmpty) {
          b.insertAll(budgetIncomeCategories, budIncRows);
        }
        if (budAllocRows.isNotEmpty) {
          b.insertAll(budgetAllocations, budAllocRows);
        }
      });
    });
  }
}
