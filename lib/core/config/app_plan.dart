/// Paket langganan aplikasi (`Free` vs `Pro`) beserta seluruh batas fitur terpusat.
enum AppPlanTier { free, pro }

class AppPlanLimits {
  AppPlanLimits._();

  /// Paket Free: maksimal 4 dompet keuangan (bebas mix tipe apapun).
  static const int freeMaxWallets = 4;

  /// Paket Free: maksimal 4 target tabungan (Saving Goals).
  static const int freeMaxSavingGoals = 4;

  /// Paket Free: maksimal 3 desain kartu bawaan (tanpa upload gambar galeri).
  static const int freeMaxCardDesigns = 3;

  /// 3 desain kartu bawaan yang terbuka gratis pada paket Free.
  static const Set<String> freeCardDesignIds = {
    'blu_wave',
    'bca_royal',
    'cash_matte',
  };

  /// Paket Free: maksimal 5 kategori Kebutuhan (Needs).
  static const int freeMaxNeedsCategories = 5;

  /// Paket Free: maksimal 5 kategori Keinginan (Wants).
  static const int freeMaxWantsCategories = 5;

  static bool isCardDesignUnlocked(String styleId, {required bool isPro}) {
    if (isPro) return true;
    return freeCardDesignIds.contains(styleId);
  }

  static bool canAddWallet(int activeWalletCount, {required bool isPro}) {
    if (isPro) return true;
    return activeWalletCount < freeMaxWallets;
  }

  static bool canAddSavingGoal(int activeSavingGoalCount, {required bool isPro}) {
    if (isPro) return true;
    return activeSavingGoalCount < freeMaxSavingGoals;
  }

  static bool canAddCategory({
    required String type,
    required String? expenseSubType,
    required int currentCount,
    required bool isPro,
  }) {
    if (isPro) return true;
    if (type != 'expense') return true;
    if (expenseSubType == 'needs') {
      return currentCount < freeMaxNeedsCategories;
    }
    if (expenseSubType == 'wants') {
      return currentCount < freeMaxWantsCategories;
    }
    return true;
  }
}
