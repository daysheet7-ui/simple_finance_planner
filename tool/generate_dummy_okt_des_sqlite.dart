import 'dart:io';
import 'dart:math';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:simple_financial_planner/core/utils/formatters.dart';
import 'package:simple_financial_planner/data/database/app_database.dart';
import 'package:simple_financial_planner/data/repositories/finance_repository.dart';
import 'package:sqlite3/sqlite3.dart' as sql;

class _ItemTemplate {
  const _ItemTemplate(this.category, this.description, this.minRp, this.maxRp);

  final String category;
  final String description;
  final int minRp;
  final int maxRp;
}

/// Generator file SQLite dummy realistis untuk fimo by daysheet:
/// - Rentang 3 bulan: Oktober 2026, November 2026, Desember 2026
/// - Tiap bulan: TEPAT 100 Pemasukan + TEPAT 100 Pengeluaran + 25 Saving + 10 Pindah Saldo + Budget lengkap
/// - Deskripsi & nominal realistis sesuai masing-masing kategori (tidak asal tulis)
/// - Budget: Oktober AMAN, November OVER BUDGET (hanya 1 bulan!), Desember AMAN
void main() {
  test('Generate realistic Oct-Dec 2026 SQLite dummy database', () async {
    await initializeDateFormatting('id_ID', null);

    final docsOut = File('docs/fimo_dummy_realistis_okt_des_2026.sqlite');
    final releaseOut = File('release/fimo_dummy_realistis_okt_des_2026.sqlite');
    final workingFile = File('build/dummy_okt_des_work.sqlite');
    for (final f in [
      workingFile,
      File('${workingFile.path}-wal'),
      File('${workingFile.path}-shm'),
    ]) {
      if (await f.exists()) await f.delete();
    }
    await docsOut.parent.create(recursive: true);
    await releaseOut.parent.create(recursive: true);
    await workingFile.parent.create(recursive: true);

    final db = AppDatabase.forTesting(NativeDatabase(workingFile));
    final repo = FinanceRepository(db);
    final rng = Random(20261221);

    int roundTo(int value, int step) {
      if (value <= 0) return step;
      return ((value + (step ~/ 2)) ~/ step) * step;
    }

    int pickAmount(int minRp, int maxRp, {int step = 5000}) {
      if (maxRp <= minRp) return minRp;
      final raw = minRp + rng.nextInt(maxRp - minRp + 1);
      return roundTo(raw, step).clamp(minRp, maxRp);
    }

    // Pool deskripsi REALISTIS per kategori Pemasukan (5 kategori)
    const incomeTemplates = <_ItemTemplate>[
      // Gaji
      _ItemTemplate('Gaji', 'Gaji Pokok Bulanan Perusahaan', 4200000, 5200000),
      _ItemTemplate('Gaji', 'Tunjangan Makan & Transportasi Kerja', 450000, 750000),
      _ItemTemplate('Gaji', 'Tunjangan Kinerja Bulanan', 650000, 1100000),
      _ItemTemplate('Gaji', 'Upah Lembur Proyek Akhir Pekan', 250000, 550000),
      _ItemTemplate('Gaji', 'Insentif Kehadiran & Kedisiplinan', 200000, 400000),
      _ItemTemplate('Gaji', 'Uang Dinas Luar Kota & Operasional', 350000, 700000),
      _ItemTemplate('Gaji', 'Tunjangan Komunikasi & Internet Kerja', 150000, 300000),
      _ItemTemplate('Gaji', 'Tunjangan Jabatan & Koordinator Tim', 500000, 850000),
      // Bonus
      _ItemTemplate('Bonus', 'Bonus Pencapaian Target KPI Tim', 400000, 900000),
      _ItemTemplate('Bonus', 'Komisi Penjualan Paket Layanan', 250000, 650000),
      _ItemTemplate('Bonus', 'Bonus Referral Klien Baru', 200000, 500000),
      _ItemTemplate('Bonus', 'Insentif Closing Proyek Cepat', 300000, 750000),
      _ItemTemplate('Bonus', 'Cashback Transaksi Kartu Debit & QRIS', 35000, 120000),
      _ItemTemplate('Bonus', 'Bonus Evaluasi Kualitas Produk', 250000, 600000),
      _ItemTemplate('Bonus', 'Reward Poin Loyalty Bank', 50000, 180000),
      // Freelance
      _ItemTemplate('Freelance', 'Proyek Desain UI/UX Aplikasi Mobile', 450000, 1250000),
      _ItemTemplate('Freelance', 'Jasa Pembuatan Landing Page UMKM', 350000, 950000),
      _ItemTemplate('Freelance', 'Revisi Tampilan & Optimasi Website Klien', 200000, 550000),
      _ItemTemplate('Freelance', 'Konsultasi Struktur Database & API', 300000, 800000),
      _ItemTemplate('Freelance', 'Jasa Pembuatan Template Laporan Excel', 120000, 350000),
      _ItemTemplate('Freelance', 'Maintenance Bulanan Sistem Web Klien', 300000, 650000),
      _ItemTemplate('Freelance', 'Desain Banner & Konten Promosi Digital', 150000, 400000),
      _ItemTemplate('Freelance', 'Jasa Editing Video Reels & Promosi', 180000, 480000),
      _ItemTemplate('Freelance', 'Audit Performa & Keamanan Web Klien', 350000, 850000),
      _ItemTemplate('Freelance', 'Integrasi Payment Gateway Toko Online', 400000, 950000),
      // Investasi
      _ItemTemplate('Investasi', 'Dividen Reksadana Pasar Uang', 85000, 260000),
      _ItemTemplate('Investasi', 'Kupon Bulanan Obligasi Ritel ORI', 150000, 420000),
      _ItemTemplate('Investasi', 'Imbal Hasil Deposito Digital Berjangka', 120000, 350000),
      _ItemTemplate('Investasi', 'Profit Penjualan Saham Bluechip', 200000, 650000),
      _ItemTemplate('Investasi', 'Bunga Tabungan Berjangka Bulanan', 65000, 190000),
      _ItemTemplate('Investasi', 'Dividen Reksadana Pendapatan Tetap', 110000, 310000),
      _ItemTemplate('Investasi', 'Kupon SBN Ritel SBR Bulanan', 140000, 380000),
      _ItemTemplate('Investasi', 'Imbal Hasil Emas Digital Terjual', 180000, 520000),
      // Lainnya
      _ItemTemplate('Lainnya', 'Penjualan Aksesoris Gadget Bekas Layak Pakai', 120000, 380000),
      _ItemTemplate('Lainnya', 'Pengembalian Uang Talangan Makan Tim', 75000, 240000),
      _ItemTemplate('Lainnya', 'Royalti Penjualan Template Digital', 90000, 280000),
      _ItemTemplate('Lainnya', 'Reimbursement Biaya Transport Meeting', 85000, 250000),
      _ItemTemplate('Lainnya', 'Hasil Jual Buku Koleksi Preloved', 60000, 175000),
      _ItemTemplate('Lainnya', 'Refund Pembatalan Pesanan Marketplace', 80000, 260000),
      _ItemTemplate('Lainnya', 'Cashback Promo Top Up E-Wallet', 25000, 95000),
    ];

    // Pool deskripsi REALISTIS per kategori Pengeluaran (5 Needs + 5 Wants = 10 kategori)
    const expenseByCategory = <String, List<_ItemTemplate>>{
      // NEEDS
      'Makan & Minum': [
        _ItemTemplate('Makan & Minum', 'Sarapan Nasi Uduk & Teh Hangat', 18000, 32000),
        _ItemTemplate('Makan & Minum', 'Makan Siang Warteg & Es Teh', 24000, 42000),
        _ItemTemplate('Makan & Minum', 'Belanja Sayur, Ayam & Lauk Mingguan', 95000, 185000),
        _ItemTemplate('Makan & Minum', 'Isi Ulang Galon Air Mineral', 20000, 26000),
        _ItemTemplate('Makan & Minum', 'Makan Malam Nasi Ayam Bakar & Lalapan', 30000, 52000),
        _ItemTemplate('Makan & Minum', 'Beli Beras 5kg & Minyak Goreng 2L', 105000, 155000),
        _ItemTemplate('Makan & Minum', 'Buah Potong, Pisang & Susu UHT', 38000, 72000),
        _ItemTemplate('Makan & Minum', 'Makan Siang Nasi Padang Komplit', 32000, 54000),
        _ItemTemplate('Makan & Minum', 'Telur Ayam 1kg, Tempe & Bumbu Dapur', 45000, 82000),
        _ItemTemplate('Makan & Minum', 'Mie Ayam Bakso & Air Mineral', 24000, 38000),
        _ItemTemplate('Makan & Minum', 'Sate Ayam Lontong Makan Malam', 32000, 55000),
        _ItemTemplate('Makan & Minum', 'Belanja Stok Roti Tawar, Selai & Kopi Sachet', 48000, 85000),
      ],
      'Transportasi': [
        _ItemTemplate('Transportasi', 'Isi Bensin Pertamax Motor', 35000, 65000),
        _ItemTemplate('Transportasi', 'Parkir Harian Gedung Kantor', 10000, 22000),
        _ItemTemplate('Transportasi', 'Ojek Online Berangkat & Pulang Stasiun', 22000, 48000),
        _ItemTemplate('Transportasi', 'Top Up Saldo Kartu KRL & TransJakarta', 50000, 120000),
        _ItemTemplate('Transportasi', 'Ganti Oli & Servis Ringan Motor', 115000, 210000),
        _ItemTemplate('Transportasi', 'Cuci Steam Motor Bersih', 25000, 40000),
        _ItemTemplate('Transportasi', 'Tambal Ban & Isi Nitrogen Motor', 20000, 45000),
        _ItemTemplate('Transportasi', 'Taksi Online Pulang Lembur Malam', 45000, 95000),
      ],
      'Kostan': [
        _ItemTemplate('Kostan', 'Bayar Sewa Kamar Kos Bulanan', 1650000, 1850000),
        _ItemTemplate('Kostan', 'Iuran Kebersihan, Air & Keamanan Kos', 75000, 125000),
        _ItemTemplate('Kostan', 'Laundry Kiloan & Setrika Mingguan', 35000, 65000),
        _ItemTemplate('Kostan', 'Sabun Cuci Baju, Pewangi & Pembersih Lantai', 48000, 88000),
        _ItemTemplate('Kostan', 'Perlengkapan Mandi (Sabun, Sampo, Pasta Gigi)', 55000, 98000),
        _ItemTemplate('Kostan', 'Beli Lampu LED & Stop Kontak Kamar', 45000, 95000),
        _ItemTemplate('Kostan', 'Tisu Kering, Pengharum Ruangan & Kantong Sampah', 32000, 62000),
      ],
      'Kuota & Listrik': [
        _ItemTemplate('Kuota & Listrik', 'Beli Token Listrik PLN Prabayar', 150000, 250000),
        _ItemTemplate('Kuota & Listrik', 'Paket Data Internet Bulanan Utama', 95000, 165000),
        _ItemTemplate('Kuota & Listrik', 'Iuran WiFi Fiber Cepat Bulanan', 180000, 260000),
        _ItemTemplate('Kuota & Listrik', 'Isi Pulsa Reguler & Paket Telepon', 35000, 65000),
        _ItemTemplate('Kuota & Listrik', 'Tambahan Kuota Hotspot Meeting Klien', 30000, 60000),
        _ItemTemplate('Kuota & Listrik', 'Langganan Penyimpanan Cloud Kerja', 35000, 75000),
      ],
      'Kesehatan': [
        _ItemTemplate('Kesehatan', 'Beli Vitamin C, D3 & Zinc Harian', 65000, 135000),
        _ItemTemplate('Kesehatan', 'Obat Flu, Batuk & Parasetamol Apotek', 35000, 85000),
        _ItemTemplate('Kesehatan', 'Cek Kesehatan & Tes Laboratorium Ringan', 140000, 260000),
        _ItemTemplate('Kesehatan', 'Konsultasi Dokter Umum Klinik', 100000, 185000),
        _ItemTemplate('Kesehatan', 'Obat Tetes Mata & Perlengkapan P3K', 38000, 78000),
        _ItemTemplate('Kesehatan', 'Masker Medis, Hand Sanitizer & Tolak Angin', 32000, 68000),
        _ItemTemplate('Kesehatan', 'Pembersihan Karang Gigi Berkala', 160000, 280000),
      ],
      // WANTS
      'Nongkrong & Kopi': [
        _ItemTemplate('Nongkrong & Kopi', 'Kopi Susu Gula Aren Pagi', 22000, 38000),
        _ItemTemplate('Nongkrong & Kopi', 'Ngopi & Kerja Santai di Kafe', 48000, 92000),
        _ItemTemplate('Nongkrong & Kopi', 'Matcha Latte & Croissant Sore', 52000, 88000),
        _ItemTemplate('Nongkrong & Kopi', 'Nongkrong Akhir Pekan Bareng Teman', 75000, 145000),
        _ItemTemplate('Nongkrong & Kopi', 'Es Americano & Camilan Kafe', 35000, 65000),
        _ItemTemplate('Nongkrong & Kopi', 'Minuman Boba & Roti Bakar Malam', 42000, 78000),
      ],
      'Hiburan & Nonton': [
        _ItemTemplate('Hiburan & Nonton', 'Tiket Bioskop XXI & Popcorn', 65000, 135000),
        _ItemTemplate('Hiburan & Nonton', 'Langganan Streaming Film Bulanan', 55000, 120000),
        _ItemTemplate('Hiburan & Nonton', 'Langganan Musik Premium Bulanan', 50000, 75000),
        _ItemTemplate('Hiburan & Nonton', 'Sewa Lapangan Badminton Bareng Teman', 55000, 110000),
        _ItemTemplate('Hiburan & Nonton', 'Karaoke & Minuman Ringan Akhir Pekan', 85000, 165000),
        _ItemTemplate('Hiburan & Nonton', 'Tiket Event Musik & Pameran Kreatif', 95000, 195000),
      ],
      'Belanja Pribadi': [
        _ItemTemplate('Belanja Pribadi', 'Beli Kaos Polos & Kemeja Kasual', 95000, 225000),
        _ItemTemplate('Belanja Pribadi', 'Skincare Facial Wash & Sunscreen', 85000, 185000),
        _ItemTemplate('Belanja Pribadi', 'Potong Rambut & Hair Tonic Barbershop', 55000, 95000),
        _ItemTemplate('Belanja Pribadi', 'Kabel Charger USB-C Fast Charging & Case HP', 75000, 165000),
        _ItemTemplate('Belanja Pribadi', 'Beli Sepatu Olahraga & Kaos Kaki', 180000, 395000),
        _ItemTemplate('Belanja Pribadi', 'Parfum Harian & Deodoran', 95000, 210000),
        _ItemTemplate('Belanja Pribadi', 'Tas Sling Bag Harian Anti Air', 120000, 245000),
      ],
      'Liburan & Travel': [
        _ItemTemplate('Liburan & Travel', 'Tiket Kereta Wisata Akhir Pekan', 125000, 260000),
        _ItemTemplate('Liburan & Travel', 'Booking Penginapan Staycation Singkat', 220000, 420000),
        _ItemTemplate('Liburan & Travel', 'Oleh-oleh Khas Daerah untuk Keluarga', 85000, 185000),
        _ItemTemplate('Liburan & Travel', 'Tiket Masuk Objek Wisata Alam & Parkir', 55000, 130000),
        _ItemTemplate('Liburan & Travel', 'Kulineran Khas Saat Wisata Luar Kota', 95000, 195000),
      ],
      'Hobi & Game': [
        _ItemTemplate('Hobi & Game', 'Top Up Voucher Game Online', 50000, 145000),
        _ItemTemplate('Hobi & Game', 'Beli Buku Pengembangan Diri & Finansial', 75000, 155000),
        _ItemTemplate('Hobi & Game', 'Aksesoris Keycaps & Mousepad Deskmat', 85000, 195000),
        _ItemTemplate('Hobi & Game', 'Langganan Game Pass Bulanan', 65000, 115000),
        _ItemTemplate('Hobi & Game', 'Koleksi Miniatur & Perlengkapan Hobi', 95000, 210000),
      ],
    };

    // Distribusi tepat 100 pengeluaran per bulan across 10 kategori
    const monthlyExpenseQuota = <String, int>{
      'Makan & Minum': 24,
      'Transportasi': 14,
      'Kostan': 7,
      'Kuota & Listrik': 8,
      'Kesehatan': 7,
      'Nongkrong & Kopi': 12,
      'Hiburan & Nonton': 8,
      'Belanja Pribadi': 8,
      'Liburan & Travel': 6,
      'Hobi & Game': 6,
    };
    assert(
      monthlyExpenseQuota.values.fold<int>(0, (a, b) => a + b) == 100,
      'Expense quota must sum to exactly 100',
    );

    const monthLabels = <int, String>{
      10: 'Oktober',
      11: 'November',
      12: 'Desember',
    };

    try {
      // 1. Setup 4 dompet aktif (saldo awal per 1 Oktober 2026)
      final existingMethods = await repo.getPaymentMethods();
      final cashId = existingMethods.first.id;
      await repo.updatePaymentMethod(
        id: cashId,
        name: 'Dompet Tunai',
        initialBalance: 1850000,
        initialBalanceDate: DateTime(2026, 10, 1),
        iconName: 'cash',
        colorHex: 0xFF10B981,
        cardStyle: 'cash_matte',
        cardType: 'Tunai',
      );

      final bcaId = await repo.createPaymentMethod(
        name: 'BCA Utama',
        initialBalance: 18500000,
        initialBalanceDate: DateTime(2026, 10, 1),
        iconName: 'card',
        colorHex: 0xFF1E64B5,
        cardStyle: 'bca_royal',
        cardType: 'Debit',
      );

      final mandiriId = await repo.createPaymentMethod(
        name: 'Mandiri Tabungan',
        initialBalance: 24000000,
        initialBalanceDate: DateTime(2026, 10, 1),
        iconName: 'savings',
        colorHex: 0xFF0C244D,
        cardStyle: 'mandiri_navy',
        cardType: 'Tabungan',
      );

      final gopayId = await repo.createPaymentMethod(
        name: 'GoPay Harian',
        initialBalance: 2750000,
        initialBalanceDate: DateTime(2026, 10, 1),
        iconName: 'ewallet',
        colorHex: 0xFF0088B8,
        cardStyle: 'gopay_sky',
        cardType: 'E-Wallet',
      );

      final cats = await repo.getCategories();
      int catId(String name) => cats.firstWhere((c) => c.name == name).id;

      // 2. Buat 4 Target Saving realistis
      final goalDaruratId = await repo.createSavingGoal(
        name: 'Dana Darurat',
        targetAmount: 35000000,
        notes: 'Cadangan wajib 6x pengeluaran bulanan',
        colorHex: 0xFF0FA378,
      );
      final goalNikahId = await repo.createSavingGoal(
        name: 'Tabungan Nikah',
        targetAmount: 60000000,
        notes: 'Persiapan akad, resepsi & kebutuhan keluarga',
        colorHex: 0xFF0284C7,
      );
      final goalRumahId = await repo.createSavingGoal(
        name: 'DP Rumah Impian',
        targetAmount: 100000000,
        notes: 'Uang muka & biaya legalitas rumah',
        colorHex: 0xFF7C3AED,
      );
      final goalLiburanId = await repo.createSavingGoal(
        name: 'Liburan Akhir Tahun',
        targetAmount: 12000000,
        notes: 'Tiket, penginapan & oleh-oleh liburan',
        colorHex: 0xFFF59E0B,
      );

      final savingGoalList = <(int, String, int)>[
        (goalDaruratId, 'Dana Darurat', mandiriId),
        (goalNikahId, 'Tabungan Nikah', mandiriId),
        (goalRumahId, 'DP Rumah Impian', bcaId),
        (goalLiburanId, 'Liburan Akhir Tahun', bcaId),
      ];

      final savingDescPool = <String>[
        'Sisihan Rutin Gaji ke',
        'Setoran Mingguan Target',
        'Tambahan Tabungan dari Proyek untuk',
        'Alokasi Dana Lebih ke',
        'Setoran Konsisten untuk',
      ];

      // Pilih dompet secara realistis berdasarkan jenis transaksi
      int pickIncomeWallet(String category) {
        return switch (category) {
          'Gaji' => rng.nextDouble() < 0.8 ? bcaId : mandiriId,
          'Bonus' => rng.nextDouble() < 0.65 ? bcaId : mandiriId,
          'Freelance' => rng.nextDouble() < 0.75 ? bcaId : gopayId,
          'Investasi' => rng.nextDouble() < 0.85 ? mandiriId : bcaId,
          _ => [bcaId, gopayId, cashId][rng.nextInt(3)],
        };
      }

      int pickExpenseWallet(String category) {
        return switch (category) {
          'Kostan' => bcaId,
          'Makan & Minum' => [cashId, gopayId, bcaId][rng.nextInt(3)],
          'Transportasi' => rng.nextDouble() < 0.6 ? gopayId : cashId,
          'Kuota & Listrik' => rng.nextDouble() < 0.55 ? gopayId : bcaId,
          'Nongkrong & Kopi' => rng.nextDouble() < 0.7 ? gopayId : cashId,
          'Belanja Pribadi' => rng.nextDouble() < 0.75 ? bcaId : gopayId,
          'Liburan & Travel' => bcaId,
          _ => [bcaId, gopayId, cashId][rng.nextInt(3)],
        };
      }

      // Generate bulan demi bulan: Oktober (10), November (11), Desember (12)
      for (final month in const [10, 11, 12]) {
        final maxDay = month == 10 ? 31 : (month == 11 ? 30 : 21);
        final monthName = monthLabels[month]!;

        int totalMonthIncome = 0;
        final spentByCategory = <String, int>{};

        // --- A. 100 PEMASUKAN REALISTIS ---
        // Pastikan 100 data tersebar merata di seluruh tanggal & 5 kategori
        final incomeByCategory = <String, List<_ItemTemplate>>{};
        for (final t in incomeTemplates) {
          incomeByCategory.putIfAbsent(t.category, () => []).add(t);
        }
        const monthlyIncomeQuota = <String, int>{
          'Gaji': 16,
          'Bonus': 16,
          'Freelance': 30,
          'Investasi': 20,
          'Lainnya': 18,
        };
        assert(
          monthlyIncomeQuota.values.fold<int>(0, (a, b) => a + b) == 100,
          'Income quota must sum to 100',
        );

        final incomePlan = <(String, _ItemTemplate)>[];
        for (final entry in monthlyIncomeQuota.entries) {
          final pool = incomeByCategory[entry.key]!;
          for (var i = 0; i < entry.value; i++) {
            // Item pertama Gaji pakai gaji pokok, sisanya rotasi natural (hindari duplikat gaji pokok 16x)
            final tpl = (entry.key == 'Gaji' && i > 0)
                ? pool[1 + ((i - 1) % (pool.length - 1))]
                : pool[i % pool.length];
            incomePlan.add((entry.key, tpl));
          }
        }
        incomePlan.shuffle(rng);

        for (var i = 0; i < incomePlan.length; i++) {
          final (catName, tpl) = incomePlan[i];
          final day = 1 + ((i * maxDay) ~/ incomePlan.length);
          final date = DateTime(2026, month, day.clamp(1, maxDay));
          final amt = pickAmount(tpl.minRp, tpl.maxRp, step: 5000);
          totalMonthIncome += amt;

          final suffix = (i % 5 == 0) ? ' ($monthName)' : '';
          await repo.addTransaction(
            type: 'income',
            date: date,
            description: '${tpl.description}$suffix',
            categoryId: catId(catName),
            amount: amt,
            paymentMethodId: pickIncomeWallet(catName),
          );
        }

        // --- B. 10 PINDAH SALDO ANTAR DOMPET (jaga saldo GoPay & Tunai selalu tebal!) ---
        for (var i = 0; i < 10; i++) {
          final day = 1 + ((i * maxDay) ~/ 10);
          final date = DateTime(2026, month, day.clamp(1, maxDay));
          if (i % 3 == 0) {
            await repo.addWalletTransfer(
              date: date,
              fromPaymentMethodId: bcaId,
              toPaymentMethodId: gopayId,
              amount: pickAmount(750000, 1500000, step: 50000),
              description: 'Top Up GoPay Harian dari BCA Utama',
            );
          } else if (i % 3 == 1) {
            await repo.addWalletTransfer(
              date: date,
              fromPaymentMethodId: bcaId,
              toPaymentMethodId: cashId,
              amount: pickAmount(500000, 1100000, step: 50000),
              description: 'Tarik Tunai ATM ke Dompet Tunai',
            );
          } else {
            await repo.addWalletTransfer(
              date: date,
              fromPaymentMethodId: bcaId,
              toPaymentMethodId: mandiriId,
              amount: pickAmount(1500000, 2800000, step: 100000),
              description: 'Pindah Dana Tabungan ke Mandiri Tabungan',
            );
          }
        }

        // --- C. 100 PENGELUARAN REALISTIS ---
        final expensePlan = <(String, _ItemTemplate)>[];
        for (final entry in monthlyExpenseQuota.entries) {
          final pool = expenseByCategory[entry.key]!;
          for (var i = 0; i < entry.value; i++) {
            // Sewa kos hanya 1x sebulan, sisanya kebutuhan kos harian (laundry, sabun, dll.)
            final tpl = (entry.key == 'Kostan' && i > 0)
                ? pool[1 + ((i - 1) % (pool.length - 1))]
                : pool[i % pool.length];
            expensePlan.add((entry.key, tpl));
          }
        }
        expensePlan.shuffle(rng);

        // Bulan November dibuat sedikit lebih konsumtif di beberapa kategori agar OVER BUDGET terasa nyata
        const novOverCategories = <String>{
          'Makan & Minum',
          'Nongkrong & Kopi',
          'Belanja Pribadi',
          'Hiburan & Nonton',
          'Liburan & Travel',
        };

        for (var i = 0; i < expensePlan.length; i++) {
          final (catName, tpl) = expensePlan[i];
          final day = 1 + ((i * maxDay) ~/ expensePlan.length);
          final date = DateTime(2026, month, day.clamp(1, maxDay));

          var amt = pickAmount(tpl.minRp, tpl.maxRp, step: 1000);
          if (month == 11 && novOverCategories.contains(catName)) {
            amt = roundTo((amt * 1.32).round(), 1000);
          }

          spentByCategory[catName] = (spentByCategory[catName] ?? 0) + amt;

          // Cek saldo bebas dompet pilihan; fallback ke BCA Utama bila perlu agar anti minus
          var pmId = pickExpenseWallet(catName);
          final balances = await repo.getPaymentMethodBalances();
          final chosen = balances.firstWhere((b) => b.paymentMethod.id == pmId);
          if (chosen.freeBalance < amt) {
            pmId = bcaId;
          }

          await repo.addTransaction(
            type: 'expense',
            date: date,
            description: tpl.description,
            categoryId: catId(catName),
            amount: amt,
            paymentMethodId: pmId,
          );
        }

        // --- D. 25 SETORAN SAVING REALISTIS ---
        for (var i = 0; i < 25; i++) {
          final day = 1 + ((i * maxDay) ~/ 25);
          final date = DateTime(2026, month, day.clamp(1, maxDay));
          final (goalId, goalName, prefPmId) =
              savingGoalList[i % savingGoalList.length];
          final amt = pickAmount(150000, 650000, step: 25000);
          final descPrefix = savingDescPool[i % savingDescPool.length];

          var pmId = prefPmId;
          final balances = await repo.getPaymentMethodBalances();
          final chosen = balances.firstWhere((b) => b.paymentMethod.id == pmId);
          if (chosen.freeBalance < amt) {
            pmId = balances
                .reduce((a, b) => a.freeBalance >= b.freeBalance ? a : b)
                .paymentMethod
                .id;
          }

          await repo.addSavingEntry(
            date: date,
            description: '$descPrefix $goalName ($monthName)',
            savingGoalId: goalId,
            amount: amt,
            paymentMethodId: pmId,
          );
        }

        // --- E. ANGGARAN (BUDGET) BULANAN ---
        // Oktober 2026  -> AMAN (0 over budget, semua kategori 75%-88% terpakai)
        // November 2026 -> OVER BUDGET (hanya bulan ini! 5 kategori over budget + total over budget)
        // Desember 2026 -> AMAN (0 over budget, semua kategori 72%-86% terpakai)
        final allocations = <int, int>{};
        for (final catName in monthlyExpenseQuota.keys) {
          final spent = spentByCategory[catName] ?? 0;
          int alloc;
          if (month == 11) {
            if (novOverCategories.contains(catName)) {
              // Sengaja 22%-30% lebih kecil dari realisasi agar jelas OVER BUDGET di November
              alloc = roundTo((spent * 0.74).round(), 50000);
              if (alloc >= spent) {
                alloc = ((spent - 50000) ~/ 50000) * 50000;
              }
            } else {
              // Kategori wajib lain tetap aman ~90% terpakai
              alloc = roundTo((spent * 1.12).round(), 50000);
              if (alloc <= spent) alloc = spent + 50000;
            }
          } else {
            // Oktober & Desember 100% AMAN (tidak ada satupun kategori over budget)
            final factor = month == 12 ? 1.28 : 1.22;
            alloc = roundTo((spent * factor).round(), 50000);
            if (alloc <= spent) alloc = ((spent ~/ 50000) + 2) * 50000;
          }
          allocations[catId(catName)] = alloc.clamp(100000, 15000000);
        }

        await repo.saveBudgetIncomeFilter(
          periodType: 'monthly',
          year: 2026,
          month: month,
          incomeFilterMode: 'all',
          selectedIncomeCategoryIds: const {},
        );
        await repo.saveBudgetAllocations(
          periodType: 'monthly',
          year: 2026,
          month: month,
          categoryAllocations: allocations,
        );

        // Log ringkasan bulan ini
        final summary = await repo.getBudgetPeriodSummary(
          periodType: 'monthly',
          year: 2026,
          month: month,
        );
        final allItems = summary.categoryProgresses;
        final overItems = allItems
            .where((x) => x.allocatedAmount > 0 && x.spentAmount > x.allocatedAmount)
            .toList();

        // Verifikasi ketat aturan budget per bulan!
        if (month == 11) {
          expect(
            overItems.length,
            greaterThanOrEqualTo(4),
            reason: 'November wajib over budget!',
          );
          expect(
            summary.totalSpent,
            greaterThan(summary.totalAllocated),
            reason: 'Total pengeluaran November wajib melebihi total budget!',
          );
        } else {
          expect(
            overItems,
            isEmpty,
            reason: '$monthName tidak boleh over budget di kategori manapun!',
          );
          expect(
            summary.totalSpent,
            lessThan(summary.totalAllocated),
            reason: 'Total pengeluaran $monthName wajib di bawah total budget!',
          );
        }
        expect(
          summary.totalAllocated,
          lessThanOrEqualTo(totalMonthIncome),
          reason: 'Total alokasi budget $monthName harus <= total pemasukan',
        );

        // ignore: avoid_print
        print(
          '[$monthName 2026] Income=${Formatters.rupiah(totalMonthIncome)} | '
          'Expense=${Formatters.rupiah(summary.totalSpent)} | '
          'Budget=${Formatters.rupiah(summary.totalAllocated)} | '
          'OverCategories=${overItems.length} (${overItems.map((e) => e.category.name).join(', ')})',
        );
      }

      // Cek kesehatan seluruh saldo dompet
      final finalBalances = await repo.getPaymentMethodBalances();
      for (final b in finalBalances) {
        expect(b.realBalance, greaterThan(0));
        expect(b.freeBalance, greaterThan(0));
        // ignore: avoid_print
        print(
          '  Dompet ${b.paymentMethod.name}: Real=${Formatters.rupiah(b.realBalance)} | '
          'Saving=${Formatters.rupiah(b.totalSavingAllocated)} | '
          'Bebas=${Formatters.rupiah(b.freeBalance)}',
        );
      }

      // Ekspor single-file snapshot bersih (aman untuk WAL mode)
      await db.exportBackupTo(docsOut.path);
      await db.exportBackupTo(releaseOut.path);
    } finally {
      await db.close();
    }

    // Verifikasi file SQLite hasil akhir secara independen
    final checkDb =
        sql.sqlite3.open(docsOut.path, mode: sql.OpenMode.readOnly);
    try {
      expect(
        checkDb.select('PRAGMA quick_check(1)').first.values.first.toString().toLowerCase(),
        'ok',
      );
      expect(checkDb.select('PRAGMA user_version').first.values.first, 7);

      for (final ym in const ['2026-10', '2026-11', '2026-12']) {
        final inc = checkDb.select(
          "SELECT COUNT(*) AS c FROM transactions WHERE type='income' AND date LIKE ?",
          ['$ym-%'],
        ).first['c'] as int;
        final exp = checkDb.select(
          "SELECT COUNT(*) AS c FROM transactions WHERE type='expense' AND date LIKE ?",
          ['$ym-%'],
        ).first['c'] as int;
        final sav = checkDb.select(
          'SELECT COUNT(*) AS c FROM saving_entries WHERE date LIKE ?',
          ['$ym-%'],
        ).first['c'] as int;
        final trf = checkDb.select(
          'SELECT COUNT(*) AS c FROM wallet_transfers WHERE date LIKE ?',
          ['$ym-%'],
        ).first['c'] as int;
        expect(inc, 100);
        expect(exp, 100);
        expect(sav, 25);
        expect(trf, 10);
      }

      final sizeKb = (await docsOut.length()) / 1024.0;
      // ignore: avoid_print
      print(
        'SUKSES! File SQLite dibuat di ${docsOut.path} & ${releaseOut.path} (${sizeKb.toStringAsFixed(1)} KB)',
      );
    } finally {
      checkDb.close();
      for (final f in [
        workingFile,
        File('${workingFile.path}-wal'),
        File('${workingFile.path}-shm'),
      ]) {
        if (await f.exists()) await f.delete();
      }
    }
  });
}
