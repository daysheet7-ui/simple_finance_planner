import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/config/app_plan.dart';
import '../core/l10n/app_strings.dart';
import '../core/performance/device_performance.dart';
import '../core/theme/app_theme.dart';
import '../core/utils/formatters.dart';
import '../data/database/app_database.dart';
import '../data/models/finance_models.dart';
import '../providers/app_providers.dart';
import '../providers/custom_card_designs_provider.dart';
import 'reset_undo_storage.dart' as storage;

/// Metadata ringkas snapshot cadangan otomatis sebelum Reset Data Awal.
class ResetUndoMeta {
  const ResetUndoMeta({
    required this.resetAt,
    required this.expiresAt,
    required this.walletCount,
    required this.transactionCount,
    required this.savingEntryCount,
    required this.walletTransferCount,
    required this.budgetCount,
    required this.profileName,
    required this.wasPro,
  });

  final DateTime resetAt;
  final DateTime expiresAt;
  final int walletCount;
  final int transactionCount;
  final int savingEntryCount;
  final int walletTransferCount;
  final int budgetCount;
  final String profileName;
  final bool wasPro;

  bool isExpiredAt(DateTime now) => now.isAfter(expiresAt);

  int remainingDaysAt(DateTime now) {
    final diff = expiresAt.difference(now);
    if (diff.isNegative) return 0;
    return (diff.inHours / 24).ceil().clamp(1, 7);
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'reset_at': resetAt.toIso8601String(),
        'expires_at': expiresAt.toIso8601String(),
        'wallet_count': walletCount,
        'transaction_count': transactionCount,
        'saving_entry_count': savingEntryCount,
        'wallet_transfer_count': walletTransferCount,
        'budget_count': budgetCount,
        'profile_name': profileName,
        'was_pro': wasPro,
      };

  static ResetUndoMeta? fromJson(Map<String, dynamic> json) {
    final resetAt = DateTime.tryParse(json['reset_at']?.toString() ?? '');
    final expiresAt = DateTime.tryParse(json['expires_at']?.toString() ?? '');
    if (resetAt == null || expiresAt == null) return null;
    return ResetUndoMeta(
      resetAt: resetAt,
      expiresAt: expiresAt,
      walletCount: (json['wallet_count'] as num?)?.toInt() ?? 0,
      transactionCount: (json['transaction_count'] as num?)?.toInt() ?? 0,
      savingEntryCount: (json['saving_entry_count'] as num?)?.toInt() ?? 0,
      walletTransferCount: (json['wallet_transfer_count'] as num?)?.toInt() ?? 0,
      budgetCount: (json['budget_count'] as num?)?.toInt() ?? 0,
      profileName: (json['profile_name']?.toString().trim().isNotEmpty ?? false)
          ? json['profile_name'].toString().trim()
          : 'fimo by daysheet',
      wasPro: json['was_pro'] == true,
    );
  }
}

class PreservedResetUndoHandle {
  const PreservedResetUndoHandle({
    required this.meta,
    required this.metaJson,
    this.fallbackPayload,
  });

  final ResetUndoMeta meta;
  final String metaJson;
  final String? fallbackPayload;
}

/// Layanan Cadangan Aman & Undo untuk fitur "Hapus Data Aplikasi (Reset Awal)".
/// - Sebelum reset, seluruh 9 tabel SQLite + seluruh preferensi (profil, tema, bahasa,
///   lisensi Pro, desain kartu, posisi menubar) dibungkus dalam snapshot terkompresi
///   yang berlaku 7 hari secara otomatis.
/// - Bisa dipulihkan kapan saja dalam 7 hari dari layar Welcome/Onboarding maupun Pengaturan,
///   atau dihapus permanen tanpa jejak bila user mencentang opsi Hapus Permanen.
class ResetUndoService {
  ResetUndoService._();

  static const String metaPrefKey = 'fimo_reset_undo_meta_v1';
  static const Duration retentionWindow = Duration(days: 7);

  static bool _isUndoInternalKey(String key) =>
      key.startsWith('fimo_reset_undo_');

