import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../providers/app_providers.dart';
import '../../services/device_tracker_service.dart';
import '../../services/pro_license_service.dart';
import '../config/app_plan.dart';
import '../theme/app_theme.dart';
import '../utils/formatters.dart';
import 'keyboard_inset_padding.dart';
import 'qr_matrix_view.dart';

/// Menampilkan bottom sheet Upgrade ke Pro beserta:
/// - Harga dinamis (Harga Asli, Harga Diskon/Coret, & Countdown Flash Sale live) dari `wms.daysheet.id`,
/// - Checkout instan langsung di dalam APK (QRIS / Virtual Account / E-Wallet via Lynk.id Open API),
/// - Tabel perbandingan lengkap fitur Free vs Pro,
/// - Verifikasi otomatis status Pro (email / kode lisensi / install_id).
Future<void> showProUpgradeSheet(
  BuildContext context,
  WidgetRef ref, {
  String? reason,
}) async {
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (ctx) => _ProUpgradeSheetContent(reason: reason),
  );
}

class _ProUpgradeSheetContent extends ConsumerStatefulWidget {
  const _ProUpgradeSheetContent({this.reason});

  final String? reason;

  @override
  ConsumerState<_ProUpgradeSheetContent> createState() =>
      _ProUpgradeSheetContentState();
}

