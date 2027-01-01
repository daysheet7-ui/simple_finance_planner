import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/config/app_plan.dart';
import '../../core/responsive/responsive_layout.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../core/utils/icon_catalog.dart';
import '../../core/widgets/fimo_action_menu_button.dart';
import '../../core/widgets/fimo_app_tour.dart';
import '../../core/widgets/fimo_dropdown_field.dart';
import '../../core/widgets/fimo_logo_loader.dart';
import '../../core/widgets/keyboard_inset_padding.dart';
import '../../core/widgets/pro_upgrade_sheet.dart';
import '../../core/widgets/rooster_bank_icon.dart';
import '../../core/widgets/unsaved_changes_guard.dart';
import '../../data/database/app_database.dart';
import '../../data/models/finance_models.dart';
import '../../data/repositories/finance_repository.dart';
import '../../providers/app_providers.dart';

class SavingScreen extends ConsumerWidget {
  const SavingScreen({super.key});

  /// Helper publik agar halaman lain (Beranda / Aktivitas) bisa membuka form
  /// tambah Setoran Tabungan secara langsung pada tanggal tertentu.
  static Future<void> openAddSavingEntrySheet(
    BuildContext context,
    WidgetRef ref, {
    DateTime? initialDate,
    int? preselectedGoalId,
  }) {
    return const SavingScreen()._openSavingEntryForm(
      context,
      ref,
      initialDate: initialDate,
      preselectedGoalId: preselectedGoalId,
    );
  }

