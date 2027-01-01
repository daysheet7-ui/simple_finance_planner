import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../core/utils/icon_catalog.dart';
import '../../core/widgets/rooster_bank_icon.dart';
import '../../data/models/finance_models.dart';
import '../../data/repositories/finance_repository.dart';
import '../../providers/app_providers.dart';
import '../saving/saving_screen.dart';
import 'transaction_form_sheet.dart';
import 'wallet_transfer_sheet.dart';

/// Membuka bottom sheet Detail Aktivitas dari item [ActivityFeedItem] (Beranda -> Aktivitas Terbaru),
/// lengkap dengan tombol **Ubah** dan **Hapus**.
Future<void> showActivityDetailByFeedItem(
  BuildContext context,
  WidgetRef ref,
  ActivityFeedItem item,
) async {
  final repo = ref.read(financeRepositoryProvider);
  if (item.activityType == ActivityType.income ||
      item.activityType == ActivityType.expense) {
    final tx = await repo.getTransactionViewItemById(item.id);
    if (!context.mounted) return;
    if (tx == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Data transaksi tidak ditemukan.')),
      );
      return;
    }
    await showTransactionDetailSheet(context, ref, tx);
  } else if (item.activityType == ActivityType.walletTransfer) {
    final tr = await repo.getWalletTransferViewItemById(item.id);
    if (!context.mounted) return;
    if (tr == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Data pindah saldo tidak ditemukan.')),
      );
      return;
    }
    await showWalletTransferDetailSheet(context, ref, tr);
  } else {
    final sav = await repo.getSavingEntryViewItemById(item.id);
    if (!context.mounted) return;
    if (sav == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Data saving tidak ditemukan.')),
      );
      return;
    }
    await showSavingDetailSheet(context, ref, sav);
  }
}

