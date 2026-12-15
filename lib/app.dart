import 'package:device_preview/device_preview.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/config/app_config.dart';
import 'core/responsive/responsive_layout.dart';
import 'core/theme/app_theme.dart';
import 'core/widgets/liquid_glass_nav_bar.dart';
import 'features/budget/budget_screen.dart';
import 'features/dashboard/dashboard_screen.dart';
import 'features/saving/saving_screen.dart';
import 'features/settings/settings_screen.dart';
import 'features/statement/bank_statement_screen.dart';
import 'features/transactions/transaction_form_sheet.dart';
import 'features/transactions/transactions_screen.dart';
import 'providers/app_providers.dart';
import 'services/device_tracker_service.dart';

class SimpleFinancialPlannerApp extends ConsumerWidget {
  const SimpleFinancialPlannerApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final themeMode = ref.watch(themeModeProvider);
    return MaterialApp(
      title: AppConfig.appName,
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      themeMode: themeMode,
      locale: kIsWeb
          ? (DevicePreview.locale(context) ?? const Locale('id', 'ID'))
          : const Locale('id', 'ID'),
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
        Widget wrapped = MediaQuery(
          data: mq.copyWith(textScaler: clampedScaler),
          child: child ?? const SizedBox.shrink(),
        );
        if (kIsWeb) {
          return DevicePreview.appBuilder(context, wrapped);
        }
        return wrapped;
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
      home: const MainNavigationShell(),
    );
  }
}

class MainNavigationShell extends ConsumerStatefulWidget {
  const MainNavigationShell({super.key});

  @override
  ConsumerState<MainNavigationShell> createState() =>
      _MainNavigationShellState();
}

class _MainNavigationShellState extends ConsumerState<MainNavigationShell> {
  bool _dismissedUpdateBanner = false;
  final Set<int> _activatedTabs = {0};

  static const _screens = [
    DashboardScreen(),
    TransactionsScreen(),
    SavingScreen(),
    BudgetScreen(),
    SettingsScreen(),
  ];

  static const _navItems = [
    LiquidGlassNavItem(
      label: 'Beranda',
      icon: Icons.home_outlined,
      activeIcon: Icons.home_rounded,
    ),
    LiquidGlassNavItem(
      label: 'Aktivitas',
      icon: Icons.calendar_month_outlined,
      activeIcon: Icons.calendar_month_rounded,
    ),
    LiquidGlassNavItem(
      label: 'Saving',
      icon: Icons.savings_outlined,
      activeIcon: Icons.savings_rounded,
    ),
    LiquidGlassNavItem(
      label: 'Budget',
      icon: Icons.pie_chart_outline_rounded,
      activeIcon: Icons.pie_chart_rounded,
    ),
    LiquidGlassNavItem(
      label: 'Pengaturan',
      icon: Icons.settings_outlined,
      activeIcon: Icons.settings_rounded,
    ),
  ];

  @override
  void initState() {
    super.initState();
    // Sync metadata device anonim ke Supabase secara senyap HANYA saat online & dikonfigurasi
    DeviceTrackerService.syncDeviceIfOnline();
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
                const Text(
                  'Catat Cepat',
                  style: TextStyle(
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
                        title: 'Pemasukan',
                        subtitle: 'Catat uang masuk',
                        icon: Icons.south_west_rounded,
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
                        title: 'Pengeluaran',
                        subtitle: 'Needs / Wants',
                        icon: Icons.north_east_rounded,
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
                        title: 'Saving & Target',
                        subtitle: 'Setor / WD / Pindah',
                        icon: Icons.savings_rounded,
                        color: AppColors.saving,
                        bgColor:
                            AppColors.bentoBg(context, AppColors.bentoLavender),
                        onTap: () {
                          Navigator.pop(sheetCtx);
                          ref.read(selectedNavIndexProvider.notifier).state = 2;
                        },
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _QuickCatatTile(
                        title: 'Rekening Koran',
                        subtitle: 'Unduh PDF / Excel',
                        icon: Icons.receipt_long_rounded,
                        color: AppColors.primary,
                        bgColor: AppColors.bentoBg(context, AppColors.bentoIce),
                        onTap: () {
                          Navigator.pop(sheetCtx);
                          Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) => const BankStatementScreen(),
                            ),
                          );
                        },
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final selectedIndex = ref.watch(selectedNavIndexProvider);
    _activatedTabs.add(selectedIndex);
    final isWide = ResponsiveLayout.isTabletOrLarger(context);
    final lowEndMode = ref.watch(effectiveLowEndModeProvider) ||
        MediaQuery.disableAnimationsOf(context);
    final updateAsync = ref.watch(updateCheckProvider);
    final updateInfo = updateAsync.valueOrNull;
    final showBanner = updateInfo != null &&
        updateInfo.isUpdateAvailable &&
        !_dismissedUpdateBanner;

    final bodyContent = Column(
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
                        'Update versi ${updateInfo.latestVersion} tersedia!',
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
                      child: const Text('Update'),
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
    );

    if (isWide) {
      return Scaffold(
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
                            color: AppColors.primary.withValues(alpha: 0.35),
                            blurRadius: 10,
                            offset: const Offset(0, 4),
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
                    const Text(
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
              destinations: _navItems
                  .map(
                    (d) => NavigationRailDestination(
                      icon: Icon(d.icon),
                      selectedIcon: Icon(d.activeIcon),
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
    }

    // extendBody: true agar konten halaman mengalir di balik kapsul Liquid Glass
    return Scaffold(
      extendBody: true,
      body: bodyContent,
      bottomNavigationBar: LiquidGlassNavBar(
        items: _navItems,
        selectedIndex: selectedIndex,
        lowEndMode: lowEndMode,
        onSelected: (i) =>
            ref.read(selectedNavIndexProvider.notifier).state = i,
      ),
    );
  }
}

class _QuickCatatTile extends StatelessWidget {
  const _QuickCatatTile({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.color,
    required this.bgColor,
    required this.onTap,
  });

  final String title;
  final String subtitle;
  final IconData icon;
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
                child: Icon(icon, color: color, size: 22),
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