  /// Helper publik agar halaman lain (Beranda / Aktivitas) bisa membuka form edit
  /// Setoran atau Withdraw Saving secara langsung.
  static Future<void> openEditSavingEntrySheet(
    BuildContext context,
    WidgetRef ref, {
    required SavingEntryViewItem existing,
  }) {
    return const SavingScreen()._openSavingEntryForm(
      context,
      ref,
      existing: existing,
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final goalsAsync = ref.watch(savingGoalSummariesProvider);
    final entriesAsync = ref.watch(allSavingEntriesProvider);
    final isPro = ref.watch(isProPlanProvider);
    final activeGoalCount = goalsAsync.valueOrNull?.length ?? 0;
    final theme = Theme.of(context);
    final s = ref.watch(appStringsProvider);

    void handleAddGoalTap(BuildContext tapCtx) {
      if (!AppPlanLimits.canAddSavingGoal(activeGoalCount, isPro: isPro)) {
        showProUpgradeSheet(
          tapCtx,
          ref,
          reason: s.tr(
            'Paket Free maksimal ${AppPlanLimits.freeMaxSavingGoals} target tabungan. Upgrade ke fimo Pro untuk membuat target tabungan tanpa batas.',
            'Free plan allows up to ${AppPlanLimits.freeMaxSavingGoals} saving goals. Upgrade to fimo Pro for unlimited saving goals.',
          ),
        );
        return;
      }
      _openGoalForm(tapCtx, ref);
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(s.tr('Tabungan & Target', 'Savings & Goals')),
        actions: [
          IconButton(
            tooltip: s.tr(
              'Pindah Tabungan antar Dompet',
              'Transfer Savings between Wallets',
            ),
            onPressed: () => _openTransferSavingForm(context, ref),
            icon: const Icon(Icons.swap_horiz_rounded),
          ),
          Padding(
            padding: const EdgeInsets.only(right: 10),
            child: KeyedSubtree(
              key: FimoTourKeys.savingNewGoalBtn,
              child: FilledButton.tonalIcon(
                key: const Key('saving_add_goal_appbar_btn'),
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.primary.withValues(alpha: 0.12),
                foregroundColor: AppColors.primary,
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(20),
                ),
              ),
              onPressed: () => handleAddGoalTap(context),
              icon: const Icon(Icons.add_rounded, size: 18),
              label: Text(
                s.tr('Target Baru', 'New Goal'),
                style:
                    const TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5),
              ),
              ),
            ),
          ),
        ],
      ),
      floatingActionButton: Padding(
        padding: EdgeInsets.only(
          bottom: ResponsiveLayout.isTabletOrLarger(context) ? 0 : 4,
        ),
        child: KeyedSubtree(
          key: FimoTourKeys.savingAddFab,
          child: _ExpandableMiniActionFab(
            actions: [
              _MiniFabAction(
                label: s.tr('Tarik Dana', 'Withdraw'),
                icon: Icons.output_rounded,
                color: AppColors.warning,
                onTap: () => _openWithdrawForm(context, ref),
              ),
              _MiniFabAction(
                label: s.tr('Setor Tabungan', 'Deposit Savings'),
                icon: Icons.savings_rounded,
                iconWidget: const RoosterBankIcon(color: Colors.white, size: 18),
                color: AppColors.primary,
                onTap: () => _openSavingEntryForm(context, ref),
              ),
            ],
          ),
        ),
      ),
      body: RefreshIndicator(
        onRefresh: () async => notifyDataChanged(ref, silent: true),
        child: _buildVirtualizedSavingList(
          context,
          ref,
          theme: theme,
          goalsAsync: goalsAsync,
          entriesAsync: entriesAsync,
        ),
      ),
    );
  }

  Widget _buildVirtualizedSavingList(
    BuildContext context,
    WidgetRef ref, {
    required ThemeData theme,
    required AsyncValue<List<SavingGoalSummary>> goalsAsync,
    required AsyncValue<List<SavingEntryViewItem>> entriesAsync,
  }) {
    final isWideScreen = ResponsiveLayout.isTabletOrLarger(context);
    final isPro = ref.watch(isProPlanProvider);
    final s = ref.watch(appStringsProvider);
    final builders = <Widget Function(BuildContext)>[];

    goalsAsync.when(
      data: (goals) {
        final totalSaved = goals.fold<int>(0, (s, g) => s + g.currentSaved);
        final totalTarget =
            goals.fold<int>(0, (s, g) => s + g.goal.targetAmount);
        final totalRemaining =
            goals.fold<int>(0, (s, g) => s + g.remainingTarget);

        builders.add(
          (ctx) => _buildSavingHeroBanner(
            ctx,
            ref,
            totalSaved: totalSaved,
            totalTarget: totalTarget,
            totalRemaining: totalRemaining,
          ),
        );
        builders.add(
          (ctx) => Padding(
            padding: const EdgeInsets.only(top: 16, bottom: 10),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Text(
                    isPro
                        ? s.tr(
                            'Daftar Target Saving (${goals.length})',
                            'Saving Goals (${goals.length})',
                          )
                        : s.tr(
                            'Daftar Target Saving (${goals.length}/${AppPlanLimits.freeMaxSavingGoals} • Free)',
                            'Saving Goals (${goals.length}/${AppPlanLimits.freeMaxSavingGoals} • Free)',
                          ),
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleMedium
                        ?.copyWith(fontWeight: FontWeight.w700),
                  ),
                ),
                const SizedBox(width: 8),
                OutlinedButton.icon(
                  key: const Key('saving_add_goal_btn'),
                  onPressed: () {
                    if (!AppPlanLimits.canAddSavingGoal(
                      goals.length,
                      isPro: isPro,
                    )) {
                      showProUpgradeSheet(
                        ctx,
                        ref,
                        reason: s.tr(
                          'Paket Free maksimal ${AppPlanLimits.freeMaxSavingGoals} target tabungan. Upgrade ke fimo Pro untuk membuat target tabungan tanpa batas.',
                          'Free plan allows up to ${AppPlanLimits.freeMaxSavingGoals} saving goals. Upgrade to fimo Pro for unlimited saving goals.',
                        ),
                      );
                      return;
                    }
                    _openGoalForm(ctx, ref);
                  },
                  icon: const Icon(Icons.add_rounded, size: 16),
                  label: Text(s.tr('Buat Target', 'Create Goal')),
                ),
              ],
            ),
          ),
        );

        if (goals.isEmpty) {
          builders.add(
            (_) => Card(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  children: [
                    Icon(
                      Icons.flag_outlined,
                      size: 44,
                      color: theme.colorScheme.outline,
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      'Belum ada target saving (misal: Nikah, Dana Darurat, Beli Rumah).',
                      textAlign: TextAlign.center,
                    ),
                  ],
                ),
              ),
            ),
          );
        } else if (isWideScreen) {
          builders.add(
            (ctx) => LayoutBuilder(
              builder: (ctx, constraints) {
                if (constraints.maxWidth >= 700) {
                  return Wrap(
                    spacing: 12,
                    runSpacing: 12,
                    children: goals
                        .map(
                          (g) => SizedBox(
                            width: (constraints.maxWidth - 12) / 2,
                            child: _buildGoalCardWidget(ctx, ref, g),
                          ),
                        )
                        .toList(),
                  );
                }
                return Column(
                  children: goals
                      .map(
                        (g) => Padding(
                          padding: const EdgeInsets.only(bottom: 12),
                          child: _buildGoalCardWidget(ctx, ref, g),
                        ),
                      )
                      .toList(),
                );
              },
            ),
          );
        } else {
          // Virtualisasi per-kartu di HP!
          for (final g in goals) {
            builders.add(
              (ctx) => Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: _buildGoalCardWidget(ctx, ref, g),
              ),
            );
          }
        }
      },
      loading: () => builders.add(
        (_) => const Center(
          child: Padding(
            padding: EdgeInsets.all(24),
            child: FimoLogoLoader(width: 84),
          ),
        ),
      ),
      error: (e, _) => builders.add((_) => Text('Error: $e')),
    );

    builders.add(
      (_) => Padding(
        padding: const EdgeInsets.only(top: 12, bottom: 10),
        child: Text(
          'Riwayat Setoran & Withdraw Saving',
          style:
              theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
        ),
      ),
    );

    entriesAsync.when(
      data: (entries) {
        if (entries.isEmpty) {
          builders.add(
            (_) => Card(
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Text(
                  'Belum ada catatan setoran atau withdraw saving.',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            ),
          );
        } else {
          // Virtualisasi per-baris riwayat tanpa shrinkWrap: true!
          final isDark = theme.brightness == Brightness.dark;
          final cardBg = isDark ? AppColors.darkSurface : Colors.white;
          final borderCol =
              isDark ? AppColors.darkBorder : AppColors.lightBorder;

          for (var idx = 0; idx < entries.length; idx++) {
            final e = entries[idx];
            final isFirst = idx == 0;
            final isLast = idx == entries.length - 1;
            builders.add(
              (ctx) => DecoratedBox(
                decoration: BoxDecoration(
                  color: cardBg,
                  borderRadius: BorderRadius.vertical(
                    top: isFirst ? const Radius.circular(18) : Radius.zero,
                    bottom: isLast ? const Radius.circular(18) : Radius.zero,
                  ),
                  border: Border(
                    top: isFirst
                        ? BorderSide(color: borderCol)
                        : BorderSide.none,
                    left: BorderSide(color: borderCol),
                    right: BorderSide(color: borderCol),
                    bottom: BorderSide(color: borderCol),
                  ),
                ),
                child: _buildSavingEntryTile(ctx, ref, e),
              ),
            );
          }
        }
      },
      loading: () => builders.add(
        (_) => const Center(child: CircularProgressIndicator()),
      ),
      error: (e, _) => builders.add((_) => Text('Error: $e')),
    );

    return ListView.builder(
      physics: const AlwaysScrollableScrollPhysics(),
      cacheExtent: 650,
      padding: EdgeInsets.fromLTRB(
        ResponsiveLayout.horizontalPadding(context),
        8,
        ResponsiveLayout.horizontalPadding(context),
        isWideScreen ? 130 : MediaQuery.paddingOf(context).bottom + 175,
      ),
      itemCount: builders.length,
      itemBuilder: (ctx, idx) => ResponsiveSliverItem(
        child: builders[idx](ctx),
      ),
    );
  }

  Widget _buildSavingHeroBanner(
    BuildContext context,
    WidgetRef ref, {
    required int totalSaved,
    required int totalTarget,
    required int totalRemaining,
  }) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: AppColors.brandGradient(context),
        borderRadius: BorderRadius.circular(26),
        boxShadow: AppColors.brandGlowShadow(context),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 9, vertical: 3.5),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.22),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Text(
                  'GOALS & SAVING',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              const Expanded(
                child: Text(
                  'Total Saldo Saving Terkumpul',
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: Colors.white70,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              Formatters.rupiah(totalSaved),
              style: const TextStyle(
                color: Colors.white,
                fontSize: 30,
                fontWeight: FontWeight.w800,
                letterSpacing: -0.8,
                fontFeatures: [
                  FontFeature.tabularFigures(),
                ],
              ),
            ),
          ),
          if (totalTarget > 0) ...[
            const SizedBox(height: 10),
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: LinearProgressIndicator(
                value: (totalSaved / totalTarget).clamp(0.0, 1.0),
                minHeight: 7,
                backgroundColor: Colors.white.withValues(alpha: 0.24),
                valueColor: const AlwaysStoppedAnimation<Color>(
                  Colors.white,
                ),
              ),
            ),
          ],
          const SizedBox(height: 10),
          Text(
            'Total Target: ${Formatters.rupiah(totalTarget)}  •  Sisa: ${Formatters.rupiah(totalRemaining)}',
            style: const TextStyle(
              color: Colors.white,
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              FilledButton.tonalIcon(
                style: FilledButton.styleFrom(
                  backgroundColor: Colors.white.withValues(alpha: 0.12),
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                ),
                onPressed: () => _openTransferSavingForm(context, ref),
                icon: const Icon(Icons.swap_horiz_rounded, size: 16),
                label: const Text(
                  'Pindah Kartu',
                  style: TextStyle(fontSize: 12.5),
                ),
              ),
              FilledButton.tonalIcon(
                style: FilledButton.styleFrom(
                  backgroundColor: Colors.white.withValues(alpha: 0.12),
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                ),
                onPressed: () => _openWithdrawForm(context, ref),
                icon: const Icon(Icons.output_rounded, size: 16),
                label: const Text(
                  'Withdraw',
                  style: TextStyle(fontSize: 12.5),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildGoalCardWidget(
    BuildContext context,
    WidgetRef ref,
    SavingGoalSummary g,
  ) {
    return _SavingGoalCard(
      summary: g,
      onTap: () => _showGoalDetail(context, ref, g),
      onAddDeposit: () => _openSavingEntryForm(
        context,
        ref,
        preselectedGoalId: g.goal.id,
      ),
      onWithdraw: g.currentSaved > 0
          ? () => _openWithdrawForm(
                context,
                ref,
                preselectedGoalId: g.goal.id,
              )
          : null,
      onTransfer: g.currentSaved > 0
          ? () => _openTransferSavingForm(
                context,
                ref,
                preselectedGoalId: g.goal.id,
              )
          : null,
      onEdit: () => _openGoalForm(context, ref, existing: g.goal),
    );
  }

  Widget _buildSavingEntryTile(
    BuildContext context,
    WidgetRef ref,
    SavingEntryViewItem e,
  ) {
    final isWd = e.entry.entryType == 'withdraw';
    final isTransfer = e.entry.entryType == 'transfer';
    final isWdOut = isWd && e.entry.deductsRealBalance;
    final badgeColor = isTransfer
        ? const Color(0xFF0EA5E9)
        : (isWdOut
            ? AppColors.expense
            : (isWd ? AppColors.needs : AppColors.saving));
    final badgeLabel = isTransfer
        ? 'PINDAH'
        : (isWdOut ? 'WD KELUAR' : (isWd ? 'KE SALDO BEBAS' : 'SETOR'));
    final pmDisplay = e.destinationPaymentMethod != null
        ? '${e.paymentMethod.name} → ${e.destinationPaymentMethod!.name}'
        : e.paymentMethod.name;
    return ListTile(
      leading: CircleAvatar(
        backgroundColor: badgeColor.withValues(alpha: 0.14),
        child: isTransfer
            ? Icon(Icons.swap_horiz_rounded, color: badgeColor, size: 20)
            : (isWd
                ? Icon(Icons.output_rounded, color: badgeColor, size: 20)
                : RoosterBankIcon(color: badgeColor, size: 21)),
      ),
      title: Row(
        children: [
          Flexible(
            child: Text(
              e.entry.description,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
          ),
          const SizedBox(width: 6),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
            decoration: BoxDecoration(
              color: badgeColor.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(6),
            ),
            child: Text(
              badgeLabel,
              style: TextStyle(
                fontSize: 9.5,
                fontWeight: FontWeight.w700,
                color: badgeColor,
              ),
            ),
          ),
        ],
      ),
      subtitle: Text(
        '${e.goal.name} • $pmDisplay • ${Formatters.dateSlashFromIso(e.entry.date)}',
      ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            '${isTransfer ? '' : (isWd ? '-' : '+')}${Formatters.rupiah(e.entry.amount)}',
            style: TextStyle(
              fontWeight: FontWeight.w700,
              color: badgeColor,
            ),
          ),
          const SizedBox(width: 4),
          FimoActionMenuButton(
            tooltip: ref.read(appStringsProvider).tr('Opsi', 'Options'),
            editLabel: ref.read(appStringsProvider).tr('Edit', 'Edit'),
            deleteLabel: ref.read(appStringsProvider).tr('Hapus', 'Delete'),
            onEdit: isTransfer
                ? null
                : () => _openSavingEntryForm(context, ref, existing: e),
            onDelete: () => _deleteSavingEntry(context, ref, e),
          ),
        ],
      ),
    );
  }

  Future<void> _openGoalForm(
    BuildContext context,
    WidgetRef ref, {
    SavingGoal? existing,
  }) async {
    final nameCtrl = TextEditingController(text: existing?.name ?? '');
    final targetCtrl = TextEditingController(
      text: existing != null ? Formatters.plainNumber(existing.targetAmount) : '',
    );
    final notesCtrl = TextEditingController(text: existing?.notes ?? '');
    var selectedColor = existing?.colorHex ?? IconCatalog.colorPalette[3];
    final formKey = GlobalKey<FormState>();
    final initialName = (existing?.name ?? '').trim();
    final initialTarget = existing?.targetAmount ?? 0;
    final initialNotes = (existing?.notes ?? '').trim();
    final initialColor = selectedColor;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          bool hasGoalChanges() =>
              nameCtrl.text.trim() != initialName ||
              Formatters.parseRupiah(targetCtrl.text) != initialTarget ||
              notesCtrl.text.trim() != initialNotes ||
              selectedColor != initialColor;

          Future<void> saveGoal() async {
            if (!formKey.currentState!.validate()) return;
            final repo = ref.read(financeRepositoryProvider);
            final amount = Formatters.parseRupiah(targetCtrl.text);
            if (existing == null) {
              final isPro = ref.read(isProPlanProvider);
              final existingGoals = await repo.getSavingGoals();
              if (!AppPlanLimits.canAddSavingGoal(
                existingGoals.length,
                isPro: isPro,
              )) {
                final s = ref.read(appStringsProvider);
                if (ctx.mounted) {
                  await showProUpgradeSheet(
                    ctx,
                    ref,
                    reason: s.tr(
                      'Paket Free maksimal ${AppPlanLimits.freeMaxSavingGoals} target tabungan. Upgrade ke fimo Pro untuk membuat target tabungan tanpa batas.',
                      'Free plan allows up to ${AppPlanLimits.freeMaxSavingGoals} saving goals. Upgrade to fimo Pro for unlimited saving goals.',
                    ),
                  );
                }
                return;
              }
              await repo.createSavingGoal(
                name: nameCtrl.text,
                targetAmount: amount,
                notes: notesCtrl.text,
                colorHex: selectedColor,
              );
            } else {
              await repo.updateSavingGoal(
                id: existing.id,
                name: nameCtrl.text,
                targetAmount: amount,
                notes: notesCtrl.text,
                colorHex: selectedColor,
              );
            }
            notifyDataChanged(
              ref,
              message: ref.read(appStringsProvider).tr(
                    existing == null
                        ? 'Target tabungan "${nameCtrl.text.trim()}" berhasil ditambahkan'
                        : 'Target tabungan berhasil diperbarui',
                    existing == null
                        ? 'Savings goal "${nameCtrl.text.trim()}" created'
                        : 'Savings goal updated',
                  ),
            );
            final tourNotifier = ref.read(appTourProvider.notifier);
            tourNotifier.notifyActionAfterPop(FimoTourEvents.savedSavingGoal);
            if (ctx.mounted) Navigator.pop(ctx);
          }

          return UnsavedChangesScope(
            hasUnsavedChanges: hasGoalChanges,
            strings: ref.read(appStringsProvider),
            isEdit: existing != null,
            onSave: saveGoal,
            child: AlertDialog(
              title: Text(
                  existing == null ? 'Buat Target Saving' : 'Edit Target Saving'),
          content: SingleChildScrollView(
            child: Form(
              key: formKey,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  TextFormField(
                    controller: nameCtrl,
                    textCapitalization: TextCapitalization.words,
                    decoration: const InputDecoration(
                      labelText: 'Nama Target / Plan',
                      hintText: 'Contoh: Nikah, Dana Darurat, DP Rumah',
                    ),
                    validator: (v) =>
                        v == null || v.trim().isEmpty ? 'Wajib diisi' : null,
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: targetCtrl,
                    keyboardType: TextInputType.number,
                    inputFormatters: [ThousandsSeparatorInputFormatter()],
                    decoration: const InputDecoration(
                      labelText: 'Target Nominal',
                      prefixText: 'Rp ',
                    ),
                    validator: (v) => Formatters.parseRupiah(v ?? '') <= 0
                        ? 'Nominal target harus > 0'
                        : null,
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: notesCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Catatan (Opsional)',
                    ),
                  ),
                  const SizedBox(height: 14),
                  const Text('Warna Target:',
                      style: TextStyle(fontWeight: FontWeight.w600)),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: IconCatalog.colorPalette.map((hex) {
                      final isSel = hex == selectedColor;
                      return GestureDetector(
                        onTap: () => setDialogState(() => selectedColor = hex),
                        child: Container(
                          width: 30,
                          height: 30,
                          decoration: BoxDecoration(
                            color: Color(hex),
                            shape: BoxShape.circle,
                            border: isSel
                                ? Border.all(
                                    color: Theme.of(ctx).colorScheme.onSurface,
                                    width: 2.5,
                                  )
                                : null,
                          ),
                          child: isSel
                              ? const Icon(Icons.check,
                                  color: Colors.white, size: 16)
                              : null,
                        ),
                      );
                    }).toList(),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            if (existing != null)
              TextButton(
                onPressed: () async {
                  await ref
                      .read(financeRepositoryProvider)
                      .deleteOrArchiveSavingGoal(existing.id);
                  notifyDataChanged(
                    ref,
                    message: ref.read(appStringsProvider).tr(
                          'Target tabungan "${existing.name}" berhasil dihapus',
                          'Savings goal "${existing.name}" deleted',
                        ),
                    type: ActionFeedbackType.deleted,
                  );
                  if (ctx.mounted) Navigator.pop(ctx);
                },
                style: TextButton.styleFrom(foregroundColor: AppColors.expense),
                child: const Text('Hapus'),
              ),
            TextButton(
              onPressed: () => Navigator.maybePop(ctx),
              child: const Text('Batal'),
            ),
            FilledButton(
              onPressed: saveGoal,
              child: const Text('Simpan'),
            ),
          ],
        ),
      );
      },
      ),
    );
  }

  /// Form Catat Setoran Saving (atau Edit Setoran/Withdraw tunggal) — Deskripsi OPSIONAL.
  Future<void> _openSavingEntryForm(
    BuildContext context,
    WidgetRef ref, {
    DateTime? initialDate,
    int? preselectedGoalId,
    SavingEntryViewItem? existing,
  }) async {
    final goals = await ref.read(financeRepositoryProvider).getSavingGoals();
    final rawBalances =
        await ref.read(financeRepositoryProvider).getPaymentMethodBalances();
    final balances = applyWalletOrder(
      rawBalances,
      ref.read(walletOrderIdsProvider),
      (b) => b.paymentMethod.id,
    );
    final effectiveDefaultWalletId = resolveDefaultWalletId(
      balances.map((b) => b.paymentMethod.id).toList(growable: false),
      ref.read(defaultWalletIdProvider),
    );
    if (!context.mounted) return;

    if (goals.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Buat Target Saving terlebih dahulu (misal: Nikah).'),
        ),
      );
      await _openGoalForm(context, ref);
      return;
    }

    if (balances.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content:
              Text('Tambahkan Dompet Keuangan di Pengaturan terlebih dahulu.'),
        ),
      );
      return;
    }

    final isEditingWithdraw = existing?.entry.entryType == 'withdraw';
    final formKey = GlobalKey<FormState>();
    var selectedDate = existing != null
        ? DateTime.parse(existing.entry.date)
        : (initialDate ?? DateTime.now());
    var selectedGoalId = existing?.entry.savingGoalId ??
        preselectedGoalId ??
        goals.first.id;
    var selectedPmId = existing?.entry.paymentMethodId ??
        effectiveDefaultWalletId ??
        balances.first.paymentMethod.id;
    final descCtrl = TextEditingController(
      text: existing?.entry.description ?? '',
    );
    final amountCtrl = TextEditingController(
      text: existing != null ? Formatters.plainNumber(existing.entry.amount) : '',
    );
    final initialDateIso = Formatters.isoDate(selectedDate);
    final initialGoalId = selectedGoalId;
    final initialPmId = selectedPmId;
    final initialDesc = descCtrl.text.trim();
    final initialAmount = existing?.entry.amount ?? 0;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) {
          final selectedBalance = balances
              .where((b) => b.paymentMethod.id == selectedPmId)
              .firstOrNull;
          final enteredAmount = Formatters.parseRupiah(amountCtrl.text);
          final exceedsFree = !isEditingWithdraw &&
              selectedBalance != null &&
              enteredAmount > selectedBalance.freeBalance &&
              existing == null;

          bool hasEntryChanges() =>
              Formatters.parseRupiah(amountCtrl.text) != initialAmount ||
              descCtrl.text.trim() != initialDesc ||
              Formatters.isoDate(selectedDate) != initialDateIso ||
              selectedGoalId != initialGoalId ||
              selectedPmId != initialPmId;

          Future<void> saveEntry() async {
            if (!formKey.currentState!.validate()) return;
            try {
              final repo = ref.read(financeRepositoryProvider);
              final amt = Formatters.parseRupiah(amountCtrl.text);
              if (existing == null) {
                await repo.addSavingEntry(
                  date: selectedDate,
                  description: descCtrl.text,
                  savingGoalId: selectedGoalId,
                  amount: amt,
                  paymentMethodId: selectedPmId,
                );
              } else {
                await repo.updateSavingEntry(
                  id: existing.entry.id,
                  date: selectedDate,
                  description: descCtrl.text,
                  savingGoalId: selectedGoalId,
                  amount: amt,
                  paymentMethodId: selectedPmId,
                );
              }
              notifyDataChanged(
                ref,
                message: ref.read(appStringsProvider).tr(
                      existing == null
                          ? 'Setoran tabungan ${Formatters.rupiah(amt)} berhasil disimpan'
                          : 'Perubahan catatan tabungan berhasil disimpan',
                      existing == null
                          ? 'Savings deposit ${Formatters.rupiah(amt)} saved'
                          : 'Savings record updated',
                    ),
              );
              final tourNotifier = ref.read(appTourProvider.notifier);
              tourNotifier
                  .notifyActionAfterPop(FimoTourEvents.savedSavingDeposit);
              if (ctx.mounted) Navigator.pop(ctx);
            } on FinanceValidationException catch (e) {
              if (ctx.mounted) {
                ScaffoldMessenger.of(ctx).showSnackBar(
                  SnackBar(
                    content: Text(e.message),
                    backgroundColor: AppColors.expense,
                  ),
                );
              }
            }
          }

          return UnsavedChangesScope(
            hasUnsavedChanges: hasEntryChanges,
            strings: ref.read(appStringsProvider),
            isEdit: existing != null,
            onSave: saveEntry,
            child: KeyboardInsetPadding(
              child: RepaintBoundary(
                child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 14, 20, 24),
                child: Form(
                  key: formKey,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            existing == null
                                ? 'Catat Setoran Saving'
                                : (isEditingWithdraw
                                    ? 'Edit Withdraw Saving'
                                    : 'Edit Setoran Saving'),
                            style: Theme.of(ctx)
                                .textTheme
                                .titleMedium
                                ?.copyWith(fontWeight: FontWeight.w700),
                          ),
                          IconButton(
                            icon: const Icon(Icons.close_rounded),
                            onPressed: () => Navigator.maybePop(ctx),
                          ),
                        ],
                      ),
                    const SizedBox(height: 10),
                    InkWell(
                      borderRadius: BorderRadius.circular(12),
                      onTap: () async {
                        final picked = await showDatePicker(
                          context: ctx,
                          initialDate: selectedDate,
                          firstDate: DateTime(2000),
                          lastDate: DateTime(2100),
                          locale: const Locale('id', 'ID'),
                        );
                        if (picked != null) {
                          setSheetState(() => selectedDate = picked);
                        }
                      },
                      child: InputDecorator(
                        decoration: const InputDecoration(
                          labelText: 'Tanggal',
                          prefixIcon: Icon(Icons.calendar_today_rounded),
                        ),
                        child: Text(Formatters.dateFull(selectedDate)),
                      ),
                    ),
                    const SizedBox(height: 12),
                    FimoDropdownField<int>(
                      initialValue: goals.any((g) => g.id == selectedGoalId)
                          ? selectedGoalId
                          : goals.first.id,
                      decoration: const InputDecoration(
                        labelText: 'Kategori / Target Saving',
                        prefixIcon: Icon(Icons.flag_rounded),
                      ),
                      items: goals
                          .map(
                            (g) => DropdownMenuItem(
                              value: g.id,
                              child: Text(
                                '${g.name} (Target ${Formatters.compactRupiah(g.targetAmount)})',
                              ),
                            ),
                          )
                          .toList(),
                      onChanged: (v) {
                        if (v != null) setSheetState(() => selectedGoalId = v);
                      },
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: amountCtrl,
                      keyboardType: TextInputType.number,
                      inputFormatters: [ThousandsSeparatorInputFormatter()],
                      decoration: InputDecoration(
                        labelText: isEditingWithdraw
                            ? 'Nominal Withdraw'
                            : 'Nominal Saving',
                        prefixText: 'Rp ',
                      ),
                      onChanged: (_) => setSheetState(() {}),
                      validator: (v) => Formatters.parseRupiah(v ?? '') <= 0
                          ? 'Nominal harus lebih dari 0'
                          : null,
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: descCtrl,
                      textCapitalization: TextCapitalization.sentences,
                      decoration: const InputDecoration(
                        labelText: 'Deskripsi (Opsional)',
                        hintText: 'Boleh dikosongkan...',
                        prefixIcon: Icon(Icons.description_outlined),
                      ),
                    ),
                    const SizedBox(height: 12),
                    FimoDropdownField<int>(
                      initialValue: balances
                              .any((b) => b.paymentMethod.id == selectedPmId)
                          ? selectedPmId
                          : balances.first.paymentMethod.id,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'Dompet Keuangan (Tempat Uang Disimpan)',
                        prefixIcon: Icon(Icons.account_balance_wallet_rounded),
                      ),
                      items: balances.map((b) {
                        final isDef =
                            b.paymentMethod.id == effectiveDefaultWalletId;
                        final defaultTag = isDef ? 'Default • ' : '';
                        return DropdownMenuItem(
                          value: b.paymentMethod.id,
                          child: Text(
                            '${b.paymentMethod.name} (${defaultTag}Bebas: ${Formatters.rupiah(b.freeBalance)})',
                            overflow: TextOverflow.ellipsis,
                          ),
                        );
                      }).toList(),
                      onChanged: (v) {
                        if (v != null) setSheetState(() => selectedPmId = v);
                      },
                    ),
                    if (exceedsFree) ...[
                      const SizedBox(height: 8),
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: AppColors.warning.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          'Info: Nominal saving melebihi saldo bebas di ${selectedBalance.paymentMethod.name} (${Formatters.rupiah(selectedBalance.freeBalance)}). Pastikan saldo awal / pemasukan sudah dicatat.',
                          style: const TextStyle(
                            fontSize: 12,
                            color: AppColors.warning,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                    const SizedBox(height: 18),
                    FilledButton.icon(
                      onPressed: saveEntry,
                      icon: const Icon(Icons.check_rounded),
                      label: Text(
                        existing == null ? 'Simpan Saving' : 'Simpan Perubahan',
                      ),
                    ),
                  ],
                ),
              ),
            ),
            ),
            ),
          );
        },
      ),
    );
  }

  /// Form Withdraw Saving: mendukung pilih MULTIPLE payment method sekaligus!
  Future<void> _openWithdrawForm(
    BuildContext context,
    WidgetRef ref, {
    int? preselectedGoalId,
  }) async {
    final allSummaries =
        await ref.read(financeRepositoryProvider).getSavingGoalSummaries();
    final rawPaymentMethods =
        await ref.read(financeRepositoryProvider).getPaymentMethods();
    final allPaymentMethods = applyWalletOrder(
      rawPaymentMethods,
      ref.read(walletOrderIdsProvider),
      (m) => m.id,
    );
    if (!context.mounted) return;

    final goalsWithBalance =
        allSummaries.where((g) => g.currentSaved > 0 && g.methodSplits.isNotEmpty).toList();

    if (goalsWithBalance.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Belum ada saldo saving yang bisa di-withdraw.'),
        ),
      );
      return;
    }

    var selectedGoalId = preselectedGoalId != null &&
            goalsWithBalance.any((g) => g.goal.id == preselectedGoalId)
        ? preselectedGoalId
        : goalsWithBalance.first.goal.id;
    var selectedDate = DateTime.now();
    var deductsRealBalance = true;
    int? destinationPaymentMethodId; // null = tetap di payment method asal
    final descCtrl = TextEditingController();

    // Map per goalId -> per paymentMethodId -> selected & nominal controller
    final selectedMethodIds = <int>{};
    final amountControllers = <int, TextEditingController>{};

    void resetSplitsForGoal(SavingGoalSummary summary) {
      for (final c in amountControllers.values) {
        c.dispose();
      }
      amountControllers.clear();
      selectedMethodIds.clear();
      for (final split in summary.methodSplits) {
        amountControllers[split.paymentMethod.id] = TextEditingController();
      }
      // Otomatis centang payment method pertama agar cepat dipakai
      if (summary.methodSplits.isNotEmpty) {
        selectedMethodIds.add(summary.methodSplits.first.paymentMethod.id);
      }
    }

    resetSplitsForGoal(
      goalsWithBalance.firstWhere((g) => g.goal.id == selectedGoalId),
    );

    String? inlineError;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) {
          final currentGoalSummary =
              goalsWithBalance.firstWhere((g) => g.goal.id == selectedGoalId);

          var totalWithdraw = 0;
          var hasOverflowError = false;
          for (final split in currentGoalSummary.methodSplits) {
            final pmId = split.paymentMethod.id;
            if (!selectedMethodIds.contains(pmId)) continue;
            final amt =
                Formatters.parseRupiah(amountControllers[pmId]?.text ?? '');
            totalWithdraw += amt;
            if (amt > split.amount) {
              hasOverflowError = true;
            }
          }

          bool hasWithdrawChanges() {
            if (descCtrl.text.trim().isNotEmpty) return true;
            for (final c in amountControllers.values) {
              if (Formatters.parseRupiah(c.text) > 0) return true;
            }
            return false;
          }

          Future<void> saveWithdraw() async {
            if (hasOverflowError) return;
            final splits = <SavingWithdrawSplitInput>[];
            for (final split in currentGoalSummary.methodSplits) {
              final pmId = split.paymentMethod.id;
              if (!selectedMethodIds.contains(pmId)) continue;
              final amt = Formatters.parseRupiah(
                amountControllers[pmId]?.text ?? '',
              );
              if (amt <= 0) {
                setSheetState(() {
                  inlineError =
                      'Isi nominal withdraw (> 0) untuk ${split.paymentMethod.name} atau hapus centangnya.';
                });
                return;
              }
              splits.add(
                SavingWithdrawSplitInput(
                  paymentMethodId: pmId,
                  amount: amt,
                ),
              );
            }

            if (splits.isEmpty) {
              setSheetState(() {
                inlineError = 'Pilih minimal 1 dompet keuangan untuk withdraw.';
              });
              return;
            }

            try {
              await ref.read(financeRepositoryProvider).addSavingWithdraws(
                    date: selectedDate,
                    description: descCtrl.text,
                    savingGoalId: selectedGoalId,
                    splits: splits,
                    deductsRealBalance: deductsRealBalance,
                    destinationPaymentMethodId: deductsRealBalance
                        ? null
                        : destinationPaymentMethodId,
                  );
              notifyDataChanged(
                ref,
                message: ref.read(appStringsProvider).tr(
                      deductsRealBalance
                          ? 'Penarikan tabungan berhasil disimpan'
                          : 'Saldo tabungan berhasil dipindahkan ke saldo bebas',
                      deductsRealBalance
                          ? 'Savings withdrawal saved'
                          : 'Savings moved back to free balance',
                    ),
              );
              if (ctx.mounted) Navigator.pop(ctx);
            } on FinanceValidationException catch (e) {
              setSheetState(() => inlineError = e.message);
            }
          }

          return UnsavedChangesScope(
            hasUnsavedChanges: hasWithdrawChanges,
            strings: ref.read(appStringsProvider),
            isEdit: false,
            onSave: saveWithdraw,
            child: DraggableScrollableSheet(
              expand: false,
              initialChildSize: 0.8,
              maxChildSize: 0.95,
              builder: (ctx, scrollCtrl) => KeyboardInsetPadding(
                horizontal: 20,
                top: 14,
                extraBottom: 20,
                child: RepaintBoundary(
                  child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Text(
                            'Withdraw Saldo Saving',
                            style: Theme.of(ctx)
                                .textTheme
                                .titleMedium
                                ?.copyWith(fontWeight: FontWeight.w700),
                          ),
                        ),
                        IconButton(
                          icon: const Icon(Icons.close_rounded),
                          onPressed: () => Navigator.maybePop(ctx),
                        ),
                      ],
                    ),
                  // 2 Mode Withdraw Jelas: Pengeluaran vs Pindah ke Saldo Bebas
                  SegmentedButton<bool>(
                    showSelectedIcon: false,
                    segments: const [
                      ButtonSegment(
                        value: true,
                        label: Text('Pengeluaran'),
                        icon: Icon(Icons.north_east_rounded, size: 16),
                      ),
                      ButtonSegment(
                        value: false,
                        label: Text('Ke Saldo Bebas'),
                        icon: Icon(Icons.account_balance_wallet_rounded,
                            size: 16),
                      ),
                    ],
                    selected: {deductsRealBalance},
                    onSelectionChanged: (set) {
                      setSheetState(() {
                        deductsRealBalance = set.first;
                        if (deductsRealBalance) {
                          destinationPaymentMethodId = null;
                        }
                      });
                    },
                  ),
                  const SizedBox(height: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 12, vertical: 9),
                    decoration: BoxDecoration(
                      color: (deductsRealBalance
                              ? AppColors.expense
                              : AppColors.needs)
                          .withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: (deductsRealBalance
                                ? AppColors.expense
                                : AppColors.needs)
                            .withValues(alpha: 0.22),
                      ),
                    ),
                    child: Text(
                      deductsRealBalance
                          ? 'Mode Pengeluaran: Memotong saldo real & saldo saving, otomatis masuk Total Pengeluaran Dashboard (tanpa Needs/Wants).'
                          : 'Mode Ke Saldo Bebas: Melepas dana saving menjadi saldo bebas (bisa tetap di kartu asal atau langsung pindah ke kartu/kas tujuan tanpa dihitung sebagai pengeluaran).',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: deductsRealBalance
                            ? AppColors.expense
                            : AppColors.needs,
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Expanded(
                    child: ListView(
                      controller: scrollCtrl,
                      children: [
                        // Tujuan Saldo Bebas (khusus Mode 2: Ke Saldo Bebas)
                        if (!deductsRealBalance) ...[
                          FimoDropdownField<int?>(
                            initialValue: destinationPaymentMethodId,
                            isExpanded: true,
                            decoration: const InputDecoration(
                              labelText: 'Tujuan Saldo Bebas',
                              prefixIcon: Icon(Icons.swap_horiz_rounded),
                            ),
                            items: [
                              const DropdownMenuItem<int?>(
                                value: null,
                                child: Text(
                                  'Tetap di kartu / dompet keuangan asal',
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              ...allPaymentMethods.map(
                                (pm) => DropdownMenuItem<int?>(
                                  value: pm.id,
                                  child: Text(
                                    'Pindah ke ${pm.name}',
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ),
                            ],
                            onChanged: (v) => setSheetState(
                              () => destinationPaymentMethodId = v,
                            ),
                          ),
                          const SizedBox(height: 12),
                        ],
                        // Tanggal
                        InkWell(
                          borderRadius: BorderRadius.circular(12),
                          onTap: () async {
                            final picked = await showDatePicker(
                              context: ctx,
                              initialDate: selectedDate,
                              firstDate: DateTime(2000),
                              lastDate: DateTime(2100),
                              locale: const Locale('id', 'ID'),
                            );
                            if (picked != null) {
                              setSheetState(() => selectedDate = picked);
                            }
                          },
                          child: InputDecorator(
                            decoration: const InputDecoration(
                              labelText: 'Tanggal Withdraw',
                              prefixIcon: Icon(Icons.calendar_today_rounded),
                            ),
                            child: Text(Formatters.dateFull(selectedDate)),
                          ),
                        ),
                        const SizedBox(height: 12),

                        // Pilih Target Saving
                        FimoDropdownField<int>(
                          initialValue: selectedGoalId,
                          isExpanded: true,
                          decoration: const InputDecoration(
                            labelText: 'Target / Kategori Saving',
                            prefixIcon: Icon(Icons.flag_rounded),
                          ),
                          items: goalsWithBalance
                              .map(
                                (g) => DropdownMenuItem(
                                  value: g.goal.id,
                                  child: Text(
                                    '${g.goal.name} (Tersedia: ${Formatters.rupiah(g.currentSaved)})',
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              )
                              .toList(),
                          onChanged: (v) {
                            if (v == null || v == selectedGoalId) return;
                            setSheetState(() {
                              selectedGoalId = v;
                              inlineError = null;
                              resetSplitsForGoal(
                                goalsWithBalance
                                    .firstWhere((g) => g.goal.id == v),
                              );
                            });
                          },
                        ),
                        const SizedBox(height: 12),

                        // Deskripsi Optional
                        TextField(
                          controller: descCtrl,
                          textCapitalization: TextCapitalization.sentences,
                          decoration: const InputDecoration(
                            labelText: 'Deskripsi (Opsional)',
                            hintText: 'Boleh dikosongkan...',
                            prefixIcon: Icon(Icons.description_outlined),
                          ),
                        ),
                        const SizedBox(height: 16),

                        // Pilih Multiple Payment Method + Nominal masing-masing
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Expanded(
                              child: Text(
                                'Pilih Sumber Dompet Keuangan (Bisa Multiple):',
                                style: Theme.of(ctx)
                                    .textTheme
                                    .titleSmall
                                    ?.copyWith(fontWeight: FontWeight.w700),
                              ),
                            ),
                            if (currentGoalSummary.methodSplits.length > 1)
                              TextButton(
                                onPressed: () {
                                  setSheetState(() {
                                    final allSelected =
                                        selectedMethodIds.length ==
                                            currentGoalSummary
                                                .methodSplits.length;
                                    if (allSelected) {
                                      selectedMethodIds.clear();
                                    } else {
                                      for (final s
                                          in currentGoalSummary.methodSplits) {
                                        selectedMethodIds
                                            .add(s.paymentMethod.id);
                                      }
                                    }
                                    inlineError = null;
                                  });
                                },
                                child: Text(
                                  selectedMethodIds.length ==
                                          currentGoalSummary.methodSplits.length
                                      ? 'Batal Semua'
                                      : 'Pilih Semua',
                                ),
                              ),
                          ],
                        ),
                        const SizedBox(height: 6),

                        ...currentGoalSummary.methodSplits.map((split) {
                          final pm = split.paymentMethod;
                          final isChecked = selectedMethodIds.contains(pm.id);
                          final ctrl = amountControllers[pm.id]!;
                          final val = Formatters.parseRupiah(ctrl.text);
                          final over = isChecked && val > split.amount;

                          return Card(
                            margin: const EdgeInsets.only(bottom: 10),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                              side: BorderSide(
                                color: over
                                    ? AppColors.expense
                                    : (isChecked
                                        ? AppColors.warning
                                        : Theme.of(ctx).dividerColor),
                                width: isChecked ? 1.6 : 1,
                              ),
                            ),
                            child: Padding(
                              padding: const EdgeInsets.all(12),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  CheckboxListTile(
                                    contentPadding: EdgeInsets.zero,
                                    dense: true,
                                    controlAffinity:
                                        ListTileControlAffinity.leading,
                                    value: isChecked,
                                    onChanged: (checked) {
                                      setSheetState(() {
                                        if (checked == true) {
                                          selectedMethodIds.add(pm.id);
                                        } else {
                                          selectedMethodIds.remove(pm.id);
                                        }
                                        inlineError = null;
                                      });
                                    },
                                    title: Text(
                                      pm.name,
                                      style: const TextStyle(
                                          fontWeight: FontWeight.w700),
                                    ),
                                    subtitle: Text(
                                      'Tersedia: ${Formatters.rupiah(split.amount)}',
                                      style: TextStyle(
                                        color: AppColors.saving,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                    secondary: CircleAvatar(
                                      radius: 16,
                                      backgroundColor: Color(pm.colorHex)
                                          .withValues(alpha: 0.14),
                                      child: Icon(
                                        IconCatalog.fromName(pm.iconName),
                                        size: 16,
                                        color: Color(pm.colorHex),
                                      ),
                                    ),
                                  ),
                                  if (isChecked) ...[
                                    const SizedBox(height: 8),
                                    Row(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Expanded(
                                          child: TextField(
                                            controller: ctrl,
                                            keyboardType: TextInputType.number,
                                            inputFormatters: [
                                              ThousandsSeparatorInputFormatter(),
                                            ],
                                            decoration: InputDecoration(
                                              labelText:
                                                  'Nominal ambil dari ${pm.name}',
                                              prefixText: 'Rp ',
                                              isDense: true,
                                              errorText: over
                                                  ? 'Maks. ${Formatters.rupiah(split.amount)}'
                                                  : null,
                                            ),
                                            onChanged: (_) => setSheetState(
                                                () => inlineError = null),
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        OutlinedButton(
                                          onPressed: () {
                                            setSheetState(() {
                                              ctrl.text = Formatters.plainNumber(
                                                  split.amount);
                                              inlineError = null;
                                            });
                                          },
                                          child: const Text('Maks'),
                                        ),
                                      ],
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          );
                        }),

                        if (inlineError != null) ...[
                          const SizedBox(height: 6),
                          Text(
                            inlineError!,
                            style: const TextStyle(
                              color: AppColors.expense,
                              fontWeight: FontWeight.w600,
                              fontSize: 12.5,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 14, vertical: 10),
                    decoration: BoxDecoration(
                      color: AppColors.warning.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'Total Withdraw (${selectedMethodIds.length} method)',
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                        Text(
                          Formatters.rupiah(totalWithdraw),
                          style: const TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 16,
                            color: AppColors.warning,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),
                  FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.warning,
                      foregroundColor: Colors.white,
                    ),
                    onPressed: hasOverflowError ? null : saveWithdraw,
                    icon: const Icon(Icons.output_rounded),
                    label: const Text('Simpan Withdraw'),
                  ),
                ],
              ),
            ),
            ),
            ),
          );
        },
      ),
    );

    descCtrl.dispose();
    for (final c in amountControllers.values) {
      c.dispose();
    }
  }

  /// Form Pindah Saldo Saving berdasarkan Payment Method (misal BCA -> Mandiri)
  Future<void> _openTransferSavingForm(
    BuildContext context,
    WidgetRef ref, {
    int? preselectedGoalId,
  }) async {
    final repo = ref.read(financeRepositoryProvider);
    final allSummaries = await repo.getSavingGoalSummaries();
    final rawMethods = await repo.getPaymentMethods();
    final allMethods = applyWalletOrder(
      rawMethods,
      ref.read(walletOrderIdsProvider),
      (m) => m.id,
    );
    if (!context.mounted) return;

    final goalsWithBalance = allSummaries
        .where((g) => g.currentSaved > 0 && g.methodSplits.isNotEmpty)
        .toList();

    if (goalsWithBalance.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Belum ada saldo saving untuk dipindahkan.'),
        ),
      );
      return;
    }

    if (allMethods.length < 2) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
              'Minimal dibutuhkan 2 dompet keuangan aktif untuk memindahkan saldo saving.'),
        ),
      );
      return;
    }

    var selectedGoalId = preselectedGoalId != null &&
            goalsWithBalance.any((g) => g.goal.id == preselectedGoalId)
        ? preselectedGoalId
        : goalsWithBalance.first.goal.id;
    var selectedDate = DateTime.now();
    var moveRealBalance = true;

    SavingGoalSummary currentGoal() =>
        goalsWithBalance.firstWhere((g) => g.goal.id == selectedGoalId);

    var fromMethodId = currentGoal().methodSplits.first.paymentMethod.id;
    var toMethodId =
        allMethods.firstWhere((m) => m.id != fromMethodId).id;

    final amountCtrl = TextEditingController();
    final descCtrl = TextEditingController();
    final formKey = GlobalKey<FormState>();

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) {
          final goalSummary = currentGoal();
          final splits = goalSummary.methodSplits;
          if (!splits.any((s) => s.paymentMethod.id == fromMethodId)) {
            fromMethodId = splits.first.paymentMethod.id;
          }
          final fromSplit =
              splits.firstWhere((s) => s.paymentMethod.id == fromMethodId);
          final destCandidates =
              allMethods.where((m) => m.id != fromMethodId).toList();
          if (!destCandidates.any((m) => m.id == toMethodId) &&
              destCandidates.isNotEmpty) {
            toMethodId = destCandidates.first.id;
          }

          bool hasTransferChanges() =>
              Formatters.parseRupiah(amountCtrl.text) > 0 ||
              descCtrl.text.trim().isNotEmpty;

          Future<void> saveTransfer() async {
            if (!formKey.currentState!.validate()) return;
            try {
              await repo.transferSavingBetweenMethods(
                date: selectedDate,
                description: descCtrl.text,
                savingGoalId: selectedGoalId,
                fromPaymentMethodId: fromMethodId,
                toPaymentMethodId: toMethodId,
                amount: Formatters.parseRupiah(amountCtrl.text),
                moveRealBalance: moveRealBalance,
              );
              notifyDataChanged(
                ref,
                message: ref.read(appStringsProvider).tr(
                      'Saldo tabungan berhasil dipindahkan antar dompet',
                      'Savings balance moved between wallets',
                    ),
              );
              if (ctx.mounted) Navigator.pop(ctx);
            } on FinanceValidationException catch (e) {
              if (ctx.mounted) {
                ScaffoldMessenger.of(ctx).showSnackBar(
                  SnackBar(
                    content: Text(e.message),
                    backgroundColor: AppColors.expense,
                  ),
                );
              }
            }
          }

          return UnsavedChangesScope(
            hasUnsavedChanges: hasTransferChanges,
            strings: ref.read(appStringsProvider),
            isEdit: false,
            onSave: saveTransfer,
            child: KeyboardInsetPadding(
              child: RepaintBoundary(
                child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 14, 20, 24),
                child: Form(
                  key: formKey,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Expanded(
                            child: Text(
                              'Pindah Saldo Saving antar Kartu',
                              style: Theme.of(ctx)
                                  .textTheme
                                  .titleMedium
                                  ?.copyWith(fontWeight: FontWeight.w800),
                            ),
                          ),
                          IconButton(
                            icon: const Icon(Icons.close_rounded),
                            onPressed: () => Navigator.maybePop(ctx),
                          ),
                        ],
                      ),
                    Text(
                      'Pindahkan lokasi penyimpanan saldo saving dari satu dompet keuangan ke dompet keuangan lain.',
                      style: Theme.of(ctx).textTheme.bodySmall?.copyWith(
                            color: Theme.of(ctx).colorScheme.onSurfaceVariant,
                          ),
                    ),
                    const SizedBox(height: 12),

                    // Tanggal
                    InkWell(
                      borderRadius: BorderRadius.circular(14),
                      onTap: () async {
                        final picked = await showDatePicker(
                          context: ctx,
                          initialDate: selectedDate,
                          firstDate: DateTime(2000),
                          lastDate: DateTime(2100),
                          locale: const Locale('id', 'ID'),
                        );
                        if (picked != null) {
                          setSheetState(() => selectedDate = picked);
                        }
                      },
                      child: InputDecorator(
                        decoration: const InputDecoration(
                          labelText: 'Tanggal',
                          prefixIcon: Icon(Icons.calendar_today_rounded),
                        ),
                        child: Text(Formatters.dateFull(selectedDate)),
                      ),
                    ),
                    const SizedBox(height: 12),

                    // Pilih Target Saving
                    FimoDropdownField<int>(
                      initialValue: selectedGoalId,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'Target Saving',
                        prefixIcon: Icon(Icons.flag_rounded),
                      ),
                      items: goalsWithBalance
                          .map(
                            (g) => DropdownMenuItem(
                              value: g.goal.id,
                              child: Text(
                                '${g.goal.name} (Total: ${Formatters.rupiah(g.currentSaved)})',
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          )
                          .toList(),
                      onChanged: (v) {
                        if (v != null) {
                          setSheetState(() {
                            selectedGoalId = v;
                            final nextSplits = goalsWithBalance
                                .firstWhere((g) => g.goal.id == v)
                                .methodSplits;
                            fromMethodId = nextSplits.first.paymentMethod.id;
                          });
                        }
                      },
                    ),
                    const SizedBox(height: 12),

                    // Dari Payment Method
                    FimoDropdownField<int>(
                      key: ValueKey('from_${selectedGoalId}_$fromMethodId'),
                      initialValue: fromMethodId,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'Dari Dompet Keuangan',
                        prefixIcon: Icon(Icons.account_balance_wallet_outlined),
                      ),
                      items: splits
                          .map(
                            (s) => DropdownMenuItem(
                              value: s.paymentMethod.id,
                              child: Text(
                                '${s.paymentMethod.name} (Tersedia: ${Formatters.rupiah(s.amount)})',
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          )
                          .toList(),
                      onChanged: (v) {
                        if (v != null) setSheetState(() => fromMethodId = v);
                      },
                    ),
                    const SizedBox(height: 12),

                    // Ke Payment Method Tujuan
                    FimoDropdownField<int>(
                      key: ValueKey('to_${fromMethodId}_$toMethodId'),
                      initialValue: toMethodId,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'Ke Dompet Keuangan Tujuan',
                        prefixIcon: Icon(Icons.swap_horiz_rounded),
                      ),
                      items: destCandidates
                          .map(
                            (m) => DropdownMenuItem(
                              value: m.id,
                              child: Text(
                                '${m.name} (${m.cardType})',
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          )
                          .toList(),
                      onChanged: (v) {
                        if (v != null) setSheetState(() => toMethodId = v);
                      },
                    ),
                    const SizedBox(height: 12),

                    // Nominal + Tombol Maks
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: TextFormField(
                            controller: amountCtrl,
                            keyboardType: TextInputType.number,
                            inputFormatters: [
                              ThousandsSeparatorInputFormatter(),
                            ],
                            decoration: const InputDecoration(
                              labelText: 'Nominal Pindah',
                              prefixText: 'Rp ',
                            ),
                            validator: (v) {
                              final parsed = Formatters.parseRupiah(v ?? '');
                              if (parsed <= 0) {
                                return 'Nominal harus lebih dari 0';
                              }
                              if (parsed > fromSplit.amount) {
                                return 'Maks. ${Formatters.rupiah(fromSplit.amount)}';
                              }
                              return null;
                            },
                          ),
                        ),
                        const SizedBox(width: 8),
                        Padding(
                          padding: const EdgeInsets.only(top: 4),
                          child: OutlinedButton(
                            onPressed: () {
                              setSheetState(() {
                                amountCtrl.text =
                                    Formatters.plainNumber(fromSplit.amount);
                              });
                            },
                            child: const Text('Maks'),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),

                    // Deskripsi Opsional
                    TextField(
                      controller: descCtrl,
                      textCapitalization: TextCapitalization.sentences,
                      decoration: const InputDecoration(
                        labelText: 'Deskripsi (Opsional)',
                        hintText: 'Contoh: Pindah ke rekening tabungan',
                        prefixIcon: Icon(Icons.description_outlined),
                      ),
                    ),
                    const SizedBox(height: 12),

                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 4),
                      decoration: BoxDecoration(
                        color: const Color(0xFF0EA5E9).withValues(alpha: 0.08),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color:
                              const Color(0xFF0EA5E9).withValues(alpha: 0.25),
                        ),
                      ),
                      child: SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        dense: true,
                        title: const Text(
                          'Sekalian pindahkan saldo real rekening',
                          style: TextStyle(
                              fontWeight: FontWeight.w700, fontSize: 13),
                        ),
                        subtitle: Text(
                          moveRealBalance
                              ? 'Saldo real asal berkurang & saldo real tujuan bertambah (seperti transfer bank)'
                              : 'Hanya memindahkan catatan alokasi saving tanpa mengubah saldo real kedua kartu',
                          style: const TextStyle(fontSize: 11.5),
                        ),
                        value: moveRealBalance,
                        onChanged: (v) =>
                            setSheetState(() => moveRealBalance = v),
                      ),
                    ),
                    const SizedBox(height: 18),

                    FilledButton.icon(
                      onPressed: saveTransfer,
                      icon: const Icon(Icons.swap_horiz_rounded),
                      label: const Text('Simpan Pindah Saving'),
                    ),
                  ],
                ),
              ),
            ),
            ),
            ),
          );
        },
      ),
    );

    amountCtrl.dispose();
    descCtrl.dispose();
  }

  Future<void> _deleteSavingEntry(
    BuildContext context,
    WidgetRef ref,
    SavingEntryViewItem item,
  ) async {
    try {
      await ref
          .read(financeRepositoryProvider)
          .deleteSavingEntry(item.entry.id);
      notifyDataChanged(
        ref,
        message: ref.read(appStringsProvider).tr(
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
  }

  Future<void> _showGoalDetail(
    BuildContext context,
    WidgetRef ref,
    SavingGoalSummary summary,
  ) async {
    final repo = ref.read(financeRepositoryProvider);
    final entries =
        await repo.getSavingEntryViewItems(savingGoalId: summary.goal.id);
    final usages = await repo.getTransactionViewItems(
      type: 'expense',
      savingGoalId: summary.goal.id,
    );
    if (!context.mounted) return;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.72,
        maxChildSize: 0.92,
        builder: (ctx, scrollCtrl) => Padding(
          padding: const EdgeInsets.all(20),
          child: ListView(
            controller: scrollCtrl,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Text(
                      summary.goal.name,
                      style: Theme.of(ctx)
                          .textTheme
                          .titleLarge
                          ?.copyWith(fontWeight: FontWeight.w800),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.edit_rounded),
                    onPressed: () {
                      Navigator.pop(ctx);
                      _openGoalForm(context, ref, existing: summary.goal);
                    },
                  ),
                ],
              ),
              if (summary.goal.notes != null) ...[
                Text(summary.goal.notes!),
                const SizedBox(height: 8),
              ],
              const SizedBox(height: 8),
              Text(
                'Terkumpul: ${Formatters.rupiah(summary.currentSaved)} / ${Formatters.rupiah(summary.goal.targetAmount)}',
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
              Text(
                'Sisa Target: ${Formatters.rupiah(summary.remainingTarget)}  •  Withdraw: ${Formatters.rupiah(summary.totalWithdrawn)}  •  Dipakai Expenses: ${Formatters.rupiah(summary.totalUsed)}',
              ),
              const SizedBox(height: 12),
              const Text(
                'Split Tersimpan di Dompet Keuangan:',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 6),
              if (summary.methodSplits.isEmpty)
                const Text('Belum ada saldo tersimpan.')
              else
                ...summary.methodSplits.map(
                  (s) => ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(
                      IconCatalog.fromName(s.paymentMethod.iconName),
                      color: Color(s.paymentMethod.colorHex),
                    ),
                    title: Text(s.paymentMethod.name),
                    trailing: Text(
                      Formatters.rupiah(s.amount),
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                ),
              const Divider(height: 24),
              Text(
                'Riwayat Setoran & Withdraw (${entries.length})',
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
              ...entries.map((d) {
                final isWd = d.entry.entryType == 'withdraw';
                final isTransfer = d.entry.entryType == 'transfer';
                final isWdOut = isWd && d.entry.deductsRealBalance;
                final pmInfo = d.destinationPaymentMethod != null
                    ? '${d.paymentMethod.name} → ${d.destinationPaymentMethod!.name}'
                    : d.paymentMethod.name;
                final label = isTransfer
                    ? 'PINDAH'
                    : (isWdOut
                        ? 'WD KELUAR'
                        : (isWd ? 'KE SALDO BEBAS' : 'SETOR'));
                final color = isTransfer
                    ? const Color(0xFF0EA5E9)
                    : (isWdOut
                        ? AppColors.expense
                        : (isWd ? AppColors.needs : AppColors.saving));
                return ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  title: Text(d.entry.description),
                  subtitle: Text(
                    '$label • ${Formatters.dateSlashFromIso(d.entry.date)} • $pmInfo',
                  ),
                  trailing: Text(
                    '${isTransfer ? '' : (isWd ? '-' : '+')}${Formatters.rupiah(d.entry.amount)}',
                    style: TextStyle(
                      color: color,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                );
              }),
              const Divider(height: 24),
              Text(
                'Riwayat Pemakaian via Expenses (${usages.length})',
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
              if (usages.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 8),
                  child: Text('Belum pernah dipakai.'),
                )
              else
                ...usages.map(
                  (u) => ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    title: Text(u.transaction.description),
                    subtitle: Text(
                        '${Formatters.dateSlashFromIso(u.transaction.date)} • ${u.category.name} • ${u.paymentMethod.name}'),
                    trailing: Text(
                      '-${Formatters.rupiah(u.transaction.amount)}',
                      style: const TextStyle(
                        color: AppColors.expense,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SavingGoalCard extends StatelessWidget {
  const _SavingGoalCard({
    required this.summary,
    required this.onTap,
    required this.onAddDeposit,
    required this.onWithdraw,
    required this.onTransfer,
    required this.onEdit,
  });

  final SavingGoalSummary summary;
  final VoidCallback onTap;
  final VoidCallback onAddDeposit;
  final VoidCallback? onWithdraw;
  final VoidCallback? onTransfer;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final accent = Color(summary.goal.colorHex);
    final pct = (summary.progress * 100).toStringAsFixed(1);

    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      color: accent.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(Icons.flag_rounded, color: accent, size: 20),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          summary.goal.name,
                          style: theme.textTheme.titleMedium
                              ?.copyWith(fontWeight: FontWeight.w700),
                        ),
                        Text(
                          'Target: ${Formatters.rupiah(summary.goal.targetAmount)}',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Setor ke Target Ini',
                    onPressed: onAddDeposit,
                    icon: const Icon(Icons.add_circle_outline_rounded),
                    color: accent,
                  ),
                  if (onTransfer != null)
                    IconButton(
                      tooltip: 'Pindah Saldo antar Kartu',
                      onPressed: onTransfer,
                      icon: const Icon(Icons.swap_horiz_rounded, size: 20),
                      color: const Color(0xFF0EA5E9),
                    ),
                  if (onWithdraw != null)
                    IconButton(
                      tooltip: 'Withdraw dari Target Ini',
                      onPressed: onWithdraw,
                      icon: const Icon(Icons.output_rounded, size: 20),
                      color: AppColors.warning,
                    ),
                  IconButton(
                    tooltip: 'Edit Target',
                    onPressed: onEdit,
                    icon: const Icon(Icons.edit_outlined, size: 20),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Flexible(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(
                        Formatters.rupiah(summary.currentSaved),
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w800,
                          color: accent,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      summary.isCompleted
                          ? 'Tercapai (100%)'
                          : 'Sisa ${Formatters.rupiah(summary.remainingTarget)} ($pct%)',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.right,
                      style: theme.textTheme.labelMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: summary.isCompleted
                            ? AppColors.income
                            : theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: LinearProgressIndicator(
                  value: summary.progress,
                  minHeight: 8,
                  color: summary.isCompleted ? AppColors.income : accent,
                  backgroundColor: accent.withValues(alpha: 0.14),
                ),
              ),
              if (summary.methodSplits.isNotEmpty) ...[
                const SizedBox(height: 12),
                Text(
                  'Tersimpan di Dompet Keuangan:',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: summary.methodSplits
                      .map(
                        (s) => Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 9, vertical: 5),
                          decoration: BoxDecoration(
                            color: Color(s.paymentMethod.colorHex)
                                .withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            '${s.paymentMethod.name}: ${Formatters.rupiah(s.amount)}',
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                              color: Color(s.paymentMethod.colorHex),
                            ),
                          ),
                        ),
                      )
                      .toList(),
                ),
              ],
              if (summary.totalWithdrawn > 0 || summary.totalUsed > 0) ...[
                const SizedBox(height: 8),
                Wrap(
                  spacing: 12,
                  runSpacing: 4,
                  children: [
                    if (summary.totalWithdrawn > 0)
                      Text(
                        'Withdraw: ${Formatters.rupiah(summary.totalWithdrawn)}',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: AppColors.warning,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    if (summary.totalUsed > 0)
                      Text(
                        'Dipakai Expenses: ${Formatters.rupiah(summary.totalUsed)}',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: AppColors.expense,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _MiniFabAction {
  const _MiniFabAction({
    required this.label,
    required this.icon,
    this.iconWidget,
    required this.color,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final Widget? iconWidget;
  final Color color;
  final VoidCallback onTap;
}

/// Ikon kecil mengambang (+) yang saat diklik memunculkan 2 tombol aksi (Withdraw & Catat Saving).
class _ExpandableMiniActionFab extends StatefulWidget {
  const _ExpandableMiniActionFab({required this.actions});

  final List<_MiniFabAction> actions;

  @override
  State<_ExpandableMiniActionFab> createState() =>
      _ExpandableMiniActionFabState();
}

class _ExpandableMiniActionFabState extends State<_ExpandableMiniActionFab> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        AnimatedSwitcher(
          duration: const Duration(milliseconds: 220),
          transitionBuilder: (child, anim) {
            return FadeTransition(
              opacity: anim,
              child: SlideTransition(
                position: Tween<Offset>(
                  begin: const Offset(0, 0.25),
                  end: Offset.zero,
                ).animate(CurvedAnimation(
                  parent: anim,
                  curve: Curves.easeOutCubic,
                )),
                child: child,
              ),
            );
          },
          child: _expanded
              ? Padding(
                  key: const ValueKey('saving_fab_open'),
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: widget.actions
                        .map(
                          (action) => Padding(
                            padding: const EdgeInsets.only(top: 8),
                            child: Material(
                              color: action.color,
                              borderRadius: BorderRadius.circular(24),
                              elevation: 4,
                              shadowColor:
                                  action.color.withValues(alpha: 0.38),
                              child: InkWell(
                                borderRadius: BorderRadius.circular(24),
                                onTap: () {
                                  setState(() => _expanded = false);
                                  action.onTap();
                                },
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 14,
                                    vertical: 10,
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      action.iconWidget ??
                                          Icon(
                                            action.icon,
                                            color: Colors.white,
                                            size: 18,
                                          ),
                                      const SizedBox(width: 8),
                                      Text(
                                        action.label,
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontWeight: FontWeight.w700,
                                          fontSize: 13,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                        )
                        .toList(),
                  ),
                )
              : const SizedBox.shrink(key: ValueKey('saving_fab_closed')),
        ),
        Builder(
          builder: (ctx) {
            final isDark = Theme.of(ctx).brightness == Brightness.dark;
            return Material(
              color: Colors.transparent,
              shape: const CircleBorder(),
              child: InkWell(
                customBorder: const CircleBorder(),
                onTap: () => setState(() => _expanded = !_expanded),
                child: Container(
                  width: 52,
                  height: 52,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: isDark ? AppColors.primaryLight : Colors.white,
                    border: Border.all(
                      color: isDark
                          ? Colors.white.withValues(alpha: 0.22)
                          : AppColors.lightBorder,
                      width: 1.5,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: isDark
                            ? Colors.black.withValues(alpha: 0.42)
                            : AppColors.primaryDeep.withValues(alpha: 0.22),
                        blurRadius: 14,
                        offset: const Offset(0, 5),
                      ),
                    ],
                  ),
                  child: AnimatedRotation(
                    duration: const Duration(milliseconds: 220),
                    turns: _expanded ? 0.125 : 0.0,
                    child: Icon(
                      Icons.add_rounded,
                      color: isDark
                          ? Theme.of(ctx).colorScheme.onPrimary
                          : AppColors.primaryDeep,
                      size: 27,
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ],
    );
  }
}