/// Membuka bottom sheet Detail Transaksi (Pemasukan / Pengeluaran) + tombol Ubah & Hapus.
Future<void> showTransactionDetailSheet(
  BuildContext context,
  WidgetRef ref,
  TransactionViewItem item,
) async {
  final tx = item.transaction;
  final cat = item.category;
  final isIncome = tx.type == 'income';
  final isPendapatan = isIncome && !tx.countAsIncome;
  final accentColor = isPendapatan
      ? const Color(0xFF0891B2)
      : (isIncome ? AppColors.income : AppColors.expense);
  final catColor = Color(cat.colorHex);
  final s = ref.read(appStringsProvider);

  String typeBadge;
  if (isPendapatan) {
    typeBadge = s.tr('PEMASUKAN • PENDAPATAN', 'INCOME • OTHER');
  } else if (isIncome) {
    typeBadge = s.tr('PEMASUKAN • PENGHASILAN', 'INCOME • EARNINGS');
  } else if (cat.expenseSubType == 'needs') {
    typeBadge = s.tr('PENGELUARAN • KEBUTUHAN', 'EXPENSE • NEEDS');
  } else if (cat.expenseSubType == 'wants') {
    typeBadge = s.tr('PENGELUARAN • KEINGINAN', 'EXPENSE • WANTS');
  } else {
    typeBadge = s.tr('PENGELUARAN', 'EXPENSE');
  }

  final parsedDate = DateTime.tryParse(tx.date);
  final formattedDate =
      parsedDate != null ? Formatters.dateFull(parsedDate) : tx.date;

  final rows = <_DetailInfoRowData>[
    _DetailInfoRowData(
      icon: Icons.description_outlined,
      label: s.tr('Deskripsi', 'Description'),
      value: tx.description,
    ),
    _DetailInfoRowData(
      icon: Icons.calendar_today_rounded,
      label: s.tr('Tanggal', 'Date'),
      value: formattedDate,
    ),
    _DetailInfoRowData(
      icon: IconCatalog.fromName(cat.iconName),
      iconWidget: cat.iconName == 'savings'
          ? const RoosterBankIcon(size: 18)
          : null,
      label: s.tr('Kategori', 'Category'),
      value: cat.name,
      trailingBadge: isIncome
          ? (isPendapatan
              ? s.tr('PENDAPATAN', 'OTHER IN')
              : s.tr('PENGHASILAN', 'EARNINGS'))
          : (cat.expenseSubType == null
              ? null
              : (cat.expenseSubType == 'needs'
                  ? s.tr('KEBUTUHAN', 'NEEDS')
                  : s.tr('KEINGINAN', 'WANTS'))),
      trailingBadgeColor: isIncome
          ? (isPendapatan ? const Color(0xFF0891B2) : AppColors.income)
          : (cat.expenseSubType == 'needs'
              ? AppColors.needs
              : (cat.expenseSubType == 'wants' ? AppColors.wants : null)),
    ),
    _DetailInfoRowData(
      icon: Icons.account_balance_wallet_rounded,
      label: isIncome
          ? s.tr('Tujuan Dompet', 'Destination Wallet')
          : s.tr('Sumber Dompet', 'Source Wallet'),
      value: item.paymentMethod.name,
    ),
    if (isIncome)
      _DetailInfoRowData(
        icon: Icons.info_outline_rounded,
        label: s.tr('Pengaruh Laporan', 'Report Impact'),
        value: tx.countAsIncome
            ? s.tr(
                'Dicatat sebagai Penghasilan (masuk ke total Penghasilan, Beranda, & plafon Anggaran).',
                'Recorded as Earnings (counted in Earnings total, Home, & Budget ceiling).',
              )
            : s.tr(
                'Dicatat sebagai Pendapatan insidental (menambah saldo dompet, terpisah dari total Penghasilan & Anggaran).',
                'Recorded as Other Income (adds to wallet balance, separate from Earnings & Budget).',
              ),
      ),
    if (item.savingGoal != null)
      _DetailInfoRowData(
        icon: Icons.account_balance_wallet_rounded,
        iconWidget: RoosterBankIcon(size: 18, color: AppColors.saving),
        label: s.tr('Sumber Saldo Tabungan', 'Saving Source'),
        value: item.savingGoal!.name,
        valueColor: AppColors.saving,
      ),
  ];

  await _showDetailModal(
    context: context,
    ref: ref,
    title: s.tr('Detail Transaksi', 'Transaction Detail'),
    typeBadge: typeBadge,
    typeBadgeColor: accentColor,
    amountText: '${isIncome ? '+' : '-'}${Formatters.rupiah(tx.amount)}',
    amountColor: accentColor,
    leadingIcon: Container(
      width: 48,
      height: 48,
      decoration: BoxDecoration(
        color: catColor.withValues(alpha: 0.15),
        shape: BoxShape.circle,
      ),
      child: IconCatalog.buildIcon(
        cat.iconName,
        color: catColor,
        size: 24,
      ),
    ),
    rows: rows,
    canEdit: true,
    onEdit: () async {
      await showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        builder: (_) => TransactionFormSheet(
          initialType: tx.type,
          existingItem: item,
        ),
      );
    },
    confirmDeleteTitle: s.tr('Hapus Transaksi?', 'Delete Transaction?'),
    confirmDeleteMessage: s.tr(
      'Yakin ingin menghapus "${tx.description}" (${Formatters.rupiah(tx.amount)})? Saldo dompet akan otomatis diperbarui.',
      'Are you sure you want to delete "${tx.description}" (${Formatters.rupiah(tx.amount)})? Wallet balance will be updated automatically.',
    ),
    onDelete: () async {
      await ref.read(financeRepositoryProvider).deleteTransaction(tx.id);
      notifyDataChanged(
        ref,
        message: s.tr(
          'Transaksi "${tx.description}" berhasil dihapus',
          'Transaction "${tx.description}" deleted',
        ),
        type: ActionFeedbackType.deleted,
      );
    },
  );
}