class _ProUpgradeSheetContentState
    extends ConsumerState<_ProUpgradeSheetContent> {
  final _checkoutEmailCtrl = TextEditingController();
  final _activationController = TextEditingController();

  String _selectedMethodCode = 'SQ'; // Default QRIS (otomatis ikut paymentFlow=='qr' dari WMS)
  bool _userPickedMethod = false;
  bool _startingCheckout = false;
  bool _verifying = false;
  bool _showActivationPanel = false;
  bool _checkoutOpened = false;
  ProCheckoutResult? _activeInvoice;
  String? _statusMessage;
  bool _statusIsError = false;

  Timer? _flashTimer;
  Timer? _paymentPollTimer;
  bool _silentPolling = false;
  DateTime _now = DateTime.now();
  // ValueNotifier khusus countdown 1 detik agar detak Flash Sale HANYA me-rebuild
  // banner angka hitung mundur (0 rebuild seluruh 1800 baris sheet setiap detik!)
  final ValueNotifier<DateTime> _flashClockNotifier =
      ValueNotifier<DateTime>(DateTime.now());

  static final _emailRegex = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');

  @override
  void dispose() {
    _flashTimer?.cancel();
    _paymentPollTimer?.cancel();
    _flashClockNotifier.dispose();
    _checkoutEmailCtrl.dispose();
    _activationController.dispose();
    super.dispose();
  }

  void _stopPaymentPolling() {
    _paymentPollTimer?.cancel();
    _paymentPollTimer = null;
  }

  void _startPaymentPolling() {
    _stopPaymentPolling();
    _paymentPollTimer = Timer.periodic(const Duration(seconds: 5), (_) async {
      if (!mounted || _silentPolling || _verifying) return;
      final inv = _activeInvoice;
      if (inv == null || !inv.hasInAppPayment) {
        _stopPaymentPolling();
        return;
      }
      if (inv.expiresAt != null && DateTime.now().isAfter(inv.expiresAt!)) {
        _stopPaymentPolling();
        return;
      }
      _silentPolling = true;
      try {
        final installId = await DeviceTrackerService.getOrCreateInstallId();
        final queryInput = _checkoutEmailCtrl.text.trim();
        final verifyFn = ref.read(proVerifyActionProvider);
        final result = await verifyFn(
          installId: installId,
          emailOrCode: queryInput,
        );
        if (!mounted) return;
        if (result.active) {
          _stopPaymentPolling();
          await ref
              .read(proLicenseRecordProvider.notifier)
              .setRecord(result.license);
          await ref.read(appPlanProvider.notifier).setPlanTier(AppPlanTier.pro);
          if (result.license != null) {
            unawaited(
              ProLicenseService.backupLicenseCodeToDownloads(
                result.license!,
                force: true,
                showNotification: true,
              ),
            );
          }
          unawaited(
            DeviceTrackerService.syncDeviceIfOnline(
              force: true,
              planTierOverride: 'pro',
            ),
          );
          final s = ref.read(appStringsProvider);
          showActionFeedback(
            ref,
            s.tr(
              'Pembayaran terkonfirmasi! Paket fimo Pro langsung aktif.',
              'Payment confirmed! fimo Pro is now active.',
            ),
          );
          if (mounted) {
            setState(() {
              _activeInvoice = null;
              _statusIsError = false;
              _statusMessage = result.message;
            });
          }
        }
      } catch (_) {
        // Polling latar diam-diam agar tidak mengganggu UX saat sinyal naik-turun
      } finally {
        _silentPolling = false;
      }
    });
  }

  void _syncFlashSaleTimer(ProPricingConfig config, bool isPro) {
    final shouldTick = !isPro &&
        config.flashSaleEnabled &&
        config.flashSaleEndAt != null &&
        config.isFlashSaleRunningAt(_now);

    if (shouldTick && _flashTimer == null) {
      _flashTimer = Timer.periodic(const Duration(seconds: 1), (_) {
        if (!mounted) {
          _flashTimer?.cancel();
          _flashTimer = null;
          return;
        }
        final next = DateTime.now();
        _now = next;
        _flashClockNotifier.value = next;
        if (!config.isFlashSaleRunningAt(next)) {
          _flashTimer?.cancel();
          _flashTimer = null;
          setState(() {});
        }
      });
    } else if (!shouldTick && _flashTimer != null) {
      _flashTimer?.cancel();
      _flashTimer = null;
    }
  }

  Future<void> _startCheckout(ProPricingConfig config) async {
    if (_startingCheckout) return;
    final s = ref.read(appStringsProvider);

    final emailText = _checkoutEmailCtrl.text.trim().toLowerCase();
    if (emailText.isEmpty || !_emailRegex.hasMatch(emailText)) {
      setState(() {
        _statusIsError = true;
        _statusMessage = s.tr(
          'Masukkan alamat email yang valid terlebih dahulu (contoh: nama@email.com).',
          'Please enter a valid email address first (e.g. name@email.com).',
        );
      });
      return;
    }

    final now = DateTime.now();
    final effectiveAmount = config.effectivePriceAt(now);

    setState(() {
      _now = now;
      _startingCheckout = true;
      _statusMessage = null;
      _statusIsError = false;
    });

    try {
      final installId = await DeviceTrackerService.getOrCreateInstallId();
      final profile = ref.read(userProfileProvider);

      final checkoutFn = ref.read(proCheckoutActionProvider);
      final result = await checkoutFn(
        installId: installId,
        config: config,
        email: emailText,
        amountIdr: effectiveAmount,
        displayName: profile.displayName,
        paymentMethod: _selectedMethodCode,
      );

      if (!mounted) return;

      if (!result.ok) {
        setState(() {
          _statusIsError = true;
          _statusMessage = result.message ??
              s.tr(
                'Gagal membuat tagihan pembayaran. Coba lagi.',
                'Failed to create payment invoice. Please try again.',
              );
        });
        return;
      }

      if (result.hasInAppPayment) {
        setState(() {
          _activeInvoice = result;
          _checkoutOpened = true;
          _statusIsError = false;
          _statusMessage = result.hasInAppQr
              ? s.tr(
                  'Scan QRIS di atas untuk membayar. Status diperiksa otomatis setiap 5 detik setelah bayar!',
                  'Scan the QRIS above to pay. Payment status is checked automatically every 5 seconds!',
                )
              : s.tr(
                  'Transfer sesuai nominal ke Virtual Account di atas. Status diperiksa otomatis setiap 5 detik!',
                  'Transfer the exact amount to the Virtual Account above. Status checks automatically every 5 seconds!',
                );
        });
        _startPaymentPolling();
        return;
      }

      final launched = await ProLicenseService.openCheckoutUrl(
        result.checkoutUrl,
      );
      if (!mounted) return;
      setState(() {
        _activeInvoice = result;
        _checkoutOpened = true;
        _showActivationPanel = true;
        _statusIsError = !launched;
        _statusMessage = launched
            ? s.tr(
                'Halaman pembayaran dibuka. Setelah bayar, klik "Cek Status & Aktifkan Pro" di bawah.',
                'Payment page opened. After paying, tap "Check Status & Activate Pro" below.',
              )
            : (result.message ??
                s.tr(
                  'Buka ${result.checkoutUrl} untuk melanjutkan pembayaran fimo Pro.',
                  'Open ${result.checkoutUrl} to complete your fimo Pro payment.',
                ));
      });
    } finally {
      if (mounted) {
        setState(() => _startingCheckout = false);
      }
    }
  }

  Future<void> _verifyAndActivate({
    bool manualLicenseCodeOnly = false,
  }) async {
    if (_verifying) return;
    final s = ref.read(appStringsProvider);

    String queryInput = '';
    if (manualLicenseCodeOnly) {
      final typed = _activationController.text.trim().toUpperCase();
      if (typed.isEmpty || typed.contains('@') || typed.length < 6) {
        setState(() {
          _statusIsError = true;
          _statusMessage = s.tr(
            'Masukkan Kode Lisensi Pro kamu (contoh: FIMO-XXXX-XXXX). Jika lupa kode lisensi, klik "Hubungi Admin" di bawah.',
            'Enter your Pro License Code (e.g. FIMO-XXXX-XXXX). If you forgot your code, tap "Contact Admin" below.',
          );
        });
        return;
      }
      queryInput = typed;
    } else {
      queryInput = _checkoutEmailCtrl.text.trim().toLowerCase();
    }

    setState(() {
      _verifying = true;
      _statusMessage = null;
      _statusIsError = false;
    });

    try {
      final installId = await DeviceTrackerService.getOrCreateInstallId();
      final verifyFn = ref.read(proVerifyActionProvider);
      final result = await verifyFn(
        installId: installId,
        emailOrCode: queryInput,
      );

      if (!mounted) return;
      if (result.active) {
        _stopPaymentPolling();
        await ref
            .read(proLicenseRecordProvider.notifier)
            .setRecord(result.license);
        await ref.read(appPlanProvider.notifier).setPlanTier(AppPlanTier.pro);
        if (result.license != null) {
          unawaited(
            ProLicenseService.backupLicenseCodeToDownloads(
              result.license!,
              force: true,
              showNotification: true,
            ),
          );
        }
        unawaited(
          DeviceTrackerService.syncDeviceIfOnline(
            force: true,
            planTierOverride: 'pro',
          ),
        );
        showActionFeedback(
          ref,
          s.tr(
            'Selamat! fimo Pro aktif & kode lisensi disimpan ke Download/fimo by daysheet/Kode Lisensi.',
            'Congratulations! fimo Pro is active & your license code was saved to Download/fimo by daysheet/Kode Lisensi.',
          ),
        );
        if (!mounted) return;
        setState(() {
          _activeInvoice = null;
          _statusIsError = false;
          _statusMessage = result.message;
        });
      } else {
        setState(() {
          _statusIsError = true;
          _statusMessage = result.message;
        });
      }
    } finally {
      if (mounted) {
        setState(() => _verifying = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final isPro = ref.watch(isProPlanProvider);
    final license = ref.watch(proLicenseRecordProvider);
    final s = ref.watch(appStringsProvider);
    final configAsync = ref.watch(proPricingConfigProvider);
    final bool isWaitingServerPrice =
        configAsync.isLoading && configAsync.valueOrNull == null;
    final config = configAsync.valueOrNull ?? ProPricingConfig.fallback();
    final methodsAsync = ref.watch(proPaymentMethodsProvider);
    final bool isWaitingMethods =
        methodsAsync.isLoading && methodsAsync.valueOrNull == null;
    final methods = methodsAsync.valueOrNull ?? ProPaymentMethodOption.defaults;

    if (!isWaitingServerPrice) {
      _syncFlashSaleTimer(config, isPro);
    }

    if (methods.isNotEmpty &&
        (!_userPickedMethod ||
            !methods.any((m) => m.code == _selectedMethodCode))) {
      final qrMethod = methods.where((m) => m.paymentFlow == 'qr').firstOrNull;
      _selectedMethodCode = (qrMethod ?? methods.first).code;
    }
    final activeMethod =
        methods.where((m) => m.code == _selectedMethodCode).firstOrNull;

    final effectivePrice = config.effectivePriceAt(_now);
    final strikePrice = config.strikeThroughPriceAt(_now);
    final discountPct = config.discountPercentAt(_now);
    final isFlashSaleRunning = config.isFlashSaleRunningAt(_now);
    final flashRemaining = config.flashSaleRemainingAt(_now);

    final features = <({
      String title,
      String freeVal,
      String proVal,
    })>[
      (
        title: s.tr('Dompet Keuangan', 'Financial Wallets'),
        freeVal: s.tr(
          'Maks. ${AppPlanLimits.freeMaxWallets}',
          'Max ${AppPlanLimits.freeMaxWallets}',
        ),
        proVal: s.tr('Tak Terbatas', 'Unlimited'),
      ),
      (
        title: s.tr('Target Tabungan', 'Saving Goals'),
        freeVal: s.tr(
          'Maks. ${AppPlanLimits.freeMaxSavingGoals}',
          'Max ${AppPlanLimits.freeMaxSavingGoals}',
        ),
        proVal: s.tr('Tak Terbatas', 'Unlimited'),
      ),
      (
        title: s.tr('Desain Kartu', 'Card Designs'),
        freeVal: s.tr(
          'Maks. ${AppPlanLimits.freeMaxCardDesigns}',
          'Max ${AppPlanLimits.freeMaxCardDesigns}',
        ),
        proVal: s.tr('Semua + Galeri', 'All + Gallery'),
      ),
      (
        title: s.tr('Foto Profil', 'Profile Photo'),
        freeVal: s.tr('Avatar bawaan', 'Built-in avatar'),
        proVal: s.tr('Upload Sendiri', 'Custom Upload'),
      ),
      (
        title: s.tr('Grafik Terboros & Terbesar', 'Top Expense & Income'),
        freeVal: s.tr('Tidak ada', 'Not included'),
        proVal: s.tr('Tersedia Penuh', 'Full Access'),
      ),
      (
        title: s.tr('Kategori Kebutuhan', 'Needs Categories'),
        freeVal: s.tr(
          'Maks. ${AppPlanLimits.freeMaxNeedsCategories}',
          'Max ${AppPlanLimits.freeMaxNeedsCategories}',
        ),
        proVal: s.tr('Tak Terbatas', 'Unlimited'),
      ),
      (
        title: s.tr('Kategori Keinginan', 'Wants Categories'),
        freeVal: s.tr(
          'Maks. ${AppPlanLimits.freeMaxWantsCategories}',
          'Max ${AppPlanLimits.freeMaxWantsCategories}',
        ),
        proVal: s.tr('Tak Terbatas', 'Unlimited'),
      ),
    ];

    return KeyboardInsetPadding(
      horizontal: 20,
      extraBottom: 18,
      useSafeAreaBottomWhenClosed: true,
      child: RepaintBoundary(
        child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Header kartu paket Pro
            Container(
              key: const Key('pro_upgrade_sheet_header'),
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                gradient: AppColors.proHeaderGradient(context),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: isPro
                              ? const Color(0xFFF59E0B)
                              : Colors.white.withValues(alpha: 0.2),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              isPro
                                  ? Icons.workspace_premium_rounded
                                  : Icons.verified_user_outlined,
                              size: 14,
                              color: Colors.white,
                            ),
                            const SizedBox(width: 5),
                            Text(
                              isPro
                                  ? s.tr(
                                      'STATUS: PRO AKTIF', 'STATUS: PRO ACTIVE')
                                  : s.tr(
                                      'STATUS: PAKET FREE', 'STATUS: FREE PLAN'),
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 10.5,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 0.4,
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (!isPro && !isWaitingServerPrice && discountPct != null)
                        Container(
                          key: const Key('pro_discount_badge'),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 9,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0xFFF43F5E),
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text(
                            s.tr(
                              'Hemat $discountPct%',
                              'Save $discountPct%',
                            ),
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 10,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        )
                      else if (!isPro &&
                          !isWaitingServerPrice &&
                          config.promoBadge != null &&
                          config.promoBadge!.isNotEmpty)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 9,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0xFFF59E0B),
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text(
                            config.promoBadge!,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 10,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Text(
                    isPro
                        ? s.tr(
                            'Semua Fitur fimo Pro Terbuka',
                            'All fimo Pro Features Unlocked',
                          )
                        : s.tr(
                            'Upgrade ke fimo Pro',
                            'Upgrade to fimo Pro',
                          ),
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 19,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.3,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    isPro
                        ? s.tr(
                            'Terima kasih! Anda menikmati akses penuh tanpa batas di seluruh fitur aplikasi.',
                            'Thank you! You have unlimited access to every premium feature.',
                          )
                        : s.tr(
                            'Bebas atur dompet, desain kartu, foto profil, grafik lengkap, dan kategori tanpa batas.',
                            'Unlock unlimited wallets, card designs, custom profile photo, full charts, and unlimited categories.',
                          ),
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.88),
                      fontSize: 12.5,
                      height: 1.35,
                    ),
                  ),
                  if (isPro && license != null) ...[
                    const SizedBox(height: 10),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 11,
                        vertical: 9,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.2),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.16),
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (license.licenseCode != null)
                            Row(
                              children: [
                                Expanded(
                                  child: SelectableText(
                                    '${s.tr('Kode Lisensi', 'License Code')}: ${license.licenseCode}',
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 12,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ),
                                IconButton(
                                  key: const Key('pro_save_license_file_btn'),
                                  visualDensity: VisualDensity.compact,
                                  padding: EdgeInsets.zero,
                                  constraints: const BoxConstraints(
                                    minWidth: 30,
                                    minHeight: 30,
                                  ),
                                  tooltip: s.tr(
                                    'Simpan ke Folder Download',
                                    'Save to Downloads Folder',
                                  ),
                                  onPressed: () async {
                                    final saved = await ProLicenseService
                                        .backupLicenseCodeToDownloads(
                                      license,
                                      force: true,
                                      showNotification: true,
                                    );
                                    if (context.mounted) {
                                      showActionFeedback(
                                        ref,
                                        saved != null
                                            ? s.tr(
                                                'Tersimpan di ${saved.displayPath}',
                                                'Saved to ${saved.displayPath}',
                                              )
                                            : s.tr(
                                                'Kode lisensi disiapkan di Download/fimo by daysheet/Kode Lisensi.',
                                                'License code saved to Download/fimo by daysheet/Kode Lisensi.',
                                              ),
                                      );
                                    }
                                  },
                                  icon: const Icon(
                                    Icons.download_for_offline_outlined,
                                    size: 17,
                                    color: Colors.white,
                                  ),
                                ),
                                IconButton(
                                  key: const Key('pro_copy_license_code_btn'),
                                  visualDensity: VisualDensity.compact,
                                  padding: EdgeInsets.zero,
                                  constraints: const BoxConstraints(
                                    minWidth: 30,
                                    minHeight: 30,
                                  ),
                                  tooltip: s.tr(
                                    'Salin Kode Lisensi',
                                    'Copy License Code',
                                  ),
                                  onPressed: () async {
                                    await Clipboard.setData(
                                      ClipboardData(text: license.licenseCode!),
                                    );
                                    if (context.mounted) {
                                      showActionFeedback(
                                        ref,
                                        s.tr(
                                          'Kode lisensi ${license.licenseCode} disalin.',
                                          'License code ${license.licenseCode} copied.',
                                        ),
                                      );
                                    }
                                  },
                                  icon: const Icon(
                                    Icons.copy_rounded,
                                    size: 16,
                                    color: Colors.white,
                                  ),
                                ),
                              ],
                            ),
                          if (license.email != null)
                            Text(
                              'Email: ${license.email}',
                              style: TextStyle(
                                color: Colors.white.withValues(alpha: 0.9),
                                fontSize: 11,
                              ),
                            ),
                          const SizedBox(height: 4),
                          Text(
                            s.tr(
                              'Otomatis tersimpan di Download/fimo by daysheet/Kode Lisensi/ untuk pemulihan saat install ulang atau ganti HP.',
                              'Automatically saved to Download/fimo by daysheet/Kode Lisensi/ for restoring after reinstall or switching phones.',
                            ),
                            style: TextStyle(
                              color: Colors.white.withValues(alpha: 0.78),
                              fontSize: 10.5,
                              height: 1.3,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                  if (!isPro) ...[
                    const SizedBox(height: 12),
                    _ProPricingHighlightBox(
                      key: const Key('pro_pricing_highlight_box'),
                      effectivePrice: effectivePrice,
                      strikePrice: strikePrice,
                      promoNote: config.promoNote,
                      isLoading: configAsync.isLoading,
                      hidePriceWhileLoading: isWaitingServerPrice,
                    ),
                    if (!isWaitingServerPrice &&
                        isFlashSaleRunning &&
                        flashRemaining != null) ...[
                      const SizedBox(height: 10),
                      ValueListenableBuilder<DateTime>(
                        valueListenable: _flashClockNotifier,
                        builder: (context, tickNow, _) {
                          final liveRemaining =
                              config.flashSaleRemainingAt(tickNow) ??
                                  Duration.zero;
                          return _FlashSaleCountdownBanner(
                            key: const Key('pro_flash_sale_banner'),
                            label: config.flashSaleLabel ?? 'Flash Sale End:',
                            remaining: liveRemaining,
                          );
                        },
                      ),
                    ],
                  ],
                ],
              ),
            ),

            if (widget.reason != null &&
                widget.reason!.trim().isNotEmpty &&
                !isPro) ...[
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(11),
                decoration: BoxDecoration(
                  color: AppColors.wants.withValues(alpha: isDark ? 0.16 : 0.11),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: AppColors.wants.withValues(alpha: 0.4),
                  ),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(
                      Icons.lock_outline_rounded,
                      size: 18,
                      color: AppColors.wants,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        widget.reason!,
                        style: theme.textTheme.bodySmall?.copyWith(
                          fontWeight: FontWeight.w700,
                          height: 1.35,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],

            // Kartu QRIS / Virtual Account In-App (muncul otomatis setelah klik Bayar)
            if (!isPro &&
                _activeInvoice != null &&
                _activeInvoice!.hasInAppPayment) ...[
              const SizedBox(height: 14),
              _InAppPaymentCard(
                key: const Key('pro_inapp_payment_card'),
                invoice: _activeInvoice!,
                verifying: _verifying,
                onCheckStatus: () => _verifyAndActivate(),
                onChangeMethod: () {
                  _stopPaymentPolling();
                  setState(() {
                    _activeInvoice = null;
                    _statusMessage = null;
                  });
                },
              ),
            ],

            // Form Checkout Instan: HANYA Email + Pilih Metode Bayar + Tombol Bayar
            if (!isPro &&
                (_activeInvoice == null ||
                    !_activeInvoice!.hasInAppPayment)) ...[
              const SizedBox(height: 14),
              Container(
                key: const Key('pro_checkout_form_card'),
                padding: const EdgeInsets.all(13),
                decoration: BoxDecoration(
                  color: isDark
                      ? AppColors.darkSurfaceElevated
                      : AppColors.skySoftCard,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: isDark ? AppColors.darkBorder : AppColors.lightBorder,
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      s.tr(
                        'Pembayaran Instan (QRIS / Virtual Account)',
                        'Instant Checkout (QRIS / Virtual Account)',
                      ),
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      s.tr(
                        'Masukkan email aktif dan pilih metode bayar. Harga otomatis mengikuti paket Pro saat ini.',
                        'Enter your active email and choose a payment method. Price follows the active Pro offer.',
                      ),
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontSize: 11.5,
                        color: theme.colorScheme.onSurfaceVariant,
                        height: 1.35,
                      ),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      key: const Key('pro_checkout_email_input'),
                      controller: _checkoutEmailCtrl,
                      keyboardType: TextInputType.emailAddress,
                      textInputAction: TextInputAction.done,
                      decoration: InputDecoration(
                        isDense: true,
                        labelText: s.tr(
                          'Email Pembeli (untuk aktivasi otomatis)',
                          'Buyer Email (for instant activation)',
                        ),
                        hintText: 'nama@email.com',
                        prefixIcon:
                            const Icon(Icons.mail_outline_rounded, size: 18),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      s.tr('Metode Pembayaran', 'Payment Method'),
                      style: theme.textTheme.labelSmall?.copyWith(
                        fontWeight: FontWeight.w800,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 6),
                    if (isWaitingMethods)
                      Padding(
                        key: const Key('pro_methods_loading_row'),
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        child: Row(
                          children: [
                            Icon(
                              Icons.cloud_sync_outlined,
                              size: 16,
                              color: theme.colorScheme.primary,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                s.tr(
                                  'Memuat metode pembayaran...',
                                  'Loading payment methods...',
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: theme.colorScheme.onSurfaceVariant,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ],
                        ),
                      )
                    else
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: methods.take(8).map((m) {
                          final selected = m.code == _selectedMethodCode;
                          final icon = m.paymentFlow == 'qr'
                              ? Icons.qr_code_2_rounded
                              : (m.paymentFlow == 'va_number'
                                  ? Icons.account_balance_rounded
                                  : Icons.account_balance_wallet_outlined);
                          return ChoiceChip(
                            key: Key('pro_method_chip_${m.code}'),
                            selected: selected,
                            visualDensity: VisualDensity.compact,
                            avatar: Icon(
                              icon,
                              size: 15,
                              color: selected
                                  ? Colors.white
                                  : theme.colorScheme.primary,
                            ),
                            label: Text(
                              m.name,
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                                color: selected ? Colors.white : null,
                              ),
                            ),
                            selectedColor: AppColors.primary,
                            onSelected: (_) {
                              setState(() {
                                _userPickedMethod = true;
                                _selectedMethodCode = m.code;
                              });
                            },
                          );
                        }).toList(),
                      ),
                    const SizedBox(height: 12),
                    FilledButton.icon(
                      key: const Key('pro_upgrade_cta_btn'),
                      onPressed: (_startingCheckout || isWaitingServerPrice)
                          ? null
                          : () => _startCheckout(config),
                      icon: _startingCheckout
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : Icon(
                              isWaitingServerPrice
                                  ? Icons.cloud_sync_outlined
                                  : ((activeMethod?.paymentFlow == 'qr')
                                      ? Icons.qr_code_2_rounded
                                      : Icons.workspace_premium_rounded),
                              size: 19,
                            ),
                      label: Text(
                        isWaitingServerPrice
                            ? s.tr('Memuat Harga...', 'Loading Price...')
                            : (_startingCheckout
                                ? s.tr('Membuat Pembayaran...',
                                    'Creating Payment...')
                                : s.tr(
                                    'Bayar Sekarang (${Formatters.rupiah(effectivePrice)})',
                                    'Pay Now (${Formatters.rupiah(effectivePrice)})',
                                  )),
                      ),
                    ),
                  ],
                ),
              ),
            ],

            if (_statusMessage != null && _statusMessage!.isNotEmpty) ...[
              const SizedBox(height: 10),
              Container(
                key: const Key('pro_status_feedback_box'),
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: (_statusIsError ? AppColors.wants : AppColors.income)
                      .withValues(alpha: isDark ? 0.18 : 0.12),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: (_statusIsError ? AppColors.wants : AppColors.income)
                        .withValues(alpha: 0.45),
                  ),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      _statusIsError
                          ? Icons.info_outline_rounded
                          : Icons.check_circle_rounded,
                      size: 16,
                      color:
                          _statusIsError ? AppColors.wants : AppColors.income,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        _statusMessage!,
                        style: theme.textTheme.bodySmall?.copyWith(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                          height: 1.35,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],

            const SizedBox(height: 14),
            // Tabel perbandingan Free vs Pro (bersih tanpa ikon berlebih, warna kolom kontras)
            Container(
              key: const Key('pro_comparison_table'),
              decoration: BoxDecoration(
                color: isDark ? AppColors.darkSurface : Colors.white,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: isDark ? AppColors.darkBorder : AppColors.lightBorder,
                ),
              ),
              clipBehavior: Clip.antiAlias,
              child: Column(
                children: [
                  IntrinsicHeight(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(
                          flex: 44,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 10,
                            ),
                            color: isDark
                                ? AppColors.darkSurfaceElevated
                                : const Color(0xFFF4F7F6),
                            alignment: Alignment.centerLeft,
                            child: Text(
                              s.tr('Fitur', 'Feature'),
                              style: theme.textTheme.labelSmall?.copyWith(
                                fontWeight: FontWeight.w800,
                                fontSize: 11.5,
                                color: theme.colorScheme.onSurface,
                              ),
                            ),
                          ),
                        ),
                        Expanded(
                          flex: 26,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 10,
                            ),
                            decoration: BoxDecoration(
                              color: isDark
                                  ? AppColors.darkSurface
                                  : Colors.white,
                              border: Border(
                                left: BorderSide(
                                  color: theme.dividerColor
                                      .withValues(alpha: 0.45),
                                  width: 0.8,
                                ),
                              ),
                            ),
                            alignment: Alignment.center,
                            child: Text(
                              'Free',
                              textAlign: TextAlign.center,
                              style: theme.textTheme.labelSmall?.copyWith(
                                fontWeight: FontWeight.w800,
                                fontSize: 11.5,
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ),
                        ),
                        Expanded(
                          flex: 30,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 10,
                            ),
                            color: AppColors.primary,
                            alignment: Alignment.center,
                            child: const Text(
                              'Pro',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontWeight: FontWeight.w900,
                                fontSize: 11.5,
                                color: Colors.white,
                                letterSpacing: 0.3,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  ...features.asMap().entries.map((entry) {
                    final i = entry.key;
                    final f = entry.value;
                    final dividerSide = BorderSide(
                      color: theme.dividerColor.withValues(alpha: 0.45),
                      width: 0.7,
                    );
                    return Container(
                      decoration: BoxDecoration(
                        border: Border(
                          top: dividerSide,
                        ),
                      ),
                      child: IntrinsicHeight(
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Expanded(
                              flex: 44,
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 10,
                                ),
                                color: isDark
                                    ? AppColors.darkSurfaceElevated
                                        .withValues(alpha: i.isEven ? 0.55 : 0.35)
                                    : (i.isEven
                                        ? const Color(0xFFF9FBFA)
                                        : const Color(0xFFF4F7F6)),
                                alignment: Alignment.centerLeft,
                                child: Text(
                                  f.title,
                                  textAlign: TextAlign.left,
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    fontWeight: FontWeight.w700,
                                    fontSize: 11.5,
                                    height: 1.25,
                                  ),
                                ),
                              ),
                            ),
                            Expanded(
                              flex: 26,
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 10,
                                ),
                                decoration: BoxDecoration(
                                  color: isDark
                                      ? AppColors.darkSurface
                                      : Colors.white,
                                  border: Border(left: dividerSide),
                                ),
                                alignment: Alignment.center,
                                child: Text(
                                  f.freeVal,
                                  textAlign: TextAlign.center,
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    color: theme.colorScheme.onSurfaceVariant,
                                    fontWeight: FontWeight.w500,
                                    fontSize: 11,
                                    height: 1.25,
                                  ),
                                ),
                              ),
                            ),
                            Expanded(
                              flex: 30,
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 10,
                                ),
                                decoration: BoxDecoration(
                                  color: isDark
                                      ? AppColors.primary.withValues(alpha: 0.18)
                                      : AppColors.skyTint,
                                  border: Border(left: dividerSide),
                                ),
                                alignment: Alignment.center,
                                child: Text(
                                  f.proVal,
                                  textAlign: TextAlign.center,
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    color: isDark
                                        ? AppColors.primaryLight
                                        : AppColors.primaryDeep,
                                    fontWeight: FontWeight.w800,
                                    fontSize: 11,
                                    height: 1.25,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  }),
                ],
              ),
            ),

            const SizedBox(height: 12),

            if (!isPro) ...[
              OutlinedButton.icon(
                key: const Key('pro_activation_toggle_btn'),
                onPressed: () {
                  setState(() {
                    _showActivationPanel = !_showActivationPanel;
                  });
                },
                icon: Icon(
                  _showActivationPanel
                      ? Icons.keyboard_arrow_up_rounded
                      : Icons.vpn_key_rounded,
                  size: 18,
                ),
                label: Text(
                  s.tr(
                    'Sudah Pernah Beli / Punya Kode Lisensi?',
                    'Already Purchased / Have a License Code?',
                  ),
                ),
              ),
              if (_showActivationPanel || _checkoutOpened) ...[
                const SizedBox(height: 10),
                Container(
                  key: const Key('pro_activation_panel'),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: isDark
                        ? AppColors.darkSurfaceElevated
                        : AppColors.skySoftCard,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: theme.colorScheme.primary.withValues(alpha: 0.35),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        s.tr(
                          'Pulihkan / Aktivasi Kode Lisensi Pro',
                          'Restore / Activate Pro License Code',
                        ),
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        s.tr(
                          'Install ulang, pindah HP baru, atau dapat kode Pro dari admin? Masukkan Kode Lisensi Pro kamu (contoh: FIMO-XXXX-XXXX) di bawah.',
                          'Reinstalled, switched phones, or received a Pro code from admin? Enter your Pro License Code (e.g. FIMO-XXXX-XXXX) below.',
                        ),
                        style: theme.textTheme.bodySmall?.copyWith(
                          fontSize: 11.5,
                          color: theme.colorScheme.onSurfaceVariant,
                          height: 1.35,
                        ),
                      ),
                      const SizedBox(height: 10),
                      TextField(
                        key: const Key('pro_activation_input'),
                        controller: _activationController,
                        textCapitalization: TextCapitalization.characters,
                        textInputAction: TextInputAction.done,
                        onSubmitted: (_) =>
                            _verifyAndActivate(manualLicenseCodeOnly: true),
                        decoration: InputDecoration(
                          isDense: true,
                          labelText: s.tr(
                            'Kode Lisensi Pro',
                            'Pro License Code',
                          ),
                          hintText: 'FIMO-XXXX-XXXX',
                          prefixIcon: const Icon(
                            Icons.vpn_key_outlined,
                            size: 18,
                          ),
                        ),
                      ),
                      const SizedBox(height: 10),
                      FilledButton.tonalIcon(
                        key: const Key('pro_verify_btn'),
                        onPressed: _verifying
                            ? null
                            : () =>
                                _verifyAndActivate(manualLicenseCodeOnly: true),
                        icon: _verifying
                            ? const SizedBox(
                                width: 15,
                                height: 15,
                                child:
                                    CircularProgressIndicator(strokeWidth: 2),
                              )
                            : const Icon(Icons.check_circle_outline_rounded,
                                size: 18),
                        label: Text(
                          _verifying
                              ? s.tr('Memeriksa...', 'Verifying...')
                              : s.tr(
                                  'Aktifkan / Pulihkan fimo Pro',
                                  'Activate / Restore fimo Pro',
                                ),
                        ),
                      ),
                      const SizedBox(height: 6),
                      TextButton.icon(
                        key: const Key('pro_forgot_license_btn'),
                        style: TextButton.styleFrom(
                          visualDensity: VisualDensity.compact,
                        ),
                        onPressed: () async {
                          final ok = await ProLicenseService.openCheckoutUrl(
                            config.supportUrl,
                          );
                          if (!ok && mounted) {
                            setState(() {
                              _statusIsError = false;
                              _statusMessage = s.tr(
                                'Hubungi admin di ${config.supportUrl} untuk bantuan pemulihan kode lisensi Pro kamu.',
                                'Contact admin at ${config.supportUrl} for help recovering your Pro license code.',
                              );
                            });
                          }
                        },
                        icon: const Icon(Icons.support_agent_rounded, size: 16),
                        label: Text(
                          s.tr(
                            'Lupa Kode Lisensi? Hubungi Admin',
                            'Forgot License Code? Contact Admin',
                          ),
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 6),
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: Text(s.tr('Nanti Saja', 'Maybe Later')),
              ),
            ] else
              FilledButton(
                onPressed: () => Navigator.pop(context),
                child: Text(s.tr('Tutup', 'Close')),
              ),
          ],
        ),
        ),
      ),
    );
  }
}