  /// Menangkap snapshot utuh database + SharedPreferences tepat sebelum reset dilakukan.
  static Future<PreservedResetUndoHandle> captureBeforeReset({
    required AppDatabase db,
    required SharedPreferences prefs,
    DateTime? nowOverride,
  }) async {
    final now = nowOverride ?? DateTime.now();
    final dbSnapshot = await db.exportAllTablesSnapshot();

    final prefsSnapshot = <String, Map<String, dynamic>>{};
    for (final key in prefs.getKeys()) {
      if (_isUndoInternalKey(key)) continue;
      final val = prefs.get(key);
      if (val is String) {
        prefsSnapshot[key] = {'t': 's', 'v': val};
      } else if (val is bool) {
        prefsSnapshot[key] = {'t': 'b', 'v': val};
      } else if (val is int) {
        prefsSnapshot[key] = {'t': 'i', 'v': val};
      } else if (val is double) {
        prefsSnapshot[key] = {'t': 'd', 'v': val};
      } else if (val is List<String>) {
        prefsSnapshot[key] = {'t': 'sl', 'v': val};
      }
    }

    final wallets = (dbSnapshot['payment_methods'] as List?)?.length ?? 0;
    final txs = (dbSnapshot['transactions'] as List?)?.length ?? 0;
    final savings = (dbSnapshot['saving_entries'] as List?)?.length ?? 0;
    final transfers = (dbSnapshot['wallet_transfers'] as List?)?.length ?? 0;
    final budgets = (dbSnapshot['budgets'] as List?)?.length ?? 0;
    final profileName =
        prefs.getString('sfp_user_display_name_v1')?.trim().isNotEmpty == true
            ? prefs.getString('sfp_user_display_name_v1')!.trim()
            : 'fimo by daysheet';
    final wasPro =
        prefs.getString(AppPlanNotifier.prefKey) == AppPlanTier.pro.name;

    final meta = ResetUndoMeta(
      resetAt: now,
      expiresAt: now.add(retentionWindow),
      walletCount: wallets,
      transactionCount: txs,
      savingEntryCount: savings,
      walletTransferCount: transfers,
      budgetCount: budgets,
      profileName: profileName,
      wasPro: wasPro,
    );

    final fullPayload = jsonEncode(<String, dynamic>{
      'version': 1,
      'meta': meta.toJson(),
      'db': dbSnapshot,
      'prefs': prefsSnapshot,
    });

    final fallbackPayload =
        await storage.writeResetUndoPayload(fullPayload, prefs);
    final metaJson = jsonEncode(meta.toJson());
    await prefs.setString(metaPrefKey, metaJson);

    return PreservedResetUndoHandle(
      meta: meta,
      metaJson: metaJson,
      fallbackPayload: fallbackPayload,
    );
  }

  /// Menyimpan kembali metadata Undo setelah `prefs.clear()` dijalankan saat Reset Awal.
  static Future<void> preserveAfterPrefsClear(
    SharedPreferences prefs,
    PreservedResetUndoHandle handle,
  ) async {
    await prefs.setString(metaPrefKey, handle.metaJson);
    await storage.restoreFallbackPayloadIfNeeded(prefs, handle.fallbackPayload);
  }

