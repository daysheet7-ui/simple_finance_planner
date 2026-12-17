import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../core/utils/icon_catalog.dart';
import '../../core/widgets/rooster_bank_icon.dart';
import '../../core/widgets/sliding_pill_control.dart';
import '../../data/database/app_database.dart';
import '../../data/models/finance_models.dart';
import '../../data/repositories/finance_repository.dart';
import '../../providers/app_providers.dart';

/// BottomSheet/Dialog untuk tambah atau edit transaksi Income / Expenses.
/// Mendukung sub Expenses (Needs/Wants), pemakaian Saldo Saving target tertentu,
/// serta panel Hide/Show lokasi saldo saving yang bisa langsung diklik untuk memilih Payment Method.
class TransactionFormSheet extends ConsumerStatefulWidget {
  const TransactionFormSheet({
    super.key,
    required this.initialType,
    this.initialDate,
    this.existingItem,
  });

  /// 'income' atau 'expense'
  final String initialType;
  final DateTime? initialDate;
  final TransactionViewItem? existingItem;

  @override
  ConsumerState<TransactionFormSheet> createState() =>
      _TransactionFormSheetState();
}

class _TransactionFormSheetState extends ConsumerState<TransactionFormSheet> {
  final _formKey = GlobalKey<FormState>();
  final _descCtrl = TextEditingController();
  final _amountCtrl = TextEditingController();

  late String _type;
  String _expenseSubType = 'needs';
  late DateTime _selectedDate;
  int? _selectedCategoryId;
  int? _selectedPaymentMethodId;
  bool _useSaving = false;
  bool _showSavingLocations = true;
  int? _selectedSavingGoalId;

  List<SavingGoalAllocationInMethod> _availableSavings = [];
  bool _loadingSavings = false;
  bool _submitting = false;