class _FlashSaleCountdownBanner extends StatelessWidget {
  const _FlashSaleCountdownBanner({
    super.key,
    required this.label,
    required this.remaining,
  });

  final String label;
  final Duration remaining;

  @override
  Widget build(BuildContext context) {
    final totalSeconds = remaining.inSeconds < 0 ? 0 : remaining.inSeconds;
    final hours = (totalSeconds ~/ 3600).toString().padLeft(2, '0');
    final minutes = ((totalSeconds % 3600) ~/ 60).toString().padLeft(2, '0');
    final seconds = (totalSeconds % 60).toString().padLeft(2, '0');

    Widget timeBox(String value) => Container(
          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
          decoration: BoxDecoration(
            color: const Color(0xFF7F1D1D).withValues(alpha: 0.72),
            borderRadius: BorderRadius.circular(7),
          ),
          child: Text(
            value,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 12,
              fontWeight: FontWeight.w900,
              fontFeatures: [FontFeature.tabularFigures()],
            ),
          ),
        );

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
          colors: [
            Color(0xFFF59E0B),
            Color(0xFFEA580C),
            Color(0xFFEF4444),
          ],
        ),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          Container(
            width: 24,
            height: 24,
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.22),
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.local_fire_department_rounded,
              size: 15,
              color: Colors.white,
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 12.5,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          const SizedBox(width: 6),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              timeBox(hours),
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 3),
                child: Text(
                  ':',
                  style: TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
              timeBox(minutes),
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 3),
                child: Text(
                  ':',
                  style: TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
              timeBox(seconds),
            ],
          ),
        ],
      ),
    );
  }
}

