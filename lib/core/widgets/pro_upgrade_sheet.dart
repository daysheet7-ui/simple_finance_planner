import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../providers/app_providers.dart';
import '../../services/device_tracker_service.dart';
import '../../services/pro_license_service.dart';
import '../config/app_plan.dart';
import '../theme/app_theme.dart';
import '../utils/formatters.dart';

/// Menampilkan bottom sheet Upgrade ke Pro beserta:
/// - Harga & promo dinamis dari panel admin `wms.daysheet.id` (mendukung Pay What You Want / Lynk.id),
/// - Tabel perbandingan lengkap fitur Free vs Pro,
/// - Tombol pembayaran via Lynk.id & verifikasi otomatis status Pro (email / kode lisensi / install_id).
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
  final _activationController = TextEditingController();
  bool _startingCheckout = false;
  bool _verifying = false;
  bool _showActivationPanel = false;
  bool _checkoutOpened = false;
  String? _statusMessage;
  bool _statusIsError = false;

  @override
  void dispose() {
    _activationController.dispose();
    super.dispose();
  }

  Future<void> _startCheckout(ProPricingConfig config) async {
    if (_startingCheckout) return;
    setState(() {
      _startingCheckout = true;
      _statusMessage = null;
      _statusIsError = false;
    });

    final s = ref.read(appStringsProvider);
    try {
      final installId = await DeviceTrackerService.getOrCreateInstallId();
      final profile = ref.read(userProfileProvider);
      final rawInput = _activationController.text.trim();
      final email = rawInput.contains('@') ? rawInput : null;

      final checkoutFn = ref.read(proCheckoutActionProvider);
      final result = await checkoutFn(
        installId: installId,
        config: config,
        email: email,
        amountIdr: config.isPayWhatYouWant
            ? config.suggestedPriceIdr
            : config.priceIdr,
        displayName: profile.displayName,
      );

      final launched = await ProLicenseService.openCheckoutUrl(
        result.checkoutUrl,
      );

      if (!mounted) return;
      setState(() {
        _checkoutOpened = true;
        _showActivationPanel = true;
        _statusIsError = !launched && !result.ok;
        _statusMessage = launched
            ? s.tr(
                'Halaman pembayaran Lynk.id dibuka. Setelah bayar, masukkan email pembelianmu lalu klik "Cek Status & Aktifkan Pro".',
                'Lynk.id payment page opened. After paying, enter your purchase email and tap "Check Status & Activate Pro".',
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

  Future<void> _verifyAndActivate() async {
    if (_verifying) return;
    setState(() {
      _verifying = true;
      _statusMessage = null;
      _statusIsError = false;
    });

    final s = ref.read(appStringsProvider);
    try {
      final installId = await DeviceTrackerService.getOrCreateInstallId();
      final verifyFn = ref.read(proVerifyActionProvider);
      final result = await verifyFn(
        installId: installId,
        emailOrCode: _activationController.text.trim(),
      );

      if (!mounted) return;
      if (result.active) {
        await ref
            .read(proLicenseRecordProvider.notifier)
            .setRecord(result.license);
        await ref.read(appPlanProvider.notifier).setPlanTier(AppPlanTier.pro);
        showActionFeedback(
          ref,
          s.tr(
            'Selamat! Paket fimo Pro berhasil diaktifkan.',
            'Congratulations! fimo Pro is now active.',
          ),
        );
        if (!mounted) return;
        setState(() {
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
    final config = configAsync.valueOrNull ?? ProPricingConfig.fallback();

    final features = <({
      IconData icon,
      String title,
      String freeVal,
      String proVal,
    })>[
      (
        icon: Icons.account_balance_wallet_rounded,
        title: s.tr('Dompet Keuangan', 'Financial Wallets'),
        freeVal: s.tr(
          'Maks. ${AppPlanLimits.freeMaxWallets} dompet',
          'Max ${AppPlanLimits.freeMaxWallets} wallets',
        ),
        proVal: s.tr('Tak Terbatas', 'Unlimited'),
      ),
      (
        icon: Icons.savings_rounded,
        title: s.tr('Target Tabungan', 'Saving Goals'),
        freeVal: s.tr(
          'Maks. ${AppPlanLimits.freeMaxSavingGoals} target',
          'Max ${AppPlanLimits.freeMaxSavingGoals} goals',
        ),
        proVal: s.tr('Tak Terbatas', 'Unlimited'),
      ),
      (
        icon: Icons.style_rounded,
        title: s.tr('Desain Kartu', 'Card Designs'),
        freeVal: s.tr(
          'Maks. ${AppPlanLimits.freeMaxCardDesigns} desain',
          'Max ${AppPlanLimits.freeMaxCardDesigns} designs',
        ),
        proVal: s.tr('Semua Desain + Galeri', 'All Designs + Gallery'),
      ),
      (
        icon: Icons.account_circle_rounded,
        title: s.tr('Foto Profil', 'Profile Photo'),
        freeVal: s.tr('Avatar bawaan', 'Built-in avatars'),
        proVal: s.tr('Upload Foto Sendiri', 'Upload Custom Photo'),
      ),
      (
        icon: Icons.bar_chart_rounded,
        title: s.tr('Grafik Terboros & Terbesar', 'Top Expense & Income Charts'),
        freeVal: s.tr('Tidak tersedia', 'Not included'),
        proVal: s.tr('Tersedia Penuh', 'Full Access'),
      ),
      (
        icon: Icons.shopping_bag_rounded,
        title: s.tr('Kategori Kebutuhan (Needs)', 'Needs Categories'),
        freeVal: s.tr(
          'Maks. ${AppPlanLimits.freeMaxNeedsCategories} kategori',
          'Max ${AppPlanLimits.freeMaxNeedsCategories} categories',
        ),
        proVal: s.tr('Tak Terbatas', 'Unlimited'),
      ),
      (
        icon: Icons.auto_awesome_rounded,
        title: s.tr('Kategori Keinginan (Wants)', 'Wants Categories'),
        freeVal: s.tr(
          'Maks. ${AppPlanLimits.freeMaxWantsCategories} kategori',
          'Max ${AppPlanLimits.freeMaxWantsCategories} categories',
        ),
        proVal: s.tr('Tak Terbatas', 'Unlimited'),
      ),
    ];

    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;
    final bottomPad = MediaQuery.paddingOf(context).bottom;

    return Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        0,
        20,
        (bottomInset > 0 ? bottomInset : bottomPad) + 18,
      ),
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
                gradient: const LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    Color(0xFF0A4F3B),
                    Color(0xFF0F9D75),
                  ],
                ),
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
                                  ? s.tr('STATUS: PRO AKTIF', 'STATUS: PRO ACTIVE')
                                  : s.tr('STATUS: PAKET FREE', 'STATUS: FREE PLAN'),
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
                      if (!isPro &&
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
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.18),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (license.licenseCode != null)
                            Text(
                              '${s.tr('Kode Lisensi', 'License Code')}: ${license.licenseCode}',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 11.5,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          if (license.email != null)
                            Text(
                              'Email: ${license.email}',
                              style: TextStyle(
                                color: Colors.white.withValues(alpha: 0.9),
                                fontSize: 11,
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
                      config: config,
                      isLoading: configAsync.isLoading,
                    ),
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

            const SizedBox(height: 14),
            // Tabel perbandingan Free vs Pro
            Container(
              decoration: BoxDecoration(
                color: isDark
                    ? AppColors.darkSurfaceElevated
                    : AppColors.skySoftCard,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: isDark ? AppColors.darkBorder : AppColors.lightBorder,
                ),
              ),
              clipBehavior: Clip.antiAlias,
              child: Column(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 9,
                    ),
                    color: isDark ? AppColors.darkSurface : AppColors.skyTint,
                    child: Row(
                      children: [
                        Expanded(
                          flex: 42,
                          child: Text(
                            s.tr('Fitur', 'Feature'),
                            style: theme.textTheme.labelSmall?.copyWith(
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                        Expanded(
                          flex: 28,
                          child: Text(
                            'Free',
                            textAlign: TextAlign.center,
                            style: theme.textTheme.labelSmall?.copyWith(
                              fontWeight: FontWeight.w800,
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                        Expanded(
                          flex: 30,
                          child: Text(
                            'Pro',
                            textAlign: TextAlign.center,
                            style: theme.textTheme.labelSmall?.copyWith(
                              fontWeight: FontWeight.w800,
                              color: AppColors.primary,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  ...features.asMap().entries.map((entry) {
                    final i = entry.key;
                    final f = entry.value;
                    return Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 9,
                      ),
                      decoration: BoxDecoration(
                        border: i == features.length - 1
                            ? null
                            : Border(
                                bottom: BorderSide(
                                  color: theme.dividerColor
                                      .withValues(alpha: 0.45),
                                  width: 0.7,
                                ),
                              ),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            flex: 42,
                            child: Row(
                              children: [
                                Icon(
                                  f.icon,
                                  size: 15,
                                  color: theme.colorScheme.primary,
                                ),
                                const SizedBox(width: 6),
                                Expanded(
                                  child: Text(
                                    f.title,
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      fontWeight: FontWeight.w700,
                                      fontSize: 11.5,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Expanded(
                            flex: 28,
                            child: Text(
                              f.freeVal,
                              textAlign: TextAlign.center,
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
                                fontSize: 10.5,
                              ),
                            ),
                          ),
                          Expanded(
                            flex: 30,
                            child: Text(
                              f.proVal,
                              textAlign: TextAlign.center,
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: isDark
                                    ? AppColors.primaryLight
                                    : AppColors.primary,
                                fontWeight: FontWeight.w800,
                                fontSize: 10.5,
                              ),
                            ),
                          ),
                        ],
                      ),
                    );
                  }),
                ],
              ),
            ),

            const SizedBox(height: 14),

            if (!isPro) ...[
              // Tombol utama pembayaran via Lynk.id
              FilledButton.icon(
                key: const Key('pro_upgrade_cta_btn'),
                onPressed: _startingCheckout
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
                    : const Icon(Icons.workspace_premium_rounded, size: 19),
                label: Text(
                  config.isPayWhatYouWant
                      ? s.tr(
                          'Bayar Seikhlasnya via Lynk.id',
                          'Pay What You Want via Lynk.id',
                        )
                      : s.tr(
                          'Upgrade ke Pro (${Formatters.rupiah(config.priceIdr)})',
                          'Upgrade to Pro (${Formatters.rupiah(config.priceIdr)})',
                        ),
                ),
              ),
              const SizedBox(height: 8),

              // Tombol toggle panel aktivasi Pro (sudah bayar / punya kode lisensi)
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
                    'Sudah Bayar? Aktifkan Pro',
                    'Already Paid? Activate Pro',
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
                          'Aktivasi Lisensi fimo Pro',
                          'Activate fimo Pro License',
                        ),
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        s.tr(
                          'Masukkan email yang dipakai saat bayar di Lynk.id atau kode lisensi Pro (contoh: FIMO-XXXX-XXXX).',
                          'Enter the email used on Lynk.id checkout or your Pro license code (e.g. FIMO-XXXX-XXXX).',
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
                        keyboardType: TextInputType.emailAddress,
                        textInputAction: TextInputAction.done,
                        onSubmitted: (_) => _verifyAndActivate(),
                        decoration: InputDecoration(
                          isDense: true,
                          labelText: s.tr(
                            'Email Lynk.id atau Kode Lisensi',
                            'Lynk.id Email or License Code',
                          ),
                          hintText: 'email@kamu.com / FIMO-XXXX-XXXX',
                          prefixIcon: const Icon(
                            Icons.verified_outlined,
                            size: 18,
                          ),
                        ),
                      ),
                      const SizedBox(height: 10),
                      FilledButton.tonalIcon(
                        key: const Key('pro_verify_btn'),
                        onPressed: _verifying ? null : _verifyAndActivate,
                        icon: _verifying
                            ? const SizedBox(
                                width: 15,
                                height: 15,
                                child: CircularProgressIndicator(strokeWidth: 2),
                              )
                            : const Icon(Icons.check_circle_outline_rounded,
                                size: 18),
                        label: Text(
                          _verifying
                              ? s.tr('Memeriksa...', 'Verifying...')
                              : s.tr(
                                  'Cek Status & Aktifkan Pro',
                                  'Check Status & Activate Pro',
                                ),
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
                      color:
                          (_statusIsError ? AppColors.wants : AppColors.income)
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
                        color: _statusIsError
                            ? AppColors.wants
                            : AppColors.income,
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

              const SizedBox(height: 6),
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: Text(s.tr('Nanti Saja', 'Maybe Later')),
              ),
            ] else ...[
              if (_statusMessage != null && _statusMessage!.isNotEmpty) ...[
                Container(
                  key: const Key('pro_status_feedback_box'),
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: AppColors.income.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    _statusMessage!,
                    style: theme.textTheme.bodySmall?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: AppColors.income,
                    ),
                  ),
                ),
                const SizedBox(height: 10),
              ],
              FilledButton(
                onPressed: () => Navigator.pop(context),
                child: Text(s.tr('Tutup', 'Close')),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _ProPricingHighlightBox extends ConsumerWidget {
  const _ProPricingHighlightBox({
    super.key,
    required this.config,
    required this.isLoading,
  });

  final ProPricingConfig config;
  final bool isLoading;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(appStringsProvider);

    final mainPrice = config.isPayWhatYouWant
        ? (config.suggestedPriceIdr > 0
            ? Formatters.rupiah(config.suggestedPriceIdr)
            : s.tr('Seikhlasnya', 'Pay What You Want'))
        : Formatters.rupiah(config.priceIdr);

    final subtitle = config.isPayWhatYouWant
        ? s.tr(
            'Bayar Seikhlasnya (Min. ${Formatters.rupiah(config.minPriceIdr)}) • Sekali bayar seumur hidup',
            'Pay What You Want (Min. ${Formatters.rupiah(config.minPriceIdr)}) • One-time lifetime',
          )
        : s.tr(
            'Sekali bayar seumur hidup • Tanpa langganan bulanan',
            'One-time lifetime payment • No monthly subscription',
          );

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
          Row(
            children: [
              Expanded(
                child: Wrap(
                  spacing: 8,
                  runSpacing: 2,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    if (config.isPayWhatYouWant && config.suggestedPriceIdr > 0)
                      Text(
                        s.tr('Saran:', 'Suggested:'),
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.8),
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    Text(
                      mainPrice,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 18,
                        fontWeight: FontWeight.w900,
                        letterSpacing: -0.3,
                      ),
                    ),
                    if (config.originalPriceIdr != null &&
                        config.originalPriceIdr! > config.priceIdr)
                      Text(
                        Formatters.rupiah(config.originalPriceIdr!),
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.65),
                          fontSize: 12,
                          decoration: TextDecoration.lineThrough,
                          decorationColor: Colors.white.withValues(alpha: 0.7),
                        ),
                      ),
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
          const SizedBox(height: 3),
          Text(
            subtitle,
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.88),
              fontSize: 11,
              fontWeight: FontWeight.w600,
            ),
          ),
          if (config.promoNote != null && config.promoNote!.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              config.promoNote!,
              style: TextStyle(
                color: Colors.white.withValues(alpha: 0.8),
                fontSize: 10.5,
                height: 1.3,
              ),
            ),
          ],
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
