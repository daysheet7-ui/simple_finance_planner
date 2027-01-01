import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../core/utils/icon_catalog.dart';
import '../../core/widgets/fimo_app_tour.dart';
import '../../core/widgets/fimo_dropdown_field.dart';
import '../../core/widgets/keyboard_inset_padding.dart';
import '../../core/widgets/rooster_bank_icon.dart';
import '../../core/widgets/sliding_pill_control.dart';
import '../../core/widgets/unsaved_changes_guard.dart';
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
    this.initialCountAsIncome = true,
  });

  /// 'income' atau 'expense'
  final String initialType;
  final DateTime? initialDate;
  final TransactionViewItem? existingItem;
  final bool initialCountAsIncome;

  @override
  ConsumerState<TransactionFormSheet> createState() =>
      _TransactionFormSheetState();
}

class _QueuedTransactionDraft {
  const _QueuedTransactionDraft({
    required this.type,
    required this.expenseSubType,
    required this.date,
    required this.amount,
    required this.categoryId,
    required this.categoryName,
    required this.description,
    required this.paymentMethodId,
    required this.paymentMethodName,
    this.savingGoalId,
    this.savingGoalName,
    this.countAsIncome = true,
  });

  final String type;
  final String expenseSubType;
  final DateTime date;
  final int amount;
  final int categoryId;
  final String categoryName;
  final String description;
  final int paymentMethodId;
  final String paymentMethodName;
  final int? savingGoalId;
  final String? savingGoalName;
  final bool countAsIncome;

  BatchTransactionInput toBatchInput() => BatchTransactionInput(
        type: type,
        date: date,
        description: description,
        categoryId: categoryId,
        amount: amount,
        paymentMethodId: paymentMethodId,
        savingGoalId: savingGoalId,
        countAsIncome: type == 'income' ? countAsIncome : true,
      );
}

class _TransactionFormSheetState extends ConsumerState<TransactionFormSheet> {
  final _formKey = GlobalKey<FormState>();
  final _descCtrl = TextEditingController();
  final _amountCtrl = TextEditingController();
  final List<_QueuedTransactionDraft> _queuedItems = [];

  late String _type;
  String _expenseSubType = 'needs';
  late DateTime _selectedDate;
  int? _selectedCategoryId;
  int? _selectedPaymentMethodId;
  bool _useSaving = false;
  bool _countAsIncome = true;
  bool _showSavingLocations = true;
  int? _selectedSavingGoalId;

  List<SavingGoalAllocationInMethod> _availableSavings = [];
  bool _loadingSavings = false;
  bool _submitting = false;

