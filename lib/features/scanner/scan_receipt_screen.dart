import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/responsive/responsive_layout.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../data/database/app_database.dart';
import '../../data/models/finance_models.dart';
import '../../data/repositories/finance_repository.dart';
import '../../providers/app_providers.dart';
import '../../services/receipt_ocr_service.dart';
import '../../services/receipt_parser.dart';

enum _ReceiptSaveMode { combined, splitItems }

class _EditableReceiptItem {
  _EditableReceiptItem({
    required String name,
    required int amount,
    required this.subType,
    required this.categoryId,
    this.quantity = 1,
  })  : included = true,
        nameCtrl = TextEditingController(text: name),
        amountCtrl = TextEditingController(
          text: amount > 0 ? Formatters.plainNumber(amount) : '',
        );

  final TextEditingController nameCtrl;
  final TextEditingController amountCtrl;
  String subType; // 'needs' | 'wants'
  int? categoryId;
  int quantity;
  bool included;

  int get amount => Formatters.parseRupiah(amountCtrl.text);

  void dispose() {
    nameCtrl.dispose();
    amountCtrl.dispose();
  }
}

/// Layar Scan Struk 100% Offline (Google ML Kit Latin OCR + Parser Struk Indonesia):
/// - Membaca toko, tanggal, total, dan daftar isi item belanjaan
/// - 2 mode simpan: Gabung 1 Transaksi atau Pecah per Item (bisa pisah Needs & Wants!)
class ScanReceiptScreen extends ConsumerStatefulWidget {
  const ScanReceiptScreen({super.key});

  @override
  ConsumerState<ScanReceiptScreen> createState() => _ScanReceiptScreenState();
}

class _ScanReceiptScreenState extends ConsumerState<ScanReceiptScreen> {
  static const _sampleReceiptIndomaret = '''
INDOMARET SUDIRMAN 2
JL. JEND SUDIRMAN NO. 45
12/12/2026 14:15  KASIR: RINA
--------------------------------
INDOMILK UHT 1L   2  17.000   34.000
ROTI TAWAR SARI   1  16.500   16.500
AQUA BOTOL 600ML
  2 x 4.000                    8.000
KOPI KENANGAN     1  22.000   22.000
CHITATO SAPI PGG  1  12.500   12.500
--------------------------------
SUBTOTAL                      93.000
DISKON                         3.000
TOTAL BELANJA                 90.000
QRIS                          90.000
TERIMA KASIH
''';

  bool _scanning = false;
  bool _saving = false;
  ParsedReceipt? _parsed;
  _ReceiptSaveMode _saveMode = _ReceiptSaveMode.combined;

  DateTime _selectedDate = DateTime.now();
  int? _selectedPaymentMethodId;

  // Mode Gabung (1 Transaksi)
  final _combinedDescCtrl = TextEditingController();
  final _combinedAmountCtrl = TextEditingController();
  String _combinedSubType = 'needs';
  int? _combinedCategoryId;

  // Mode Pecah per Item
  final List<_EditableReceiptItem> _editableItems = [];

  @override
  void dispose() {
    _combinedDescCtrl.dispose();
    _combinedAmountCtrl.dispose();
    for (final item in _editableItems) {
      item.dispose();
    }
    super.dispose();
  }

  void _clearEditableItems() {
    for (final item in _editableItems) {
      item.dispose();
    }
    _editableItems.clear();
  }

  int? _defaultCategoryForSubType(
    String subType,
    List<Category> needsCats,
    List<Category> wantsCats,
  ) {
    final pool = subType == 'wants' ? wantsCats : needsCats;
    if (pool.isNotEmpty) return pool.first.id;
    final fallback = subType == 'wants' ? needsCats : wantsCats;
    return fallback.isNotEmpty ? fallback.first.id : null;
  }