/// Membuka bottom sheet Detail Pindah Saldo antar Dompet + tombol Ubah & Hapus.
Future<void> showWalletTransferDetailSheet(
  BuildContext context,
  WidgetRef ref,
  WalletTransferViewItem item,
) async {
  final tr = item.transfer;
  final s = ref.read(appStringsProvider);
  final isIncomeTransfer = item.countsAsIncome;
  final accentColor =
      isIncomeTransfer ? AppColors.income : const Color(0xFF0284C7);
  final parsedDate = DateTime.tryParse(tr.date);
  final formattedDate =
      parsedDate != null ? Formatters.dateFull(parsedDate) : tr.date;

  final rows = <_DetailInfoRowData>[
    _DetailInfoRowData(
      icon: Icons.notes_rounded,
      label: s.tr('Catatan', 'Notes'),
      value: tr.description,
    ),
    if (isIncomeTransfer)
      _DetailInfoRowData(
        icon: Icons.category_rounded,
        label: s.tr('Kategori Pemasukan', 'Income Category'),
        value: item.incomeCategory!.name,
        valueColor: AppColors.income,
      ),
    _DetailInfoRowData(
      icon: Icons.calendar_today_rounded,
      label: s.tr('Tanggal', 'Date'),
      value: formattedDate,
    ),
    _DetailInfoRowData(
      icon: Icons.call_made_rounded,
      label: s.tr('Dompet Asal', 'From Wallet'),
      value: item.fromMethod.name,
    ),
    _DetailInfoRowData(
      icon: Icons.call_received_rounded,
      label: s.tr('Dompet Tujuan', 'To Wallet'),
      value: item.toMethod.name,
      valueColor: accentColor,
    ),
    _DetailInfoRowData(
      icon: Icons.info_outline_rounded,
      label: s.tr('Pengaruh Laporan', 'Report Impact'),
      value: isIncomeTransfer
          ? s.tr(
              'Memindahkan saldo dari ${item.fromMethod.name} ke ${item.toMethod.name} (saldo tidak dobel) & dihitung ke total Penghasilan (${item.incomeCategory!.name}).',
              'Moves balance from ${item.fromMethod.name} to ${item.toMethod.name} (no double balance) & counted toward Earnings (${item.incomeCategory!.name}).',
            )
          : s.tr(
              'Hanya memindahkan saldo antar dompet (tidak masuk Pengeluaran maupun Penghasilan).',
              'Only moves balance between wallets (not counted as Expense or Earnings).',
            ),
    ),
  ];

  await _showDetailModal(
    context: context,
    ref: ref,
    title: s.tr('Detail Pindah Saldo', 'Transfer Detail'),
    typeBadge: isIncomeTransfer
        ? s.tr('PINDAH SALDO • PENGHASILAN', 'TRANSFER • EARNINGS')
        : s.tr('PINDAH SALDO', 'WALLET TRANSFER'),
    typeBadgeColor: accentColor,
    amountText: isIncomeTransfer
        ? '+${Formatters.rupiah(tr.amount)}'
        : Formatters.rupiah(tr.amount),
    amountColor: accentColor,
    leadingIcon: Container(
      width: 48,
      height: 48,
      decoration: BoxDecoration(
        color: accentColor.withValues(alpha: 0.15),
        shape: BoxShape.circle,
      ),
      child: Icon(
        Icons.swap_horiz_rounded,
        color: accentColor,
        size: 24,
      ),
    ),
    rows: rows,
    canEdit: true,
    onEdit: () async {
      await showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        builder: (_) => WalletTransferSheet(existingItem: item),
      );
    },
    confirmDeleteTitle: s.tr('Hapus Pindah Saldo?', 'Delete Wallet Transfer?'),
    confirmDeleteMessage: s.tr(
      'Yakin ingin menghapus pindah saldo ${Formatters.rupiah(tr.amount)} (${item.fromMethod.name} → ${item.toMethod.name})? Saldo kedua dompet akan otomatis dikembalikan.',
      'Delete transfer of ${Formatters.rupiah(tr.amount)} (${item.fromMethod.name} → ${item.toMethod.name})? Both wallet balances will be restored automatically.',
    ),
    onDelete: () async {
      await ref.read(financeRepositoryProvider).deleteWalletTransfer(tr.id);
      notifyDataChanged(
        ref,
        message: s.tr(
          'Riwayat pindah saldo berhasil dihapus',
          'Wallet transfer deleted',
        ),
        type: ActionFeedbackType.deleted,
      );
    },
  );
}