  /// Memuat metadata Undo yang masih aktif (otomatis membersihkan jika sudah kadaluarsa > 7 hari).
  static Future<ResetUndoMeta?> loadAvailableMeta({
    DateTime? nowOverride,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(metaPrefKey);
    if (raw == null || raw.isEmpty) return null;

    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) {
        await discardSnapshot();
        return null;
      }
      final meta = ResetUndoMeta.fromJson(Map<String, dynamic>.from(decoded));
      if (meta == null) {
        await discardSnapshot();
        return null;
      }
      final now = nowOverride ?? DateTime.now();
      if (meta.isExpiredAt(now)) {
        await discardSnapshot();
        return null;
      }
      final payload = await storage.readResetUndoPayload(prefs);
      if (payload == null || payload.isEmpty) {
        await prefs.remove(metaPrefKey);
        return null;
      }
      return meta;
    } catch (_) {
      await discardSnapshot();
      return null;
    }
  }

  /// Menghapus snapshot Undo secara permanen (dipakai jika user memilih "Hapus Permanen" atau membuang Undo).
  static Future<void> discardSnapshot() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(metaPrefKey);
    await storage.deleteResetUndoPayload(prefs);
  }

  /// Memulihkan seluruh database SQLite + seluruh preferensi aplikasi dari snapshot Undo terakhir.
  static Future<ResetUndoMeta> restoreFromUndo(WidgetRef ref) async {
    final prefs = await SharedPreferences.getInstance();
    final rawPayload = await storage.readResetUndoPayload(prefs);
    if (rawPayload == null || rawPayload.isEmpty) {
      await discardSnapshot();
      throw Exception('Snapshot cadangan Undo tidak ditemukan atau sudah habis.');
    }

    final decoded = jsonDecode(rawPayload);
    if (decoded is! Map) {
      throw Exception('Format snapshot Undo tidak valid.');
    }
    final payloadMap = Map<String, dynamic>.from(decoded);
    final metaRaw = payloadMap['meta'];
    final dbRaw = payloadMap['db'];
    final prefsRaw = payloadMap['prefs'];
    if (metaRaw is! Map || dbRaw is! Map) {
      throw Exception('Isi snapshot Undo tidak lengkap.');
    }

    final meta = ResetUndoMeta.fromJson(Map<String, dynamic>.from(metaRaw));
    if (meta == null) {
      throw Exception('Metadata snapshot Undo rusak.');
    }
    if (meta.isExpiredAt(DateTime.now())) {
      await discardSnapshot();
      throw Exception('Masa berlaku Undo (7 hari) sudah berakhir.');
    }

    // 1. Pulihkan 9 tabel SQLite secara atomik beserta ID & relasi aslinya
    final db = ref.read(databaseProvider);
    await db.restoreAllTablesSnapshot(Map<String, dynamic>.from(dbRaw));

    // 2. Pulihkan seluruh SharedPreferences (kecuali key internal undo)
    await prefs.clear();
    if (prefsRaw is Map) {
      for (final entry in prefsRaw.entries) {
        final key = entry.key.toString();
        if (_isUndoInternalKey(key)) continue;
        final box = entry.value;
        if (box is! Map) continue;
        final type = box['t']?.toString();
        final value = box['v'];
        switch (type) {
          case 's':
            if (value is String) await prefs.setString(key, value);
          case 'b':
            if (value is bool) await prefs.setBool(key, value);
          case 'i':
            if (value is num) await prefs.setInt(key, value.toInt());
          case 'd':
            if (value is num) await prefs.setDouble(key, value.toDouble());
          case 'sl':
            if (value is List) {
              await prefs.setStringList(
                key,
                value.map((e) => e.toString()).toList(),
              );
            }
        }
      }
    }
    await prefs.setBool(OnboardingCompletedNotifier.prefKey, true);

    // 3. Sinkronkan seluruh Riverpod notifier secara langsung agar UI langsung kembali seperti semula
    final restoredName = prefs.getString('sfp_user_display_name_v1') ??
        meta.profileName;
    final restoredAvatar = prefs.getString('sfp_user_avatar_path_v1');
    await ref.read(userProfileProvider.notifier).updateProfile(
          displayName: restoredName,
          avatarPath: restoredAvatar,
          clearAvatar: restoredAvatar == null || restoredAvatar.isEmpty,
        );

    final pinnedRaw = prefs.getStringList('sfp_home_pinned_accounts_v1');
    await ref.read(pinnedHomeAccountIdsProvider.notifier).setPinnedIds(
          pinnedRaw?.map((e) => int.tryParse(e)).whereType<int>().toSet(),
        );

    final walletOrderRaw = prefs.getStringList(WalletOrderNotifier.prefKey);
    await ref.read(walletOrderIdsProvider.notifier).setOrder(
          walletOrderRaw?.map(int.tryParse).whereType<int>().toList() ??
              const <int>[],
        );

    final defaultWalletRaw = prefs.getInt(DefaultWalletNotifier.prefKey);
    await ref
        .read(defaultWalletIdProvider.notifier)
        .setDefaultWalletId(defaultWalletRaw);

    final planRaw = prefs.getString(AppPlanNotifier.prefKey);
    await ref.read(appPlanProvider.notifier).setPlanTier(
          planRaw == AppPlanTier.pro.name ? AppPlanTier.pro : AppPlanTier.free,
        );

    final paletteRaw = prefs.getString('fimo_theme_palette_v1');
    await ref.read(appThemePaletteProvider.notifier).setPalette(
          paletteRaw == AppThemePalette.neonWave.name
              ? AppThemePalette.neonWave
              : AppThemePalette.oceanMint,
        );

    final themeRaw = prefs.getString('sfp_theme_mode');
    await ref.read(themeModeProvider.notifier).setThemeMode(
          themeRaw == ThemeMode.dark.name ? ThemeMode.dark : ThemeMode.light,
        );

    final langRaw = prefs.getString('fimo_app_language_v1');
    await ref.read(appLanguageProvider.notifier).setLanguage(
          langRaw == AppLanguage.en.name ? AppLanguage.en : AppLanguage.id,
        );

    final perfRaw = prefs.getString('sfp_performance_mode_v1');
    final perfMode = AppPerformanceMode.values
            .where((m) => m.name == perfRaw)
            .firstOrNull ??
        AppPerformanceMode.auto;
    await ref.read(performanceModeProvider.notifier).setMode(perfMode);

    final savedOffset = prefs.getDouble('sfp_nav_bar_offset_v2');
    if (savedOffset != null) {
      await ref
          .read(navBarBottomOffsetProvider.notifier)
          .commitOffset(savedOffset);
    }

    ref.invalidate(proLicenseRecordProvider);
    ref.invalidate(customCardDesignsProvider);

    // 4. Hapus snapshot yang sudah terpakai & kembalikan user langsung ke Beranda
    await discardSnapshot();
    ref.read(resetUndoMetaProvider.notifier).clearState();

    ref.read(selectedNavIndexProvider.notifier).state = 0;
    ref.read(dashboardFilterProvider.notifier).state =
        DashboardFilter.initial();
    await ref.read(onboardingCompletedProvider.notifier).markCompleted();

    final s = ref.read(appStringsProvider);
    notifyDataChanged(
      ref,
      message: s.tr(
        'Data sebelum reset berhasil dipulihkan! (${meta.walletCount} dompet & ${meta.transactionCount} transaksi)',
        'Pre-reset data restored! (${meta.walletCount} wallets & ${meta.transactionCount} transactions)',
      ),
      type: ActionFeedbackType.success,
    );
    return meta;
  }
}

