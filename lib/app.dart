import 'dart:async';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'core/config/app_config.dart';
import 'core/config/app_plan.dart';
import 'core/l10n/app_strings.dart';
import 'core/platform/ios_ui.dart';
import 'core/preview/preview_wrapper.dart';
import 'core/responsive/responsive_layout.dart';
import 'core/theme/app_theme.dart';
import 'core/widgets/fimo_app_tour.dart';
import 'core/widgets/fimo_logo_loader.dart';
import 'core/widgets/fimo_splash_overlay.dart';
import 'core/widgets/ios_liquid_glass_nav_bar.dart';
import 'core/widgets/modern_bottom_nav_bar.dart';
import 'core/widgets/rooster_bank_icon.dart';
import 'core/widgets/user_avatar_widget.dart';
import 'features/budget/budget_screen.dart';
import 'features/dashboard/dashboard_screen.dart';
import 'features/onboarding/onboarding_screen.dart';
import 'features/saving/saving_screen.dart';
import 'features/settings/settings_screen.dart';
import 'features/statement/bank_statement_screen.dart';
import 'features/transactions/transaction_form_sheet.dart';
import 'features/transactions/transactions_screen.dart';
import 'features/transactions/wallet_transfer_sheet.dart';
import 'providers/app_providers.dart';
import 'services/device_tracker_service.dart';
import 'services/home_widget_service.dart';
import 'services/local_file_saver.dart';
import 'services/pro_license_service.dart';

class SimpleFinancialPlannerApp extends ConsumerWidget {
  const SimpleFinancialPlannerApp({
    super.key,
    this.showSplash = true,
  });

  final bool showSplash;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final themeMode = ref.watch(themeModeProvider);
    final themePalette = ref.watch(appThemePaletteProvider);
    AppColors.setPalette(themePalette);
    final appStrings = ref.watch(appStringsProvider);
    return MaterialApp(
      navigatorKey: fimoRootNavigatorKey,
      navigatorObservers: [fimoTourNavigatorObserver],
      title: AppConfig.appName,
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(palette: themePalette),
      darkTheme: AppTheme.dark(palette: themePalette),
      themeMode: themeMode,
      themeAnimationDuration: Duration.zero,
      locale: appStrings.locale,
      scrollBehavior: const _SolidEdgeScrollBehavior(),
      builder: (context, child) {
        // Batasi ekstrem font-scaling sistem secara adaptif berdasarkan lebar layar
        // (maks 1.10x di layar ultra-kecil <350dp, maks 1.22x di layar standar/besar)
        // agar seluruh kartu, tabel, & tombol tetap terbaca jelas tanpa pecah/overflow.
        final mq = MediaQuery.of(context);
        final maxScale = mq.size.width < 350 ? 1.10 : 1.22;
        final clampedScaler = mq.textScaler.clamp(
          minScaleFactor: 0.85,
          maxScaleFactor: maxScale,
        );
        Widget wrapped = Listener(
          behavior: HitTestBehavior.translucent,
          onPointerDown: (PointerDownEvent event) {
            final currentFocus = FocusManager.instance.primaryFocus;
            if (currentFocus == null ||
                !currentFocus.hasPrimaryFocus ||
                currentFocus.context == null) {
              return;
            }
            final renderObject = currentFocus.context!.findRenderObject();
            if (renderObject is RenderBox && renderObject.hasSize) {
              final topLeft = renderObject.localToGlobal(Offset.zero);
              final focusRect = Rect.fromLTWH(
                topLeft.dx - 48,
                topLeft.dy - 18,
                renderObject.size.width + 96,
                renderObject.size.height + 36,
              );
              if (!focusRect.contains(event.position)) {
                currentFocus.unfocus();
              }
            } else {
              currentFocus.unfocus();
            }
          },
          child: MediaQuery(
            data: mq.copyWith(textScaler: clampedScaler),
            child: Stack(
              fit: StackFit.expand,
              children: [
                child ?? const SizedBox.shrink(),
                const Positioned.fill(
                  child: FimoAppTourOverlay(),
                ),
              ],
            ),
          ),
        );
        return applyWebPreviewAppBuilder(context, wrapped);
      },
      supportedLocales: const [
        Locale('id', 'ID'),
        Locale('en', 'US'),
      ],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      home: MainNavigationShell(showSplash: showSplash),
    );
  }
}