/// Membuka bottom sheet Detail Saving (Setoran / Withdraw / Pindah Saldo) + tombol Ubah & Hapus.
Future<void> showSavingDetailSheet(
  BuildContext context,
  WidgetRef ref,
  SavingEntryViewItem item,
) async {
  final entry = item.entry;
  final isWd = entry.entryType == 'withdraw';
  final isTransfer = entry.entryType == 'transfer';
  final isWdOut = isWd && entry.deductsRealBalance;
  final s = ref.read(appStringsProvider);

  final Color accentColor;
  final String typeBadge;
  final String amountPrefix;
  final String effectNote;

  if (isTransfer) {
    accentColor = const Color(0xFF0EA5E9);
    typeBadge = s.tr('PINDAH SALDO TABUNGAN', 'SAVING TRANSFER');
    amountPrefix = '';
    effectNote = s.tr(
      'Memindahkan alokasi tabungan antar dompet (total saldo gabungan tetap).',
      'Moves saving allocation between wallets (combined balance unchanged).',
    );
  } else if (isWdOut) {
    accentColor = AppColors.expense;
    typeBadge = s.tr('TARIK DANA • PENGELUARAN', 'WITHDRAW • EXPENSE');
    amountPrefix = '-';
    effectNote = s.tr(
      'Menarik dana tabungan dan memotong saldo asli dompet sebagai pengeluaran.',
      'Withdraws saving funds and deducts real wallet balance as expense.',
    );
  } else if (isWd) {
    accentColor = AppColors.needs;
    typeBadge = s.tr('TARIK DANA • KE SALDO BEBAS', 'WITHDRAW • TO FREE BALANCE');
    amountPrefix = '';
    effectNote = s.tr(
      'Mengembalikan alokasi tabungan ke saldo bebas dompet tanpa memotong saldo asli.',
      'Returns saving allocation to free balance without deducting real balance.',
    );
  } else {
    accentColor = AppColors.saving;
    typeBadge = s.tr('SETORAN TABUNGAN', 'SAVING DEPOSIT');
    amountPrefix = '+';
    effectNote = s.tr(
      'Menyisihkan sebagian saldo bebas ke target tabungan (saldo asli dompet tetap utuh).',
      'Earmarks free balance toward saving goal (real wallet balance stays intact).',
    );
  }

  final parsedDate = DateTime.tryParse(entry.date);
  final formattedDate =
      parsedDate != null ? Formatters.dateFull(parsedDate) : entry.date;

  final pmValue = item.destinationPaymentMethod != null
      ? '${item.paymentMethod.name} → ${item.destinationPaymentMethod!.name}'
      : item.paymentMethod.name;

  final rows = <_DetailInfoRowData>[
    _DetailInfoRowData(
      icon: Icons.description_outlined,
      label: s.tr('Deskripsi', 'Description'),
      value: entry.description,
    ),
    _DetailInfoRowData(
      icon: Icons.calendar_today_rounded,
      label: s.tr('Tanggal', 'Date'),
      value: formattedDate,
    ),
    _DetailInfoRowData(
      icon: Icons.flag_rounded,
      label: s.tr('Target Tabungan', 'Saving Goal'),
      value: item.goal.name,
      valueColor: AppColors.saving,
    ),
    _DetailInfoRowData(
      icon: isTransfer
          ? Icons.swap_horiz_rounded
          : Icons.account_balance_wallet_rounded,
      label: isTransfer
          ? s.tr('Rute Dompet', 'Wallet Route')
          : s.tr('Dompet Keuangan', 'Wallet'),
      value: pmValue,
    ),
    _DetailInfoRowData(
      icon: Icons.info_outline_rounded,
      label: s.tr('Dampak Saldo', 'Balance Impact'),
      value: effectNote,
    ),
  ];

  await _showDetailModal(
    context: context,
    ref: ref,
    title: s.tr('Detail Tabungan', 'Saving Detail'),
    typeBadge: typeBadge,
    typeBadgeColor: accentColor,
    amountText: '$amountPrefix${Formatters.rupiah(entry.amount)}',
    amountColor: accentColor,
    leadingIcon: Container(
      width: 48,
      height: 48,
      decoration: BoxDecoration(
        color: accentColor.withValues(alpha: 0.15),
        shape: BoxShape.circle,
      ),
      child: Center(
        child: isTransfer
            ? Icon(Icons.swap_horiz_rounded, color: accentColor, size: 24)
            : (isWd
                ? Icon(Icons.output_rounded, color: accentColor, size: 24)
                : RoosterBankIcon(color: accentColor, size: 24)),
      ),
    ),
    rows: rows,
    canEdit: !isTransfer,
    onEdit: isTransfer
        ? null
        : () async {
            await SavingScreen.openEditSavingEntrySheet(
              context,
              ref,
              existing: item,
            );
          },
    confirmDeleteTitle: s.tr('Hapus Catatan Saving?', 'Delete Saving Record?'),
    confirmDeleteMessage: s.tr(
      'Yakin ingin menghapus "${entry.description}" (${Formatters.rupiah(entry.amount)})?',
      'Are you sure you want to delete "${entry.description}" (${Formatters.rupiah(entry.amount)})?',
    ),
    onDelete: () async {
      try {
        await ref.read(financeRepositoryProvider).deleteSavingEntry(entry.id);
        notifyDataChanged(
          ref,
          message: s.tr(
            'Catatan tabungan berhasil dihapus',
            'Savings record deleted',
          ),
          type: ActionFeedbackType.deleted,
        );
      } on FinanceValidationException catch (e) {
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(e.message),
              backgroundColor: AppColors.expense,
            ),
          );
        }
      }
    },
  );
}

