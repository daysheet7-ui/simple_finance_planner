import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/responsive/responsive_layout.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/fimo_logo_loader.dart';
import '../../core/widgets/sliding_pill_control.dart';
import '../../data/database/app_database.dart';
import '../../data/models/finance_models.dart';
import '../../data/repositories/finance_repository.dart';
import '../../providers/app_providers.dart';
import '../../services/receipt_ai_service.dart';
import '../../services/receipt_ocr_service.dart';
import '../../services/receipt_parser.dart';
import 'gemini_key_sheet.dart';
import 'receipt_camera_screen.dart';

enum _ReceiptSaveMode { combined, splitItems }

enum _QuickScanInput { pasteText, sampleReceipt }

class _EditableReceiptItem {
  _EditableReceiptItem({
    required String name,
    required int amount,
    required this.subType,
    required this.categoryId,
    this.quantity = 1,
    this.unitPrice,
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
  int? unitPrice;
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
  const ScanReceiptScreen({
    super.key,
    this.embedded = false,
  });

  /// true ketika tampil langsung sebagai tab di bottom navigation bar (tanpa tombol back).
  final bool embedded;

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
  bool _isSamplePreview = false;
  ParsedReceipt? _parsed;
  String? _fallbackNotice;
  _ReceiptSaveMode _saveMode = _ReceiptSaveMode.combined;
  ReceiptImageSource _selectedMediaAction = ReceiptImageSource.camera;
  _QuickScanInput _selectedQuickAction = _QuickScanInput.pasteText;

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

  void _cancelParsedReceipt() {
    setState(() {
      _parsed = null;
      _isSamplePreview = false;
      _fallbackNotice = null;
      _saveMode = _ReceiptSaveMode.combined;
      _combinedDescCtrl.clear();
      _combinedAmountCtrl.clear();
      _clearEditableItems();
    });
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
    List<PaymentMethodBalanceSummary> balances, {
    String? fallbackNotice,
    bool isSample = false,
  }) {
    _clearEditableItems();

    _parsed = result;
    _isSamplePreview = isSample;
    _fallbackNotice = fallbackNotice;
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
          unitPrice: item.unitPrice,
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

  Future<void> _selectScanEngine(ReceiptScanEngine target) async {
    if (target == ReceiptScanEngine.offline) {
      await ref
          .read(receiptScanEngineProvider.notifier)
          .setEngine(ReceiptScanEngine.offline);
      return;
    }

    final savedKey = ref.read(geminiApiKeyProvider);
    if (!ReceiptAiService.hasUsableKey(savedKey)) {
      await showReceiptEngineSettingsSheet(
        context,
        ref,
        autoSelectAiOnSave: true,
      );
      return;
    }

    await ref
        .read(receiptScanEngineProvider.notifier)
        .setEngine(ReceiptScanEngine.aiVision);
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
            'Scan kamera/galeri aktif di Android/iOS APK. Di Web preview kamu bisa klik "Coba Contoh Struk" atau "Tempel Teks"!',
          ),
        ),
      );
      return;
    }

    final engine = ref.read(receiptScanEngineProvider);
    final resolvedKey =
        ReceiptAiService.resolveApiKey(ref.read(geminiApiKeyProvider));