  void _applyParsedReceipt(
    ParsedReceipt result,
    List<Category> needsCats,
    List<Category> wantsCats,
    List<PaymentMethodBalanceSummary> balances,
  ) {
    _clearEditableItems();

    _parsed = result;
    _selectedDate = result.date;
    _selectedPaymentMethodId ??=
        balances.isNotEmpty ? balances.first.paymentMethod.id : null;

    _combinedSubType = result.suggestedSubType;
    _combinedCategoryId =
        _defaultCategoryForSubType(_combinedSubType, needsCats, wantsCats);
    _combinedDescCtrl.text = result.buildCombinedDescription();
    _combinedAmountCtrl.text =
        result.totalAmount > 0 ? Formatters.plainNumber(result.totalAmount) : '';

    for (final item in result.items) {
      final label = item.quantity > 1
          ? '${item.name} (x${item.quantity})'
          : item.name;
      _editableItems.add(
        _EditableReceiptItem(
          name: label,
          amount: item.totalPrice,
          quantity: item.quantity,
          subType: item.suggestedSubType,
          categoryId: _defaultCategoryForSubType(
            item.suggestedSubType,
            needsCats,
            wantsCats,
          ),
        ),
      );
    }

    // Jika terdeteksi >= 2 item, tetap default ke Gabung tapi badge jumlah item terlihat jelas
    _saveMode = _ReceiptSaveMode.combined;
    setState(() {});
  }