class _DetailInfoRowData {
  const _DetailInfoRowData({
    required this.icon,
    this.iconWidget,
    required this.label,
    required this.value,
    this.valueColor,
    this.trailingBadge,
    this.trailingBadgeColor,
  });

  final IconData icon;
  final Widget? iconWidget;
  final String label;
  final String value;
  final Color? valueColor;
  final String? trailingBadge;
  final Color? trailingBadgeColor;
}

Future<void> _showDetailModal({
  required BuildContext context,
  required WidgetRef ref,
  required String title,
  required String typeBadge,
  required Color typeBadgeColor,
  required String amountText,
  required Color amountColor,
  required Widget leadingIcon,
  required List<_DetailInfoRowData> rows,
  required bool canEdit,
  Future<void> Function()? onEdit,
  required String confirmDeleteTitle,
  required String confirmDeleteMessage,
  required Future<void> Function() onDelete,
}) async {
  final s = ref.read(appStringsProvider);

  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
    ),
    builder: (sheetCtx) {
      final theme = Theme.of(sheetCtx);
      final isDark = theme.brightness == Brightness.dark;
      final panelBg = isDark
          ? Colors.white.withValues(alpha: 0.04)
          : AppColors.skySoftCard;
      final panelBorder = isDark ? AppColors.darkBorder : AppColors.lightBorder;

      return SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 2, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Header judul + tombol tutup
              Row(
                children: [
                  leadingIcon,
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w800,
                            letterSpacing: -0.2,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: typeBadgeColor.withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            typeBadge,
                            style: TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w800,
                              color: typeBadgeColor,
                              letterSpacing: 0.2,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: s.tr('Tutup', 'Close'),
                    onPressed: () => Navigator.pop(sheetCtx),
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
              const SizedBox(height: 16),

              // Nominal utama
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 14,
                ),
                decoration: BoxDecoration(
                  color: amountColor.withValues(alpha: isDark ? 0.14 : 0.08),
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(
                    color: amountColor.withValues(alpha: isDark ? 0.30 : 0.20),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      s.tr('Nominal', 'Amount'),
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 4),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(
                        amountText,
                        style: theme.textTheme.headlineSmall?.copyWith(
                          fontWeight: FontWeight.w800,
                          color: amountColor,
                          letterSpacing: -0.5,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),

              // Kartu detail lengkap (tidak terpotong ...)
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: panelBg,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: panelBorder),
                ),
                child: Column(
                  children: List.generate(rows.length, (i) {
                    final r = rows[i];
                    return Column(
                      children: [
                        if (i > 0) Divider(height: 1, color: panelBorder),
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 11),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Padding(
                                padding: const EdgeInsets.only(top: 1),
                                child: r.iconWidget ??
                                    Icon(
                                      r.icon,
                                      size: 18,
                                      color:
                                          theme.colorScheme.onSurfaceVariant,
                                    ),
                              ),
                              const SizedBox(width: 11),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      r.label,
                                      style: theme.textTheme.labelSmall?.copyWith(
                                        color: theme.colorScheme.onSurfaceVariant,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Row(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.center,
                                      children: [
                                        Expanded(
                                          child: Text(
                                            r.value,
                                            style: theme.textTheme.bodyMedium
                                                ?.copyWith(
                                              fontWeight: FontWeight.w700,
                                              color: r.valueColor ??
                                                  theme.colorScheme.onSurface,
                                            ),
                                          ),
                                        ),
                                        if (r.trailingBadge != null) ...[
                                          const SizedBox(width: 8),
                                          Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 7,
                                              vertical: 2,
                                            ),
                                            decoration: BoxDecoration(
                                              color: (r.trailingBadgeColor ??
                                                      AppColors.primary)
                                                  .withValues(alpha: 0.14),
                                              borderRadius:
                                                  BorderRadius.circular(6),
                                            ),
                                            child: Text(
                                              r.trailingBadge!,
                                              style: TextStyle(
                                                fontSize: 10,
                                                fontWeight: FontWeight.w800,
                                                color: r.trailingBadgeColor ??
                                                    AppColors.primary,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    );
                  }),
                ),
              ),
              const SizedBox(height: 18),

              // Tombol aksi: Hapus & Ubah
              Row(
                children: [
                  Expanded(
                    child: SizedBox(
                      height: 48,
                      child: OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AppColors.expense,
                          side: BorderSide(
                            color: AppColors.expense.withValues(alpha: 0.45),
                          ),
                        ),
                        onPressed: () async {
                          final ok = await showDialog<bool>(
                            context: sheetCtx,
                            builder: (dCtx) => AlertDialog(
                              title: Text(confirmDeleteTitle),
                              content: Text(confirmDeleteMessage),
                              actions: [
                                TextButton(
                                  onPressed: () => Navigator.pop(dCtx, false),
                                  child: Text(s.tr('Batal', 'Cancel')),
                                ),
                                FilledButton(
                                  style: FilledButton.styleFrom(
                                    backgroundColor: AppColors.expense,
                                  ),
                                  onPressed: () => Navigator.pop(dCtx, true),
                                  child: Text(s.tr('Hapus', 'Delete')),
                                ),
                              ],
                            ),
                          );
                          if (ok == true) {
                            if (sheetCtx.mounted) Navigator.pop(sheetCtx);
                            await onDelete();
                          }
                        },
                        icon: const Icon(Icons.delete_outline_rounded, size: 19),
                        label: Text(s.tr('Hapus', 'Delete')),
                      ),
                    ),
                  ),
                  if (canEdit && onEdit != null) ...[
                    const SizedBox(width: 10),
                    Expanded(
                      flex: 2,
                      child: SizedBox(
                        height: 48,
                        child: FilledButton.icon(
                          onPressed: () async {
                            Navigator.pop(sheetCtx);
                            await onEdit();
                          },
                          icon: const Icon(Icons.edit_rounded, size: 19),
                          label: Text(s.tr('Ubah Data', 'Edit')),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ],
          ),
        ),
      );
    },
  );
}