    try {
      String? galleryPath;
      if (source == ReceiptImageSource.gallery) {
        setState(() => _scanning = true);
        galleryPath = await ReceiptOcrService.pickGalleryImagePath();
        if (mounted) setState(() => _scanning = false);
        if (galleryPath == null || !mounted) return;
      }

      final outcome = await Navigator.of(context).push<ReceiptCameraOutcome>(
        MaterialPageRoute<ReceiptCameraOutcome>(
          builder: (_) => ReceiptCameraScreen(
            initialEngine: engine,
            resolvedApiKey: resolvedKey,
            initialGalleryImagePath: galleryPath,
            onEngineChanged: (nextEngine) {
              ref
                  .read(receiptScanEngineProvider.notifier)
                  .setEngine(nextEngine);
            },
          ),
        ),
      );

      if (!mounted || outcome == null) return;

      final result = outcome.receipt;
      if (result.rawText.trim().isEmpty &&
          result.totalAmount <= 0 &&
          result.items.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Teks pada struk tidak terbaca jelas. Coba arahkan lebih dekat ke dalam bingkai & nyalakan flash jika redup.',
            ),
          ),
        );
      } else {
        _applyParsedReceipt(
          result,
          needsCats,
          wantsCats,
          balances,
          fallbackNotice: outcome.fallbackNotice,
        );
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
    final parsed = ReceiptParser.parseFromRawText(
      submitted,
      engineLabel: 'Teks Manual',
    );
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
        const SnackBar(content: Text('Pilih Dompet Keuangan terlebih dahulu.')),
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
        if (widget.embedded) {
          setState(() {
            _parsed = null;
            _fallbackNotice = null;
            _clearEditableItems();
          });
        } else {
          Navigator.of(context).pop(true);
        }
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
        if (widget.embedded) {
          setState(() {
            _parsed = null;
            _fallbackNotice = null;
            _clearEditableItems();
          });
        } else {
          Navigator.of(context).pop(true);
        }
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
    final s = ref.watch(appStringsProvider);
    final needsCats = ref.watch(needsCategoriesProvider).valueOrNull ?? const [];
    final wantsCats = ref.watch(wantsCategoriesProvider).valueOrNull ?? const [];
    final balances =
        ref.watch(paymentMethodBalancesProvider).valueOrNull ?? const [];
    final scanEngine = ref.watch(receiptScanEngineProvider);
    final savedApiKey = ref.watch(geminiApiKeyProvider);
    final hasAiKey = ReceiptAiService.hasUsableKey(savedApiKey);
    final isAiMode = scanEngine == ReceiptScanEngine.aiVision && hasAiKey;

    if (_selectedPaymentMethodId == null && balances.isNotEmpty) {
      _selectedPaymentMethodId = balances.first.paymentMethod.id;
    }

    final checkedItems =
        _editableItems.where((e) => e.included && e.amount > 0).toList();
    final splitTotal = checkedItems.fold<int>(0, (s, e) => s + e.amount);

    return Scaffold(
      backgroundColor: widget.embedded ? Colors.transparent : null,
      appBar: AppBar(
        automaticallyImplyLeading: !widget.embedded,
        backgroundColor: widget.embedded ? Colors.transparent : null,
        foregroundColor: widget.embedded ? Colors.white : null,
        iconTheme: widget.embedded
            ? const IconThemeData(color: Colors.white)
            : null,
        titleTextStyle: widget.embedded
            ? const TextStyle(
                fontFamily: 'Inter',
                fontSize: 21,
                fontWeight: FontWeight.w800,
                color: Colors.white,
                letterSpacing: -0.5,
              )
            : null,
        title: Text(s.tr('Pindai Struk', 'Scan Receipt')),
        actions: [
          Padding(
            padding: EdgeInsets.only(
              right: (ResponsiveLayout.horizontalPadding(context) - 9)
                  .clamp(4.0, 24.0),
            ),
            child: IconButton(
              tooltip: s.tr(
                'Pengaturan Mode Scan & AI Key',
                'Scan Mode & AI Key Settings',
              ),
              constraints: const BoxConstraints.tightFor(width: 40, height: 40),
              padding: EdgeInsets.zero,
              icon: Icon(
                isAiMode ? Icons.auto_awesome_rounded : Icons.tune_rounded,
                size: 22,
              ),
              onPressed: () => showReceiptEngineSettingsSheet(context, ref),
            ),
          ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: ListView(
              physics: const ClampingScrollPhysics(),
              padding: EdgeInsets.fromLTRB(
                ResponsiveLayout.horizontalPadding(context),
                8,
                ResponsiveLayout.horizontalPadding(context),
                widget.embedded
                    ? MediaQuery.paddingOf(context).bottom + 16
                    : 24,
              ),
              children: [
                Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 960),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        // 1. Hero Scan Card Putih Bersih (kontras di atas background emerald)
                        Container(
                          padding: const EdgeInsets.all(18),
                          decoration: BoxDecoration(
                            color: isDark ? AppColors.darkSurface : Colors.white,
                            borderRadius: BorderRadius.circular(24),
                            border: Border.all(
                              color: isDark
                                  ? AppColors.darkBorder
                                  : AppColors.lightBorder,
                            ),
                            boxShadow: AppColors.floatingCardShadow(context),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  Flexible(
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 10,
                                        vertical: 4,
                                      ),
                                      decoration: BoxDecoration(
                                        color: isDark
                                            ? AppColors.darkSurfaceElevated
                                            : AppColors.skyTint,
                                        borderRadius: BorderRadius.circular(10),
                                      ),
                                      child: Text(
                                        isAiMode
                                            ? s.tr(
                                                'AI VISI • GEMINI FLASH',
                                                'AI VISION • GEMINI FLASH',
                                              )
                                            : s.tr(
                                                '100% LURING • POTONG OTOMATIS',
                                                '100% OFFLINE • AUTO-CROP',
                                              ),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          color: isDark
                                              ? AppColors.primaryLight
                                              : AppColors.primary,
                                          fontSize: 10,
                                          fontWeight: FontWeight.w800,
                                        ),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  InkWell(
                                    borderRadius: BorderRadius.circular(12),
                                    onTap: () =>
                                        showReceiptEngineSettingsSheet(
                                      context,
                                      ref,
                                    ),
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 6,
                                        vertical: 3,
                                      ),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Icon(
                                            Icons.vpn_key_rounded,
                                            color: isDark
                                                ? AppColors.primaryLight
                                                : AppColors.primary,
                                            size: 13.5,
                                          ),
                                          const SizedBox(width: 4),
                                          Text(
                                            hasAiKey ? 'AI Siap' : 'Atur AI',
                                            style: TextStyle(
                                              color: isDark
                                                  ? AppColors.primaryLight
                                                  : AppColors.primary,
                                              fontSize: 11.5,
                                              fontWeight: FontWeight.w700,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 12),
                              Text(
                                s.tr(
                                  'Baca Total & Isi Struk Otomatis',
                                  'Auto-Read Receipt Total & Items',
                                ),
                                style: TextStyle(
                                  color: theme.colorScheme.onSurface,
                                  fontSize: 18,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: -0.3,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                isAiMode
                                    ? s.tr(
                                        'Bingkai foto + Potong Otomatis + Gemini AI membaca detail huruf & item sangat akurat (otomatis luring bila tanpa sinyal).',
                                        'Camera frame + Auto-Crop + Gemini AI reads receipt text & items accurately (falls back to Offline when disconnected).',
                                      )
                                    : s.tr(
                                        'Bingkai kotak tengah + Lampu Kilat + Potong Otomatis & Penajaman langsung di HP tanpa internet.',
                                        'Center frame + Flash + Auto-Crop & Contrast Boost with on-device ML Kit, 100% offline.',
                                      ),
                                style: TextStyle(
                                  color: theme.colorScheme.onSurfaceVariant,
                                  fontSize: 12.2,
                                  height: 1.38,
                                ),
                              ),
                              const SizedBox(height: 14),
                              // Pilihan Mode Pindai (Ellipse Slider bisa digeser): Bawaan (Luring) vs AI Visi
                              SlidingPillControl<ReceiptScanEngine>(
                                height: 44,
                                fontSize: 12.2,
                                selectedValue: isAiMode
                                    ? ReceiptScanEngine.aiVision
                                    : ReceiptScanEngine.offline,
                                options: [
                                  SlidingPillOption(
                                    value: ReceiptScanEngine.offline,
                                    label: s.tr(
                                      'Bawaan (Luring)',
                                      'Built-in (Offline)',
                                    ),
                                    icon: Icons.offline_bolt_rounded,
                                  ),
                                  SlidingPillOption(
                                    value: ReceiptScanEngine.aiVision,
                                    label: s.tr('AI Visi', 'AI Vision'),
                                    icon: Icons.auto_awesome_rounded,
                                  ),
                                ],
                                onChanged: (engine) => _selectScanEngine(engine),
                              ),
                              const SizedBox(height: 11),
                              // Slider menyatu: Kamera | Galeri (bisa di-tap maupun digeser)
                              SlidingPillControl<ReceiptImageSource>(
                                height: 44,
                                fontSize: 12.5,
                                enabled: !_scanning,
                                selectedValue: _selectedMediaAction,
                                options: [
                                  SlidingPillOption(
                                    value: ReceiptImageSource.camera,
                                    label: s.tr('Kamera', 'Camera'),
                                    icon: Icons.camera_alt_rounded,
                                  ),
                                  SlidingPillOption(
                                    value: ReceiptImageSource.gallery,
                                    label: s.tr('Galeri', 'Gallery'),
                                    icon: Icons.photo_library_rounded,
                                  ),
                                ],
                                onChanged: (src) =>
                                    setState(() => _selectedMediaAction = src),
                                onCommitted: (src) => _scanFromSource(
                                  src,
                                  needsCats,
                                  wantsCats,
                                  balances,
                                ),
                              ),
                              const SizedBox(height: 10),
                              // Slider menyatu: Tempel Teks | Coba Contoh Struk (bisa di-tap maupun digeser)
                              SlidingPillControl<_QuickScanInput>(
                                height: 42,
                                fontSize: 12.0,
                                enabled: !_scanning,
                                selectedValue: _selectedQuickAction,
                                options: [
                                  SlidingPillOption(
                                    value: _QuickScanInput.pasteText,
                                    label: s.tr('Tempel Teks', 'Paste Text'),
                                    icon: Icons.paste_rounded,
                                  ),
                                  SlidingPillOption(
                                    value: _QuickScanInput.sampleReceipt,
                                    label: s.tr(
                                      'Coba Contoh Struk',
                                      'Try Sample',
                                    ),
                                    icon: Icons.receipt_long_rounded,
                                  ),
                                ],
                                onChanged: (act) =>
                                    setState(() => _selectedQuickAction = act),
                                onCommitted: (act) {
                                  if (act == _QuickScanInput.pasteText) {
                                    _openPasteTextDialog(
                                      needsCats,
                                      wantsCats,
                                      balances,
                                    );
                                  } else {
                                    _applyParsedReceipt(
                                      ReceiptParser.parseFromRawText(
                                        _sampleReceiptIndomaret,
                                        engineLabel: 'Contoh Struk',
                                      ),
                                      needsCats,
                                      wantsCats,
                                      balances,
                                      isSample: true,
                                    );
                                  }
                                },
                              ),
                            ],
                          ),
                        ),

                        if (_scanning) ...[
                          const SizedBox(height: 24),
                          const Center(
                            child: FimoLogoLoader(
                              width: 92,
                              message: 'Membaca isi struk...',
                            ),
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
                                            const SizedBox(height: 5),
                                            Wrap(
                                              spacing: 6,
                                              runSpacing: 4,
                                              children: [
                                                Container(
                                                  padding: const EdgeInsets
                                                      .symmetric(
                                                    horizontal: 8,
                                                    vertical: 2.5,
                                                  ),
                                                  decoration: BoxDecoration(
                                                    color: (_parsed!
                                                                .engineLabel
                                                                .contains('AI')
                                                            ? AppColors.primary
                                                            : AppColors.income)
                                                        .withValues(alpha: 0.12),
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                      8,
                                                    ),
                                                  ),
                                                  child: Text(
                                                    _parsed!.engineLabel,
                                                    style: TextStyle(
                                                      fontSize: 10.5,
                                                      fontWeight:
                                                          FontWeight.w700,
                                                      color: _parsed!
                                                              .engineLabel
                                                              .contains('AI')
                                                          ? AppColors.primary
                                                          : AppColors.income,
                                                    ),
                                                  ),
                                                ),
                                                if (_parsed!.notes != null &&
                                                    _parsed!.notes!.isNotEmpty)
                                                  Container(
                                                    padding: const EdgeInsets
                                                        .symmetric(
                                                      horizontal: 8,
                                                      vertical: 2.5,
                                                    ),
                                                    decoration: BoxDecoration(
                                                      color: theme.colorScheme
                                                          .surfaceContainerHighest,
                                                      borderRadius:
                                                          BorderRadius.circular(
                                                        8,
                                                      ),
                                                    ),
                                                    child: Text(
                                                      _parsed!.notes!,
                                                      maxLines: 1,
                                                      overflow:
                                                          TextOverflow.ellipsis,
                                                      style: theme
                                                          .textTheme.labelSmall,
                                                    ),
                                                  ),
                                              ],
                                            ),
                                          ],
                                        ),
                                      ),
                                              if (_isSamplePreview)
                                                IconButton(
                                                  tooltip: s.tr('Tutup contoh', 'Close sample'),
                                                  visualDensity: VisualDensity.compact,
                                                  padding: EdgeInsets.zero,
                                                  constraints: const BoxConstraints.tightFor(
                                                    width: 32,
                                                    height: 32,
                                                  ),
                                                  icon: Icon(
                                                    Icons.close_rounded,
                                                    size: 19,
                                                    color: theme.colorScheme.onSurfaceVariant,
                                                  ),
                                                  onPressed: _cancelParsedReceipt,
                                                ),
                                            ],
                                          ),
                                          if (_fallbackNotice != null) ...[
                                    const SizedBox(height: 10),
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 11,
                                        vertical: 8,
                                      ),
                                      decoration: BoxDecoration(
                                        color: AppColors.warning
                                            .withValues(alpha: 0.14),
                                        borderRadius: BorderRadius.circular(12),
                                      ),
                                      child: Row(
                                        children: [
                                          const Icon(
                                            Icons.info_outline_rounded,
                                            size: 16,
                                            color: AppColors.warning,
                                          ),
                                          const SizedBox(width: 8),
                                          Expanded(
                                            child: Text(
                                              _fallbackNotice!,
                                              style: theme.textTheme.bodySmall,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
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
                                      labelText: 'Dompet Keuangan',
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

                          // 3. Pilih Mode Simpan (Ellipse Slider bisa digeser): Gabung vs Pecah per Item
                          SlidingPillControl<_ReceiptSaveMode>(
                            height: 44,
                            fontSize: 12.6,
                            selectedValue: _saveMode,
                            options: [
                              SlidingPillOption(
                                value: _ReceiptSaveMode.combined,
                                icon: Icons.receipt_rounded,
                                label: s.tr('Gabung (1)', 'Combined (1)'),
                              ),
                              SlidingPillOption(
                                value: _ReceiptSaveMode.splitItems,
                                icon: Icons.checklist_rounded,
                                label: s.tr(
                                  'Pecah Item (${_editableItems.length})',
                                  'Split Items (${_editableItems.length})',
                                ),
                              ),
                            ],
                            onChanged: (mode) =>
                                setState(() => _saveMode = mode),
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
                                    SlidingPillControl<String>(
                                      height: 42,
                                      selectedValue: _combinedSubType,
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
                                          _combinedSubType = nextSub;
                                          _combinedCategoryId =
                                              _defaultCategoryForSubType(
                                            nextSub,
                                            needsCats,
                                            wantsCats,
                                          );
                                        });
                                      },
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
                                            labelText: _combinedSubType == 'needs'
                                                ? s.tr(
                                                    'Kategori (Kebutuhan)',
                                                    'Category (Needs)',
                                                  )
                                                : s.tr(
                                                    'Kategori (Keinginan)',
                                                    'Category (Wants)',
                                                  ),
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
                                            decoration: InputDecoration(
                                              labelText: 'Nominal',
                                              prefixText: 'Rp ',
                                              helperText: item.unitPrice !=
                                                          null &&
                                                      item.quantity > 1
                                                  ? '${item.quantity} × ${Formatters.rupiah(item.unitPrice!)}'
                                                  : null,
                                              isDense: true,
                                            ),
                                          ),
                                          const SizedBox(height: 8),
                                          SlidingPillControl<String>(
                                            height: 38,
                                            fontSize: 12,
                                            selectedValue: item.subType,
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
                                                item.subType = nextSub;
                                                item.categoryId =
                                                    _defaultCategoryForSubType(
                                                  nextSub,
                                                  needsCats,
                                                  wantsCats,
                                                );
                                              });
                                            },
                                          ),
                                          const SizedBox(height: 8),
                                          DropdownButtonFormField<int>(
                                            initialValue: validCat,
                                            isExpanded: true,
                                            decoration: InputDecoration(
                                              labelText: item.subType == 'needs'
                                                  ? s.tr(
                                                      'Kategori (Kebutuhan)',
                                                      'Category (Needs)',
                                                    )
                                                  : s.tr(
                                                      'Kategori (Keinginan)',
                                                      'Category (Wants)',
                                                    ),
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
                              if (!_isSamplePreview)
                                OutlinedButton.icon(
                                  onPressed: () =>
                                      _addManualItem(needsCats, wantsCats),
                                  icon: const Icon(Icons.add_rounded, size: 18),
                                  label: Text(
                                    s.tr('Tambah Item Lain', 'Add Another Item'),
                                  ),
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

          // Sticky Bottom Save Bar + Tombol Batal (disembunyikan pada pratinjau Contoh Struk)
          if (_parsed != null && !_scanning && !_isSamplePreview)
            Container(
              padding: EdgeInsets.fromLTRB(
                16,
                12,
                16,
                widget.embedded ? 10 : 14,
              ),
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
                child: Row(
                  children: [
                    Expanded(
                      flex: 1,
                      child: SizedBox(
                        height: 48,
                        child: OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            foregroundColor: AppColors.expense,
                            side: BorderSide(
                              color: AppColors.expense.withValues(alpha: 0.45),
                            ),
                            padding: const EdgeInsets.symmetric(horizontal: 10),
                          ),
                          onPressed: _saving ? null : _cancelParsedReceipt,
                          icon: const Icon(Icons.close_rounded, size: 17),
                          label: Text(
                            s.tr('Batal', 'Cancel'),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      flex: 2,
                      child: SizedBox(
                        height: 48,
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
                              : const Icon(Icons.check_rounded, size: 19),
                          label: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              _saveMode == _ReceiptSaveMode.combined
                                  ? s.tr('Simpan Pengeluaran', 'Save Expense')
                                  : s.tr(
                                      'Simpan ${checkedItems.length} Item (${Formatters.rupiah(splitTotal)})',
                                      'Save ${checkedItems.length} Items (${Formatters.rupiah(splitTotal)})',
                                    ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}