class MainNavigationShell extends ConsumerStatefulWidget {
  const MainNavigationShell({
    super.key,
    this.showSplash = true,
  });

  final bool showSplash;

  @override
  ConsumerState<MainNavigationShell> createState() =>
      _MainNavigationShellState();
}

class _MainNavigationShellState extends ConsumerState<MainNavigationShell>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  static const _privacyChannel = MethodChannel(
    'com.simplefinancialplanner.app/privacy_shield',
  );

  bool _dismissedUpdateBanner = false;
  late bool _showSplash = widget.showSplash;
  bool _showPrivacyShield = false;
  final Set<int> _activatedTabs = {0};
  late final AnimationController _syncPulseCtrl;
  bool _precachedAssets = false;
  DateTime? _lastProRevalidateAt;
  bool _revalidatingPro = false;
  DateTime? _lastBackPressAt;

  static const _screens = [
    DashboardScreen(),
    TransactionsScreen(),
    BudgetScreen(),
    SettingsScreen(),
  ];

  void _setPrivacyShield(bool visible) {
    if (!mounted || _showPrivacyShield == visible) return;
    setState(() => _showPrivacyShield = visible);
    if (visible) {
      // Paksa Flutter langsung commit frame hijau ke SurfaceView sebelum OS membekukan frame
      WidgetsBinding.instance.scheduleForcedFrame();
    }
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _syncPulseCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2200),
    );
    // Sync metadata device anonim ke WMS secara senyap HANYA saat online
    DeviceTrackerService.syncDeviceIfOnline();
    // Jika user Pro & baru install/update APK, otomatis salin Kode Lisensi ke Download/fimo by daysheet/Kode Lisensi/
    ProLicenseService.syncSavedLicenseFileIfNeeded();
    // Cek ulang status lisensi Pro saat online agar bila di-Revoke di WMS otomatis kembali ke Free
    unawaited(_revalidateProLicenseInBackground());
    // Bersihkan alokasi budget lama 1x agar Budget Needs & Wants mulai 100% kosong sesuai permintaan
    _clearLegacyBudgetMemoryOnce();
    // Daftarkan handler aksi cepat Android Home Screen Widget (+ Masuk / - Keluar / Tabungan)
    HomeWidgetService.setActionHandler(_handleHomeWidgetAction);
    // Terima sinyal layar privasi Recent Apps dari MainActivity (onTopResumedActivityChanged / onUserLeaveHint / onPause)
    _privacyChannel.setMethodCallHandler((call) async {
      if (call.method == 'setShield') {
        _setPrivacyShield(call.arguments == true);
      }
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _syncHomeWidgets();
      _checkPendingWidgetAction();
      // Pre-warm harga Pro dari wms.daysheet.id secara senyap agar saat user membuka
      // Upgrade ke Pro langsung menampilkan harga live terbaru tanpa berkedip Rp 99.000.
      ref.read(proPricingConfigProvider);
      if (ref.read(onboardingCompletedProvider)) {
        requestDownloadNotificationPermissionIfNeeded();
      }
    });
  }

  void _syncHomeWidgets() {
    if (!mounted) return;
    final repo = ref.read(financeRepositoryProvider);
    final hideBalances = ref.read(hideBalancesProvider);
    final isEn = ref.read(appLanguageProvider) == AppLanguage.en;
    HomeWidgetService.syncFromRepository(
      repo,
      hideBalances: hideBalances,
      isEn: isEn,
    );
  }

  Future<void> _checkPendingWidgetAction() async {
    final action = await HomeWidgetService.consumePendingAction();
    if (action != null && mounted) {
      _handleHomeWidgetAction(action);
    }
  }

  void _handleHomeWidgetAction(String action) {
    if (!mounted) return;
    if (!ref.read(onboardingCompletedProvider)) return;
    if (_showSplash) {
      setState(() => _showSplash = false);
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      switch (action) {
        case 'add_income':
          showModalBottomSheet<void>(
            context: context,
            isScrollControlled: true,
            useSafeArea: true,
            builder: (_) => const TransactionFormSheet(initialType: 'income'),
          );
        case 'add_expense':
          showModalBottomSheet<void>(
            context: context,
            isScrollControlled: true,
            useSafeArea: true,
            builder: (_) => const TransactionFormSheet(initialType: 'expense'),
          );
        case 'open_savings':
          Navigator.of(context).push(
            MaterialPageRoute<void>(builder: (_) => const SavingScreen()),
          );
        case 'open_home':
        default:
          ref.read(selectedNavIndexProvider.notifier).state = 0;
      }
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_precachedAssets) {
      _precachedAssets = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        precacheImage(
          const AssetImage('assets/images/fimo_logotype.png'),
          context,
        );
        if (!ref.read(onboardingCompletedProvider)) {
          precacheImage(
            const AssetImage('assets/images/onboard_wallet.jpg'),
            context,
          );
          precacheImage(
            const AssetImage('assets/images/onboard_offline_report.jpg'),
            context,
          );
        }
      });
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    super.didChangeAppLifecycleState(state);
    // Hanya tampilkan layar privasi hijau saat benar-benar pindah aplikasi (hidden/paused),
    // JANGAN pada inactive agar tangkapan layar (screenshot) & panel notifikasi tetap normal.
    if (state == AppLifecycleState.hidden ||
        state == AppLifecycleState.paused) {
      _setPrivacyShield(true);
    } else if (state == AppLifecycleState.resumed) {
      _setPrivacyShield(false);
      unawaited(_revalidateProLicenseInBackground());
    }
  }

  Future<void> _revalidateProLicenseInBackground() async {
    if (_revalidatingPro || !mounted) return;
    final now = DateTime.now();
    if (_lastProRevalidateAt != null &&
        now.difference(_lastProRevalidateAt!) < const Duration(seconds: 15)) {
      return;
    }
    _revalidatingPro = true;
    _lastProRevalidateAt = now;
    try {
      final prefs = await SharedPreferences.getInstance();
      if (prefs.getString(AppPlanNotifier.prefKey) != AppPlanTier.pro.name) {
        return;
      }
      final stored = await ProLicenseService.loadLocalLicense();
      if (stored == null || (stored.licenseCode?.trim().isEmpty ?? true)) {
        return;
      }
      final installId = await DeviceTrackerService.getOrCreateInstallId();
      final result = await ProLicenseService.revalidateStoredProLicenseIfOnline(
        installId: installId,
        storedLicense: stored,
      );
      if (!mounted) return;
      if (result.outcome == ProRevalidationOutcome.revoked) {
        await ref.read(proLicenseRecordProvider.notifier).setRecord(null);
        await ref.read(appPlanProvider.notifier).setPlanTier(AppPlanTier.free);
        unawaited(
          DeviceTrackerService.syncDeviceIfOnline(
            force: true,
            planTierOverride: 'free',
          ),
        );
        if (mounted) {
          final s = ref.read(appStringsProvider);
          showActionFeedback(
            ref,
            s.tr(
              'Lisensi fimo Pro telah dinonaktifkan oleh admin. Akun kembali ke paket Free.',
              'Your fimo Pro license has been revoked by admin. Account reverted to Free plan.',
            ),
            type: ActionFeedbackType.info,
          );
        }
      } else if (result.outcome == ProRevalidationOutcome.stillPro &&
          result.license != null) {
        await ref
            .read(proLicenseRecordProvider.notifier)
            .setRecord(result.license);
      }
    } catch (_) {
      // Aman diabaikan saat offline / error jaringan
    } finally {
      _revalidatingPro = false;
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    HomeWidgetService.setActionHandler(null);
    _privacyChannel.setMethodCallHandler(null);
    _syncPulseCtrl.dispose();
    super.dispose();
  }

  Future<void> _clearLegacyBudgetMemoryOnce() async {
    try {
      const flagKey = 'fimo_clear_legacy_budgets_v1';
      final prefs = await SharedPreferences.getInstance();
      if (prefs.getBool(flagKey) == true) return;
      await prefs.setBool(flagKey, true);
      await ref.read(financeRepositoryProvider).clearAllBudgetAllocations();
      if (mounted) {
        notifyDataChanged(ref, silent: true);
      }
    } catch (_) {
      // Aman diabaikan bila storage belum siap
    }
  }

  Future<void> _openQuickCatatSheet() async {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      backgroundColor: isDark ? AppColors.darkSurface : Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
      ),
      builder: (sheetCtx) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 22),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  ref.read(appStringsProvider).tr('Catat Cepat', 'Quick Add'),
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.3,
                  ),
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: _QuickCatatTile(
                        title: ref
                            .read(appStringsProvider)
                            .tr('Pemasukan', 'Income'),
                        subtitle: ref
                            .read(appStringsProvider)
                            .tr('Catat uang masuk', 'Record income'),
                        iconWidget: const Icon(
                          Icons.south_west_rounded,
                          color: AppColors.income,
                          size: 22,
                        ),
                        color: AppColors.income,
                        bgColor: AppColors.bentoBg(context, AppColors.bentoSage),
                        onTap: () async {
                          Navigator.pop(sheetCtx);
                          await showModalBottomSheet<void>(
                            context: context,
                            isScrollControlled: true,
                            useSafeArea: true,
                            builder: (_) => const TransactionFormSheet(
                              initialType: 'income',
                            ),
                          );
                        },
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _QuickCatatTile(
                        title: ref
                            .read(appStringsProvider)
                            .tr('Pengeluaran', 'Expenses'),
                        subtitle: ref
                            .read(appStringsProvider)
                            .tr('Kebutuhan / Keinginan', 'Needs / Wants'),
                        iconWidget: const Icon(
                          Icons.north_east_rounded,
                          color: AppColors.expense,
                          size: 22,
                        ),
                        color: AppColors.expense,
                        bgColor: AppColors.bentoBg(context, AppColors.bentoBlush),
                        onTap: () async {
                          Navigator.pop(sheetCtx);
                          await showModalBottomSheet<void>(
                            context: context,
                            isScrollControlled: true,
                            useSafeArea: true,
                            builder: (_) => const TransactionFormSheet(
                              initialType: 'expense',
                            ),
                          );
                        },
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: _QuickCatatTile(
                        title: ref
                            .read(appStringsProvider)
                            .tr('Tabungan & Target', 'Savings & Goals'),
                        subtitle: ref
                            .read(appStringsProvider)
                            .tr('Setor / Tarik / Pindah', 'Deposit / Withdraw / Move'),
                        iconWidget: RoosterBankIcon(
                          color: AppColors.saving,
                          size: 22,
                        ),
                        color: AppColors.saving,
                        bgColor:
                            AppColors.bentoBg(context, AppColors.bentoLavender),
                        onTap: () {
                          Navigator.pop(sheetCtx);
                          Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) => const SavingScreen(),
                            ),
                          );
                        },
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _QuickCatatTile(
                        title: ref
                            .read(appStringsProvider)
                            .tr('Pindah Saldo', 'Transfer Balance'),
                        subtitle: ref
                            .read(appStringsProvider)
                            .tr('Antar dompet (bukan keluar)', 'Wallet-to-wallet'),
                        iconWidget: const Icon(
                          Icons.swap_horiz_rounded,
                          color: Color(0xFF0284C7),
                          size: 22,
                        ),
                        color: const Color(0xFF0284C7),
                        bgColor: AppColors.bentoBg(context, AppColors.bentoIce),
                        onTap: () async {
                          Navigator.pop(sheetCtx);
                          await showModalBottomSheet<void>(
                            context: context,
                            isScrollControlled: true,
                            useSafeArea: true,
                            builder: (_) => const WalletTransferSheet(),
                          );
                        },
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                _QuickCatatTile(
                  title: ref
                      .read(appStringsProvider)
                      .tr('Rekening Koran', 'Bank Statement'),
                  subtitle: ref
                      .read(appStringsProvider)
                      .tr('Unduh PDF / Excel', 'Download PDF / Excel'),
                  iconWidget: Icon(
                    Icons.receipt_long_rounded,
                    color: AppColors.primary,
                    size: 22,
                  ),
                  color: AppColors.primary,
                  bgColor: AppColors.bentoBg(context, AppColors.bentoIce),
                  onTap: () {
                    Navigator.pop(sheetCtx);
                    Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => const BankStatementScreen(),
                      ),
                    );
                  },
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  void _handleRootBackPressed() {
    if (_showSplash || !ref.read(onboardingCompletedProvider)) return;
    if (ref.read(appTourProvider).isVisible) return;

    if (ref.read(navBarRepositionModeProvider)) {
      final currentOffset = ref.read(navBarBottomOffsetProvider);
      ref.read(navBarBottomOffsetProvider.notifier).commitOffset(currentOffset);
      ref.read(navBarRepositionModeProvider.notifier).state = false;
      return;
    }

    final currentTab = ref.read(selectedNavIndexProvider);
    if (currentTab != 0) {
      // Dari Aktivitas (1), Anggaran (2), atau Profil (3) -> kembali dulu ke Beranda (0)
      _lastBackPressAt = null;
      ref.read(selectedNavIndexProvider.notifier).state = 0;
      return;
    }

    // Sudah di Beranda (0): ketuk 2x dalam 2 detik untuk keluar aplikasi
    final now = DateTime.now();
    if (_lastBackPressAt != null &&
        now.difference(_lastBackPressAt!) < const Duration(seconds: 2)) {
      _lastBackPressAt = null;
      SystemNavigator.pop();
      return;
    }

    _lastBackPressAt = now;
    final s = ref.read(appStringsProvider);
    final messenger = ScaffoldMessenger.maybeOf(context);
    messenger?.clearSnackBars();
    messenger?.showSnackBar(
      SnackBar(
        key: const Key('double_back_exit_snackbar'),
        duration: const Duration(seconds: 2),
        behavior: SnackBarBehavior.floating,
        margin: const EdgeInsets.fromLTRB(28, 0, 28, 12),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
        ),
        content: Text(
          s.tr(
            'Ketuk 2 kali untuk keluar aplikasi',
            'Press back again to exit app',
          ),
          textAlign: TextAlign.center,
          style: const TextStyle(
            fontWeight: FontWeight.w700,
            fontSize: 13,
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final onboardingDone = ref.watch(onboardingCompletedProvider);
    final selectedIndex =
        ref.watch(selectedNavIndexProvider).clamp(0, _screens.length - 1);
    _activatedTabs.add(selectedIndex);
    final isWide = ResponsiveLayout.isTabletOrLarger(context);
    final userProfile = ref.watch(userProfileProvider);
    final s = ref.watch(appStringsProvider);
    final brightness = Theme.of(context).brightness;
    final updateAsync = ref.watch(updateCheckProvider);
    final updateInfo = updateAsync.valueOrNull;
    final showBanner = updateInfo != null &&
        updateInfo.isUpdateAvailable &&
        !_dismissedUpdateBanner;
    final globalLoadingMsg = ref.watch(globalLoadingMessageProvider);
    final actionFeedback = ref.watch(actionFeedbackProvider);

    ref.listen<ActionFeedback?>(actionFeedbackProvider, (prev, next) {
      if (!_showSplash &&
          next != null &&
          next.id != prev?.id &&
          ref.read(globalLoadingMessageProvider) == null) {
        _syncPulseCtrl.forward(from: 0.0);
      }
    });

    ref.listen<int>(dataRevisionProvider, (prev, next) {
      if (next > (prev ?? 0)) {
        _syncHomeWidgets();
      }
      if (!_showSplash &&
          ref.read(globalLoadingMessageProvider) == null &&
          next > (prev ?? 0) &&
          !_syncPulseCtrl.isAnimating &&
          ref.read(actionFeedbackProvider) == null) {
        _syncPulseCtrl.forward(from: 0.0);
      }
    });

    ref.listen<bool>(hideBalancesProvider, (prev, next) {
      if (prev != next) _syncHomeWidgets();
    });

    ref.listen<AppLanguage>(appLanguageProvider, (prev, next) {
      if (prev != next) _syncHomeWidgets();
    });

    // Bila user mereset / menghapus data aplikasi, tampilkan ulang Welcome Splash & Onboarding
    ref.listen<bool>(onboardingCompletedProvider, (prev, next) {
      if (prev == true && !next && mounted) {
        ref.read(selectedNavIndexProvider.notifier).state = 0;
        setState(() => _showSplash = true);
      }
    });

    final isIosUi = AppPlatform.isIosUi(context);
    final localizedNavItems = [
      ModernNavItem(
        label: s.tr('Beranda', 'Home'),
        icon: isIosUi ? CupertinoIcons.house : Icons.home_outlined,
        activeIcon: isIosUi ? CupertinoIcons.house_fill : Icons.home_rounded,
      ),
      ModernNavItem(
        label: s.tr('Aktivitas', 'Activity'),
        icon: isIosUi ? CupertinoIcons.calendar : Icons.calendar_month_outlined,
        activeIcon:
            isIosUi ? CupertinoIcons.calendar : Icons.calendar_month_rounded,
      ),
      ModernNavItem(
        label: s.tr('Anggaran', 'Budget'),
        icon: isIosUi ? CupertinoIcons.chart_pie : Icons.pie_chart_outline_rounded,
        activeIcon:
            isIosUi ? CupertinoIcons.chart_pie_fill : Icons.pie_chart_rounded,
      ),
      ModernNavItem(
        label: s.tr('Profil', 'Profile'),
        icon: isIosUi ? CupertinoIcons.person : Icons.person_outline_rounded,
        activeIcon:
            isIosUi ? CupertinoIcons.person_fill : Icons.person_rounded,
        isUserAvatar: true,
      ),
    ];

    final bodyContent = DecoratedBox(
      decoration: BoxDecoration(
        gradient: AppColors.pageBackdropGradient(context),
      ),
      child: Column(
        children: [
          if (showBanner)
            Material(
              color: AppColors.primaryDeep,
              child: SafeArea(
                bottom: false,
                child: Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                  child: Row(
                    children: [
                      const Icon(Icons.system_update_rounded,
                          color: AppColors.gold, size: 20),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          s.tr(
                            'Pembaruan versi ${updateInfo.latestVersion} tersedia!',
                            'Version ${updateInfo.latestVersion} update available!',
                          ),
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w700,
                            fontSize: 13,
                          ),
                        ),
                      ),
                      TextButton(
                        style: TextButton.styleFrom(
                          foregroundColor: Colors.white,
                          backgroundColor: Colors.white.withValues(alpha: 0.18),
                        ),
                        onPressed: () => showUpdateDialog(context, updateInfo),
                        child: Text(s.tr('Perbarui', 'Update')),
                      ),
                      if (!updateInfo.forceUpdate)
                        IconButton(
                          icon: const Icon(Icons.close_rounded,
                              color: Colors.white, size: 18),
                          onPressed: () =>
                              setState(() => _dismissedUpdateBanner = true),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          Expanded(
            child: IndexedStack(
              key: ValueKey<Brightness>(brightness),
              index: selectedIndex,
              children: List<Widget>.generate(
                _screens.length,
                (i) => _activatedTabs.contains(i)
                    ? RepaintBoundary(child: _screens[i])
                    : const SizedBox.shrink(),
              ),
            ),
          ),
        ],
      ),
    );

    final Widget shell;
    if (isWide) {
      shell = Scaffold(
        body: Row(
          children: [
            NavigationRail(
              selectedIndex: selectedIndex,
              onDestinationSelected: (i) =>
                  ref.read(selectedNavIndexProvider.notifier).state = i,
              labelType: NavigationRailLabelType.all,
              leading: Padding(
                padding: const EdgeInsets.symmetric(vertical: 14),
                child: Column(
                  children: [
                    Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        gradient: AppColors.appBarGradient(context),
                        borderRadius: BorderRadius.circular(14),
                        boxShadow: [
                          BoxShadow(
                            color: AppColors.primary.withValues(alpha: 0.30),
                            blurRadius: 8,
                            offset: const Offset(0, 3),
                          ),
                        ],
                      ),
                      child: IconButton(
                        tooltip: 'Catat Cepat',
                        icon: const Icon(Icons.add_rounded,
                            color: Colors.white, size: 24),
                        onPressed: _openQuickCatatSheet,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Catat',
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w700,
                        color: AppColors.primary,
                      ),
                    ),
                  ],
                ),
              ),
              destinations: localizedNavItems
                  .map(
                    (d) => NavigationRailDestination(
                      icon: d.isUserAvatar
                          ? UserAvatarWidget(profile: userProfile, size: 24)
                          : Icon(d.icon),
                      selectedIcon: d.isUserAvatar
                          ? UserAvatarWidget(
                              profile: userProfile,
                              size: 24,
                              borderWidth: 1.8,
                              borderColor: AppColors.primary,
                            )
                          : Icon(d.activeIcon),
                      label: Text(d.label),
                    ),
                  )
                  .toList(),
            ),
            const VerticalDivider(width: 1),
            Expanded(child: bodyContent),
          ],
        ),
      );
    } else if (isIosUi) {
      // iOS Liquid Glass Floating Tab Bar + status bar adaptif (gelap di kanvas terang Apple)
      final overlayStyle = brightness == Brightness.dark
          ? SystemUiOverlayStyle.light
          : SystemUiOverlayStyle.dark;
      shell = AnnotatedRegion<SystemUiOverlayStyle>(
        value: overlayStyle,
        child: Scaffold(
          extendBody: true,
          body: bodyContent,
          bottomNavigationBar: IosLiquidGlassNavBar(
            items: localizedNavItems,
            selectedIndex: selectedIndex,
            userProfile: userProfile,
            onSelected: (i) =>
                ref.read(selectedNavIndexProvider.notifier).state = i,
          ),
        ),
      );
    } else {
      // Android: Floating Telegram-style capsule bottom navigation bar (0 BackdropFilter, 120Hz mulus)
      final navBarOffset = ref.watch(navBarBottomOffsetProvider);
      final isRepositionMode = ref.watch(navBarRepositionModeProvider);
      shell = AnnotatedRegion<SystemUiOverlayStyle>(
        value: SystemUiOverlayStyle.light,
        child: Scaffold(
          extendBody: true,
          body: bodyContent,
          bottomNavigationBar: ModernBottomNavBar(
            items: localizedNavItems,
            selectedIndex: selectedIndex,
            userProfile: userProfile,
            extraBottomOffset: navBarOffset,
            isRepositionMode: isRepositionMode,
            repositionHintLabel: s.tr('Tarik atas / bawah', 'Drag up / down'),
            resetLabel: s.tr('Reset', 'Reset'),
            doneLabel: s.tr('Simpan', 'Save'),
            onRepositionDragUpdate: (next) => ref
                .read(navBarBottomOffsetProvider.notifier)
                .setPreviewOffset(next),
            onRepositionDragEnd: (next) => ref
                .read(navBarBottomOffsetProvider.notifier)
                .commitOffset(next),
            onRepositionReset: () =>
                ref.read(navBarBottomOffsetProvider.notifier).resetDefault(),
            onRepositionDone: () {
              final cur = ref.read(navBarBottomOffsetProvider);
              ref.read(navBarBottomOffsetProvider.notifier).commitOffset(cur);
              ref.read(navBarRepositionModeProvider.notifier).state = false;
              showActionFeedback(
                ref,
                s.tr(
                  'Posisi menubar tersimpan (${cur.round()} dp)',
                  'Menu bar position saved (${cur.round()} dp)',
                ),
                type: ActionFeedbackType.success,
              );
            },
            onSelected: (i) =>
                ref.read(selectedNavIndexProvider.notifier).state = i,
          ),
        ),
      );
    }

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        _handleRootBackPressed();
      },
      child: Stack(
        children: [
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 340),
            switchInCurve: Curves.easeOutCubic,
            switchOutCurve: Curves.easeInCubic,
            child: onboardingDone
                ? KeyedSubtree(
                    key: const ValueKey<String>('main_navigation_shell_body'),
                    child: shell,
                  )
                : OnboardingScreen(
                    key: const ValueKey<String>('first_launch_onboarding'),
                    isActive: !_showSplash,
                    onCompleted: () {
                      unawaited(
                        ref
                            .read(appTourProvider.notifier)
                            .offerAfterOnboarding(),
                      );
                    },
                  ),
          ),
          if (onboardingDone)
            Positioned.fill(
              child: FimoActionPulseToast(
                controller: _syncPulseCtrl,
                message: actionFeedback?.message ??
                    s.tr('Data berhasil diperbarui', 'Data updated'),
                type: actionFeedback?.type ?? ActionFeedbackType.success,
              ),
            ),
          if (globalLoadingMsg != null)
            Positioned.fill(
              child: FimoLoadingOverlay(message: globalLoadingMsg),
            ),
          if (_showSplash)
            Positioned.fill(
              child: FimoSplashOverlay(
                onFinished: () {
                  if (mounted) setState(() => _showSplash = false);
                },
              ),
            ),
          if (_showPrivacyShield)
            Positioned.fill(
              key: const Key('fimo_recents_privacy_shield'),
              child: IgnorePointer(
                child: Semantics(
                  label: 'fimo privacy shield',
                  child: DecoratedBox(
                    decoration: const BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          Color(0xFF14AB80),
                          Color(0xFF3FC09A),
                          Color(0xFF76D9BA),
                        ],
                      ),
                    ),
                    child: Center(
                      child: Image.asset(
                        'assets/images/fimo_logotype.png',
                        width: (MediaQuery.sizeOf(context).width * 0.56)
                            .clamp(160.0, 300.0),
                        fit: BoxFit.contain,
                        filterQuality: FilterQuality.high,
                        isAntiAlias: true,
                        gaplessPlayback: true,
                      ),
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

class _QuickCatatTile extends StatelessWidget {
  const _QuickCatatTile({
    required this.title,
    required this.subtitle,
    required this.iconWidget,
    required this.color,
    required this.bgColor,
    required this.onTap,
  });

  final String title;
  final String subtitle;
  final Widget iconWidget;
  final Color color;
  final Color bgColor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: bgColor,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(13),
                ),
                child: Center(child: iconWidget),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 13.5,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11,
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Hilangkan efek rubber-stretch overscroll Android 12+ agar saat scroll mentok
/// di batas bawah/atas, layar berhenti kokoh tanpa melar/terangkat naik.
class _SolidEdgeScrollBehavior extends MaterialScrollBehavior {
  const _SolidEdgeScrollBehavior();

  @override
  Widget buildOverscrollIndicator(
    BuildContext context,
    Widget child,
    ScrollableDetails details,
  ) {
    return child;
  }

  @override
  ScrollPhysics getScrollPhysics(BuildContext context) {
    return const ClampingScrollPhysics();
  }
}