  @override
  void initState() {
    super.initState();
    final existing = widget.existingItem;
    if (existing != null) {
      _type = existing.transaction.type;
      _expenseSubType = existing.category.expenseSubType ?? 'needs';
      _selectedDate = DateTime.parse(existing.transaction.date);
      _descCtrl.text = existing.transaction.description;
      _amountCtrl.text = Formatters.plainNumber(existing.transaction.amount);
      _selectedCategoryId = existing.transaction.categoryId;
      _selectedPaymentMethodId = existing.transaction.paymentMethodId;
      _useSaving = existing.transaction.savingGoalId != null;
      _selectedSavingGoalId = existing.transaction.savingGoalId;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_selectedPaymentMethodId != null) {
          _loadAvailableSavings(_selectedPaymentMethodId!);
        }
      });
    } else {
      _type = widget.initialType;
      _selectedDate = widget.initialDate ?? DateTime.now();
    }
  }

  @override
  void dispose() {
    _descCtrl.dispose();
    _amountCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadAvailableSavings(
    int paymentMethodId, {
    int? preferredGoalId,
  }) async {
    setState(() => _loadingSavings = true);
    try {
      final repo = ref.read(financeRepositoryProvider);
      final items = await repo.getAvailableSavingGoalsForMethod(
        paymentMethodId,
        excludeTransactionId: widget.existingItem?.transaction.id,
      );
      if (!mounted) return;
      setState(() {
        _availableSavings = items;
        if (preferredGoalId != null &&
            items.any((e) => e.goal.id == preferredGoalId)) {
          _selectedSavingGoalId = preferredGoalId;
        } else if (_selectedSavingGoalId != null &&
            !items.any((e) => e.goal.id == _selectedSavingGoalId)) {
          _selectedSavingGoalId = items.isNotEmpty ? items.first.goal.id : null;
        } else if (_useSaving &&
            _selectedSavingGoalId == null &&
            items.isNotEmpty) {
          _selectedSavingGoalId = items.first.goal.id;
        }
      });
    } finally {
      if (mounted) setState(() => _loadingSavings = false);
    }
  }

  Future<void> _selectSavingLocation({
    required int paymentMethodId,
    required int savingGoalId,
  }) async {
    setState(() {
      _useSaving = true;
      _selectedPaymentMethodId = paymentMethodId;
      _selectedSavingGoalId = savingGoalId;
    });
    await _loadAvailableSavings(
      paymentMethodId,
      preferredGoalId: savingGoalId,
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final balancesAsync = ref.watch(paymentMethodBalancesProvider);
    final savingSummariesAsync = ref.watch(savingGoalSummariesProvider);
    final incomeCatsAsync = ref.watch(incomeCategoriesProvider);
    final needsCatsAsync = ref.watch(needsCategoriesProvider);
    final wantsCatsAsync = ref.watch(wantsCategoriesProvider);

    final activeCats = _type == 'income'
        ? (incomeCatsAsync.valueOrNull ?? <Category>[])
        : (_expenseSubType == 'needs'
            ? (needsCatsAsync.valueOrNull ?? <Category>[])
            : (wantsCatsAsync.valueOrNull ?? <Category>[]));

    if (_selectedCategoryId != null &&
        activeCats.isNotEmpty &&
        !activeCats.any((c) => c.id == _selectedCategoryId)) {
      _selectedCategoryId = activeCats.first.id;
    } else if (_selectedCategoryId == null && activeCats.isNotEmpty) {
      _selectedCategoryId = activeCats.first.id;
    }

    final balances =
        balancesAsync.valueOrNull ?? <PaymentMethodBalanceSummary>[];
    if (_selectedPaymentMethodId == null && balances.isNotEmpty) {
      _selectedPaymentMethodId = balances.first.paymentMethod.id;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _selectedPaymentMethodId != null) {
          _loadAvailableSavings(_selectedPaymentMethodId!);
        }
      });
    }

    final s = ref.watch(appStringsProvider);
    final savingGoalsWithBalance = (savingSummariesAsync.valueOrNull ?? [])
        .where((g) => g.currentSaved > 0 && g.methodSplits.isNotEmpty)
        .toList();

    final selectedSavingBucket = _availableSavings
        .where((s) => s.goal.id == _selectedSavingGoalId)
        .firstOrNull;

    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 24),
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    widget.existingItem != null
                        ? s.tr('Ubah Transaksi', 'Edit Transaction')
                        : (_type == 'income'
                            ? s.tr('Catat Pemasukan', 'Add Income')
                            : s.tr('Catat Pengeluaran', 'Add Expense')),
                    style: theme.textTheme.titleMedium
                        ?.copyWith(fontWeight: FontWeight.w700),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close_rounded),
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
              const SizedBox(height: 10),

              // Switch Pemasukan vs Pengeluaran (slider kapsul hijau bisa digeser)
              SlidingPillControl<String>(
                selectedValue: _type,
                options: [
                  SlidingPillOption(
                    value: 'income',
                    label: s.tr('Pemasukan', 'Income'),
                    icon: Icons.arrow_downward_rounded,
                  ),
                  SlidingPillOption(
                    value: 'expense',
                    label: s.tr('Pengeluaran', 'Expenses'),
                    icon: Icons.arrow_upward_rounded,
                  ),
                ],
                onChanged: (nextType) {
                  setState(() {
                    _type = nextType;
                    _selectedCategoryId = null;
                    if (_type == 'income') {
                      _useSaving = false;
                      _selectedSavingGoalId = null;
                    }
                  });
                },
              ),
              const SizedBox(height: 12),

              // Sub-kategori Pengeluaran: Kebutuhan vs Keinginan (slider kapsul hijau menyatu bisa digeser)
              if (_type == 'expense') ...[
                Text(
                  s.tr('Jenis Pengeluaran', 'Expense Type'),
                  style: theme.textTheme.labelMedium
                      ?.copyWith(fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 6),
                SlidingPillControl<String>(
                  selectedValue: _expenseSubType,
                  options: [
                    SlidingPillOption(
                      value: 'needs',
                      label: s.tr('Kebutuhan', 'Needs'),
                    ),
                    SlidingPillOption(
                      value: 'wants',
                      label: s.tr('Keinginan', 'Wants'),
                    ),
                  ],
                  onChanged: (nextSub) {
                    setState(() {
                      _expenseSubType = nextSub;
                      _selectedCategoryId = null;
                    });
                  },
                ),
                const SizedBox(height: 12),
              ],

              // Tanggal
              InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: () async {
                  final picked = await showDatePicker(
                    context: context,
                    initialDate: _selectedDate,
                    firstDate: DateTime(2000),
                    lastDate: DateTime(2100),
                    locale: const Locale('id', 'ID'),
                  );
                  if (picked != null) {
                    setState(() => _selectedDate = picked);
                  }
                },
                child: InputDecorator(
                  decoration: const InputDecoration(
                    labelText: 'Tanggal',
                    prefixIcon: Icon(Icons.calendar_today_rounded),
                  ),
                  child: Text(Formatters.dateFull(_selectedDate)),
                ),
              ),
              const SizedBox(height: 12),

              // Nominal
              TextFormField(
                controller: _amountCtrl,
                keyboardType: TextInputType.number,
                inputFormatters: [ThousandsSeparatorInputFormatter()],
                decoration: const InputDecoration(
                  labelText: 'Nominal',
                  prefixText: 'Rp ',
                  hintText: '0',
                ),
                validator: (val) {
                  final parsed = Formatters.parseRupiah(val ?? '');
                  if (parsed <= 0) return 'Masukkan nominal lebih dari 0';
                  if (_type == 'expense' &&
                      _useSaving &&
                      selectedSavingBucket != null &&
                      parsed > selectedSavingBucket.amount) {
                    return 'Melebihi saldo saving tersedia (${Formatters.rupiah(selectedSavingBucket.amount)})';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 12),

              // Kategori
              DropdownButtonFormField<int>(
                initialValue: activeCats.any((c) => c.id == _selectedCategoryId)
                    ? _selectedCategoryId
                    : null,
                isExpanded: true,
                decoration: InputDecoration(
                  labelText: _type == 'income'
                      ? s.tr('Kategori Pemasukan', 'Income Category')
                      : (_expenseSubType == 'needs'
                          ? s.tr('Kategori Kebutuhan', 'Needs Category')
                          : s.tr('Kategori Keinginan', 'Wants Category')),
                  prefixIcon: const Icon(Icons.category_rounded),
                ),
                items: activeCats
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
                onChanged: (val) => setState(() => _selectedCategoryId = val),
                validator: (val) =>
                    val == null ? 'Pilih kategori terlebih dahulu' : null,
              ),
              const SizedBox(height: 12),

              // Deskripsi
              TextFormField(
                controller: _descCtrl,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(
                  labelText: 'Deskripsi',
                  hintText: 'Contoh: Gaji bulanan, Makan siang, DP Gedung...',
                  prefixIcon: Icon(Icons.description_outlined),
                ),
                validator: (val) {
                  if (val == null || val.trim().isEmpty) {
                    return 'Deskripsi wajib diisi';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 12),

              // Payment Method
              DropdownButtonFormField<int>(
                key: ValueKey('pm_dropdown_$_selectedPaymentMethodId'),
                initialValue: balances
                        .any((b) => b.paymentMethod.id == _selectedPaymentMethodId)
                    ? _selectedPaymentMethodId
                    : null,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'Dompet Keuangan',
                  prefixIcon: Icon(Icons.account_balance_wallet_rounded),
                ),
                items: balances
                    .map(
                      (b) => DropdownMenuItem<int>(
                        value: b.paymentMethod.id,
                        child: Text(
                          b.totalSavingAllocated > 0 && _type == 'expense'
                              ? '${b.paymentMethod.name} (Bebas: ${Formatters.rupiah(b.freeBalance)} • Total: ${Formatters.rupiah(b.realBalance)})'
                              : '${b.paymentMethod.name} (Saldo: ${Formatters.rupiah(b.realBalance)})',
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    )
                    .toList(),
                onChanged: (val) {
                  setState(() {
                    _selectedPaymentMethodId = val;
                    _selectedSavingGoalId = null;
                  });
                  if (val != null) {
                    _loadAvailableSavings(val);
                  }
                },
                validator: (val) => val == null
                    ? 'Pilih dompet keuangan terlebih dahulu'
                    : null,
              ),

              // Live warning box jika nominal pengeluaran melebihi saldo yang bisa dipakai
              if (_type == 'expense' && _selectedPaymentMethodId != null)
                ValueListenableBuilder<TextEditingValue>(
                  valueListenable: _amountCtrl,
                  builder: (context, _, _) {
                    final enteredAmount = Formatters.parseRupiah(_amountCtrl.text);
                    if (enteredAmount <= 0) return const SizedBox.shrink();
                    final pickedList = balances.where(
                      (b) => b.paymentMethod.id == _selectedPaymentMethodId,
                    );
                    if (pickedList.isEmpty) return const SizedBox.shrink();
                    final picked = pickedList.first;
                    if (Formatters.isoDate(_selectedDate)
                            .compareTo(picked.paymentMethod.initialBalanceDate) <
                        0) {
                      return const SizedBox.shrink();
                    }
                    // Jika sedang edit transaksi expense di payment method yang sama, kembalikan nominal lamanya dulu
                    var oldCredit = 0;
                    final existingTx = widget.existingItem?.transaction;
                    if (existingTx != null &&
                        existingTx.type == 'expense' &&
                        existingTx.paymentMethodId == _selectedPaymentMethodId &&
                        existingTx.date.compareTo(
                              picked.paymentMethod.initialBalanceDate,
                            ) >=
                            0) {
                      oldCredit = existingTx.amount;
                    }
                    final availReal = picked.realBalance + oldCredit;
                    final availFree = picked.freeBalance +
                        (existingTx?.savingGoalId == null ? oldCredit : 0);

                    String? warningMsg;
                    if (enteredAmount > availReal) {
                      final kurang = enteredAmount - availReal;
                      warningMsg =
                          'Uang kurang ${Formatters.rupiah(kurang)}! Saldo ${picked.paymentMethod.name} hanya ${Formatters.rupiah(availReal)}.';
                    } else if (!_useSaving && enteredAmount > availFree) {
                      final kurang = enteredAmount - availFree;
                      warningMsg =
                          'Saldo bebas ${picked.paymentMethod.name} hanya ${Formatters.rupiah(availFree)} (kurang ${Formatters.rupiah(kurang)}). Sisanya terkunci di Tabungan - aktifkan "Pakai Saldo Tabungan?" jika ingin memakainya.';
                    }
                    if (warningMsg == null) return const SizedBox.shrink();

                    return Padding(
                      padding: const EdgeInsets.only(top: 10),
                      child: Container(
                        padding: const EdgeInsets.all(11),
                        decoration: BoxDecoration(
                          color: AppColors.expense.withValues(alpha: 0.10),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: AppColors.expense.withValues(alpha: 0.35),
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
                                warningMsg,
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

              // Opsi Pakai Saldo Saving (khusus Expenses) + Hide/Show Lokasi Saldo Saving
              if (_type == 'expense') ...[
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppColors.saving.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: AppColors.saving.withValues(alpha: 0.25),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Material(
                        type: MaterialType.transparency,
                        child: SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          dense: true,
                          title: Text(
                            s.tr(
                              'Pakai Saldo Tabungan?',
                              'Use Savings Balance?',
                            ),
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                          subtitle: Text(
                            s.tr(
                              'Memotong saldo asli dompet & saldo tabungan target terpilih',
                              'Deducts real wallet balance & selected saving goal',
                            ),
                            style: const TextStyle(fontSize: 12),
                          ),
                          value: _useSaving,
                          onChanged: (val) {
                            setState(() {
                              _useSaving = val;
                              if (val) {
                                _showSavingLocations = true;
                                if (_selectedSavingGoalId == null &&
                                    _availableSavings.isNotEmpty) {
                                  _selectedSavingGoalId =
                                      _availableSavings.first.goal.id;
                                }
                              }
                            });
                          },
                        ),
                      ),
                      if (_useSaving) ...[
                        const SizedBox(height: 6),

                        // Panel Hide/Show Lokasi Saldo Saving di Semua Payment Method (bisa langsung klik!)
                        Container(
                          decoration: BoxDecoration(
                            color: theme.colorScheme.surface,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: AppColors.saving.withValues(alpha: 0.28),
                            ),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              InkWell(
                                borderRadius: BorderRadius.circular(10),
                                onTap: () => setState(() {
                                  _showSavingLocations = !_showSavingLocations;
                                }),
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 10, vertical: 8),
                                  child: Row(
                                    children: [
                                      const Icon(
                                        Icons.location_on_outlined,
                                        size: 16,
                                        color: AppColors.saving,
                                      ),
                                      const SizedBox(width: 6),
                                      Expanded(
                                        child: Text(
                                          'Lihat Lokasi Saldo Saving (${savingGoalsWithBalance.length} target)',
                                          style: theme.textTheme.labelMedium
                                              ?.copyWith(
                                            fontWeight: FontWeight.w700,
                                            color: AppColors.saving,
                                          ),
                                        ),
                                      ),
                                      Text(
                                        _showSavingLocations
                                            ? 'Sembunyikan'
                                            : 'Tampilkan',
                                        style: theme.textTheme.labelSmall
                                            ?.copyWith(
                                          color: AppColors.saving,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                      Icon(
                                        _showSavingLocations
                                            ? Icons.keyboard_arrow_up_rounded
                                            : Icons.keyboard_arrow_down_rounded,
                                        size: 18,
                                        color: AppColors.saving,
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                              if (_showSavingLocations) ...[
                                const Divider(height: 1),
                                Padding(
                                  padding: const EdgeInsets.all(10),
                                  child: savingGoalsWithBalance.isEmpty
                                      ? Text(
                                          'Belum ada saldo saving tersimpan di dompet keuangan mana pun.',
                                          style: theme.textTheme.bodySmall
                                              ?.copyWith(
                                            color: theme
                                                .colorScheme.onSurfaceVariant,
                                          ),
                                        )
                                      : Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              'Tap dompet keuangan di bawah untuk langsung memilihnya:',
                                              style: theme.textTheme.labelSmall
                                                  ?.copyWith(
                                                color: theme.colorScheme
                                                    .onSurfaceVariant,
                                              ),
                                            ),
                                            const SizedBox(height: 8),
                                            ...savingGoalsWithBalance.map((g) {
                                              return Padding(
                                                padding: const EdgeInsets.only(
                                                    bottom: 8),
                                                child: Column(
                                                  crossAxisAlignment:
                                                      CrossAxisAlignment.start,
                                                  children: [
                                                    Row(
                                                      children: [
                                                        Icon(
                                                          Icons.flag_rounded,
                                                          size: 14,
                                                          color: Color(
                                                              g.goal.colorHex),
                                                        ),
                                                        const SizedBox(
                                                            width: 5),
                                                        Expanded(
                                                          child: Text(
                                                            '${g.goal.name} (Total: ${Formatters.rupiah(g.currentSaved)})',
                                                            style: theme
                                                                .textTheme
                                                                .labelMedium
                                                                ?.copyWith(
                                                              fontWeight:
                                                                  FontWeight
                                                                      .w700,
                                                            ),
                                                          ),
                                                        ),
                                                      ],
                                                    ),
                                                    const SizedBox(height: 5),
                                                    Wrap(
                                                      spacing: 6,
                                                      runSpacing: 6,
                                                      children: g.methodSplits
                                                          .map((split) {
                                                        final isPicked =
                                                            _selectedPaymentMethodId ==
                                                                    split
                                                                        .paymentMethod
                                                                        .id &&
                                                                _selectedSavingGoalId ==
                                                                    g.goal.id;
                                                        final pmColor = Color(split
                                                            .paymentMethod
                                                            .colorHex);
                                                        return ActionChip(
                                                          avatar: Icon(
                                                            isPicked
                                                                ? Icons
                                                                    .check_circle_rounded
                                                                : IconCatalog
                                                                    .fromName(split
                                                                        .paymentMethod
                                                                        .iconName),
                                                            size: 15,
                                                            color: isPicked
                                                                ? Colors.white
                                                                : pmColor,
                                                          ),
                                                          backgroundColor: isPicked
                                                              ? AppColors.saving
                                                              : pmColor
                                                                  .withValues(
                                                                      alpha:
                                                                          0.1),
                                                          side: BorderSide(
                                                            color: isPicked
                                                                ? AppColors
                                                                    .saving
                                                                : pmColor
                                                                    .withValues(
                                                                        alpha:
                                                                            0.35),
                                                          ),
                                                          label: Text(
                                                            '${split.paymentMethod.name} • ${Formatters.rupiah(split.amount)}',
                                                            style: TextStyle(
                                                              fontSize: 11.5,
                                                              fontWeight:
                                                                  FontWeight
                                                                      .w700,
                                                              color: isPicked
                                                                  ? Colors.white
                                                                  : pmColor,
                                                            ),
                                                          ),
                                                          onPressed: () =>
                                                              _selectSavingLocation(
                                                            paymentMethodId: split
                                                                .paymentMethod
                                                                .id,
                                                            savingGoalId:
                                                                g.goal.id,
                                                          ),
                                                        );
                                                      }).toList(),
                                                    ),
                                                  ],
                                                ),
                                              );
                                            }),
                                          ],
                                        ),
                                ),
                              ],
                            ],
                          ),
                        ),
                        const SizedBox(height: 10),

                        if (_loadingSavings)
                          const LinearProgressIndicator()
                        else if (_availableSavings.isEmpty)
                          Text(
                            'Dompet keuangan yang dipilih belum punya saldo saving. Klik salah satu lokasi saldo saving di atas.',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: AppColors.expense,
                              fontWeight: FontWeight.w600,
                            ),
                          )
                        else
                          DropdownButtonFormField<int>(
                            key: ValueKey(
                                'saving_goal_${_selectedPaymentMethodId}_$_selectedSavingGoalId'),
                            initialValue: _availableSavings.any(
                                    (s) => s.goal.id == _selectedSavingGoalId)
                                ? _selectedSavingGoalId
                                : null,
                            isExpanded: true,
                            decoration: const InputDecoration(
                              labelText: 'Target Saving yang Dipakai',
                              prefixIcon: Padding(
                                padding: EdgeInsets.all(12),
                                child: RoosterBankIcon(size: 20),
                              ),
                            ),
                            items: _availableSavings
                                .map(
                                  (s) => DropdownMenuItem<int>(
                                    value: s.goal.id,
                                    child: Text(
                                      '${s.goal.name} (Tersedia: ${Formatters.rupiah(s.amount)})',
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                )
                                .toList(),
                            onChanged: (val) =>
                                setState(() => _selectedSavingGoalId = val),
                            validator: (val) {
                              if (_useSaving && val == null) {
                                return 'Pilih target saving yang akan dipakai';
                              }
                              return null;
                            },
                          ),
                      ],
                    ],
                  ),
                ),
              ],

              const SizedBox(height: 20),
              Row(
                children: [
                  if (widget.existingItem != null) ...[
                    Expanded(
                      child: OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AppColors.expense,
                          side: BorderSide(
                            color: AppColors.expense.withValues(alpha: 0.45),
                          ),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 14,
                          ),
                        ),
                        onPressed: _submitting ? null : _confirmDeleteExisting,
                        icon: const Icon(Icons.delete_outline_rounded, size: 18),
                        label: const Text('Hapus'),
                      ),
                    ),
                    const SizedBox(width: 10),
                  ],
                  Expanded(
                    flex: 2,
                    child: FilledButton.icon(
                      onPressed: _submitting ? null : _submit,
                      icon: _submitting
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.check_rounded),
                      label: Text(
                        widget.existingItem != null
                            ? 'Simpan Perubahan'
                            : 'Simpan Transaksi',
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _confirmDeleteExisting() async {
    final existing = widget.existingItem;
    if (existing == null) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Hapus Transaksi?'),
        content: Text(
          'Hapus "${existing.transaction.description}" sebesar ${Formatters.rupiah(existing.transaction.amount)}? Saldo berjalan akan otomatis disesuaikan.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Batal'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.expense),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Hapus'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() => _submitting = true);
    try {
      await ref
          .read(financeRepositoryProvider)
          .deleteTransaction(existing.transaction.id);
      final s = ref.read(appStringsProvider);
      notifyDataChanged(
        ref,
        message: s.tr(
          'Transaksi "${existing.transaction.description}" berhasil dihapus',
          'Transaction "${existing.transaction.description}" deleted',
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
    if (_type == 'expense' && _useSaving && _selectedSavingGoalId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
              'Pilih lokasi saldo saving di atas terlebih dahulu.'),
        ),
      );
      return;
    }

    setState(() => _submitting = true);
    try {
      final repo = ref.read(financeRepositoryProvider);
      final amount = Formatters.parseRupiah(_amountCtrl.text);
      final savingGoalId =
          (_type == 'expense' && _useSaving) ? _selectedSavingGoalId : null;

      if (widget.existingItem != null) {
        await repo.updateTransaction(
          id: widget.existingItem!.transaction.id,
          type: _type,
          date: _selectedDate,
          description: _descCtrl.text,
          categoryId: _selectedCategoryId!,
          amount: amount,
          paymentMethodId: _selectedPaymentMethodId!,
          savingGoalId: savingGoalId,
        );
      } else {
        await repo.addTransaction(
          type: _type,
          date: _selectedDate,
          description: _descCtrl.text,
          categoryId: _selectedCategoryId!,
          amount: amount,
          paymentMethodId: _selectedPaymentMethodId!,
          savingGoalId: savingGoalId,
        );
      }
      final s = ref.read(appStringsProvider);
      final feedbackMsg = widget.existingItem != null
          ? s.tr(
              'Perubahan transaksi berhasil disimpan',
              'Transaction changes saved',
            )
          : (_type == 'income'
              ? s.tr(
                  'Pemasukan ${Formatters.rupiah(amount)} berhasil disimpan',
                  'Income ${Formatters.rupiah(amount)} saved',
                )
              : s.tr(
                  'Pengeluaran ${Formatters.rupiah(amount)} berhasil disimpan',
                  'Expense ${Formatters.rupiah(amount)} saved',
                ));
      notifyDataChanged(ref, message: feedbackMsg);
      if (mounted) Navigator.pop(context);
    } on FinanceValidationException catch (e) {
      if (mounted) {
        await _showValidationAlert(
          title: e.message.toLowerCase().contains('saldo')
              ? 'Saldo Tidak Mencukupi'
              : 'Tidak Dapat Menyimpan',
          message: e.message,
        );
      }
    } catch (e) {
      if (mounted) {
        await _showValidationAlert(
          title: 'Gagal Menyimpan Transaksi',
          message: '$e',
        );
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  Future<void> _showValidationAlert({
    required String title,
    required String message,
  }) {
    return showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        icon: Container(
          width: 48,
          height: 48,
          decoration: BoxDecoration(
            color: AppColors.expense.withValues(alpha: 0.12),
            shape: BoxShape.circle,
          ),
          child: const Icon(
            Icons.account_balance_wallet_outlined,
            color: AppColors.expense,
            size: 26,
          ),
        ),
        title: Text(
          title,
          textAlign: TextAlign.center,
          style: const TextStyle(fontWeight: FontWeight.w800),
        ),
        content: Text(
          message,
          style: const TextStyle(height: 1.4),
        ),
        actions: [
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.expense,
            ),
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Mengerti'),
          ),
        ],
      ),
    );
  }
}