class _InAppPaymentCard extends ConsumerWidget {
  const _InAppPaymentCard({
    super.key,
    required this.invoice,
    required this.verifying,
    required this.onCheckStatus,
    required this.onChangeMethod,
  });

  final ProCheckoutResult invoice;
  final bool verifying;
  final VoidCallback onCheckStatus;
  final VoidCallback onChangeMethod;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final s = ref.watch(appStringsProvider);
    final billAmount = invoice.grandTotal ?? invoice.total;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: isDark ? AppColors.darkSurfaceElevated : Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: AppColors.primary.withValues(alpha: 0.45),
          width: 1.3,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(
                invoice.hasInAppQr
                    ? Icons.qr_code_scanner_rounded
                    : Icons.account_balance_rounded,
                size: 18,
                color: AppColors.primary,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  invoice.hasInAppQr
                      ? s.tr('Scan QRIS untuk Bayar', 'Scan QRIS to Pay')
                      : s.tr('Transfer Virtual Account',
                          'Virtual Account Transfer'),
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                    fontSize: 14,
                  ),
                ),
              ),
              TextButton(
                style: TextButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                ),
                onPressed: onChangeMethod,
                child: Text(s.tr('Ubah', 'Change')),
              ),
            ],
          ),
          if (billAmount != null) ...[
            const SizedBox(height: 4),
            Text(
              '${s.tr('Total Bayar', 'Total Due')}: ${Formatters.rupiah(billAmount)}',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w900,
                color: AppColors.primary,
              ),
            ),
          ],
          if (invoice.expiresAt != null) ...[
            const SizedBox(height: 2),
            Text(
              '${s.tr('Berlaku s/d', 'Valid until')}: '
              '${Formatters.dateFull(invoice.expiresAt!)} '
              '${invoice.expiresAt!.hour.toString().padLeft(2, '0')}:'
              '${invoice.expiresAt!.minute.toString().padLeft(2, '0')}',
              style: theme.textTheme.labelSmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
          const SizedBox(height: 12),
          if (invoice.hasInAppQr)
            Center(
              child: QrMatrixView(
                key: const Key('pro_qris_matrix'),
                data: invoice.qrString!,
                size: 210,
              ),
            ),
          if (invoice.hasInAppVa) ...[
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
              decoration: BoxDecoration(
                color: isDark ? AppColors.darkSurface : AppColors.skySoftCard,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: isDark ? AppColors.darkBorder : AppColors.lightBorder,
                ),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          s.tr('Nomor Virtual Account',
                              'Virtual Account Number'),
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(height: 2),
                        SelectableText(
                          invoice.vaNumber!,
                          key: const Key('pro_va_number_text'),
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w900,
                            letterSpacing: 1.0,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton.filledTonal(
                    key: const Key('pro_copy_va_btn'),
                    tooltip: s.tr('Salin Nomor VA', 'Copy VA Number'),
                    onPressed: () async {
                      await Clipboard.setData(
                        ClipboardData(text: invoice.vaNumber!),
                      );
                      if (context.mounted) {
                        showActionFeedback(
                          ref,
                          s.tr(
                            'Nomor Virtual Account disalin.',
                            'Virtual Account number copied.',
                          ),
                        );
                      }
                    },
                    icon: const Icon(Icons.copy_rounded, size: 18),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 12),
          FilledButton.icon(
            key: const Key('pro_inapp_check_status_btn'),
            onPressed: verifying ? null : onCheckStatus,
            icon: verifying
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : const Icon(Icons.verified_rounded, size: 18),
            label: Text(
              verifying
                  ? s.tr('Memeriksa Pembayaran...', 'Checking Payment...')
                  : s.tr(
                      'Sudah Bayar? Cek Status & Aktifkan Pro',
                      'Paid? Check Status & Activate Pro',
                    ),
            ),
          ),
          if (invoice.checkoutUrl.startsWith('https://')) ...[
            const SizedBox(height: 6),
            OutlinedButton.icon(
              onPressed: () =>
                  ProLicenseService.openCheckoutUrl(invoice.checkoutUrl),
              icon: const Icon(Icons.open_in_new_rounded, size: 16),
              label: Text(
                s.tr('Buka Halaman Bayar', 'Open Payment Page'),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _ProPricingHighlightBox extends ConsumerWidget {
  const _ProPricingHighlightBox({
    super.key,
    required this.effectivePrice,
    required this.strikePrice,
    required this.promoNote,
    required this.isLoading,
    this.hidePriceWhileLoading = false,
  });

  final int effectivePrice;
  final int? strikePrice;
  final String? promoNote;
  final bool isLoading;
  final bool hidePriceWhileLoading;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(appStringsProvider);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.18),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.18),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (hidePriceWhileLoading)
            Padding(
              key: const Key('pro_price_loading_indicator'),
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Row(
                children: [
                  Icon(
                    Icons.cloud_sync_outlined,
                    size: 18,
                    color: Colors.white.withValues(alpha: 0.9),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      s.tr(
                        'Memuat harga paket Pro...',
                        'Loading Pro pricing...',
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
            )
          else
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        Formatters.rupiah(effectivePrice),
                        key: const Key('pro_effective_price_text'),
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 21,
                          fontWeight: FontWeight.w900,
                          letterSpacing: -0.4,
                        ),
                      ),
                      if (strikePrice != null &&
                          strikePrice! > effectivePrice) ...[
                        const SizedBox(height: 1),
                        Text(
                          Formatters.rupiah(strikePrice!),
                          key: const Key('pro_strike_price_text'),
                          style: TextStyle(
                            color: Colors.white.withValues(alpha: 0.72),
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            decoration: TextDecoration.lineThrough,
                            decorationThickness: 1.8,
                            decorationColor:
                                Colors.white.withValues(alpha: 0.8),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                if (isLoading)
                  Icon(
                    Icons.cloud_sync_outlined,
                    size: 15,
                    color: Colors.white.withValues(alpha: 0.72),
                  ),
              ],
            ),
          const SizedBox(height: 4),
          Text(
            promoNote?.isNotEmpty == true
                ? promoNote!
                : s.tr(
                    'Sekali bayar seumur hidup • Tanpa langganan bulanan.',
                    'One-time lifetime payment • No monthly subscription.',
                  ),
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.86),
              fontSize: 11,
              fontWeight: FontWeight.w600,
              height: 1.3,
            ),
          ),
        ],
      ),
    );
  }
}

/// Pill kecil `PRO` untuk menandai fitur premium yang terkunci pada paket Free.
class ProLockBadge extends StatelessWidget {
  const ProLockBadge({super.key, this.compact = false});

  final bool compact;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 5 : 7,
        vertical: compact ? 2 : 3,
      ),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFFF59E0B), Color(0xFFD97706)],
        ),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.lock_rounded,
            size: compact ? 9 : 11,
            color: Colors.white,
          ),
          const SizedBox(width: 3),
          Text(
            'PRO',
            style: TextStyle(
              color: Colors.white,
              fontSize: compact ? 8.5 : 9.5,
              fontWeight: FontWeight.w900,
              letterSpacing: 0.4,
            ),
          ),
        ],
      ),
    );
  }
}