  late final String _initialType;
  late final String _initialExpenseSubType;
  late final String _initialDateIso;
  late final String _initialDesc;
  late final String _initialAmount;
  int? _initialCategoryId;
  int? _initialPaymentMethodId;
  late final bool _initialUseSaving;
  late final bool _initialCountAsIncome;
  int? _initialSavingGoalId;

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
      _countAsIncome = existing.transaction.countAsIncome;
      _selectedSavingGoalId = existing.transaction.savingGoalId;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_selectedPaymentMethodId != null) {
          _loadAvailableSavings(_selectedPaymentMethodId!);
        }
      });
    } else {
      _type = widget.initialType;
      _selectedDate = widget.initialDate ?? DateTime.now();
      _countAsIncome = widget.initialCountAsIncome;
    }
    _initialType = _type;
    _initialExpenseSubType = _expenseSubType;
    _initialDateIso = Formatters.isoDate(_selectedDate);
    _initialDesc = _descCtrl.text;
    _initialAmount = _amountCtrl.text;
    _initialCategoryId = _selectedCategoryId;
    _initialPaymentMethodId = _selectedPaymentMethodId;
    _initialUseSaving = _useSaving;
    _initialCountAsIncome = _countAsIncome;
    _initialSavingGoalId = _selectedSavingGoalId;
  }

  bool _hasCurrentFormInput() {
    return _descCtrl.text.trim().isNotEmpty ||
        Formatters.parseRupiah(_amountCtrl.text) > 0;
  }

  bool _hasUnsavedChanges() {
    if (_submitting) return false;
    final isEdit = widget.existingItem != null;
    if (!isEdit) {
      return _queuedItems.isNotEmpty ||
          _hasCurrentFormInput() ||
          _type != _initialType ||
          _expenseSubType != _initialExpenseSubType ||
          Formatters.isoDate(_selectedDate) != _initialDateIso ||
          _useSaving != _initialUseSaving ||
          (_type == 'income' && _countAsIncome != _initialCountAsIncome);
    }
    return _descCtrl.text.trim() != _initialDesc.trim() ||
        Formatters.parseRupiah(_amountCtrl.text) !=
            Formatters.parseRupiah(_initialAmount) ||
        _type != _initialType ||
        _expenseSubType != _initialExpenseSubType ||
        Formatters.isoDate(_selectedDate) != _initialDateIso ||
        _selectedCategoryId != _initialCategoryId ||
        _selectedPaymentMethodId != _initialPaymentMethodId ||
        _useSaving != _initialUseSaving ||
        (_type == 'income' && _countAsIncome != _initialCountAsIncome) ||
        _selectedSavingGoalId != _initialSavingGoalId;
  }

  ({int realDelta, int freeDelta}) _queuedBalanceDeltas(
    PaymentMethodBalanceSummary picked,
  ) {
    var realDelta = 0;
    var freeDelta = 0;
    for (final q in _queuedItems) {
      if (q.paymentMethodId != picked.paymentMethod.id) continue;
      if (Formatters.isoDate(q.date)
              .compareTo(picked.paymentMethod.initialBalanceDate) <
          0) {
        continue;
      }
      if (q.type == 'income') {
        realDelta += q.amount;
        freeDelta += q.amount;
      } else {
        realDelta -= q.amount;
        if (q.savingGoalId == null) {
          freeDelta -= q.amount;
        }
      }
    }
    return (realDelta: realDelta, freeDelta: freeDelta);
  }

  int _queuedSavingUsed({
    required int paymentMethodId,
    required int savingGoalId,
  }) {
    var used = 0;
    for (final q in _queuedItems) {
      if (q.type == 'expense' &&
          q.paymentMethodId == paymentMethodId &&
          q.savingGoalId == savingGoalId) {
        used += q.amount;
      }
    }
    return used;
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
    final balancesAsync = ref.watch(orderedPaymentMethodBalancesAsyncProvider);
    final savingSummariesAsync = _type == 'expense'
        ? ref.watch(savingGoalSummariesProvider)
        : const AsyncValue<List<SavingGoalSummary>>.data(<SavingGoalSummary>[]);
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
    final explicitDefaultWalletId = ref.watch(defaultWalletIdProvider);
    final effectiveDefaultWalletId = resolveDefaultWalletId(
      balances.map((b) => b.paymentMethod.id).toList(growable: false),
      explicitDefaultWalletId,
    );
    if (_selectedPaymentMethodId == null && balances.isNotEmpty) {
      _selectedPaymentMethodId =
          effectiveDefaultWalletId ?? balances.first.paymentMethod.id;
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

    return UnsavedChangesScope(
      hasUnsavedChanges: _hasUnsavedChanges,
      strings: s,
      isEdit: widget.existingItem != null,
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
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Row(
                        children: [
                          Flexible(
                            child: Text(
                              widget.existingItem != null
                                  ? s.tr('Ubah Transaksi', 'Edit Transaction')
                                  : (_type == 'income'
                                      ? s.tr('Catat Pemasukan', 'Add Income')
                                      : s.tr('Catat Pengeluaran', 'Add Expense')),
                              style: theme.textTheme.titleMedium
                                  ?.copyWith(fontWeight: FontWeight.w700),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          if (widget.existingItem == null &&
                              _queuedItems.isNotEmpty) ...[
                            const SizedBox(width: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 3,
                              ),
                              decoration: BoxDecoration(
                                color: theme.colorScheme.primary
                                    .withValues(alpha: 0.14),
                                borderRadius: BorderRadius.circular(999),
                              ),
                              child: Text(
                                s.tr(
                                  '+${_queuedItems.length} antrean',
                                  '+${_queuedItems.length} queued',
                                ),
                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: theme.colorScheme.primary,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.close_rounded),
                      onPressed: () => Navigator.maybePop(context),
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

              // Sub-jenis Pemasukan: Penghasilan (hasil kerja rutin) vs Pendapatan (insidental/non-kerja)
              if (_type == 'income') ...[
                Text(
                  s.tr('Jenis Pemasukan', 'Income Type'),
                  style: theme.textTheme.labelMedium
                      ?.copyWith(fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 6),
                SlidingPillControl<bool>(
                  key: const Key('tx_income_subtype_pill'),
                  selectedValue: _countAsIncome,
                  options: [
                    SlidingPillOption<bool>(
                      value: true,
                      label: s.tr('Penghasilan', 'Earnings'),
                    ),
                    SlidingPillOption<bool>(
                      value: false,
                      label: s.tr('Pendapatan', 'Other Income'),
                    ),
                  ],
                  onChanged: (nextSub) {
                    setState(() => _countAsIncome = nextSub);
                  },
                ),
                const SizedBox(height: 6),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      _countAsIncome
                          ? Icons.work_outline_rounded
                          : Icons.card_giftcard_rounded,
                      size: 14,
                      color: _countAsIncome
                          ? AppColors.income
                          : const Color(0xFF0891B2),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        _countAsIncome
                            ? s.tr(
                                'Hasil kerja/usaha/gaji rutin — masuk ke total Penghasilan, Beranda, & plafon Anggaran.',
                                'Regular work/business earnings — counted in Earnings, Home, & Budget ceiling.',
                              )
                            : s.tr(
                                'Uang masuk insidental (jual barang, hadiah, refund, penampungan) — hanya menambah saldo dompet.',
                                'Incidental cash in (selling items, gifts, refunds, holding) — adds to wallet balance only.',
                              ),
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: _countAsIncome
                              ? AppColors.income
                              : const Color(0xFF0891B2),
                          fontWeight: FontWeight.w600,
                          height: 1.3,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
              ],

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
                key: FimoTourKeys.txAmountField,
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
                      _selectedPaymentMethodId != null) {
                    final queuedUsed = _queuedSavingUsed(
                      paymentMethodId: _selectedPaymentMethodId!,
                      savingGoalId: selectedSavingBucket.goal.id,
                    );
                    final remainSaving =
                        selectedSavingBucket.amount - queuedUsed;
                    if (parsed > remainSaving) {
                      return 'Melebihi saldo saving tersedia (${Formatters.rupiah(remainSaving < 0 ? 0 : remainSaving)})';
                    }
                  }
                  return null;
                },
              ),
              const SizedBox(height: 12),

              // Kategori
              KeyedSubtree(
                key: FimoTourKeys.txCategoryField,
                child: FimoDropdownField<int>(
                  initialValue:
                      activeCats.any((c) => c.id == _selectedCategoryId)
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
              ),
              const SizedBox(height: 12),

              // Deskripsi (opsional)
              TextFormField(
                key: FimoTourKeys.txDescField,
                controller: _descCtrl,
                textCapitalization: TextCapitalization.sentences,
                decoration: InputDecoration(
                  labelText: s.tr('Deskripsi (Opsional)', 'Description (Optional)'),
                  hintText: s.tr(
                    'Contoh: Gaji bulanan, Makan siang, DP Gedung...',
                    'e.g. Monthly salary, Lunch, Down payment...',
                  ),
                  prefixIcon: const Icon(Icons.description_outlined),
                ),
              ),
              const SizedBox(height: 12),

              // Payment Method
              KeyedSubtree(
                key: FimoTourKeys.txWalletField,
                child: FimoDropdownField<int>(
                  key: ValueKey('pm_dropdown_$_selectedPaymentMethodId'),
                  initialValue: balances.any(
                          (b) => b.paymentMethod.id == _selectedPaymentMethodId)
                      ? _selectedPaymentMethodId
                      : null,
                  isExpanded: true,
                decoration: InputDecoration(
                  labelText: _type == 'income'
                      ? s.tr('Tujuan Dompet', 'Destination Wallet')
                      : s.tr('Sumber Dompet', 'Source Wallet'),
                  prefixIcon: const Icon(Icons.account_balance_wallet_rounded),
                ),
                  items: balances.map((b) {
                    final isDef = b.paymentMethod.id == effectiveDefaultWalletId;
                    final defaultTag = isDef ? 'Default • ' : '';
                    return DropdownMenuItem<int>(
                      value: b.paymentMethod.id,
                      child: Text(
                        b.totalSavingAllocated > 0 && _type == 'expense'
                            ? '${b.paymentMethod.name} (${defaultTag}Bebas: ${Formatters.rupiah(b.freeBalance)} • Total: ${Formatters.rupiah(b.realBalance)})'
                            : '${b.paymentMethod.name} (${defaultTag}Saldo: ${Formatters.rupiah(b.realBalance)})',
                        overflow: TextOverflow.ellipsis,
                      ),
                    );
                  }).toList(),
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
                      ? (_type == 'income'
                          ? s.tr(
                              'Pilih tujuan dompet terlebih dahulu',
                              'Please select a destination wallet',
                            )
                          : s.tr(
                              'Pilih sumber dompet terlebih dahulu',
                              'Please select a source wallet',
                            ))
                      : null,
                ),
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
                    final queuedDeltas = _queuedBalanceDeltas(picked);
                    final availReal =
                        picked.realBalance + oldCredit + queuedDeltas.realDelta;
                    final availFree = picked.freeBalance +
                        (existingTx?.savingGoalId == null ? oldCredit : 0) +
                        queuedDeltas.freeDelta;

                    String? warningMsg;
                    if (enteredAmount > availReal) {
                      final kurang = enteredAmount - availReal;
                      warningMsg =
                          'Uang kurang ${Formatters.rupiah(kurang)}! Saldo ${picked.paymentMethod.name} hanya ${Formatters.rupiah(availReal < 0 ? 0 : availReal)}.';
                    } else if (!_useSaving && enteredAmount > availFree) {
                      final kurang = enteredAmount - availFree;
                      warningMsg =
                          'Saldo bebas ${picked.paymentMethod.name} hanya ${Formatters.rupiah(availFree < 0 ? 0 : availFree)} (kurang ${Formatters.rupiah(kurang)}). Sisanya terkunci di Tabungan - aktifkan "Pakai Saldo Tabungan?" jika ingin memakainya.';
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
                                      Icon(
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
                          FimoDropdownField<int>(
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

              // Daftar antrean transaksi (khusus mode tambah multi-input)
              if (widget.existingItem == null && _queuedItems.isNotEmpty) ...[
                const SizedBox(height: 16),
                _buildQueuedItemsCard(theme, s),
              ],

              const SizedBox(height: 18),
              if (widget.existingItem != null)
                Row(
                  children: [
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
                        label: Text(s.tr('Hapus', 'Delete')),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      flex: 2,
                      child: FilledButton.icon(
                        key: const Key('tx_submit_btn'),
                        onPressed: _submitting ? null : _submit,
                        icon: _submitting
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(strokeWidth: 2),
                              )
                            : const Icon(Icons.check_rounded),
                        label: Text(
                          s.tr('Simpan Perubahan', 'Save Changes'),
                        ),
                      ),
                    ),
                  ],
                )
              else
                Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    OutlinedButton.icon(
                      key: const Key('tx_add_another_btn'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: theme.colorScheme.primary,
                        side: BorderSide(
                          color: theme.colorScheme.primary.withValues(alpha: 0.5),
                        ),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 12,
                        ),
                      ),
                      onPressed: _submitting
                          ? null
                          : () => _addCurrentToQueue(
                                activeCats: activeCats,
                                balances: balances,
                                selectedSavingBucket: selectedSavingBucket,
                              ),
                      icon: const Icon(Icons.add_circle_outline_rounded, size: 19),
                      label: Text(
                        s.tr('Tambah Data Lagi', 'Add Another Entry'),
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                    const SizedBox(height: 10),
                    AnimatedBuilder(
                      animation: Listenable.merge([_amountCtrl, _descCtrl]),
                      builder: (context, _) {
                        final totalToSave = _queuedItems.length +
                            (_hasCurrentFormInput() ? 1 : 0);
                        final submitLabel = _queuedItems.isEmpty
                            ? s.tr('Simpan Transaksi', 'Save Transaction')
                            : s.tr(
                                'Simpan Semua ($totalToSave Data)',
                                'Save All ($totalToSave Entries)',
                              );
                        return KeyedSubtree(
                          key: FimoTourKeys.txSaveBtn,
                          child: FilledButton.icon(
                            key: const Key('tx_submit_btn'),
                            onPressed: _submitting ? null : _submit,
                            icon: _submitting
                                ? const SizedBox(
                                    width: 18,
                                    height: 18,
                                    child: CircularProgressIndicator(
                                        strokeWidth: 2),
                                  )
                                : const Icon(Icons.check_rounded),
                            label: Text(submitLabel),
                          ),
                        );
                      },
                    ),
                  ],
                ),
            ],
          ),
        ),
        ),
      ),
      ),
    );
  }

  Widget _buildQueuedItemsCard(ThemeData theme, AppStrings s) {
    final totalIncome = _queuedItems
        .where((e) => e.type == 'income')
        .fold<int>(0, (sum, e) => sum + e.amount);
    final totalExpense = _queuedItems
        .where((e) => e.type != 'income')
        .fold<int>(0, (sum, e) => sum + e.amount);

    return Container(
      key: const Key('tx_queued_list_card'),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: theme.colorScheme.primary.withValues(alpha: 0.25),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(
                Icons.playlist_add_check_rounded,
                size: 18,
                color: theme.colorScheme.primary,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  s.tr(
                    'Siap Disimpan (${_queuedItems.length} Data)',
                    'Ready to Save (${_queuedItems.length} Entries)',
                  ),
                  style: theme.textTheme.labelLarge?.copyWith(
                    fontWeight: FontWeight.w800,
                    color: theme.colorScheme.primary,
                  ),
                ),
              ),
              if (_queuedItems.length > 1)
                InkWell(
                  borderRadius: BorderRadius.circular(8),
                  onTap: _submitting
                      ? null
                      : () => setState(() => _queuedItems.clear()),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 2,
                    ),
                    child: Text(
                      s.tr('Kosongkan', 'Clear'),
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: AppColors.expense,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
            ],
          ),
          if (totalIncome > 0 || totalExpense > 0) ...[
            const SizedBox(height: 6),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                if (totalIncome > 0)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.income.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      '+${Formatters.rupiah(totalIncome)}',
                      style: const TextStyle(
                        color: AppColors.income,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                if (totalExpense > 0)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.expense.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      '-${Formatters.rupiah(totalExpense)}',
                      style: const TextStyle(
                        color: AppColors.expense,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
              ],
            ),
          ],
          const SizedBox(height: 8),
          ...List.generate(_queuedItems.length, (idx) {
            final item = _queuedItems[idx];
            final isIncome = item.type == 'income';
            final accent = isIncome ? AppColors.income : AppColors.expense;
            final metaParts = <String>[
              item.categoryName,
              item.paymentMethodName,
              Formatters.dateShort(item.date),
              if (isIncome)
                item.countAsIncome
                    ? s.tr('Penghasilan', 'Earnings')
                    : s.tr('Pendapatan', 'Other Income'),
              if (item.savingGoalName != null)
                '${s.tr('Tabungan', 'Saving')}: ${item.savingGoalName}',
            ];

            return Padding(
              padding: EdgeInsets.only(
                bottom: idx == _queuedItems.length - 1 ? 0 : 6,
              ),
              child: Material(
                color: theme.colorScheme.surface,
                borderRadius: BorderRadius.circular(10),
                child: InkWell(
                  borderRadius: BorderRadius.circular(10),
                  onTap: _submitting ? null : () => _editQueuedItem(idx),
                  child: Container(
                    padding: const EdgeInsets.fromLTRB(10, 8, 6, 8),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: theme.colorScheme.outlineVariant
                            .withValues(alpha: 0.55),
                      ),
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 28,
                          height: 28,
                          decoration: BoxDecoration(
                            color: accent.withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Icon(
                            isIncome
                                ? Icons.arrow_downward_rounded
                                : Icons.arrow_upward_rounded,
                            size: 16,
                            color: accent,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                item.description.isEmpty
                                    ? item.categoryName
                                    : item.description,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.bodyMedium?.copyWith(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                metaParts.join(' • '),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          '${isIncome ? '+' : '-'}${Formatters.rupiah(item.amount)}',
                          style: theme.textTheme.labelMedium?.copyWith(
                            color: accent,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(width: 2),
                        IconButton(
                          key: Key('queued_tx_remove_$idx'),
                          visualDensity: VisualDensity.compact,
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(
                            minWidth: 28,
                            minHeight: 28,
                          ),
                          icon: Icon(
                            Icons.close_rounded,
                            size: 16,
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                          tooltip: s.tr('Hapus dari antrean', 'Remove'),
                          onPressed: _submitting
                              ? null
                              : () => setState(() => _queuedItems.removeAt(idx)),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            );
          }),
          const SizedBox(height: 6),
          Text(
            s.tr(
              'Tap item untuk ubah lagi, atau isi form di atas untuk tambah data berikutnya.',
              'Tap an item to edit it, or fill the form above to add another entry.',
            ),
            style: theme.textTheme.labelSmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _addCurrentToQueue({
    required List<Category> activeCats,
    required List<PaymentMethodBalanceSummary> balances,
    required SavingGoalAllocationInMethod? selectedSavingBucket,
  }) async {
    FocusScope.of(context).unfocus();
    if (!_formKey.currentState!.validate()) return;
    final s = ref.read(appStringsProvider);
    if (_type == 'expense' && _useSaving && _selectedSavingGoalId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            s.tr(
              'Pilih lokasi saldo saving di atas terlebih dahulu.',
              'Please select a savings balance location above first.',
            ),
          ),
        ),
      );
      return;
    }

    final amount = Formatters.parseRupiah(_amountCtrl.text);
    final catMatch = activeCats.where((c) => c.id == _selectedCategoryId);
    final pmMatch =
        balances.where((b) => b.paymentMethod.id == _selectedPaymentMethodId);
    if (catMatch.isEmpty || pmMatch.isEmpty) return;

    final pickedCat = catMatch.first;
    final pickedBalance = pmMatch.first;
    final savingGoalId =
        (_type == 'expense' && _useSaving) ? _selectedSavingGoalId : null;

    // Cek saldo anti-minus termasuk antrean sebelumnya di dompet yang sama
    if (_type == 'expense' &&
        Formatters.isoDate(_selectedDate)
                .compareTo(pickedBalance.paymentMethod.initialBalanceDate) >=
            0) {
      final deltas = _queuedBalanceDeltas(pickedBalance);
      final availReal = pickedBalance.realBalance + deltas.realDelta;
      final availFree = pickedBalance.freeBalance + deltas.freeDelta;

      if (savingGoalId != null && selectedSavingBucket != null) {
        final queuedSaving = _queuedSavingUsed(
          paymentMethodId: pickedBalance.paymentMethod.id,
          savingGoalId: savingGoalId,
        );
        final availSaving = selectedSavingBucket.amount - queuedSaving;
        if (amount > availSaving) {
          await _showValidationAlert(
            title: s.tr('Saldo Tidak Mencukupi', 'Insufficient Balance'),
            message: s.tr(
              'Saldo saving "${selectedSavingBucket.goal.name}" di ${pickedBalance.paymentMethod.name} tersisa ${Formatters.rupiah(availSaving < 0 ? 0 : availSaving)} setelah antrean.',
              'Savings balance "${selectedSavingBucket.goal.name}" in ${pickedBalance.paymentMethod.name} has ${Formatters.rupiah(availSaving < 0 ? 0 : availSaving)} left after queued items.',
            ),
          );
          return;
        }
      }

      if (amount > availReal) {
        final kurang = amount - availReal;
        await _showValidationAlert(
          title: s.tr('Saldo Tidak Mencukupi', 'Insufficient Balance'),
          message: s.tr(
            'Uang kurang ${Formatters.rupiah(kurang)}! Sisa saldo ${pickedBalance.paymentMethod.name} (setelah antrean) hanya ${Formatters.rupiah(availReal < 0 ? 0 : availReal)}.',
            'Short by ${Formatters.rupiah(kurang)}! Remaining ${pickedBalance.paymentMethod.name} balance (after queue) is ${Formatters.rupiah(availReal < 0 ? 0 : availReal)}.',
          ),
        );
        return;
      }

      if (savingGoalId == null && amount > availFree) {
        final kurang = amount - availFree;
        await _showValidationAlert(
          title: s.tr('Saldo Tidak Mencukupi', 'Insufficient Balance'),
          message: s.tr(
            'Saldo bebas ${pickedBalance.paymentMethod.name} (setelah antrean) hanya ${Formatters.rupiah(availFree < 0 ? 0 : availFree)} (kurang ${Formatters.rupiah(kurang)}).',
            'Free balance in ${pickedBalance.paymentMethod.name} (after queue) is only ${Formatters.rupiah(availFree < 0 ? 0 : availFree)} (short by ${Formatters.rupiah(kurang)}).',
          ),
        );
        return;
      }
    }

    final draft = _QueuedTransactionDraft(
      type: _type,
      expenseSubType: _expenseSubType,
      date: _selectedDate,
      amount: amount,
      categoryId: pickedCat.id,
      categoryName: pickedCat.name,
      description: _descCtrl.text.trim(),
      paymentMethodId: pickedBalance.paymentMethod.id,
      paymentMethodName: pickedBalance.paymentMethod.name,
      savingGoalId: savingGoalId,
      savingGoalName: savingGoalId != null ? selectedSavingBucket?.goal.name : null,
      countAsIncome: _type == 'income' ? _countAsIncome : true,
    );

    setState(() {
      _queuedItems.add(draft);
      _amountCtrl.clear();
      _descCtrl.clear();
    });
  }

  Future<void> _editQueuedItem(int index) async {
    final item = _queuedItems[index];
    setState(() {
      _queuedItems.removeAt(index);
      _type = item.type;
      _expenseSubType = item.expenseSubType;
      _selectedDate = item.date;
      _amountCtrl.text = Formatters.plainNumber(item.amount);
      _descCtrl.text = item.description;
      _selectedCategoryId = item.categoryId;
      _selectedPaymentMethodId = item.paymentMethodId;
      _useSaving = item.savingGoalId != null;
      _countAsIncome = item.type == 'income' ? item.countAsIncome : true;
      _selectedSavingGoalId = item.savingGoalId;
    });
    await _loadAvailableSavings(
      item.paymentMethodId,
      preferredGoalId: item.savingGoalId,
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
    final s = ref.read(appStringsProvider);
    final isEdit = widget.existingItem != null;
    final hasQueue = !isEdit && _queuedItems.isNotEmpty;
    final includeCurrentForm = isEdit || !hasQueue || _hasCurrentFormInput();

    if (includeCurrentForm) {
      if (!_formKey.currentState!.validate()) return;
      if (_type == 'expense' && _useSaving && _selectedSavingGoalId == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              s.tr(
                'Pilih lokasi saldo saving di atas terlebih dahulu.',
                'Please select a savings balance location above first.',
              ),
            ),
          ),
        );
        return;
      }
    }

    setState(() => _submitting = true);
    try {
      final repo = ref.read(financeRepositoryProvider);
      final amount = Formatters.parseRupiah(_amountCtrl.text);
      final savingGoalId =
          (_type == 'expense' && _useSaving) ? _selectedSavingGoalId : null;
      final effectiveCountAsIncome =
          _type == 'income' ? _countAsIncome : true;

      String feedbackMsg;
      if (isEdit) {
        await repo.updateTransaction(
          id: widget.existingItem!.transaction.id,
          type: _type,
          date: _selectedDate,
          description: _descCtrl.text,
          categoryId: _selectedCategoryId!,
          amount: amount,
          paymentMethodId: _selectedPaymentMethodId!,
          savingGoalId: savingGoalId,
          countAsIncome: effectiveCountAsIncome,
        );
        feedbackMsg = s.tr(
          'Perubahan transaksi berhasil disimpan',
          'Transaction changes saved',
        );
      } else if (hasQueue) {
        final batch = <BatchTransactionInput>[
          ..._queuedItems.map((e) => e.toBatchInput()),
          if (includeCurrentForm)
            BatchTransactionInput(
              type: _type,
              date: _selectedDate,
              description: _descCtrl.text,
              categoryId: _selectedCategoryId!,
              amount: amount,
              paymentMethodId: _selectedPaymentMethodId!,
              savingGoalId: savingGoalId,
              countAsIncome: effectiveCountAsIncome,
            ),
        ];
        await repo.addTransactionsBatch(batch);

        final incomeCount = batch.where((e) => e.type == 'income').length;
        final expenseCount = batch.length - incomeCount;
        final totalIncome = batch
            .where((e) => e.type == 'income')
            .fold<int>(0, (sum, e) => sum + e.amount);
        final totalExpense = batch
            .where((e) => e.type != 'income')
            .fold<int>(0, (sum, e) => sum + e.amount);

        if (expenseCount == 0) {
          feedbackMsg = s.tr(
            '$incomeCount pemasukan (${Formatters.rupiah(totalIncome)}) berhasil disimpan',
            '$incomeCount income entries (${Formatters.rupiah(totalIncome)}) saved',
          );
        } else if (incomeCount == 0) {
          feedbackMsg = s.tr(
            '$expenseCount pengeluaran (${Formatters.rupiah(totalExpense)}) berhasil disimpan',
            '$expenseCount expenses (${Formatters.rupiah(totalExpense)}) saved',
          );
        } else {
          feedbackMsg = s.tr(
            '${batch.length} transaksi berhasil disimpan',
            '${batch.length} transactions saved',
          );
        }
      } else {
        await repo.addTransaction(
          type: _type,
          date: _selectedDate,
          description: _descCtrl.text,
          categoryId: _selectedCategoryId!,
          amount: amount,
          paymentMethodId: _selectedPaymentMethodId!,
          savingGoalId: savingGoalId,
          countAsIncome: effectiveCountAsIncome,
        );
        feedbackMsg = _type == 'income'
            ? (effectiveCountAsIncome
                ? s.tr(
                    'Pemasukan ${Formatters.rupiah(amount)} berhasil disimpan',
                    'Income ${Formatters.rupiah(amount)} saved',
                  )
                : s.tr(
                    'Uang masuk ${Formatters.rupiah(amount)} disimpan (tanpa menambah Total Pemasukan)',
                    'Cash in ${Formatters.rupiah(amount)} saved (excluded from Total Income)',
                  ))
            : s.tr(
                'Pengeluaran ${Formatters.rupiah(amount)} berhasil disimpan',
                'Expense ${Formatters.rupiah(amount)} saved',
              );
      }
      notifyDataChanged(ref, message: feedbackMsg);
      final tourNotifier = ref.read(appTourProvider.notifier);
      tourNotifier.notifyActionAfterPop(FimoTourEvents.savedTransaction);
      if (mounted) Navigator.pop(context);
    } on FinanceValidationException catch (e) {
      if (mounted) {
        await _showValidationAlert(
          title: e.message.toLowerCase().contains('saldo')
              ? s.tr('Saldo Tidak Mencukupi', 'Insufficient Balance')
              : s.tr('Tidak Dapat Menyimpan', 'Cannot Save'),
          message: e.message,
        );
      }
    } catch (e) {
      if (mounted) {
        await _showValidationAlert(
          title: s.tr('Gagal Menyimpan Transaksi', 'Failed to Save Transaction'),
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
