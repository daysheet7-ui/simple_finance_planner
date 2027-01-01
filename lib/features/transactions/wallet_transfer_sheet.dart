import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/fimo_app_tour.dart';
import '../../core/widgets/fimo_dropdown_field.dart';
import '../../core/widgets/keyboard_inset_padding.dart';
import '../../core/widgets/sliding_pill_control.dart';
import '../../core/widgets/unsaved_changes_guard.dart';
import '../../data/database/app_database.dart';
import '../../data/models/finance_models.dart';
import '../../data/repositories/finance_repository.dart';
import '../../providers/app_providers.dart';

/// Bottom sheet khusus untuk menu **Pindah Saldo** antar dompet keuangan.
/// Memindahkan saldo bebas dari Dompet Asal ke Dompet Tujuan secara bersih:
/// TIDAK masuk ke total Pengeluaran maupun Pemasukan.
class WalletTransferSheet extends ConsumerStatefulWidget {
  const WalletTransferSheet({
    super.key,
    this.initialDate,
    this.initialFromMethodId,
    this.existingItem,
  });

  final DateTime? initialDate;
  final int? initialFromMethodId;
  final WalletTransferViewItem? existingItem;

  @override
  ConsumerState<WalletTransferSheet> createState() =>
      _WalletTransferSheetState();
}

class _WalletTransferSheetState extends ConsumerState<WalletTransferSheet> {
  final _formKey = GlobalKey<FormState>();
  final _amountCtrl = TextEditingController();
  final _descCtrl = TextEditingController();

  late DateTime _selectedDate;
  int? _fromMethodId;
  int? _toMethodId;
  bool _recordAsIncome = false;
  int? _incomeCategoryId;
  bool _submitting = false;

  late final String _initialDateIso;
  late final String _initialAmount;
  late final String _initialDesc;
  int? _initialFromId;
  int? _initialToId;
  late final bool _initialRecordAsIncome;
  int? _initialIncomeCategoryId;