  Future<void> _scanFromSource(
    ReceiptImageSource source,
    List<Category> needsCats,
    List<Category> wantsCats,
    List<PaymentMethodBalanceSummary> balances,
  ) async {
    if (!ReceiptOcrService.isNativeOcrSupported) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Scan kamera/galeri offline (ML Kit) aktif di Android/iOS APK. Di Web preview kamu bisa klik "Contoh Struk" atau "Tempel Teks"!',
          ),
        ),
      );
      return;
    }

    setState(() => _scanning = true);
    try {
      final result = await ReceiptOcrService.pickAndScan(source);
      if (!mounted) return;
      if (result == null) {
        setState(() => _scanning = false);
        return;
      }
      if (result.rawText.trim().isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Teks pada foto tidak terbaca jelas. Coba foto ulang dengan cahaya terang & fokus tajam.',
            ),
          ),
        );
      } else {
        _applyParsedReceipt(result, needsCats, wantsCats, balances);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Gagal memindai struk: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _scanning = false);
    }
  }

  Future<void> _openPasteTextDialog(
    List<Category> needsCats,
    List<Category> wantsCats,
    List<PaymentMethodBalanceSummary> balances,
  ) async {
    final textCtrl = TextEditingController();
    final submitted = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Tempel Teks Struk / Bukti'),
        content: TextField(
          controller: textCtrl,
          maxLines: 8,
          decoration: const InputDecoration(
            hintText: 'Tempel teks struk belanja atau bukti transfer di sini...',
            alignLabelWithHint: true,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, textCtrl.text),
            child: const Text('Baca Struk'),
          ),
        ],
      ),
    );
    textCtrl.dispose();
    if (submitted == null || submitted.trim().isEmpty || !mounted) return;
    final parsed = ReceiptParser.parseFromRawText(submitted);
    _applyParsedReceipt(parsed, needsCats, wantsCats, balances);
  }

  void _addManualItem(List<Category> needsCats, List<Category> wantsCats) {
    setState(() {
      _editableItems.add(
        _EditableReceiptItem(
          name: '',
          amount: 0,
          subType: 'needs',
          categoryId: _defaultCategoryForSubType('needs', needsCats, wantsCats),
        ),
      );
    });
  }

  Future<void> _saveToDatabase() async {
    if (_selectedPaymentMethodId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Pilih Payment Method terlebih dahulu.')),
      );
      return;
    }

    final repo = ref.read(financeRepositoryProvider);
    setState(() => _saving = true);

    try {
      if (_saveMode == _ReceiptSaveMode.combined) {
        final amount = Formatters.parseRupiah(_combinedAmountCtrl.text);
        if (amount <= 0) {
          throw Exception('Nominal total harus lebih dari Rp 0.');
        }
        if (_combinedCategoryId == null) {
          throw Exception('Pilih kategori pengeluaran terlebih dahulu.');
        }
        await repo.addTransaction(
          type: 'expense',
          date: _selectedDate,
          description: _combinedDescCtrl.text.trim(),
          categoryId: _combinedCategoryId!,
          amount: amount,
          paymentMethodId: _selectedPaymentMethodId!,
        );
        notifyDataChanged(ref);
        if (!mounted) return;
        Navigator.of(context).pop(true);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Pengeluaran ${Formatters.rupiah(amount)} berhasil disimpan dari Scan Struk!',
            ),
          ),
        );
      } else {
        final checked =
            _editableItems.where((e) => e.included && e.amount > 0).toList();
        if (checked.isEmpty) {
          throw Exception(
            'Centang minimal 1 item dengan nominal lebih dari Rp 0.',
          );
        }
        final storePrefix = (_parsed?.merchantName.trim().isNotEmpty ?? false)
            ? '${_parsed!.merchantName.trim()} - '
            : '';
        final batchItems = <({String description, int categoryId, int amount})>[];
        var savedSum = 0;
        for (final item in checked) {
          if (item.categoryId == null) {
            throw Exception('Semua item yang dicentang harus punya kategori.');
          }
          final itemName = item.nameCtrl.text.trim().isEmpty
              ? 'Item Struk'
              : item.nameCtrl.text.trim();
          batchItems.add((
            description: '$storePrefix$itemName',
            categoryId: item.categoryId!,
            amount: item.amount,
          ));
          savedSum += item.amount;
        }
        await repo.addExpenseBatch(
          date: _selectedDate,
          paymentMethodId: _selectedPaymentMethodId!,
          items: batchItems,
        );
        final savedCount = batchItems.length;
        notifyDataChanged(ref);
        if (!mounted) return;
        Navigator.of(context).pop(true);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              '$savedCount item (${Formatters.rupiah(savedSum)}) berhasil disimpan!',
            ),
          ),
        );
      }
    } on FinanceValidationException catch (e) {
      if (mounted) {
        await showDialog<void>(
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
              e.message.toLowerCase().contains('saldo')
                  ? 'Saldo Tidak Mencukupi'
                  : 'Tidak Dapat Menyimpan',
              textAlign: TextAlign.center,
              style: const TextStyle(fontWeight: FontWeight.w800),
            ),
            content: Text(
              e.message,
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
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.toString().replaceFirst('Exception: ', ''))),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final needsCats = ref.watch(needsCategoriesProvider).valueOrNull ?? const [];
    final wantsCats = ref.watch(wantsCategoriesProvider).valueOrNull ?? const [];
    final balances =
        ref.watch(paymentMethodBalancesProvider).valueOrNull ?? const [];

    if (_selectedPaymentMethodId == null && balances.isNotEmpty) {
      _selectedPaymentMethodId = balances.first.paymentMethod.id;
    }

    final checkedItems =
        _editableItems.where((e) => e.included && e.amount > 0).toList();
    final splitTotal = checkedItems.fold<int>(0, (s, e) => s + e.amount);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Scan Struk Offline'),
      ),
      body: Column(
        children: [
          Expanded(
            child: ListView(
              padding: EdgeInsets.fromLTRB(
                ResponsiveLayout.horizontalPadding(context),
                8,
                ResponsiveLayout.horizontalPadding(context),
                28,
              ),
              children: [
                Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 960),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        // 1. Hero Scan Card (Kamera / Galeri / Contoh Struk)
                        Container(
                          padding: const EdgeInsets.all(18),
                          decoration: BoxDecoration(
                            gradient: AppColors.brandGradient(context),
                            borderRadius: BorderRadius.circular(24),
                            boxShadow: AppColors.brandGlowShadow(context),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 9,
                                      vertical: 3.5,
                                    ),
                                    decoration: BoxDecoration(
                                      color: Colors.white.withValues(alpha: 0.22),
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                    child: const Text(
                                      '100% OFFLINE • GRATIS',
                                      style: TextStyle(
                                        color: Colors.white,
                                        fontSize: 10,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 10),
                              const Text(
                                'Baca Total & Isi Struk Otomatis',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 18,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              const SizedBox(height: 4),
                              const Text(
                                'Diproses langsung di HP tanpa internet & tanpa server. Mendukung struk minimarket, kafe, hingga bukti QRIS.',
                                style: TextStyle(
                                  color: Colors.white70,
                                  fontSize: 12.5,
                                ),
                              ),
                              const SizedBox(height: 14),
                              Row(
                                children: [
                                  Expanded(
                                    child: FilledButton.icon(
                                      style: FilledButton.styleFrom(
                                        backgroundColor: Colors.white,
                                        foregroundColor: AppColors.primary,
                                      ),
                                      onPressed: _scanning
                                          ? null
                                          : () => _scanFromSource(
                                                ReceiptImageSource.camera,
                                                needsCats,
                                                wantsCats,
                                                balances,
                                              ),
                                      icon: const Icon(
                                        Icons.camera_alt_rounded,
                                        size: 18,
                                      ),
                                      label: const Text('Kamera'),
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: FilledButton.icon(
                                      style: FilledButton.styleFrom(
                                        backgroundColor:
                                            Colors.white.withValues(alpha: 0.20),
                                        foregroundColor: Colors.white,
                                      ),
                                      onPressed: _scanning
                                          ? null
                                          : () => _scanFromSource(
                                                ReceiptImageSource.gallery,
                                                needsCats,
                                                wantsCats,
                                                balances,
                                              ),
                                      icon: const Icon(
                                        Icons.photo_library_rounded,
                                        size: 18,
                                      ),
                                      label: const Text('Galeri'),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 10),
                              Row(
                                children: [
                                  Expanded(
                                    child: OutlinedButton.icon(
                                      style: OutlinedButton.styleFrom(
                                        foregroundColor: Colors.white,
                                        backgroundColor:
                                            Colors.white.withValues(alpha: 0.16),
                                        side: BorderSide(
                                          color: Colors.white
                                              .withValues(alpha: 0.40),
                                        ),
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 10,
                                          vertical: 9,
                                        ),
                                      ),
                                      onPressed: _scanning
                                          ? null
                                          : () => _openPasteTextDialog(
                                                needsCats,
                                                wantsCats,
                                                balances,
                                              ),
                                      icon: const Icon(
                                        Icons.paste_rounded,
                                        size: 15,
                                        color: Colors.white,
                                      ),
                                      label: const Text(
                                        'Tempel Teks',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          color: Colors.white,
                                          fontSize: 12,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: OutlinedButton.icon(
                                      style: OutlinedButton.styleFrom(
                                        foregroundColor: Colors.white,
                                        backgroundColor:
                                            Colors.white.withValues(alpha: 0.16),
                                        side: BorderSide(
                                          color: Colors.white
                                              .withValues(alpha: 0.40),
                                        ),
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 10,
                                          vertical: 9,
                                        ),
                                      ),
                                      onPressed: _scanning
                                          ? null
                                          : () => _applyParsedReceipt(
                                                ReceiptParser.parseFromRawText(
                                                  _sampleReceiptIndomaret,
                                                ),
                                                needsCats,
                                                wantsCats,
                                                balances,
                                              ),
                                      icon: const Icon(
                                        Icons.receipt_long_rounded,
                                        size: 15,
                                        color: Colors.white,
                                      ),
                                      label: const Text(
                                        'Coba Contoh Struk',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          color: Colors.white,
                                          fontSize: 12,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),

                        if (_scanning) ...[
                          const SizedBox(height: 24),
                          const Center(child: CircularProgressIndicator()),
                          const SizedBox(height: 10),
                          const Center(
                            child: Text('Membaca teks pada struk secara offline...'),
                          ),
                        ],

                        if (_parsed != null && !_scanning) ...[
                          const SizedBox(height: 16),

                          // 2. Ringkasan Deteksi + Tanggal & Payment Method
                          Card(
                            child: Padding(
                              padding: const EdgeInsets.all(15),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  Row(
                                    children: [
                                      Container(
                                        width: 34,
                                        height: 34,
                                        decoration: BoxDecoration(
                                          color: AppColors.income
                                              .withValues(alpha: 0.14),
                                          shape: BoxShape.circle,
                                        ),
                                        child: const Icon(
                                          Icons.check_circle_rounded,
                                          color: AppColors.income,
                                          size: 20,
                                        ),
                                      ),
                                      const SizedBox(width: 10),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              _parsed!.merchantName.isEmpty
                                                  ? 'Struk Berhasil Dibaca'
                                                  : _parsed!.merchantName,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: const TextStyle(
                                                fontWeight: FontWeight.w800,
                                                fontSize: 15,
                                              ),
                                            ),
                                            Text(
                                              '${_parsed!.items.length} item terdeteksi • Total struk ${Formatters.rupiah(_parsed!.totalAmount)}',
                                              style: theme.textTheme.bodySmall
                                                  ?.copyWith(
                                                color: theme.colorScheme
                                                    .onSurfaceVariant,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 14),
                                  // Tanggal
                                  InkWell(
                                    borderRadius: BorderRadius.circular(14),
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
                                        labelText: 'Tanggal Transaksi',
                                        prefixIcon: Icon(
                                          Icons.calendar_today_rounded,
                                          size: 18,
                                        ),
                                      ),
                                      child: Text(
                                        Formatters.dateFull(_selectedDate),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(height: 12),
                                  // Payment Method
                                  DropdownButtonFormField<int>(
                                    initialValue: _selectedPaymentMethodId,
                                    isExpanded: true,
                                    decoration: const InputDecoration(
                                      labelText: 'Payment Method',
                                      prefixIcon: Icon(
                                        Icons.account_balance_wallet_rounded,
                                        size: 19,
                                      ),
                                    ),
                                    items: balances
                                        .map(
                                          (b) => DropdownMenuItem<int>(
                                            value: b.paymentMethod.id,
                                            child: Text(
                                              '${b.paymentMethod.name} (${Formatters.rupiah(b.realBalance)})',
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                          ),
                                        )
                                        .toList(),
                                    onChanged: (v) => setState(
                                      () => _selectedPaymentMethodId = v,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(height: 14),

                          // 3. Pilih Mode Simpan: Gabung vs Pecah per Item
                          SegmentedButton<_ReceiptSaveMode>(
                            showSelectedIcon: false,
                            segments: [
                              const ButtonSegment(
                                value: _ReceiptSaveMode.combined,
                                icon: Icon(Icons.receipt_rounded, size: 17),
                                label: Text('Gabung (1)'),
                              ),
                              ButtonSegment(
                                value: _ReceiptSaveMode.splitItems,
                                icon: const Icon(Icons.checklist_rounded,
                                    size: 17),
                                label: Text(
                                  'Pecah Item (${_editableItems.length})',
                                ),
                              ),
                            ],
                            selected: {_saveMode},
                            onSelectionChanged: (set) =>
                                setState(() => _saveMode = set.first),
                          ),
                          const SizedBox(height: 14),

                          // 4A. FORM MODE GABUNG (1 TRANSAKSI)
                          if (_saveMode == _ReceiptSaveMode.combined)
                            Card(
                              child: Padding(
                                padding: const EdgeInsets.all(15),
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    TextField(
                                      controller: _combinedDescCtrl,
                                      decoration: const InputDecoration(
                                        labelText: 'Deskripsi Pengeluaran',
                                        prefixIcon:
                                            Icon(Icons.description_outlined),
                                      ),
                                    ),
                                    const SizedBox(height: 12),
                                    TextField(
                                      controller: _combinedAmountCtrl,
                                      keyboardType: TextInputType.number,
                                      inputFormatters: [
                                        ThousandsSeparatorInputFormatter(),
                                      ],
                                      decoration: const InputDecoration(
                                        labelText: 'Total Nominal',
                                        prefixText: 'Rp ',
                                      ),
                                    ),
                                    const SizedBox(height: 12),
                                    Row(
                                      children: [
                                        Expanded(
                                          child: ChoiceChip(
                                            label: const Center(
                                                child: Text('Needs')),
                                            selected:
                                                _combinedSubType == 'needs',
                                            onSelected: (_) {
                                              setState(() {
                                                _combinedSubType = 'needs';
                                                _combinedCategoryId =
                                                    _defaultCategoryForSubType(
                                                  'needs',
                                                  needsCats,
                                                  wantsCats,
                                                );
                                              });
                                            },
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        Expanded(
                                          child: ChoiceChip(
                                            label: const Center(
                                                child: Text('Wants')),
                                            selected:
                                                _combinedSubType == 'wants',
                                            onSelected: (_) {
                                              setState(() {
                                                _combinedSubType = 'wants';
                                                _combinedCategoryId =
                                                    _defaultCategoryForSubType(
                                                  'wants',
                                                  needsCats,
                                                  wantsCats,
                                                );
                                              });
                                            },
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 12),
                                    Builder(
                                      builder: (_) {
                                        final catPool =
                                            _combinedSubType == 'wants'
                                                ? wantsCats
                                                : needsCats;
                                        final validCatId = catPool.any(
                                                (c) => c.id == _combinedCategoryId)
                                            ? _combinedCategoryId
                                            : (catPool.isNotEmpty
                                                ? catPool.first.id
                                                : null);
                                        if (validCatId != _combinedCategoryId) {
                                          _combinedCategoryId = validCatId;
                                        }
                                        return DropdownButtonFormField<int>(
                                          initialValue: validCatId,
                                          isExpanded: true,
                                          decoration: InputDecoration(
                                            labelText:
                                                'Kategori (${_combinedSubType.toUpperCase()})',
                                            prefixIcon: const Icon(
                                              Icons.category_rounded,
                                              size: 19,
                                            ),
                                          ),
                                          items: catPool
                                              .map(
                                                (c) => DropdownMenuItem<int>(
                                                  value: c.id,
                                                  child: Text(
                                                    c.name,
                                                    overflow:
                                                        TextOverflow.ellipsis,
                                                  ),
                                                ),
                                              )
                                              .toList(),
                                          onChanged: (v) => setState(
                                            () => _combinedCategoryId = v,
                                          ),
                                        );
                                      },
                                    ),
                                  ],
                                ),
                              ),
                            )
                          // 4B. FORM MODE PECAH PER ITEM (SPLIT NEEDS / WANTS)
                          else ...[
                            if (_editableItems.isEmpty)
                              Card(
                                child: Padding(
                                  padding: const EdgeInsets.all(18),
                                  child: Column(
                                    children: [
                                      Text(
                                        'Belum ada daftar item terdeteksi pada struk ini. Kamu bisa tambah item manual atau gunakan mode Gabung (1).',
                                        textAlign: TextAlign.center,
                                        style: theme.textTheme.bodySmall,
                                      ),
                                      const SizedBox(height: 10),
                                      OutlinedButton.icon(
                                        onPressed: () => _addManualItem(
                                          needsCats,
                                          wantsCats,
                                        ),
                                        icon: const Icon(Icons.add_rounded),
                                        label: const Text('Tambah Item Manual'),
                                      ),
                                    ],
                                  ),
                                ),
                              )
                            else ...[
                              ..._editableItems.asMap().entries.map((entry) {
                                final idx = entry.key;
                                final item = entry.value;
                                final pool = item.subType == 'wants'
                                    ? wantsCats
                                    : needsCats;
                                final validCat = pool
                                        .any((c) => c.id == item.categoryId)
                                    ? item.categoryId
                                    : (pool.isNotEmpty ? pool.first.id : null);
                                item.categoryId = validCat;

                                return Padding(
                                  padding: const EdgeInsets.only(bottom: 10),
                                  child: Card(
                                    child: Padding(
                                      padding: const EdgeInsets.all(12),
                                      child: Column(
                                        children: [
                                          Row(
                                            children: [
                                              Checkbox(
                                                value: item.included,
                                                onChanged: (v) => setState(
                                                  () =>
                                                      item.included = v ?? true,
                                                ),
                                              ),
                                              Expanded(
                                                child: TextField(
                                                  controller: item.nameCtrl,
                                                  decoration:
                                                      const InputDecoration(
                                                    labelText: 'Nama Item',
                                                    isDense: true,
                                                  ),
                                                ),
                                              ),
                                              IconButton(
                                                tooltip: 'Hapus item',
                                                icon: const Icon(
                                                  Icons.delete_outline_rounded,
                                                  color: AppColors.expense,
                                                  size: 20,
                                                ),
                                                onPressed: () {
                                                  setState(() {
                                                    final removed =
                                                        _editableItems
                                                            .removeAt(idx);
                                                    removed.dispose();
                                                  });
                                                },
                                              ),
                                            ],
                                          ),
                                          const SizedBox(height: 8),
                                          TextField(
                                            controller: item.amountCtrl,
                                            keyboardType: TextInputType.number,
                                            inputFormatters: [
                                              ThousandsSeparatorInputFormatter(),
                                            ],
                                            onChanged: (_) => setState(() {}),
                                            decoration: const InputDecoration(
                                              labelText: 'Nominal',
                                              prefixText: 'Rp ',
                                              isDense: true,
                                            ),
                                          ),
                                          const SizedBox(height: 8),
                                          Row(
                                            children: [
                                              Expanded(
                                                child: ChoiceChip(
                                                  label: const Center(
                                                      child: Text('Needs')),
                                                  selected:
                                                      item.subType == 'needs',
                                                  onSelected: (_) => setState(() {
                                                    item.subType = 'needs';
                                                    item.categoryId =
                                                        _defaultCategoryForSubType(
                                                      'needs',
                                                      needsCats,
                                                      wantsCats,
                                                    );
                                                  }),
                                                ),
                                              ),
                                              const SizedBox(width: 6),
                                              Expanded(
                                                child: ChoiceChip(
                                                  label: const Center(
                                                      child: Text('Wants')),
                                                  selected:
                                                      item.subType == 'wants',
                                                  onSelected: (_) => setState(() {
                                                    item.subType = 'wants';
                                                    item.categoryId =
                                                        _defaultCategoryForSubType(
                                                      'wants',
                                                      needsCats,
                                                      wantsCats,
                                                    );
                                                  }),
                                                ),
                                              ),
                                            ],
                                          ),
                                          const SizedBox(height: 8),
                                          DropdownButtonFormField<int>(
                                            initialValue: validCat,
                                            isExpanded: true,
                                            decoration: InputDecoration(
                                              labelText:
                                                  'Kategori (${item.subType.toUpperCase()})',
                                              isDense: true,
                                            ),
                                            items: pool
                                                .map(
                                                  (c) => DropdownMenuItem<int>(
                                                    value: c.id,
                                                    child: Text(
                                                      c.name,
                                                      overflow:
                                                          TextOverflow.ellipsis,
                                                    ),
                                                  ),
                                                )
                                                .toList(),
                                            onChanged: (v) => setState(
                                              () => item.categoryId = v,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                );
                              }),
                              OutlinedButton.icon(
                                onPressed: () =>
                                    _addManualItem(needsCats, wantsCats),
                                icon: const Icon(Icons.add_rounded, size: 18),
                                label: const Text('Tambah Item Lain'),
                              ),
                              const SizedBox(height: 8),
                              Container(
                                padding: const EdgeInsets.all(12),
                                decoration: BoxDecoration(
                                  color: isDark
                                      ? AppColors.darkSurfaceElevated
                                      : AppColors.skyTint,
                                  borderRadius: BorderRadius.circular(14),
                                ),
                                child: Row(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  children: [
                                    Expanded(
                                      child: Text(
                                        'Total ${checkedItems.length} item dicentang:',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w700,
                                          fontSize: 12.5,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Text(
                                      Formatters.rupiah(splitTotal),
                                      style: TextStyle(
                                        fontWeight: FontWeight.w800,
                                        fontSize: 14,
                                        color: isDark
                                            ? AppColors.primaryLight
                                            : AppColors.primary,
                                        fontFeatures: const [
                                          FontFeature.tabularFigures(),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ],

                          const SizedBox(height: 14),
                          // 5. Teks Mentah OCR (collapsible)
                          Card(
                            clipBehavior: Clip.antiAlias,
                            child: ExpansionTile(
                              title: const Text(
                                'Lihat Teks Asli Hasil Scan',
                                style: TextStyle(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 13.5,
                                ),
                              ),
                              children: [
                                Container(
                                  width: double.infinity,
                                  padding: const EdgeInsets.all(14),
                                  color: isDark
                                      ? AppColors.darkBackground
                                      : AppColors.skySoftCard,
                                  child: SelectableText(
                                    _parsed!.rawText,
                                    style: const TextStyle(
                                      fontFamily: 'monospace',
                                      fontSize: 11.5,
                                      height: 1.4,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),

          // Sticky Bottom Save Bar
          if (_parsed != null && !_scanning)
            Container(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
              decoration: BoxDecoration(
                color: isDark ? AppColors.darkSurface : Colors.white,
                border: Border(
                  top: BorderSide(
                    color:
                        isDark ? AppColors.darkBorder : AppColors.lightBorder,
                  ),
                ),
              ),
              child: SafeArea(
                top: false,
                child: SizedBox(
                  width: double.infinity,
                  height: 50,
                  child: FilledButton.icon(
                    onPressed: _saving ? null : _saveToDatabase,
                    icon: _saving
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Icon(Icons.check_rounded),
                    label: Text(
                      _saveMode == _ReceiptSaveMode.combined
                          ? 'Simpan Pengeluaran'
                          : 'Simpan ${checkedItems.length} Item (${Formatters.rupiah(splitTotal)})',
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