/// Notifier reaktif untuk keberadaan snapshot Undo Reset Data agar Onboarding & Pengaturan
/// otomatis menampilkan / menyembunyikan kartu "Pulihkan Data Sebelum Reset (Undo)".
class ResetUndoMetaNotifier extends StateNotifier<ResetUndoMeta?> {
  ResetUndoMetaNotifier() : super(null) {
    refresh();
  }

  Future<void> refresh() async {
    final loaded = await ResetUndoService.loadAvailableMeta();
    if (mounted) state = loaded;
  }

  void setMeta(ResetUndoMeta? meta) {
    if (mounted) state = meta;
  }

  void clearState() {
    if (mounted) state = null;
  }
}

final resetUndoMetaProvider =
    StateNotifierProvider<ResetUndoMetaNotifier, ResetUndoMeta?>((ref) {
  return ResetUndoMetaNotifier();
});

/// Dialog konfirmasi bersama (Onboarding & Pengaturan) untuk memulihkan data sebelum Reset Awal.
/// Mengembalikan `true` jika pemulihan berhasil dilakukan.
Future<bool> showResetUndoRestoreDialog(
  BuildContext context,
  WidgetRef ref, {
  required ResetUndoMeta meta,
}) async {
  final s = ref.read(appStringsProvider);
  final resetDateStr = Formatters.dateShort(meta.resetAt, isEn: s.isEn);
  final hh = meta.resetAt.hour.toString().padLeft(2, '0');
  final mm = meta.resetAt.minute.toString().padLeft(2, '0');
  final remainingDays = meta.remainingDaysAt(DateTime.now());

  final confirm = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Row(
        children: [
          Icon(Icons.history_rounded, color: AppColors.primary, size: 22),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              s.tr('Pulihkan Data Sebelum Reset?', 'Undo Factory Reset?'),
              style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
            ),
          ),
        ],
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            s.tr(
              'Seluruh data sebelum reset pada $resetDateStr pukul $hh:$mm akan dikembalikan seperti semula:',
              'All data from before your reset on $resetDateStr at $hh:$mm will be restored:',
            ),
          ),
          const SizedBox(height: 10),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(11),
            decoration: BoxDecoration(
              color: AppColors.primary.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: AppColors.primary.withValues(alpha: 0.24),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '• ${s.tr('Profil', 'Profile')}: ${meta.profileName}${meta.wasPro ? ' (PRO)' : ''}',
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  '• ${meta.walletCount} ${s.tr('dompet', 'wallets')} • ${meta.transactionCount} ${s.tr('transaksi', 'transactions')}',
                  style: const TextStyle(fontSize: 12.5),
                ),
                if (meta.savingEntryCount > 0 ||
                    meta.walletTransferCount > 0 ||
                    meta.budgetCount > 0) ...[
                  const SizedBox(height: 3),
                  Text(
                    '• ${meta.savingEntryCount} ${s.tr('tabungan', 'savings')} • ${meta.walletTransferCount} ${s.tr('pindah saldo', 'transfers')} • ${meta.budgetCount} ${s.tr('periode anggaran', 'budget periods')}',
                    style: const TextStyle(fontSize: 12.5),
                  ),
                ],
                const SizedBox(height: 5),
                Text(
                  s.tr(
                    'Masa berlaku Undo tersisa $remainingDays hari lagi.',
                    'Undo window expires in $remainingDays day(s).',
                  ),
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: AppColors.primary,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx, false),
          child: Text(s.tr('Batal', 'Cancel')),
        ),
        FilledButton.icon(
          key: const Key('confirm_undo_reset_btn'),
          onPressed: () => Navigator.pop(ctx, true),
          icon: const Icon(Icons.undo_rounded, size: 18),
          label: Text(s.tr('Pulihkan Sekarang', 'Restore Now')),
        ),
      ],
    ),
  );

  if (confirm != true || !context.mounted) return false;

  try {
    await ResetUndoService.restoreFromUndo(ref);
    return true;
  } catch (e) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            s.tr('Gagal memulihkan data: $e', 'Failed to restore data: $e'),
          ),
          backgroundColor: AppColors.expense,
        ),
      );
    }
    return false;
  }
}