  @override
  void initState() {
    super.initState();
    final existing = widget.existingItem;
    if (existing != null) {
      _selectedDate = DateTime.parse(existing.transfer.date);
      _amountCtrl.text = Formatters.plainNumber(existing.transfer.amount);
      _descCtrl.text = existing.transfer.description;
      _fromMethodId = existing.transfer.fromPaymentMethodId;
      _toMethodId = existing.transfer.toPaymentMethodId;
      _recordAsIncome = existing.transfer.incomeCategoryId != null;
      _incomeCategoryId = existing.transfer.incomeCategoryId;
    } else {
      _selectedDate = widget.initialDate ?? DateTime.now();
      _fromMethodId = widget.initialFromMethodId;
    }
    _initialDateIso = Formatters.isoDate(_selectedDate);
    _initialAmount = _amountCtrl.text;
    _initialDesc = _descCtrl.text;
    _initialFromId = _fromMethodId;
    _initialToId = _toMethodId;
    _initialRecordAsIncome = _recordAsIncome;
    _initialIncomeCategoryId = _incomeCategoryId;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      ref
          .read(appTourProvider.notifier)
          .triggerContextualTourIfNeeded(FimoMiniTourIds.transfer);
    });
  }

  @override
  void dispose() {
    _amountCtrl.dispose();
    _descCtrl.dispose();
    super.dispose();
  }

  bool _hasUnsavedChanges() {
    if (_submitting) return false;
    final isEdit = widget.existingItem != null;
    if (!isEdit) {
      return Formatters.parseRupiah(_amountCtrl.text) > 0 ||
          _descCtrl.text.trim().isNotEmpty ||
          Formatters.isoDate(_selectedDate) != _initialDateIso;
    }
    return Formatters.parseRupiah(_amountCtrl.text) !=
            Formatters.parseRupiah(_initialAmount) ||
        _descCtrl.text.trim() != _initialDesc.trim() ||
        Formatters.isoDate(_selectedDate) != _initialDateIso ||
        _fromMethodId != _initialFromId ||
        _toMethodId != _initialToId ||
        _recordAsIncome != _initialRecordAsIncome ||
        (_recordAsIncome && _incomeCategoryId != _initialIncomeCategoryId);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final s = ref.watch(appStringsProvider);
    final balancesAsync = ref.watch(orderedPaymentMethodBalancesAsyncProvider);
    final incomeCatsAsync = ref.watch(incomeCategoriesProvider);
    final explicitDefaultWalletId = ref.watch(defaultWalletIdProvider);
    final balances =
        balancesAsync.valueOrNull ?? const <PaymentMethodBalanceSummary>[];
    final incomeCats = incomeCatsAsync.valueOrNull ?? const <Category>[];
    final effectiveDefaultWalletId = resolveDefaultWalletId(
      balances.map((b) => b.paymentMethod.id).toList(growable: false),
      explicitDefaultWalletId,
    );

    if (_recordAsIncome && incomeCats.isNotEmpty) {
      if (_incomeCategoryId == null ||
          !incomeCats.any((c) => c.id == _incomeCategoryId)) {
        _incomeCategoryId = incomeCats.first.id;
      }
    }

    if (balances.isNotEmpty) {
      if (_fromMethodId == null ||
          !balances.any((b) => b.paymentMethod.id == _fromMethodId)) {
        _fromMethodId =
            effectiveDefaultWalletId ?? balances.first.paymentMethod.id;
      }
      if (balances.length >= 2 &&
          (_toMethodId == null ||
              _toMethodId == _fromMethodId ||
              !balances.any((b) => b.paymentMethod.id == _toMethodId))) {
        _toMethodId = balances
            .firstWhere((b) => b.paymentMethod.id != _fromMethodId)
            .paymentMethod
            .id;
      }
    }

    final isEdit = widget.existingItem != null;

    return UnsavedChangesScope(
      hasUnsavedChanges: _hasUnsavedChanges,
      strings: s,
      isEdit: isEdit,
      onSave: _submit,
      child: KeyboardInsetPadding(
        child: RepaintBoundary(
          child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 24),
          child: Form(
            key: _formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Container(
                      width: 34,
                      height: 34,
                      decoration: BoxDecoration(
                        color: const Color(0xFF0284C7).withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: const Icon(
                        Icons.swap_horiz_rounded,
                        color: Color(0xFF0284C7),
                        size: 20,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        isEdit
                            ? s.tr('Ubah Pindah Saldo', 'Edit Wallet Transfer')
                            : s.tr('Pindah Saldo', 'Transfer Balance'),
                        style: theme.textTheme.titleMedium
                            ?.copyWith(fontWeight: FontWeight.w800),
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.close_rounded),
                      onPressed: () => Navigator.maybePop(context),
                    ),
                  ],
                ),
                const SizedBox(height: 10),

                // Pilihan mekanik: Hanya Pindah Saldo vs Pindah + Catat sbg Pemasukan
                SlidingPillControl<bool>(
                  key: const Key('transfer_mode_pill'),
                  selectedValue: _recordAsIncome,
                  options: [
                    SlidingPillOption<bool>(
                      value: false,
                      label: s.tr('Hanya Pindah', 'Transfer Only'),
                      icon: Icons.swap_horiz_rounded,
                    ),
                    SlidingPillOption<bool>(
                      value: true,
                      label: s.tr('Catat Pemasukan', 'As Income'),
                      icon: Icons.arrow_downward_rounded,
                    ),
                  ],
                  onChanged: (asIncome) {
                    setState(() {
                      _recordAsIncome = asIncome;
                      if (_recordAsIncome &&
                          _incomeCategoryId == null &&
                          incomeCats.isNotEmpty) {
                        _incomeCategoryId = incomeCats.first.id;
                      }
                    });
                  },
                ),
                const SizedBox(height: 10),

                // Penjelasan mode aktif (Hanya Pindah vs Catat sbg Pemasukan)
                Container(
                  key: FimoTourKeys.transferInfoBox,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 9,
                  ),
                  decoration: BoxDecoration(
                    color: (_recordAsIncome
                            ? AppColors.income
                            : const Color(0xFF0284C7))
                        .withValues(alpha: 0.10),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: (_recordAsIncome
                              ? AppColors.income
                              : const Color(0xFF0284C7))
                          .withValues(alpha: 0.28),
                    ),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(
                        _recordAsIncome
                            ? Icons.check_circle_outline_rounded
                            : Icons.info_outline_rounded,
                        size: 16,
                        color: _recordAsIncome
                            ? AppColors.income
                            : const Color(0xFF0284C7),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          _recordAsIncome
                              ? s.tr(
                                  'Memindahkan saldo antar dompet & menampilkannya di filter Pemasukan sesuai kategori terpilih (tidak menambah angka total Pemasukan/Pengeluaran).',
                                  'Moves balance between wallets & shows it under the Income filter with the selected category (does not inflate total Income/Expense).',
                                )
                              : s.tr(
                                  'Memindahkan dana antar dompet secara langsung. Tidak dihitung sebagai Pengeluaran maupun Pemasukan.',
                                  'Moves funds directly between wallets. Not counted as Expense or Income.',
                                ),
                          style: theme.textTheme.bodySmall?.copyWith(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            height: 1.3,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),

                if (balances.length < 2)
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: AppColors.warning.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: AppColors.warning.withValues(alpha: 0.35),
                      ),
                    ),
                    child: Column(
                      children: [
                        const Icon(
                          Icons.account_balance_wallet_outlined,
                          size: 32,
                          color: AppColors.warning,
                        ),
                        const SizedBox(height: 8),
                        Text(
                          s.tr(
                            'Tambahkan minimal 2 dompet keuangan di Pengaturan untuk memindahkan saldo antar dompet.',
                            'Add at least 2 wallets in Settings to transfer balance between wallets.',
                          ),
                          textAlign: TextAlign.center,
                          style: theme.textTheme.bodySmall?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  )
                else ...[
                  // Kategori Pemasukan (tampil saat opsi "Catat Pemasukan" aktif)
                  if (_recordAsIncome) ...[
                    FimoDropdownField<int>(
                      key: ValueKey('transfer_inc_cat_$_incomeCategoryId'),
                      initialValue: incomeCats
                              .any((c) => c.id == _incomeCategoryId)
                          ? _incomeCategoryId
                          : null,
                      isExpanded: true,
                      decoration: InputDecoration(
                        labelText: s.tr(
                          'Kategori Pemasukan',
                          'Income Category',
                        ),
                        prefixIcon: const Icon(Icons.category_rounded),
                      ),
                      items: incomeCats
                          .map(
                            (c) => DropdownMenuItem<int>(
                              value: c.id,
                              child: Text(
                                c.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          )
                          .toList(),
                      onChanged: (val) =>
                          setState(() => _incomeCategoryId = val),
                      validator: (val) => _recordAsIncome && val == null
                          ? s.tr(
                              'Pilih kategori pemasukan terlebih dahulu',
                              'Please select an income category',
                            )
                          : null,
                    ),
                    const SizedBox(height: 12),
                  ],

                  // Dompet Asal
                  FimoDropdownField<int>(
                    key: ValueKey('transfer_from_$_fromMethodId'),
                    initialValue: _fromMethodId,
                    isExpanded: true,
                    decoration: InputDecoration(
                      labelText: s.tr('Dari Dompet (Asal)', 'From Wallet'),
                      prefixIcon: const Icon(Icons.call_made_rounded),
                    ),
                    items: balances.map((b) {
                      final isDef =
                          b.paymentMethod.id == effectiveDefaultWalletId;
                      final defaultTag = isDef ? 'Default • ' : '';
                      return DropdownMenuItem<int>(
                        value: b.paymentMethod.id,
                        child: Text(
                          '${b.paymentMethod.name} ($defaultTag${s.tr('Bebas', 'Free')}: ${Formatters.rupiah(b.freeBalance)})',
                          overflow: TextOverflow.ellipsis,
                        ),
                      );
                    }).toList(),
                    onChanged: (val) {
                      if (val == null) return;
                      setState(() {
                        if (val == _toMethodId) {
                          _toMethodId = _fromMethodId;
                        }
                        _fromMethodId = val;
                      });
                    },
                    validator: (v) => v == null
                        ? s.tr('Pilih dompet asal', 'Select source wallet')
                        : null,
                  ),

                  // Tombol Tukar Dompet Asal <-> Tujuan
                  Center(
                    child: IconButton(
                      key: const Key('transfer_swap_wallets_btn'),
                      tooltip: s.tr('Tukar dompet', 'Swap wallets'),
                      visualDensity: VisualDensity.compact,
                      onPressed: () {
                        setState(() {
                          final tmp = _fromMethodId;
                          _fromMethodId = _toMethodId;
                          _toMethodId = tmp;
                        });
                      },
                      icon: const Icon(
                        Icons.swap_vert_rounded,
                        color: Color(0xFF0284C7),
                      ),
                    ),
                  ),

                  // Dompet Tujuan
                  FimoDropdownField<int>(
                    key: ValueKey('transfer_to_$_toMethodId'),
                    initialValue: _toMethodId,
                    isExpanded: true,
                    decoration: InputDecoration(
                      labelText: s.tr('Ke Dompet (Tujuan)', 'To Wallet'),
                      prefixIcon: const Icon(Icons.call_received_rounded),
                    ),
                    items: balances.map((b) {
                      final isDef =
                          b.paymentMethod.id == effectiveDefaultWalletId;
                      final defaultTag = isDef ? 'Default • ' : '';
                      return DropdownMenuItem<int>(
                        value: b.paymentMethod.id,
                        child: Text(
                          '${b.paymentMethod.name} ($defaultTag${s.tr('Saldo', 'Balance')}: ${Formatters.rupiah(b.realBalance)})',
                          overflow: TextOverflow.ellipsis,
                        ),
                      );
                    }).toList(),
                    onChanged: (val) {
                      if (val == null) return;
                      setState(() {
                        if (val == _fromMethodId) {
                          _fromMethodId = _toMethodId;
                        }
                        _toMethodId = val;
                      });
                    },
                    validator: (v) {
                      if (v == null) {
                        return s.tr('Pilih dompet tujuan', 'Select destination wallet');
                      }
                      if (v == _fromMethodId) {
                        return s.tr(
                          'Dompet tujuan harus berbeda dengan dompet asal',
                          'Destination wallet must differ from source wallet',
                        );
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 12),

                  // Nominal Pindah Saldo
                  TextFormField(
                    key: const Key('transfer_amount_input'),
                    controller: _amountCtrl,
                    keyboardType: TextInputType.number,
                    inputFormatters: [ThousandsSeparatorInputFormatter()],
                    decoration: InputDecoration(
                      labelText: s.tr('Nominal Pindah Saldo', 'Transfer Amount'),
                      prefixText: 'Rp ',
                      hintText: '0',
                    ),
                    validator: (val) {
                      final parsed = Formatters.parseRupiah(val ?? '');
                      if (parsed <= 0) {
                        return s.tr(
                          'Masukkan nominal lebih dari 0',
                          'Enter amount greater than 0',
                        );
                      }
                      return null;
                    },
                  ),

                  // Live warning jika nominal melebihi saldo bebas dompet asal
                  if (_fromMethodId != null)
                    ValueListenableBuilder<TextEditingValue>(
                      valueListenable: _amountCtrl,
                      builder: (context, _, _) {
                        final entered = Formatters.parseRupiah(_amountCtrl.text);
                        if (entered <= 0) return const SizedBox.shrink();
                        final srcList = balances.where(
                          (b) => b.paymentMethod.id == _fromMethodId,
                        );
                        if (srcList.isEmpty) return const SizedBox.shrink();
                        final src = srcList.first;
                        if (Formatters.isoDate(_selectedDate)
                                .compareTo(src.paymentMethod.initialBalanceDate) <
                            0) {
                          return const SizedBox.shrink();
                        }
                        var oldCredit = 0;
                        final ex = widget.existingItem?.transfer;
                        if (ex != null &&
                            ex.fromPaymentMethodId == _fromMethodId &&
                            ex.date.compareTo(
                                  src.paymentMethod.initialBalanceDate,
                                ) >=
                                0) {
                          oldCredit = ex.amount;
                        }
                        final availFree = src.freeBalance + oldCredit;
                        if (entered <= availFree) {
                          return const SizedBox.shrink();
                        }
                        final kurang = entered - availFree;
                        return Padding(
                          padding: const EdgeInsets.only(top: 10),
                          child: Container(
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: AppColors.expense.withValues(alpha: 0.10),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color:
                                    AppColors.expense.withValues(alpha: 0.35),
                              ),
                            ),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Icon(
                                  Icons.error_outline_rounded,
                                  size: 18,
                                  color: AppColors.expense,
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    s.tr(
                                      'Saldo bebas ${src.paymentMethod.name} hanya ${Formatters.rupiah(availFree < 0 ? 0 : availFree)} (kurang ${Formatters.rupiah(kurang)}).',
                                      'Free balance in ${src.paymentMethod.name} is only ${Formatters.rupiah(availFree < 0 ? 0 : availFree)} (short by ${Formatters.rupiah(kurang)}).',
                                    ),
                                    style: const TextStyle(
                                      color: AppColors.expense,
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                  const SizedBox(height: 12),

                  // Tanggal
                  InkWell(
                    borderRadius: BorderRadius.circular(12),
                    onTap: () async {
                      final picked = await showDatePicker(
                        context: context,
                        initialDate: _selectedDate,
                        firstDate: DateTime(2000),
                        lastDate: DateTime(2100),
                        locale: s.locale,
                      );
                      if (picked != null) {
                        setState(() => _selectedDate = picked);
                      }
                    },
                    child: InputDecorator(
                      decoration: InputDecoration(
                        labelText: s.tr('Tanggal', 'Date'),
                        prefixIcon: const Icon(Icons.calendar_today_rounded),
                      ),
                      child: Text(Formatters.dateFull(_selectedDate)),
                    ),
                  ),
                  const SizedBox(height: 12),

                  // Catatan (opsional)
                  TextFormField(
                    key: const Key('transfer_desc_input'),
                    controller: _descCtrl,
                    textCapitalization: TextCapitalization.sentences,
                    decoration: InputDecoration(
                      labelText: s.tr('Catatan (Opsional)', 'Notes (Optional)'),
                      hintText: s.tr(
                        'Contoh: Top up GoPay, Tarik tunai ATM...',
                        'e.g. Top up GoPay, ATM withdrawal...',
                      ),
                      prefixIcon: const Icon(Icons.notes_rounded),
                    ),
                  ),
                  const SizedBox(height: 18),

                  Row(
                    children: [
                      if (isEdit) ...[
                        Expanded(
                          child: OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(
                              foregroundColor: AppColors.expense,
                              side: BorderSide(
                                color:
                                    AppColors.expense.withValues(alpha: 0.45),
                              ),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 14,
                              ),
                            ),
                            onPressed: _submitting ? null : _confirmDelete,
                            icon: const Icon(
                              Icons.delete_outline_rounded,
                              size: 18,
                            ),
                            label: Text(s.tr('Hapus', 'Delete')),
                          ),
                        ),
                        const SizedBox(width: 10),
                      ],
                      Expanded(
                        flex: 2,
                        child: FilledButton.icon(
                          key: const Key('transfer_submit_btn'),
                          onPressed: _submitting ? null : _submit,
                          icon: _submitting
                              ? const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : const Icon(Icons.swap_horiz_rounded),
                          label: Text(
                            isEdit
                                ? s.tr('Simpan Perubahan', 'Save Changes')
                                : (_recordAsIncome
                                    ? s.tr(
                                        'Pindah & Catat Pemasukan',
                                        'Transfer & Record Income',
                                      )
                                    : s.tr('Pindahkan Saldo', 'Transfer Now')),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
          ),
        ),
      ),
    );
  }

  Future<void> _confirmDelete() async {
    final existing = widget.existingItem;
    if (existing == null) return;
    final s = ref.read(appStringsProvider);
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(s.tr('Hapus Pindah Saldo?', 'Delete Wallet Transfer?')),
        content: Text(
          s.tr(
            'Hapus riwayat pindah saldo ${Formatters.rupiah(existing.transfer.amount)} (${existing.fromMethod.name} → ${existing.toMethod.name})? Saldo kedua dompet akan dikembalikan otomatis.',
            'Delete transfer of ${Formatters.rupiah(existing.transfer.amount)} (${existing.fromMethod.name} → ${existing.toMethod.name})? Both wallet balances will be restored automatically.',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(s.tr('Batal', 'Cancel')),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.expense),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(s.tr('Hapus', 'Delete')),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() => _submitting = true);
    try {
      await ref
          .read(financeRepositoryProvider)
          .deleteWalletTransfer(existing.transfer.id);
      notifyDataChanged(
        ref,
        message: s.tr(
          'Riwayat pindah saldo berhasil dihapus',
          'Wallet transfer deleted',
        ),
        type: ActionFeedbackType.deleted,
      );
      if (mounted) Navigator.pop(context);
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    if (_fromMethodId == null || _toMethodId == null) return;

    setState(() => _submitting = true);
    final s = ref.read(appStringsProvider);
    try {
      final repo = ref.read(financeRepositoryProvider);
      final amount = Formatters.parseRupiah(_amountCtrl.text);
      final selectedIncomeCategoryId =
          _recordAsIncome ? _incomeCategoryId : null;
      if (widget.existingItem != null) {
        await repo.updateWalletTransfer(
          id: widget.existingItem!.transfer.id,
          date: _selectedDate,
          fromPaymentMethodId: _fromMethodId!,
          toPaymentMethodId: _toMethodId!,
          amount: amount,
          description: _descCtrl.text,
          incomeCategoryId: selectedIncomeCategoryId,
        );
      } else {
        await repo.addWalletTransfer(
          date: _selectedDate,
          fromPaymentMethodId: _fromMethodId!,
          toPaymentMethodId: _toMethodId!,
          amount: amount,
          description: _descCtrl.text,
          incomeCategoryId: selectedIncomeCategoryId,
        );
      }
      notifyDataChanged(
        ref,
        message: widget.existingItem != null
            ? s.tr(
                'Perubahan pindah saldo berhasil disimpan',
                'Transfer changes saved',
              )
            : (_recordAsIncome
                ? s.tr(
                    'Pindah saldo ${Formatters.rupiah(amount)} & tercatat sebagai Pemasukan',
                    'Transferred ${Formatters.rupiah(amount)} & recorded as Income',
                  )
                : s.tr(
                    'Pindah saldo ${Formatters.rupiah(amount)} berhasil dicatat',
                    'Transferred ${Formatters.rupiah(amount)} successfully',
                  )),
      );
      if (mounted) Navigator.pop(context);
    } on FinanceValidationException catch (e) {
      if (mounted) {
        await showDialog<void>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: Text(
              s.tr('Tidak Dapat Memindahkan Saldo', 'Cannot Transfer Balance'),
              style: const TextStyle(fontWeight: FontWeight.w800),
            ),
            content: Text(e.message),
            actions: [
              FilledButton(
                style: FilledButton.styleFrom(backgroundColor: AppColors.expense),
                onPressed: () => Navigator.pop(ctx),
                child: Text(s.tr('Mengerti', 'Got It')),
              ),
            ],
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }
}
