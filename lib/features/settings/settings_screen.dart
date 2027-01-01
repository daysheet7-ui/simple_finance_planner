import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform, kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/config/app_config.dart';
import '../../core/config/app_plan.dart';
import '../../core/l10n/app_strings.dart';
import '../../core/performance/device_performance.dart';
import '../../core/platform/ios_ui.dart';
import '../../core/responsive/responsive_layout.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../core/utils/icon_catalog.dart';
import '../../core/widgets/daysheet_copyright_footer.dart';
import '../../core/widgets/fimo_app_tour.dart';
import '../../core/widgets/fimo_dropdown_field.dart';
import '../../core/widgets/fimo_logo_loader.dart';
import '../../core/widgets/keyboard_inset_padding.dart';
import '../../core/widgets/payment_bank_card.dart';
import '../../core/widgets/pro_upgrade_sheet.dart';
import '../../core/widgets/saved_file_sheet.dart';
import '../../core/widgets/sliding_pill_control.dart';
import '../../core/widgets/unsaved_changes_guard.dart';
import '../../core/widgets/user_avatar_widget.dart';
import '../../data/database/app_database.dart';
import '../../data/models/finance_models.dart';
import '../../providers/ads_providers.dart';
import '../../providers/app_providers.dart';
import '../../providers/custom_card_designs_provider.dart';
import '../../services/backup_service.dart';
import '../../services/device_tracker_service.dart';
import '../../services/export_service.dart';
import '../../services/privacy_shield_guard.dart';
import '../../services/reset_undo_service.dart';
import '../../services/update_service.dart';
import '../ads/promo_banner_carousel.dart';
import '../statement/bank_statement_screen.dart';

class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  final ScrollController _scrollCtrl = ScrollController();
  late DateTime _exportStart;
  late DateTime _exportEnd;
  bool _busyExport = false;
  bool _busyBackup = false;
  bool _checkingUpdate = false;
  String _pkgVersion = '1.1.0';
  int _pkgBuildNumber = 5030;
  String _installId = '-';

  @override
  void dispose() {
    _scrollCtrl.dispose();
    super.dispose();
  }

  String _formattedVersionLabel(AppStrings s) => AppConfig.formatFullVersion(
        _pkgVersion,
        _pkgBuildNumber,
        isEn: s.isEn,
      );

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _exportStart = DateTime(now.year, now.month, 1);
    _exportEnd = DateTime(now.year, now.month + 1, 0);
    _loadAppMeta();
  }

  Future<void> _loadAppMeta() async {
    final pkg = await PackageInfo.fromPlatform();
    final id = await DeviceTrackerService.getOrCreateInstallId();
    if (!mounted) return;
    setState(() {
      _pkgVersion = pkg.version;
      _pkgBuildNumber = int.tryParse(pkg.buildNumber) ?? 5030;
      _installId = id;
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final themeMode = ref.watch(themeModeProvider);
    final themePalette = ref.watch(appThemePaletteProvider);
    final appLang = ref.watch(appLanguageProvider);
    final s = ref.watch(appStringsProvider);
    FimoTourActions.openManageWallets = () {
      if (!mounted) return;
      ref
          .read(appTourProvider.notifier)
          .notifyAction(FimoTourEvents.openedManageWallets);
      Navigator.push(
        context,
        MaterialPageRoute<void>(
          builder: (_) => const _PaymentMethodsManagerPage(),
        ),
      );
    };
    final performanceMode = ref.watch(performanceModeProvider);
    final effectiveLowEnd = ref.watch(effectiveLowEndModeProvider);
    final userProfile = ref.watch(userProfileProvider);
    final isPro = ref.watch(isProPlanProvider);
    final adsFeed = ref.watch(promoAdsProvider).valueOrNull;
    final hasPromoBanners =
        adsFeed != null && adsFeed.isOnline && adsFeed.bannerItems.isNotEmpty;
    final isDark = theme.brightness == Brightness.dark;
    final screenW = MediaQuery.sizeOf(context).width;
    final splitHeight = screenW < 360 ? 248.0 : 260.0;
    final itemTitleStyle = TextStyle(
      fontSize: 14,
      fontWeight: FontWeight.w700,
      height: 1.25,
      color: theme.colorScheme.onSurface,
    );
    final itemSubtitleStyle = TextStyle(
      fontSize: 12,
      fontWeight: FontWeight.w400,
      height: 1.3,
      color: theme.colorScheme.onSurfaceVariant,
    );

    final hPad = ResponsiveLayout.horizontalPadding(context);
    Widget sectionWrap(Widget child) => RepaintBoundary(
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: hPad),
            child: ResponsiveSliverItem(maxWidth: 1000, child: child),
          ),
        );

    final isIos = AppPlatform.isIosUi(context);

    final settingsSections = <Widget Function(BuildContext)>[
      // 0: Kartu Profil + Upgrade ke Pro
      (ctx) => sectionWrap(
            Container(
              key: const Key('settings_plan_card'),
              padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
              decoration: BoxDecoration(
                gradient: isPro ? AppColors.proHeaderGradient(context) : null,
                color: isPro
                    ? null
                    : (isDark ? AppColors.darkSurface : Colors.white),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: isPro
                      ? const Color(0xFFF59E0B).withValues(alpha: 0.65)
                      : (isDark ? AppColors.darkBorder : AppColors.lightBorder),
                ),
                boxShadow: AppColors.floatingCardShadow(context),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  InkWell(
                    borderRadius: BorderRadius.circular(14),
                    onTap: () => showEditProfileSheet(context, ref),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        Stack(
                          clipBehavior: Clip.none,
                          children: [
                            UserAvatarWidget(
                              key: const Key('profile_avatar_edit_btn'),
                              profile: userProfile,
                              size: ResponsiveLayout.isSmallPhone(context)
                                  ? 50
                                  : 56,
                              borderWidth: 2,
                              borderColor: isPro
                                  ? Colors.white.withValues(alpha: 0.85)
                                  : theme.colorScheme.primary
                                      .withValues(alpha: 0.35),
                            ),
                            Positioned(
                              right: -2,
                              bottom: -2,
                              child: Container(
                                width: 22,
                                height: 22,
                                decoration: BoxDecoration(
                                  color: isPro
                                      ? const Color(0xFFF59E0B)
                                      : theme.colorScheme.primary,
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                    color: isPro
                                        ? Colors.white
                                        : (isDark
                                            ? AppColors.darkSurface
                                            : Colors.white),
                                    width: 2,
                                  ),
                                ),
                                child: const Icon(
                                  Icons.edit_rounded,
                                  size: 11.5,
                                  color: Colors.white,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Flexible(
                                    child: Text(
                                      userProfile.displayName,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        color: isPro
                                            ? Colors.white
                                            : theme.colorScheme.onSurface,
                                        fontSize: ResponsiveLayout.isSmallPhone(
                                                context)
                                            ? 15.5
                                            : 17,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                  Container(
                                    key: const Key('profile_plan_status_badge'),
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 7,
                                      vertical: 2,
                                    ),
                                    decoration: BoxDecoration(
                                      color: isPro
                                          ? const Color(0xFFF59E0B)
                                          : theme.colorScheme.primary
                                              .withValues(alpha: 0.14),
                                      borderRadius: BorderRadius.circular(999),
                                      border: Border.all(
                                        color: isPro
                                            ? const Color(0xFFFDE68A)
                                            : theme.colorScheme.primary
                                                .withValues(alpha: 0.35),
                                        width: 0.9,
                                      ),
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        if (isPro) ...[
                                          const Icon(
                                            Icons.workspace_premium_rounded,
                                            size: 11,
                                            color: Colors.white,
                                          ),
                                          const SizedBox(width: 3),
                                        ],
                                        Text(
                                          isPro ? 'PRO' : 'FREE',
                                          style: TextStyle(
                                            color: isPro
                                                ? Colors.white
                                                : theme.colorScheme.primary,
                                            fontSize: 9.5,
                                            fontWeight: FontWeight.w900,
                                            letterSpacing: 0.5,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 3),
                              Text(
                                '${AppConfig.appName} • ${_formattedVersionLabel(s)}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: isPro
                                      ? Colors.white70
                                      : theme.colorScheme.onSurfaceVariant,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  if (!isPro)
                    FilledButton.icon(
                      key: const Key('settings_upgrade_pro_btn'),
                      style: FilledButton.styleFrom(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 11,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      onPressed: () => showProUpgradeSheet(context, ref),
                      icon: const Icon(
                        Icons.workspace_premium_rounded,
                        size: 17,
                      ),
                      label: Text(
                        s.tr('Upgrade ke Pro', 'Upgrade to Pro'),
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    )
                  else
                    OutlinedButton.icon(
                      key: const Key('settings_upgrade_pro_btn'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: Colors.white,
                        side: BorderSide(
                          color: Colors.white.withValues(alpha: 0.55),
                        ),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 10,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      onPressed: () => showProUpgradeSheet(context, ref),
                      icon: const Icon(
                        Icons.verified_rounded,
                        size: 16,
                      ),
                      label: Text(
                        s.tr('Lihat Detail Paket Pro', 'View Pro Plan Details'),
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
          // Bagian Atas: Saat online & ada promo aktif -> tata letak 2 kolom ala Shopee:
          // KIRI = Banner Iklan Portrait (auto-slide mulus menyambung tanpa pembatas),
          // KANAN = Kartu Data Utama (Kelola Dompet & Kelola Kategori) setinggi banner.
          // Saat offline / tidak ada promo -> Data Utama tampil penuh seperti biasa.
      (ctx) => Padding(
            padding: const EdgeInsets.only(top: 12),
            child: sectionWrap(
            hasPromoBanners
                ? Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        flex: 45,
                        child: PromoBannerCarousel(
                          portraitMode: true,
                          height: splitHeight,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        flex: 55,
                        child: SizedBox(
                          height: splitHeight,
                          child: Container(
                            decoration: BoxDecoration(
                              color: isDark
                                  ? AppColors.darkSurface
                                  : Colors.white,
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(
                                color: isDark
                                    ? AppColors.darkBorder
                                    : AppColors.lightBorder,
                              ),
                              boxShadow: AppColors.floatingCardShadow(context),
                            ),
                            clipBehavior: Clip.antiAlias,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                    vertical: 8,
                                  ),
                                  decoration: BoxDecoration(
                                    color: isDark
                                        ? AppColors.darkSurfaceElevated
                                        : AppColors.skySoftCard,
                                    border: Border(
                                      bottom: BorderSide(
                                        color: isDark
                                            ? AppColors.darkBorder
                                            : AppColors.lightBorder,
                                        width: 0.8,
                                      ),
                                    ),
                                  ),
                                  child: Row(
                                    children: [
                                      Icon(
                                        Icons.dashboard_customize_rounded,
                                        size: 14,
                                        color: isDark
                                            ? AppColors.primaryLight
                                            : AppColors.primary,
                                      ),
                                      const SizedBox(width: 6),
                                      Expanded(
                                        child: Text(
                                          s.tr('Data Utama', 'Master Data'),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            fontSize: 13.5,
                                            fontWeight: FontWeight.w800,
                                            color: isDark
                                                ? AppColors.primaryLight
                                                : AppColors.primaryDeep,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                Expanded(
                                  child: InkWell(
                                    key: FimoTourKeys.manageWalletsTile,
                                    onTap: () {
                                      ref
                                          .read(appTourProvider.notifier)
                                          .notifyAction(
                                            FimoTourEvents.openedManageWallets,
                                          );
                                      Navigator.push(
                                        context,
                                        MaterialPageRoute<void>(
                                          builder: (_) =>
                                              const _PaymentMethodsManagerPage(),
                                        ),
                                      );
                                    },
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 10,
                                        vertical: 8,
                                      ),
                                      child: Row(
                                        children: [
                                          _SettingsIconBadge(
                                            icon: Icons
                                                .account_balance_wallet_rounded,
                                            color: AppColors.primary,
                                            size: 34,
                                            iconSize: 18,
                                          ),
                                          const SizedBox(width: 9),
                                          Expanded(
                                            child: Column(
                                              mainAxisAlignment:
                                                  MainAxisAlignment.center,
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              children: [
                                                Text(
                                                  s.tr(
                                                    'Kelola Dompet Keuangan',
                                                    'Manage Wallets',
                                                  ),
                                                  maxLines: 2,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: itemTitleStyle,
                                                ),
                                                const SizedBox(height: 2),
                                                Text(
                                                  s.tr(
                                                    'Atur kartu & saldo awal',
                                                    'Cards & opening balance',
                                                  ),
                                                  maxLines: 2,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: itemSubtitleStyle,
                                                ),
                                              ],
                                            ),
                                          ),
                                          Icon(
                                            Icons.chevron_right_rounded,
                                            size: 18,
                                            color: theme
                                                .colorScheme.onSurfaceVariant,
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                                Divider(
                                  height: 1,
                                  thickness: 0.8,
                                  color: isDark
                                      ? AppColors.darkBorder
                                      : AppColors.lightBorder,
                                ),
                                Expanded(
                                  child: InkWell(
                                    onTap: () => Navigator.push(
                                      context,
                                      MaterialPageRoute<void>(
                                        builder: (_) =>
                                            const _CategoriesManagerPage(),
                                      ),
                                    ),
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 10,
                                        vertical: 8,
                                      ),
                                      child: Row(
                                        children: [
                                          _SettingsIconBadge(
                                            icon: Icons.category_rounded,
                                            color: AppColors.saving,
                                            size: 34,
                                            iconSize: 18,
                                          ),
                                          const SizedBox(width: 9),
                                          Expanded(
                                            child: Column(
                                              mainAxisAlignment:
                                                  MainAxisAlignment.center,
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              children: [
                                                Text(
                                                  s.tr(
                                                    'Kelola Kategori',
                                                    'Manage Categories',
                                                  ),
                                                  maxLines: 2,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: itemTitleStyle,
                                                ),
                                                const SizedBox(height: 2),
                                                Text(
                                                  s.tr(
                                                    'Atur sub kategori pemasukan',
                                                    'Income sub-categories',
                                                  ),
                                                  maxLines: 2,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: itemSubtitleStyle,
                                                ),
                                              ],
                                            ),
                                          ),
                                          Icon(
                                            Icons.chevron_right_rounded,
                                            size: 18,
                                            color: theme
                                                .colorScheme.onSurfaceVariant,
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _SectionHeader(
                        title: s.tr('Data Utama', 'Master Data'),
                        onDarkBackdrop: true,
                      ),
                      Card(
                        child: Column(
                          children: [
                            ListTile(
                              key: FimoTourKeys.manageWalletsTile,
                              leading: _SettingsIconBadge(
                                icon: Icons.account_balance_wallet_rounded,
                                color: AppColors.primary,
                              ),
                              title: Text(
                                s.tr('Kelola Dompet Keuangan', 'Manage Wallets'),
                                style: itemTitleStyle,
                              ),
                              subtitle: Text(
                                s.tr(
                                  'Atur kartu atau rekening aktif serta input saldo awal',
                                  'Configure active cards or accounts and opening balances',
                                ),
                                style: itemSubtitleStyle,
                              ),
                              trailing: const Icon(Icons.chevron_right_rounded),
                              onTap: () {
                                ref
                                    .read(appTourProvider.notifier)
                                    .notifyAction(
                                      FimoTourEvents.openedManageWallets,
                                    );
                                Navigator.push(
                                  context,
                                  MaterialPageRoute<void>(
                                    builder: (_) =>
                                        const _PaymentMethodsManagerPage(),
                                  ),
                                );
                              },
                            ),
                            const Divider(),
                            ListTile(
                              leading: _SettingsIconBadge(
                                icon: Icons.category_rounded,
                                color: AppColors.saving,
                              ),
                              title: Text(
                                s.tr('Kelola Kategori', 'Manage Categories'),
                                style: itemTitleStyle,
                              ),
                              subtitle: Text(
                                s.tr(
                                  'Atur sub kategori pemasukan',
                                  'Configure income sub-categories',
                                ),
                                style: itemSubtitleStyle,
                              ),
                              trailing: const Icon(Icons.chevron_right_rounded),
                              onTap: () => Navigator.push(
                                context,
                                MaterialPageRoute<void>(
                                  builder: (_) =>
                                      const _CategoriesManagerPage(),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
            ),
          ),
      (ctx) => Padding(
            padding: const EdgeInsets.only(top: 18),
            child: sectionWrap(
              Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _SectionHeader(
                    title: s.tr(
                      'Rekening Koran',
                      'Bank Statements',
                    ),
                  ),
                Card(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      ListTile(
                        leading: _SettingsIconBadge(
                          icon: Icons.receipt_long_rounded,
                          color: AppColors.cyan,
                        ),
                        title: Text(
                          s.tr(
                            'Laporan Rekening Koran',
                            'Bank Statement Report',
                          ),
                          style: itemTitleStyle,
                        ),
                        subtitle: Text(
                          s.tr(
                            'Unduh Laporan Bank/ATM dalam bentuk PDF/Excel',
                            'Download Bank/ATM Statement in PDF/Excel format',
                          ),
                          style: itemSubtitleStyle,
                        ),
                        trailing: const Icon(Icons.chevron_right_rounded),
                        onTap: () => Navigator.push(
                          context,
                          MaterialPageRoute<void>(
                            builder: (_) => const BankStatementScreen(),
                          ),
                        ),
                      ),
                      const Divider(),
                      Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            OutlinedButton.icon(
                              onPressed: () async {
                                final picked = await showDateRangePicker(
                                  context: context,
                                  firstDate: DateTime(2000),
                                  lastDate: DateTime(2100),
                                  initialDateRange: DateTimeRange(
                                    start: _exportStart,
                                    end: _exportEnd,
                                  ),
                                  locale: s.locale,
                                );
                                if (picked != null) {
                                  setState(() {
                                    _exportStart = picked.start;
                                    _exportEnd = picked.end;
                                  });
                                }
                              },
                              icon: const Icon(Icons.date_range_rounded),
                              label: Text(
                                s.tr(
                                  'Rentang Rekening Koran: ${Formatters.dateShort(_exportStart)} - ${Formatters.dateShort(_exportEnd)}',
                                  'Statement Range: ${Formatters.dateShort(_exportStart)} - ${Formatters.dateShort(_exportEnd)}',
                                ),
                              ),
                            ),
                            const SizedBox(height: 12),
                            Row(
                              children: [
                                Expanded(
                                  child: FilledButton.icon(
                                    key: const Key('settings_export_excel_btn'),
                                    style: FilledButton.styleFrom(
                                      minimumSize: const Size(0, 46),
                                      fixedSize: const Size.fromHeight(46),
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 10,
                                      ),
                                    ),
                                    onPressed:
                                        _busyExport ? null : _exportExcel,
                                    icon: const Icon(
                                      Icons.table_view_rounded,
                                      size: 18,
                                    ),
                                    label: FittedBox(
                                      fit: BoxFit.scaleDown,
                                      child: Text(
                                        s.tr('Ekspor Excel', 'Export Excel'),
                                        maxLines: 1,
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: FilledButton.tonalIcon(
                                    key: const Key('settings_export_pdf_btn'),
                                    style: FilledButton.styleFrom(
                                      minimumSize: const Size(0, 46),
                                      fixedSize: const Size.fromHeight(46),
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 10,
                                      ),
                                    ),
                                    onPressed: _busyExport ? null : _exportPdf,
                                    icon: const Icon(
                                      Icons.picture_as_pdf_rounded,
                                      size: 18,
                                    ),
                                    label: FittedBox(
                                      fit: BoxFit.scaleDown,
                                      child: Text(
                                        s.tr('Ekspor PDF', 'Export PDF'),
                                        maxLines: 1,
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            if (_busyExport) ...[
                              const SizedBox(height: 10),
                              const LinearProgressIndicator(),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            ),
          ),
      (ctx) => Padding(
            padding: const EdgeInsets.only(top: 18),
            child: sectionWrap(
              Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _SectionHeader(
                    title: s.tr(
                      'Cadangkan & Pulihkan Data SQLite',
                      'Backup & Restore SQLite Database',
                    ),
                  ),
                Card(
                  child: Column(
                    children: [
                      ListTile(
                        leading: _SettingsIconBadge(
                          icon: Icons.backup_rounded,
                          color: AppColors.brandMid,
                        ),
                        title: Text(
                          s.tr(
                            'Cadangkan Data (.sqlite)',
                            'Backup Database (.sqlite)',
                          ),
                          style: itemTitleStyle,
                        ),
                        subtitle: Text(
                          s.tr(
                            'Simpan langsung ke folder Download/fimo by daysheet (bisa dibagikan juga)',
                            'Save directly to Download/fimo by daysheet folder (shareable too)',
                          ),
                          style: itemSubtitleStyle,
                        ),
                        trailing: _busyBackup
                            ? const SizedBox(
                                width: 20,
                                height: 20,
                                child:
                                    CircularProgressIndicator(strokeWidth: 2),
                              )
                            : const Icon(Icons.download_for_offline_rounded),
                        onTap: _busyBackup ? null : _backupDb,
                      ),
                      const Divider(),
                      ListTile(
                        leading: _SettingsIconBadge(
                          icon: Icons.restore_rounded,
                          color: AppColors.warning,
                        ),
                        title: Text(
                          s.tr('Pulihkan Data', 'Restore Database'),
                          style: itemTitleStyle,
                        ),
                        subtitle: Text(
                          s.tr(
                            'Gabungkan atau timpa data dari berkas .sqlite',
                            'Merge or replace records from a .sqlite file',
                          ),
                          style: itemSubtitleStyle,
                        ),
                        trailing: const Icon(Icons.upload_file_rounded),
                        onTap: _busyBackup ? null : _restoreDb,
                      ),
                      const Divider(),
                      ListTile(
                        key: const Key('settings_reset_all_data_btn'),
                        leading: _SettingsIconBadge(
                          icon: Icons.delete_sweep_rounded,
                          color: AppColors.expense,
                        ),
                        title: Text(
                          s.tr(
                            'Hapus Data Aplikasi (Reset Awal)',
                            'Clear App Data (Factory Reset)',
                          ),
                          style: itemTitleStyle,
                        ),
                        subtitle: Text(
                          s.tr(
                            'Hapus semua data & mulai ulang dari layar Welcome tanpa perlu uninstall APK',
                            'Erase all data & restart from Welcome screen without uninstalling the app',
                          ),
                          style: itemSubtitleStyle,
                        ),
                        trailing: const Icon(
                          Icons.restart_alt_rounded,
                          color: AppColors.expense,
                        ),
                        onTap: _busyBackup ? null : _resetAllAppData,
                      ),
                      Consumer(
                        builder: (undoCtx, undoRef, _) {
                          final undoMeta = undoRef.watch(resetUndoMetaProvider);
                          if (undoMeta == null) return const SizedBox.shrink();
                          final daysLeft =
                              undoMeta.remainingDaysAt(DateTime.now());
                          return Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Divider(),
                              ListTile(
                                key: const Key('settings_undo_reset_btn'),
                                leading: _SettingsIconBadge(
                                  icon: Icons.undo_rounded,
                                  color: AppColors.primary,
                                ),
                                title: Text(
                                  s.tr(
                                    'Pulihkan Data Sebelum Reset (Undo)',
                                    'Undo Last Factory Reset',
                                  ),
                                  style: itemTitleStyle.copyWith(
                                    color: AppColors.primary,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                subtitle: Text(
                                  s.tr(
                                    '${undoMeta.walletCount} dompet • ${undoMeta.transactionCount} transaksi • Berlaku $daysLeft hari lagi',
                                    '${undoMeta.walletCount} wallets • ${undoMeta.transactionCount} transactions • $daysLeft day(s) left',
                                  ),
                                  style: itemSubtitleStyle,
                                ),
                                trailing: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    IconButton(
                                      key: const Key(
                                          'settings_discard_undo_btn'),
                                      tooltip: s.tr(
                                        'Hapus cadangan Undo permanen',
                                        'Discard Undo backup permanently',
                                      ),
                                      visualDensity: VisualDensity.compact,
                                      icon: Icon(
                                        Icons.delete_outline_rounded,
                                        size: 19,
                                        color: Theme.of(undoCtx)
                                            .colorScheme
                                            .onSurfaceVariant,
                                      ),
                                      onPressed: _busyBackup
                                          ? null
                                          : () => _discardResetUndo(undoCtx),
                                    ),
                                    Icon(
                                      Icons.restore_rounded,
                                      color: AppColors.primary,
                                    ),
                                  ],
                                ),
                                onTap: _busyBackup
                                    ? null
                                    : () => _undoLastReset(undoMeta),
                              ),
                            ],
                          );
                        },
                      ),
                    ],
                  ),
                ),
              ],
            ),
            ),
          ),
      (ctx) => Padding(
            padding: const EdgeInsets.only(top: 18),
            child: sectionWrap(
              Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _SectionHeader(
                    title: s.tr('Tampilan & Aplikasi', 'Appearance & App'),
                  ),
                Card(
                  child: Column(
                    children: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              s.tr('Bahasa Aplikasi', 'App Language'),
                              style: itemTitleStyle,
                            ),
                            const SizedBox(height: 8),
                            SlidingPillControl<AppLanguage>(
                              selectedValue: appLang,
                              options: const [
                                SlidingPillOption(
                                  value: AppLanguage.id,
                                  label: 'Indonesia (ID)',
                                ),
                                SlidingPillOption(
                                  value: AppLanguage.en,
                                  label: 'English (EN)',
                                ),
                              ],
                              onChanged: (lang) {
                                ref
                                    .read(appLanguageProvider.notifier)
                                    .setLanguage(lang);
                              },
                            ),
                            const SizedBox(height: 14),
                            Text(
                              s.tr('Tema Aplikasi', 'App Theme'),
                              style: itemTitleStyle,
                            ),
                            const SizedBox(height: 8),
                            FimoDropdownField<AppThemePalette>(
                              key: const Key('settings_theme_palette_dropdown'),
                              value: themePalette,
                              decoration: InputDecoration(
                                isDense: true,
                                contentPadding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                  vertical: 12,
                                ),
                                prefixIcon: Icon(
                                  Icons.palette_rounded,
                                  size: 19,
                                  color: isDark
                                      ? AppColors.primaryLight
                                      : AppColors.primary,
                                ),
                              ),
                              items: const [
                                DropdownMenuItem<AppThemePalette>(
                                  value: AppThemePalette.oceanMint,
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      _ThemeSwatchDot(
                                        colors: [
                                          Color(0xFF34D399),
                                          Color(0xFF0EA5E9),
                                        ],
                                      ),
                                      SizedBox(width: 9),
                                      Text('Ocean Mint'),
                                    ],
                                  ),
                                ),
                                DropdownMenuItem<AppThemePalette>(
                                  value: AppThemePalette.neonWave,
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      _ThemeSwatchDot(
                                        colors: [
                                          Color(0xFF3B82F6),
                                          Color(0xFF8B5CF6),
                                        ],
                                      ),
                                      SizedBox(width: 9),
                                      Text('Neon Wave'),
                                    ],
                                  ),
                                ),
                              ],
                              onChanged: (palette) {
                                if (palette == null) return;
                                ref
                                    .read(appThemePaletteProvider.notifier)
                                    .setPalette(palette);
                              },
                            ),
                            const SizedBox(height: 14),
                            Text(
                              s.tr('Mode Tema', 'Theme Mode'),
                              style: itemTitleStyle,
                            ),
                            const SizedBox(height: 8),
                            SlidingPillControl<ThemeMode>(
                              key: const Key('settings_theme_mode_control'),
                              selectedValue: themeMode == ThemeMode.dark
                                  ? ThemeMode.dark
                                  : ThemeMode.light,
                              options: [
                                SlidingPillOption(
                                  value: ThemeMode.light,
                                  label: s.tr('Terang', 'Light'),
                                  icon: Icons.light_mode_rounded,
                                ),
                                SlidingPillOption(
                                  value: ThemeMode.dark,
                                  label: s.tr('Gelap', 'Dark'),
                                  icon: Icons.dark_mode_rounded,
                                ),
                              ],
                              onChanged: (mode) {
                                ref
                                    .read(themeModeProvider.notifier)
                                    .setThemeMode(mode);
                              },
                            ),
                            const SizedBox(height: 14),
                            Text(
                              s.tr(
                                'Mode Performa & Render Adaptif',
                                'Performance & Adaptive Render',
                              ),
                              style: itemTitleStyle,
                            ),
                            const SizedBox(height: 4),
                            Text(
                              performanceMode == AppPerformanceMode.auto
                                  ? s.tr(
                                      'Otomatis aktif (${effectiveLowEnd ? 'Mode Ringan terdeteksi' : 'Mode 120Hz Halus aktif'})',
                                      'Auto active (${effectiveLowEnd ? 'Lite Mode detected' : '120Hz Smooth Mode active'})',
                                    )
                                  : (performanceMode == AppPerformanceMode.low
                                      ? s.tr(
                                          'Mode Hemat: bayangan minimal agar sangat ringan di HP RAM kecil',
                                          'Eco Mode: minimal shadows for smooth performance on low-RAM phones',
                                        )
                                      : s.tr(
                                          'Mode Tinggi: animasi pegas 120Hz & visual penuh',
                                          'High Mode: 120Hz spring animations & full visuals',
                                        )),
                              style: itemSubtitleStyle,
                            ),
                            const SizedBox(height: 8),
                            SlidingPillControl<AppPerformanceMode>(
                              selectedValue: performanceMode,
                              options: [
                                SlidingPillOption(
                                  value: AppPerformanceMode.auto,
                                  label: s.tr('Otomatis', 'Auto'),
                                ),
                                SlidingPillOption(
                                  value: AppPerformanceMode.low,
                                  label: s.tr('Hemat', 'Eco'),
                                ),
                                SlidingPillOption(
                                  value: AppPerformanceMode.high,
                                  label: s.tr('Tinggi', 'High'),
                                ),
                              ],
                              onChanged: (mode) {
                                ref
                                    .read(performanceModeProvider.notifier)
                                    .setMode(mode);
                              },
                            ),
                            const SizedBox(height: 14),
                            // Consumer kecil agar geser slider/posisi menubar HANYA me-rebuild
                            // bagian kontrol posisi ini (0 rebuild seluruh halaman Pengaturan!)
                            Consumer(
                              builder: (navCtx, navRef, _) {
                                final navBarOffset =
                                    navRef.watch(navBarBottomOffsetProvider);
                                final isRepositioningNavBar =
                                    navRef.watch(navBarRepositionModeProvider);
                                return Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Expanded(
                                          child: Text(
                                            s.tr(
                                              'Posisi Menubar Bawah',
                                              'Bottom Menu Bar Position',
                                            ),
                                            style: itemTitleStyle,
                                          ),
                                        ),
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 8,
                                            vertical: 3,
                                          ),
                                          decoration: BoxDecoration(
                                            color: AppColors.primary.withValues(
                                              alpha: isDark ? 0.22 : 0.10,
                                            ),
                                            borderRadius:
                                                BorderRadius.circular(10),
                                          ),
                                          child: Text(
                                            '${navBarOffset.round()} dp',
                                            key: const Key(
                                              'settings_navbar_offset_badge',
                                            ),
                                            style: TextStyle(
                                              fontSize: 11.5,
                                              fontWeight: FontWeight.w800,
                                              color: isDark
                                                  ? AppColors.primaryLight
                                                  : AppColors.primary,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      s.tr(
                                        'Tarik menubar bebas dari mentok bawah (0 dp) hingga tinggi sesuai layar HP Anda. Posisi terkunci otomatis agar aman bagi gestur layar penuh.',
                                        'Drag the menu bar freely from the bottom edge (0 dp) upward to fit your screen. It locks automatically to stay safe with full-screen gestures.',
                                      ),
                                      style: itemSubtitleStyle,
                                    ),
                                    const SizedBox(height: 6),
                                    SliderTheme(
                                      data: SliderTheme.of(navCtx).copyWith(
                                        trackHeight: 4,
                                        thumbShape: const RoundSliderThumbShape(
                                          enabledThumbRadius: 8,
                                        ),
                                        overlayShape:
                                            const RoundSliderOverlayShape(
                                          overlayRadius: 16,
                                        ),
                                      ),
                                      child: Slider(
                                        key: const Key(
                                          'settings_navbar_offset_slider',
                                        ),
                                        value: navBarOffset.clamp(
                                          NavBarBottomOffsetNotifier.minOffset,
                                          NavBarBottomOffsetNotifier.maxOffset,
                                        ),
                                        min:
                                            NavBarBottomOffsetNotifier.minOffset,
                                        max:
                                            NavBarBottomOffsetNotifier.maxOffset,
                                        activeColor: isDark
                                            ? AppColors.primaryLight
                                            : AppColors.primary,
                                        onChanged: (v) => navRef
                                            .read(navBarBottomOffsetProvider
                                                .notifier)
                                            .setPreviewOffset(v),
                                        onChangeEnd: (v) => navRef
                                            .read(navBarBottomOffsetProvider
                                                .notifier)
                                            .commitOffset(v),
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    Row(
                                      children: [
                                        Expanded(
                                          child: OutlinedButton.icon(
                                            key: const Key(
                                              'settings_navbar_reposition_btn',
                                            ),
                                            style: OutlinedButton.styleFrom(
                                              foregroundColor:
                                                  isRepositioningNavBar
                                                      ? Colors.white
                                                      : (isDark
                                                          ? AppColors
                                                              .primaryLight
                                                          : AppColors.primary),
                                              backgroundColor:
                                                  isRepositioningNavBar
                                                      ? AppColors.primary
                                                      : null,
                                              side: BorderSide(
                                                color: isDark
                                                    ? AppColors.primaryLight
                                                        .withValues(alpha: 0.55)
                                                    : AppColors.primary
                                                        .withValues(
                                                            alpha: 0.45),
                                              ),
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                horizontal: 12,
                                                vertical: 10,
                                              ),
                                              shape: RoundedRectangleBorder(
                                                borderRadius:
                                                    BorderRadius.circular(12),
                                              ),
                                            ),
                                            icon: Icon(
                                              isRepositioningNavBar
                                                  ? Icons.check_rounded
                                                  : Icons.swap_vert_rounded,
                                              size: 18,
                                            ),
                                            label: Text(
                                              isRepositioningNavBar
                                                  ? s.tr(
                                                      'Kunci Posisi',
                                                      'Lock Position',
                                                    )
                                                  : s.tr(
                                                      'Geser Atas-Bawah',
                                                      'Drag Up / Down',
                                                    ),
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: const TextStyle(
                                                fontSize: 12.5,
                                                fontWeight: FontWeight.w700,
                                              ),
                                            ),
                                            onPressed: () {
                                              if (isRepositioningNavBar) {
                                                navRef
                                                    .read(
                                                      navBarBottomOffsetProvider
                                                          .notifier,
                                                    )
                                                    .commitOffset(navBarOffset);
                                                navRef
                                                    .read(
                                                      navBarRepositionModeProvider
                                                          .notifier,
                                                    )
                                                    .state = false;
                                              } else {
                                                navRef
                                                    .read(
                                                      navBarRepositionModeProvider
                                                          .notifier,
                                                    )
                                                    .state = true;
                                              }
                                            },
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        TextButton(
                                          key: const Key(
                                              'settings_navbar_reset_btn'),
                                          style: TextButton.styleFrom(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 12,
                                              vertical: 10,
                                            ),
                                            shape: RoundedRectangleBorder(
                                              borderRadius:
                                                  BorderRadius.circular(12),
                                            ),
                                          ),
                                          onPressed: () => navRef
                                              .read(
                                                navBarBottomOffsetProvider
                                                    .notifier,
                                              )
                                              .resetDefault(),
                                          child: Text(
                                            s.tr('Reset', 'Reset'),
                                            style: TextStyle(
                                              fontSize: 12.5,
                                              fontWeight: FontWeight.w700,
                                              color: itemSubtitleStyle.color,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ],
                                );
                              },
                            ),
                          ],
                        ),
                      ),
                      const Divider(),
                      ListTile(
                        leading: Icon(Icons.system_update_rounded,
                            color: AppColors.primary),
                        title: Text(
                          s.tr('Cek Pembaruan Versi', 'Check App Update'),
                          style: itemTitleStyle,
                        ),
                        subtitle: Text(
                          s.tr(
                            'Versi saat ini: ${_formattedVersionLabel(s)} • Membutuhkan internet',
                            'Current version: ${_formattedVersionLabel(s)} • Internet required',
                          ),
                          style: itemSubtitleStyle,
                        ),
                        trailing: _checkingUpdate
                            ? const SizedBox(
                                width: 20,
                                height: 20,
                                child:
                                    CircularProgressIndicator(strokeWidth: 2),
                              )
                            : const Icon(Icons.refresh_rounded),
                        onTap: _checkingUpdate ? null : _checkUpdateManually,
                      ),
                      const Divider(),
                      ListTile(
                        key: const Key('settings_start_tour_tile'),
                        leading: Icon(
                          Icons.explore_rounded,
                          color: isDark
                              ? AppColors.primaryLight
                              : AppColors.primary,
                        ),
                        title: Text(
                          s.tr(
                            'Tour & Panduan Aplikasi',
                            'App Tour & Guide',
                          ),
                          style: itemTitleStyle,
                        ),
                        subtitle: Text(
                          s.tr(
                            'Lihat panduan interaktif fitur fimo langkah demi langkah',
                            'View interactive step-by-step guide of fimo features',
                          ),
                          style: itemSubtitleStyle,
                        ),
                        trailing: const Icon(
                          Icons.play_arrow_rounded,
                          size: 20,
                        ),
                        onTap: () {
                          if (_scrollCtrl.hasClients) {
                            _scrollCtrl.jumpTo(0);
                          }
                          ref.read(appTourProvider.notifier).startTour();
                        },
                      ),
                      const Divider(),
                      ListTile(
                        key: const Key('settings_whatsapp_group_tile'),
                        leading: Icon(
                          Icons.groups_rounded,
                          color: AppColors.primary,
                        ),
                        title: Text(
                          s.tr(
                            'Gabung Grup Komunitas',
                            'Join Community Group',
                          ),
                          style: itemTitleStyle,
                        ),
                        subtitle: Text(
                          s.tr(
                            'Diskusi, saran fitur & info update terbaru di WhatsApp',
                            'Discussions, feature requests & latest updates on WhatsApp',
                          ),
                          style: itemSubtitleStyle,
                        ),
                        trailing: const Icon(
                          Icons.open_in_new_rounded,
                          size: 18,
                        ),
                        onTap: _openCommunityGroup,
                      ),
                      const Divider(),
                      ListTile(
                        leading: Icon(
                          Icons.shield_outlined,
                          color: isDark
                              ? AppColors.primaryLight
                              : AppColors.primary,
                        ),
                        title: Text(
                          s.tr(
                            'Privasi & Penyimpanan Lokal',
                            'Privacy & Local Storage',
                          ),
                          style: itemTitleStyle,
                        ),
                        subtitle: Text(
                          '${isIos ? s.tr(
                              'Seluruh data tersimpan aman secara lokal di perangkat iOS Anda.',
                              'All data is stored safely locally on your iOS device.',
                            ) : s.tr(
                              'Seluruh data tersimpan aman di APK file Android Anda.',
                              'All data is stored safely in your Android app file.',
                            )}\nInstall ID: $_installId',
                          style: itemSubtitleStyle,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            ),
          ),
      (ctx) => Padding(
            padding: const EdgeInsets.only(top: 22),
            child: sectionWrap(
              const DaysheetCopyrightFooter(showSubtitle: true),
            ),
          ),
    ];

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: Column(
        children: [
          // Judul halaman Pengaturan FIXED di atas (seragam Android & iOS)
          SafeArea(
            bottom: false,
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1000),
                child: SizedBox(
                  width: double.infinity,
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(hPad, 12, hPad, 10),
                    child: Text(
                      s.tr('Pengaturan', 'Settings'),
                      textAlign: TextAlign.left,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 22,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.4,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
          Expanded(
            child: ListView.builder(
              controller: _scrollCtrl,
              key: const PageStorageKey<String>('settings_list_scroll'),
              physics: AppPlatform.scrollPhysics(context),
              cacheExtent: 650,
              padding: EdgeInsets.only(
                top: 4,
                bottom: ResponsiveLayout.isTabletOrLarger(context)
                    ? 32
                    : MediaQuery.paddingOf(context).bottom + 14,
              ),
              itemCount: settingsSections.length,
              itemBuilder: (itemCtx, idx) => settingsSections[idx](itemCtx),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _openCommunityGroup() async {
    final s = ref.read(appStringsProvider);
    final uri = Uri.parse(
      'https://chat.whatsapp.com/I13e8CczIdE1hHWrjjcVnY',
    );
    final launched = await launchUrl(
      uri,
      mode: LaunchMode.externalApplication,
    );
    if (!launched && mounted) {
      showActionFeedback(
        ref,
        s.tr(
          'Tidak dapat membuka tautan grup WhatsApp',
          'Could not open WhatsApp group link',
        ),
        type: ActionFeedbackType.error,
      );
    }
  }

  Future<void> _exportExcel() async {
    final s = ref.read(appStringsProvider);
    setState(() => _busyExport = true);
    try {
      final service = ExportService(ref.read(financeRepositoryProvider));
      final saved = await runWithGlobalLoading(
        ref,
        () => service.saveExcelToAppFolder(
          startDate: _exportStart,
          endDate: _exportEnd,
          isEn: s.isEn,
        ),
        message: s.tr('Menyimpan file Excel...', 'Saving Excel file...'),
      );
      if (!mounted) return;
      showActionFeedback(
        ref,
        s.tr(
          'Excel Rekening Koran tersimpan di Download/fimo by daysheet',
          'Bank Statement Excel saved to Download/fimo by daysheet',
        ),
      );
      await showSavedFileResultSheet(
        context,
        ref,
        savedFile: saved,
        title: s.tr('Excel Rekening Koran Tersimpan', 'Statement Excel Saved'),
        shareSubject: s.tr(
          'Rekening Koran (${Formatters.dateShort(_exportStart, isEn: false)} - ${Formatters.dateShort(_exportEnd, isEn: false)})',
          'Bank Statement (${Formatters.dateShort(_exportStart, isEn: true)} - ${Formatters.dateShort(_exportEnd, isEn: true)})',
        ),
        icon: Icons.table_view_rounded,
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              s.tr('Gagal export Excel: $e', 'Failed to export Excel: $e'),
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _busyExport = false);
    }
  }

  Future<void> _exportPdf() async {
    final s = ref.read(appStringsProvider);
    setState(() => _busyExport = true);
    try {
      final service = ExportService(ref.read(financeRepositoryProvider));
      final saved = await runWithGlobalLoading(
        ref,
        () => service.savePdfToAppFolder(
          startDate: _exportStart,
          endDate: _exportEnd,
          isEn: s.isEn,
        ),
        message: s.tr(
          'Menyimpan PDF Rekening Koran...',
          'Saving Bank Statement PDF...',
        ),
      );
      if (!mounted) return;
      showActionFeedback(
        ref,
        s.tr(
          'PDF Rekening Koran tersimpan di Download/fimo by daysheet',
          'Bank Statement PDF saved to Download/fimo by daysheet',
        ),
      );
      await showSavedFileResultSheet(
        context,
        ref,
        savedFile: saved,
        title: s.tr('PDF Rekening Koran Tersimpan', 'Statement PDF Saved'),
        shareSubject: s.tr(
          'Rekening Koran (${Formatters.dateShort(_exportStart, isEn: false)} - ${Formatters.dateShort(_exportEnd, isEn: false)})',
          'Bank Statement (${Formatters.dateShort(_exportStart, isEn: true)} - ${Formatters.dateShort(_exportEnd, isEn: true)})',
        ),
        icon: Icons.picture_as_pdf_rounded,
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              s.tr('Gagal export PDF: $e', 'Failed to export PDF: $e'),
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _busyExport = false);
    }
  }

  Future<void> _backupDb() async {
    final s = ref.read(appStringsProvider);
    setState(() => _busyBackup = true);
    try {
      final saved = await runWithGlobalLoading(
        ref,
        () => BackupService.backupDatabase(ref.read(databaseProvider)),
        message: s.tr('Menyimpan cadangan data...', 'Saving data backup...'),
      );
      if (!mounted) return;
      showActionFeedback(
        ref,
        s.tr(
          'Cadangan data tersimpan di Download/fimo by daysheet/Backup',
          'Backup saved to Download/fimo by daysheet/Backup',
        ),
      );
      await showSavedFileResultSheet(
        context,
        ref,
        savedFile: saved,
        title: s.tr('Cadangan Data Tersimpan', 'Data Backup Saved'),
        shareSubject: 'Backup Database fimo by daysheet',
        icon: Icons.backup_rounded,
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              s.tr('Gagal backup database: $e', 'Failed to backup database: $e'),
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _busyBackup = false);
    }
  }

  Future<void> _restoreDb() async {
    final s = ref.read(appStringsProvider);
    final selectedMode = await showDialog<RestoreDatabaseMode>(
      context: context,
      builder: (ctx) {
        final theme = Theme.of(ctx);
        final isDark = theme.brightness == Brightness.dark;
        return AlertDialog(
          title: Text(
            s.tr('Pilih Mode Pulihkan Data', 'Choose Restore Mode'),
            style: const TextStyle(fontWeight: FontWeight.w800),
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                s.tr(
                  'Tentukan bagaimana data dari file .sqlite yang kamu pilih akan diterapkan:',
                  'Choose how records from the selected .sqlite file should be applied:',
                ),
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                  height: 1.4,
                ),
              ),
              const SizedBox(height: 14),
              InkWell(
                key: const Key('restore_mode_merge_btn'),
                borderRadius: BorderRadius.circular(14),
                onTap: () => Navigator.pop(ctx, RestoreDatabaseMode.merge),
                child: Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppColors.primary.withValues(
                      alpha: isDark ? 0.16 : 0.08,
                    ),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: AppColors.primary.withValues(alpha: 0.45),
                      width: 1.2,
                    ),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(
                        Icons.merge_type_rounded,
                        color: isDark
                            ? AppColors.primaryLight
                            : AppColors.primaryDeep,
                        size: 22,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              s.tr(
                                'Gabungkan Data (Tambahkan)',
                                'Merge Data (Append)',
                              ),
                              style: TextStyle(
                                fontWeight: FontWeight.w800,
                                fontSize: 13.5,
                                color: isDark
                                    ? AppColors.primaryLight
                                    : AppColors.primaryDeep,
                              ),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              s.tr(
                                'Data lamamu tetap aman tersimpan. Dompet, transaksi, tabungan, pindah saldo & anggaran dari file .sqlite akan ditambahkan.',
                                'Your existing data stays intact. Wallets, transactions, savings, transfers & budgets from the .sqlite file will be appended.',
                              ),
                              style: theme.textTheme.bodySmall?.copyWith(
                                fontSize: 11.8,
                                height: 1.35,
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 10),
              InkWell(
                key: const Key('restore_mode_replace_btn'),
                borderRadius: BorderRadius.circular(14),
                onTap: () => Navigator.pop(ctx, RestoreDatabaseMode.replace),
                child: Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppColors.expense.withValues(
                      alpha: isDark ? 0.12 : 0.05,
                    ),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: AppColors.expense.withValues(alpha: 0.35),
                    ),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Icon(
                        Icons.swap_horiz_rounded,
                        color: AppColors.expense,
                        size: 22,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              s.tr(
                                'Timpa Semua Data (Ganti Total)',
                                'Replace All Data',
                              ),
                              style: const TextStyle(
                                fontWeight: FontWeight.w800,
                                fontSize: 13.5,
                                color: AppColors.expense,
                              ),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              s.tr(
                                'Menghapus & mengganti seluruh data saat ini dengan isi file backup .sqlite yang dipilih.',
                                'Replaces all current data with the selected .sqlite backup file.',
                              ),
                              style: theme.textTheme.bodySmall?.copyWith(
                                fontSize: 11.8,
                                height: 1.35,
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text(s.tr('Batal', 'Cancel')),
            ),
          ],
        );
      },
    );
    if (selectedMode == null) return;

    setState(() => _busyBackup = true);
    try {
      final result = await runWithGlobalLoading(
        ref,
        () => BackupService.restoreDatabase(ref, mode: selectedMode),
        message: selectedMode == RestoreDatabaseMode.merge
            ? s.tr('Menggabungkan data .sqlite...', 'Merging .sqlite data...')
            : s.tr('Memulihkan database...', 'Restoring database...'),
      );
      if (result.restored && mounted) {
        final msg = result.mode == RestoreDatabaseMode.merge
            ? s.tr(
                'Berhasil menggabungkan +${result.addedTransactions} transaksi, +${result.addedSavingEntries} tabungan & +${result.addedWalletTransfers} pindah saldo (data lama tetap aman)!',
                'Merged +${result.addedTransactions} transactions, +${result.addedSavingEntries} savings & +${result.addedWalletTransfers} transfers (existing data preserved)!',
              )
            : s.tr(
                'Database berhasil dipulihkan! Seluruh data telah diperbarui.',
                'Database restored successfully! All data has been updated.',
              );
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(msg)),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              s.tr('Gagal memulihkan data: $e', 'Failed to restore: $e'),
            ),
            backgroundColor: AppColors.expense,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _busyBackup = false);
    }
  }

  Future<void> _undoLastReset(ResetUndoMeta meta) async {
    setState(() => _busyBackup = true);
    try {
      await showResetUndoRestoreDialog(context, ref, meta: meta);
    } finally {
      if (mounted) setState(() => _busyBackup = false);
    }
  }

  Future<void> _discardResetUndo(BuildContext ctx) async {
    final s = ref.read(appStringsProvider);
    final ok = await showDialog<bool>(
      context: ctx,
      builder: (dialogCtx) => AlertDialog(
        title: Text(
          s.tr('Hapus Cadangan Undo Permanen?', 'Discard Undo Backup?'),
        ),
        content: Text(
          s.tr(
            'Snapshot data sebelum reset akan dihapus permanen dari perangkat ini dan tidak bisa dipulihkan lagi lewat tombol Undo.',
            'The pre-reset snapshot will be permanently deleted from this device and can no longer be restored via Undo.',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogCtx, false),
            child: Text(s.tr('Batal', 'Cancel')),
          ),
          FilledButton(
            key: const Key('confirm_discard_undo_btn'),
            style: FilledButton.styleFrom(backgroundColor: AppColors.expense),
            onPressed: () => Navigator.pop(dialogCtx, true),
            child: Text(s.tr('Hapus Permanen', 'Delete Permanently')),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    await ResetUndoService.discardSnapshot();
    ref.read(resetUndoMetaProvider.notifier).clearState();
    showActionFeedback(
      ref,
      s.tr(
        'Cadangan Undo telah dihapus permanen',
        'Undo backup permanently removed',
      ),
      type: ActionFeedbackType.deleted,
    );
  }

  Future<void> _resetAllAppData() async {
    final s = ref.read(appStringsProvider);
    var permanentDelete = false;
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: Text(
            s.tr('Hapus Semua Data Aplikasi?', 'Clear All App Data?'),
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                s.tr(
                  'Seluruh transaksi, dompet, tabungan, anggaran, dan profil akan dihapus lalu aplikasi dimulai ulang dari layar Welcome & Onboarding (tanpa perlu uninstall).',
                  'All transactions, wallets, savings, budgets, and profile settings will be erased and the app will restart from the Welcome & Onboarding screen (no uninstall needed).',
                ),
              ),
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: permanentDelete
                      ? AppColors.expense.withValues(alpha: 0.08)
                      : AppColors.primary.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: permanentDelete
                        ? AppColors.expense.withValues(alpha: 0.28)
                        : AppColors.primary.withValues(alpha: 0.24),
                  ),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      permanentDelete
                          ? Icons.warning_amber_rounded
                          : Icons.shield_outlined,
                      size: 17,
                      color: permanentDelete
                          ? AppColors.expense
                          : AppColors.primary,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        permanentDelete
                            ? s.tr(
                                'Mode Hapus Permanen aktif: data tidak dapat di-Undo setelah dihapus.',
                                'Permanent delete enabled: data cannot be undone after clearing.',
                              )
                            : s.tr(
                                'Cadangan Undo otomatis disimpan lokal 7 hari jika Anda berubah pikiran.',
                                'An automatic local Undo backup is kept for 7 days in case you change your mind.',
                              ),
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: permanentDelete
                              ? AppColors.expense
                              : AppColors.primary,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 6),
              CheckboxListTile(
                key: const Key('reset_permanent_checkbox'),
                value: permanentDelete,
                onChanged: (v) =>
                    setDialogState(() => permanentDelete = v == true),
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                dense: true,
                title: Text(
                  s.tr(
                    'Hapus permanen (tanpa opsi Undo)',
                    'Delete permanently (no Undo backup)',
                  ),
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(s.tr('Batal', 'Cancel')),
            ),
            FilledButton(
              key: const Key('confirm_reset_all_data_btn'),
              style: FilledButton.styleFrom(backgroundColor: AppColors.expense),
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(s.tr('Hapus & Mulai Ulang', 'Clear & Restart')),
            ),
          ],
        ),
      ),
    );
    if (confirm != true || !mounted) return;

    setState(() => _busyBackup = true);
    try {
      final db = ref.read(databaseProvider);
      final prefs = await SharedPreferences.getInstance();

      // Tangkap snapshot Undo otomatis sebelum menghapus data (kecuali user pilih Hapus Permanen)
      PreservedResetUndoHandle? preservedUndo;
      if (!permanentDelete) {
        preservedUndo = await ResetUndoService.captureBeforeReset(
          db: db,
          prefs: prefs,
        );
      }

      await db.resetAllDataToFresh();
      await prefs.clear();

      if (preservedUndo != null) {
        await ResetUndoService.preserveAfterPrefsClear(prefs, preservedUndo);
        ref.read(resetUndoMetaProvider.notifier).setMeta(preservedUndo.meta);
      } else {
        await ResetUndoService.discardSnapshot();
        ref.read(resetUndoMetaProvider.notifier).clearState();
      }

      await ref.read(userProfileProvider.notifier).updateProfile(
            displayName: 'fimo by daysheet',
            clearAvatar: true,
          );
      await ref.read(pinnedHomeAccountIdsProvider.notifier).setPinnedIds(null);
      await ref.read(walletOrderIdsProvider.notifier).reset();
      await ref.read(defaultWalletIdProvider.notifier).reset();
      await ref.read(appPlanProvider.notifier).setPlanTier(AppPlanTier.free);
      ref.invalidate(proLicenseRecordProvider);
      // Kembalikan tema, mode, bahasa, dan tab aktif ke default awal (Ocean Mint Terang)
      await ref
          .read(appThemePaletteProvider.notifier)
          .setPalette(AppThemePalette.oceanMint);
      await ref.read(themeModeProvider.notifier).setThemeMode(ThemeMode.light);
      await ref.read(appLanguageProvider.notifier).setLanguage(AppLanguage.id);
      ref.read(selectedNavIndexProvider.notifier).state = 0;
      ref.read(hideBalancesProvider.notifier).state = false;
      ref.read(dashboardFilterProvider.notifier).state =
          DashboardFilter.initial();
      notifyDataChanged(ref, silent: true);

      // Kembalikan ke Welcome Splash + Onboarding & tawarkan Tour lagi saat selesai!
      await ref.read(appTourProvider.notifier).resetForFreshStart();
      await ref.read(onboardingCompletedProvider.notifier).resetForFreshStart();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              s.tr('Gagal menghapus data: $e', 'Failed to clear data: $e'),
            ),
            backgroundColor: AppColors.expense,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _busyBackup = false);
    }
  }

  Future<void> _checkUpdateManually() async {
    if (!AppConfig.isUpdateCheckerConfigured) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'URL version.json belum dikonfigurasi di AppConfig.updateManifestUrl.',
          ),
        ),
      );
      return;
    }

    setState(() => _checkingUpdate = true);
    try {
      final info = await runWithGlobalLoading(
        ref,
        () => UpdateService.checkForUpdate(throwOnError: true),
        message: 'Memeriksa pembaruan...',
      );
      if (!mounted) return;
      if (info == null || !info.isUpdateAvailable) {
        final s = ref.read(appStringsProvider);
        showActionFeedback(
          ref,
          s.tr(
            'Aplikasi sudah versi terbaru (${_formattedVersionLabel(s)})',
            'App is up to date (${_formattedVersionLabel(s)})',
          ),
          type: ActionFeedbackType.info,
        );
      } else {
        await showUpdateDialog(context, info);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('$e')),
        );
      }
    } finally {
      if (mounted) setState(() => _checkingUpdate = false);
    }
  }
}

Future<void> showUpdateDialog(BuildContext context, AppUpdateInfo info) {
  return showDialog<void>(
    context: context,
    barrierDismissible: !info.forceUpdate,
    builder: (_) => _InAppUpdateDialog(info: info),
  );
}

class _InAppUpdateDialog extends ConsumerStatefulWidget {
  const _InAppUpdateDialog({required this.info});

  final AppUpdateInfo info;

  @override
  ConsumerState<_InAppUpdateDialog> createState() => _InAppUpdateDialogState();
}

class _InAppUpdateDialogState extends ConsumerState<_InAppUpdateDialog> {
  bool _downloading = false;
  bool _cancelled = false;
  bool _needsPermission = false;
  int _receivedBytes = 0;
  int _totalBytes = -1;
  String? _downloadedApkPath;
  String? _errorMessage;

  String _formatMb(int bytes) => (bytes / (1024 * 1024)).toStringAsFixed(1);

  Future<void> _startInAppUpdate() async {
    if (!UpdateService.canDownloadAndInstallInApp) {
      await UpdateService.openDownloadUrl(widget.info.downloadUrl);
      if (mounted && !widget.info.forceUpdate) {
        Navigator.pop(context);
      }
      return;
    }

    setState(() {
      _downloading = true;
      _cancelled = false;
      _needsPermission = false;
      _receivedBytes = 0;
      _totalBytes = -1;
      _errorMessage = null;
    });

    try {
      final path = await UpdateService.downloadUpdateApk(
        url: widget.info.downloadUrl,
        onProgress: (received, total) {
          if (!mounted) return;
          setState(() {
            _receivedBytes = received;
            _totalBytes = total;
          });
        },
        isCancelled: () => _cancelled || !mounted,
      );

      if (!mounted) return;
      setState(() {
        _downloading = false;
        _downloadedApkPath = path;
      });
      await _launchInstaller(path);
    } catch (e) {
      if (!mounted) return;
      if (UpdateService.isCancelled(e)) {
        setState(() {
          _downloading = false;
          _receivedBytes = 0;
          _totalBytes = -1;
        });
        return;
      }
      setState(() {
        _downloading = false;
        _errorMessage = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  Future<void> _launchInstaller(String apkPath) async {
    try {
      final status = await UpdateService.installDownloadedApk(apkPath);
      if (!mounted) return;
      if (status == ApkInstallLaunchStatus.needsPermission) {
        setState(() {
          _needsPermission = true;
          _errorMessage = null;
        });
      } else {
        setState(() {
          _needsPermission = false;
          _errorMessage = null;
        });
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _errorMessage = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  @override
  void dispose() {
    _cancelled = true;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final info = widget.info;
    final s = ref.watch(appStringsProvider);
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final canInApp = UpdateService.canDownloadAndInstallInApp;
    final hasKnownTotal = _totalBytes > 0;
    final progress = hasKnownTotal
        ? (_receivedBytes / _totalBytes).clamp(0.0, 1.0)
        : null;
    final percentText =
        progress != null ? '${(progress * 100).round()}%' : '...';

    return PopScope(
      canPop: !info.forceUpdate && !_downloading,
      child: AlertDialog(
        title: Row(
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: AppColors.primary.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(11),
              ),
              child: Icon(
                Icons.system_update_rounded,
                color: AppColors.primary,
                size: 20,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                s.tr(
                  'Update Tersedia (v${info.latestVersion})',
                  'Update Available (v${info.latestVersion})',
                ),
                style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ],
        ),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                s.tr(
                  'Terpasang: ${info.formattedCurrentLabel(isEn: false)}  →  ${info.formattedLatestSubLabel(isEn: false)}',
                  'Installed: ${info.formattedCurrentLabel(isEn: true)}  →  ${info.formattedLatestSubLabel(isEn: true)}',
                ),
                style: theme.textTheme.bodySmall?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: isDark
                      ? AppColors.darkSurfaceElevated
                      : AppColors.skySoftCard,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color:
                        isDark ? AppColors.darkBorder : AppColors.lightBorder,
                  ),
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.verified_user_rounded,
                      size: 16,
                      color:
                          isDark ? AppColors.primaryLight : AppColors.primary,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        s.tr(
                          'Data Anda tetap aman (timpa langsung tanpa uninstall).',
                          'Your data stays safe (direct update without uninstalling).',
                        ),
                        style: const TextStyle(
                          fontSize: 11.8,
                          fontWeight: FontWeight.w600,
                          height: 1.3,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              if (info.changelog.isNotEmpty && !_downloading) ...[
                const SizedBox(height: 12),
                Text(
                  s.tr('Perubahan baru:', "What's new:"),
                  style: const TextStyle(
                      fontWeight: FontWeight.w700, fontSize: 13),
                ),
                const SizedBox(height: 5),
                ...info.changelog.map(
                  (c) => Padding(
                    padding: const EdgeInsets.only(bottom: 3),
                    child: Text(
                      '• $c',
                      style: const TextStyle(fontSize: 12.2, height: 1.35),
                    ),
                  ),
                ),
              ],
              if (_downloading) ...[
                const SizedBox(height: 16),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      s.tr('Mengunduh pembaruan...', 'Downloading update...'),
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      percentText,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                        color:
                            isDark ? AppColors.primaryLight : AppColors.primary,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                ClipRRect(
                  borderRadius: BorderRadius.circular(6),
                  child: LinearProgressIndicator(
                    value: progress,
                    minHeight: 8,
                    backgroundColor: isDark
                        ? AppColors.darkSurfaceElevated
                        : AppColors.skyTint,
                  ),
                ),
                const SizedBox(height: 6),
                Center(
                  child: Text(
                    hasKnownTotal
                        ? '${_formatMb(_receivedBytes)} MB / ${_formatMb(_totalBytes)} MB'
                        : s.tr(
                            '${_formatMb(_receivedBytes)} MB terunduh...',
                            '${_formatMb(_receivedBytes)} MB downloaded...',
                          ),
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
              ],
              if (_needsPermission && !_downloading) ...[
                const SizedBox(height: 14),
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: AppColors.warning.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: AppColors.warning.withValues(alpha: 0.35),
                    ),
                  ),
                  child: Text(
                    s.tr(
                      'File update sudah selesai diunduh! Aktifkan izin "Izinkan dari sumber ini" agar fimo by daysheet dapat memasang pembaruan langsung, lalu tekan "Install Sekarang".',
                      'Update downloaded! Enable "Allow from this source" so fimo by daysheet can install directly, then tap "Install Now".',
                    ),
                    style: const TextStyle(fontSize: 12, height: 1.35),
                  ),
                ),
              ],
              if (_downloadedApkPath != null &&
                  !_downloading &&
                  !_needsPermission &&
                  _errorMessage == null) ...[
                const SizedBox(height: 14),
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: AppColors.income.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.check_circle_rounded,
                        size: 18,
                        color: AppColors.income,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          s.tr(
                            'Unduhan selesai! Jika jendela instalasi belum muncul, tekan "Install Sekarang".',
                            'Download complete! If the installer did not open, tap "Install Now".',
                          ),
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              if (_errorMessage != null && !_downloading) ...[
                const SizedBox(height: 14),
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: AppColors.expense.withValues(alpha: 0.11),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    _errorMessage!,
                    style: const TextStyle(
                      color: AppColors.expense,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
        actions: [
          if (_downloading)
            TextButton(
              onPressed: () {
                setState(() => _cancelled = true);
              },
              child: Text(s.tr('Batal Unduh', 'Cancel')),
            )
          else ...[
            if (!info.forceUpdate)
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: Text(s.tr('Nanti', 'Later')),
              ),
            if (_errorMessage != null)
              TextButton(
                onPressed: () =>
                    UpdateService.openDownloadUrl(info.downloadUrl),
                child: Text(s.tr('Via Browser', 'Open Browser')),
              ),
            if (_needsPermission)
              OutlinedButton.icon(
                onPressed: () => UpdateService.openInstallPermissionSettings(),
                icon: const Icon(Icons.settings_rounded, size: 16),
                label: Text(s.tr('Buka Izin', 'Open Permission')),
              ),
            if (_downloadedApkPath != null)
              FilledButton.icon(
                onPressed: () => _launchInstaller(_downloadedApkPath!),
                icon: const Icon(Icons.install_mobile_rounded, size: 18),
                label: Text(s.tr('Install Sekarang', 'Install Now')),
              )
            else
              FilledButton.icon(
                onPressed: _startInAppUpdate,
                icon: const Icon(Icons.download_rounded, size: 18),
                label: Text(
                  canInApp
                      ? s.tr('Perbarui Sekarang', 'Update Now')
                      : s.tr('Unduh Pembaruan', 'Download Update'),
                ),
              ),
          ],
        ],
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({
    required this.title,
    this.onDarkBackdrop = true,
  });
  final String title;
  final bool onDarkBackdrop;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Padding(
      padding: const EdgeInsets.only(left: 4, bottom: 8),
      child: Text(
        title,
        style: Theme.of(context).textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w800,
              color: onDarkBackdrop
                  ? Colors.white
                  : (isDark
                      ? AppColors.primaryLight
                      : AppColors.primaryDeep),
              shadows: onDarkBackdrop
                  ? [
                      Shadow(
                        color: AppColors.primaryDeep.withValues(alpha: 0.25),
                        blurRadius: 4,
                        offset: const Offset(0, 1),
                      ),
                    ]
                  : null,
            ),
      ),
    );
  }
}

class _ThemeSwatchDot extends StatelessWidget {
  const _ThemeSwatchDot({required this.colors});

  final List<Color> colors;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 14,
      height: 14,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: colors,
        ),
      ),
    );
  }
}

// =============================================================================
// SUB-PAGE 1: KELOLA PAYMENT METHOD (DESAIN KARTU REKENING + GAMBAR CUSTOM)
// =============================================================================

class _PaymentMethodsManagerPage extends ConsumerWidget {
  const _PaymentMethodsManagerPage();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(appStringsProvider);
    final balancesAsync = ref.watch(orderedPaymentMethodBalancesAsyncProvider);
    final explicitDefaultId = ref.watch(defaultWalletIdProvider);
    final hideBalances = ref.watch(hideBalancesProvider);
    final isPro = ref.watch(isProPlanProvider);
    final activeWalletCount = balancesAsync.valueOrNull?.length ?? 0;
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Scaffold(
      appBar: AppBar(
        title: Text(s.tr('Kelola Dompet Keuangan', 'Manage Wallets')),
        actions: [
          IconButton(
            tooltip: hideBalances
                ? s.tr('Tampilkan Saldo', 'Show Balance')
                : s.tr('Sembunyikan Saldo', 'Hide Balance'),
            onPressed: () =>
                ref.read(hideBalancesProvider.notifier).state = !hideBalances,
            icon: Icon(
              hideBalances
                  ? Icons.visibility_off_outlined
                  : Icons.visibility_outlined,
            ),
          ),
        ],
      ),
      floatingActionButton: KeyedSubtree(
        key: FimoTourKeys.addWalletBtn,
        child: Builder(
          builder: (fabCtx) {
            void triggerAddWallet() {
              if (!AppPlanLimits.canAddWallet(activeWalletCount, isPro: isPro)) {
                showProUpgradeSheet(
                  fabCtx,
                  ref,
                  reason: s.tr(
                    'Paket Free maksimal ${AppPlanLimits.freeMaxWallets} dompet keuangan (bebas mix tipe). Upgrade ke fimo Pro untuk menambah dompet tanpa batas.',
                    'Free plan allows up to ${AppPlanLimits.freeMaxWallets} wallets of any type. Upgrade to fimo Pro for unlimited wallets.',
                  ),
                );
                return;
              }
              _openPaymentMethodForm(fabCtx, ref);
            }

            FimoTourActions.openAddWalletForm = triggerAddWallet;
            return FloatingActionButton.extended(
              key: const Key('wallets_add_fab'),
              onPressed: triggerAddWallet,
              icon: const Icon(Icons.add_card_rounded),
              label: Text(
                !isPro && activeWalletCount >= AppPlanLimits.freeMaxWallets
                    ? s.tr(
                        'Dompet Penuh (${AppPlanLimits.freeMaxWallets}/${AppPlanLimits.freeMaxWallets})',
                        'Limit Reached (${AppPlanLimits.freeMaxWallets}/${AppPlanLimits.freeMaxWallets})',
                      )
                    : s.tr('Tambah Kartu', 'Add Wallet'),
              ),
            );
          },
        ),
      ),
      body: balancesAsync.when(
        data: (list) {
          if (list.isEmpty) {
            return Center(
              child: Text(
                s.tr(
                  'Belum ada kartu/rekening. Tekan + untuk menambah.',
                  'No wallets yet. Tap + to add one.',
                ),
              ),
            );
          }

          final totalAll = list.fold<int>(0, (sum, b) => sum + b.realBalance);
          final isWide = ResponsiveLayout.isTabletOrLarger(context);
          final orderedIds =
              list.map((b) => b.paymentMethod.id).toList(growable: false);
          final effectiveDefaultId =
              resolveDefaultWalletId(orderedIds, explicitDefaultId);
          final activeDefaultSummary = list
              .where((b) => b.paymentMethod.id == effectiveDefaultId)
              .firstOrNull;
          final hPad = ResponsiveLayout.horizontalPadding(context);

          Future<void> setDefaultWallet(PaymentMethod pm) async {
            HapticFeedback.selectionClick();
            await ref
                .read(defaultWalletIdProvider.notifier)
                .setDefaultWalletId(pm.id);
            showActionFeedback(
              ref,
              s.tr(
                '"${pm.name}" dijadikan dompet default input',
                '"${pm.name}" set as default input wallet',
              ),
            );
          }

          final summaryCard = Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              isPro
                                  ? s.tr(
                                      'Total Saldo (${list.length} Kartu)',
                                      'Total Balance (${list.length} Wallets)',
                                    )
                                  : s.tr(
                                      'Total Saldo (${list.length}/${AppPlanLimits.freeMaxWallets} Dompet • Free)',
                                      'Total Balance (${list.length}/${AppPlanLimits.freeMaxWallets} Wallets • Free)',
                                    ),
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                            const SizedBox(height: 4),
                            FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: Alignment.centerLeft,
                              child: Text(
                                hideBalances
                                    ? 'Rp ••••••••'
                                    : Formatters.rupiah(totalAll),
                                style: theme.textTheme.headlineSmall?.copyWith(
                                  fontWeight: FontWeight.w800,
                                  fontFeatures: const [
                                    FontFeature.tabularFigures(),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        s.tr('Tap kartu untuk edit', 'Tap card to edit'),
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                  if (activeDefaultSummary != null || list.length > 1) ...[
                    const SizedBox(height: 12),
                    Divider(
                      height: 1,
                      color: theme.dividerColor.withValues(alpha: 0.6),
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        if (activeDefaultSummary != null)
                          Container(
                            key: const Key('wallets_active_default_badge'),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 5,
                            ),
                            decoration: BoxDecoration(
                              color: theme.colorScheme.primary
                                  .withValues(alpha: isDark ? 0.20 : 0.11),
                              borderRadius: BorderRadius.circular(999),
                              border: Border.all(
                                color: theme.colorScheme.primary
                                    .withValues(alpha: isDark ? 0.45 : 0.30),
                              ),
                            ),
                            child: Text(
                              s.tr(
                                'Default Input: ${activeDefaultSummary.paymentMethod.name}',
                                'Default Input: ${activeDefaultSummary.paymentMethod.name}',
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.labelSmall?.copyWith(
                                fontWeight: FontWeight.w800,
                                color: theme.colorScheme.primary,
                              ),
                            ),
                          ),
                        if (list.length > 1)
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.drag_indicator_rounded,
                                size: 15,
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                              const SizedBox(width: 3),
                              Flexible(
                                child: Text(
                                  isWide
                                      ? s.tr(
                                          'Panah untuk ubah urutan',
                                          'Use arrows to reorder',
                                        )
                                      : s.tr(
                                          'Geser kartu atau grip untuk ubah urutan',
                                          'Drag card or grip to reorder',
                                        ),
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    fontSize: 11,
                                    color: theme.colorScheme.onSurfaceVariant,
                                  ),
                                ),
                              ),
                            ],
                          ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          );

          if (isWide) {
            return ListView(
              padding: EdgeInsets.fromLTRB(hPad, 10, hPad, 96),
              children: [
                Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 1000),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        summaryCard,
                        const SizedBox(height: 16),
                        GridView.builder(
                          shrinkWrap: true,
                          physics: const NeverScrollableScrollPhysics(),
                          itemCount: list.length,
                          gridDelegate:
                              const SliverGridDelegateWithFixedCrossAxisCount(
                            crossAxisCount: 2,
                            crossAxisSpacing: 14,
                            mainAxisSpacing: 14,
                            mainAxisExtent: 268,
                          ),
                          itemBuilder: (context, idx) {
                            final b = list[idx];
                            final isDefault =
                                b.paymentMethod.id == effectiveDefaultId;
                            return _ManagedCardItem(
                              summary: b,
                              index: idx,
                              totalCount: list.length,
                              isDefault: isDefault,
                              enableDragReorder: false,
                              hideBalances: hideBalances,
                              onEdit: () => _openPaymentMethodForm(
                                context,
                                ref,
                                existing: b.paymentMethod,
                              ),
                              onSetDefault: () =>
                                  setDefaultWallet(b.paymentMethod),
                              onMoveUp: idx > 0
                                  ? () => ref
                                      .read(walletOrderIdsProvider.notifier)
                                      .moveBy(orderedIds, idx, -1)
                                  : null,
                              onMoveDown: idx < list.length - 1
                                  ? () => ref
                                      .read(walletOrderIdsProvider.notifier)
                                      .moveBy(orderedIds, idx, 1)
                                  : null,
                            );
                          },
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            );
          }

          return ReorderableListView.builder(
            padding: EdgeInsets.fromLTRB(hPad, 10, hPad, 96),
            buildDefaultDragHandles: false,
            header: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1000),
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 16),
                  child: summaryCard,
                ),
              ),
            ),
            onReorderStart: (_) => HapticFeedback.mediumImpact(),
            onReorder: (oldIndex, newIndex) {
              HapticFeedback.selectionClick();
              ref
                  .read(walletOrderIdsProvider.notifier)
                  .reorder(orderedIds, oldIndex, newIndex);
            },
            proxyDecorator: (child, index, animation) {
              return _WalletDragProxy(
                animation: animation,
                child: child,
              );
            },
            itemCount: list.length,
            itemBuilder: (context, idx) {
              final b = list[idx];
              final isDefault = b.paymentMethod.id == effectiveDefaultId;
              return Center(
                key: ValueKey('wallet_card_item_${b.paymentMethod.id}'),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 1000),
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 16),
                    child: RepaintBoundary(
                      child: _ManagedCardItem(
                        summary: b,
                        index: idx,
                        totalCount: list.length,
                        isDefault: isDefault,
                        enableDragReorder: list.length > 1,
                        hideBalances: hideBalances,
                        onEdit: () => _openPaymentMethodForm(
                          context,
                          ref,
                          existing: b.paymentMethod,
                        ),
                        onSetDefault: () => setDefaultWallet(b.paymentMethod),
                      ),
                    ),
                  ),
                ),
              );
            },
          );
        },
        loading: () => const Center(child: FimoLogoLoader(width: 88)),
        error: (e, _) => Center(child: Text('Error: $e')),
      ),
    );
  }

  Future<void> _openPaymentMethodForm(
    BuildContext context,
    WidgetRef ref, {
    PaymentMethod? existing,
  }) async {
    ref
        .read(appTourProvider.notifier)
        .notifyAction(FimoTourEvents.openedWalletForm);
    final formKey = GlobalKey<FormState>();
    final nameCtrl = TextEditingController(text: existing?.name ?? '');
    final initBalCtrl = TextEditingController(
      text: existing != null
          ? Formatters.plainNumber(existing.initialBalance)
          : '0',
    );
    final topLabelCtrl =
        TextEditingController(text: existing?.cardTopLabel ?? '');
    final badgeLabelCtrl =
        TextEditingController(text: existing?.cardBadgeLabel ?? '');
    final customDesignNameCtrl =
        TextEditingController(text: existing?.customDesignName ?? '');

    var initDate = existing != null
        ? DateTime.parse(existing.initialBalanceDate)
        : DateTime.now();
    var selectedIcon = existing?.iconName ?? 'card';
    var selectedStyle = existing?.cardStyle ?? 'blu_wave';
    var selectedType = existing?.cardType ?? 'Debit';
    String? customImagePath = existing?.customImagePath;
    var clearedCustomImage = false;
    var pickingGallery = false;
    var userEditedInitBalance = false;
    var autoCarriedBalance = false;

    WalletDateProjection? dateProjection;
    if (existing != null) {
      dateProjection = await ref
          .read(financeRepositoryProvider)
          .getWalletDateProjection(
            paymentMethodId: existing.id,
            candidateInitialDate: initDate,
          );
      if (!context.mounted) return;
    }

    final initialName = (existing?.name ?? '').trim();
    final initialBal = existing?.initialBalance ?? 0;
    final initialDateIso = Formatters.isoDate(initDate);
    final initialIcon = selectedIcon;
    final initialStyle = selectedStyle;
    final initialType = selectedType;
    final initialCustomImage = customImagePath;
    final initialTopLabel = (existing?.cardTopLabel ?? '').trim();
    final initialBadgeLabel = (existing?.cardBadgeLabel ?? '').trim();
    final initialCustomDesignName = (existing?.customDesignName ?? '').trim();
    final currentExplicitDefaultId = ref.read(defaultWalletIdProvider);
    final currentBalances =
        ref.read(orderedPaymentMethodBalancesAsyncProvider).valueOrNull ??
            const [];
    final currentEffectiveDefaultId = resolveDefaultWalletId(
      currentBalances.map((b) => b.paymentMethod.id).toList(growable: false),
      currentExplicitDefaultId,
    );
    var markAsDefault =
        existing != null && existing.id == currentEffectiveDefaultId;
    final initialMarkAsDefault = markAsDefault;

    const methodIcons = ['card', 'bank', 'ewallet', 'cash', 'wallet', 'savings'];

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) => Consumer(
        builder: (ctx, sheetRef, _) {
          final s = sheetRef.watch(appStringsProvider);
          final isPro = sheetRef.watch(isProPlanProvider);
          final savedCustomDesigns = sheetRef.watch(customCardDesignsProvider);
          return StatefulBuilder(
            builder: (ctx, setSheetState) {
              final previewPreset = CardStyleCatalog.byId(selectedStyle);
              final previewName = nameCtrl.text.trim().isEmpty
                  ? s.tr('Nama Kartu / Rekening', 'Wallet / Card Name')
                  : nameCtrl.text.trim();
              final previewBal = Formatters.parseRupiah(initBalCtrl.text);
              final previewRealBalance = existing != null && dateProjection != null
                  ? previewBal + dateProjection!.netOnOrAfterCandidate
                  : previewBal;
              final previewSavingAllocated =
                  existing != null ? (dateProjection?.totalSavingAllocated ?? 0) : 0;

              Future<void> applyPickedInitDate(DateTime nextDate) async {
                if (existing == null) {
                  setSheetState(() => initDate = nextDate);
                  return;
                }
                final nextProj = await ref
                    .read(financeRepositoryProvider)
                    .getWalletDateProjection(
                      paymentMethodId: existing.id,
                      candidateInitialDate: nextDate,
                    );
                if (!ctx.mounted) return;
                setSheetState(() {
                  initDate = nextDate;
                  dateProjection = nextProj;
                  if (nextProj != null && !userEditedInitBalance) {
                    if (nextProj.isAdvancingDate && nextProj.carriedDelta != 0) {
                      final carried = nextProj.carriedOpeningBalance < 0
                          ? 0
                          : nextProj.carriedOpeningBalance;
                      initBalCtrl.text = Formatters.plainNumber(carried);
                      autoCarriedBalance = true;
                    } else if (autoCarriedBalance) {
                      initBalCtrl.text =
                          Formatters.plainNumber(existing.initialBalance);
                      autoCarriedBalance = false;
                    }
                  }
                });
              }

              Future<String?> askCustomDesignName(String initialName) async {
                final ctrl = TextEditingController(text: initialName);
                final res = await showDialog<String>(
                  context: ctx,
                  builder: (dCtx) => AlertDialog(
                    title: const Text('Nama Desain Custom'),
                    content: TextField(
                      controller: ctrl,
                      autofocus: true,
                      textCapitalization: TextCapitalization.words,
                      decoration: const InputDecoration(
                        labelText: 'Nama Desain Kartu',
                        hintText: 'Contoh: BCA Aesthetic, Desain Pribadi',
                      ),
                    ),
                    actions: [
                      TextButton(
                        onPressed: () => Navigator.pop(dCtx, initialName),
                        child: const Text('Pakai Default'),
                      ),
                      FilledButton(
                        onPressed: () {
                          final v = ctrl.text.trim();
                          Navigator.pop(
                            dCtx,
                            v.isEmpty ? initialName : v,
                          );
                        },
                        child: const Text('Simpan Desain'),
                      ),
                    ],
                  ),
                );
                Future.delayed(
                  const Duration(milliseconds: 350),
                  ctrl.dispose,
                );
                return res;
              }

              Future<void> pickCustomGalleryImage() async {
                if (!isPro) {
                  await showProUpgradeSheet(
                    ctx,
                    sheetRef,
                    reason: s.tr(
                      'Desain kartu custom dari galeri khusus pengguna fimo Pro. Paket Free menyediakan ${AppPlanLimits.freeMaxCardDesigns} desain kartu bawaan.',
                      'Custom gallery card designs are exclusive to fimo Pro. Free plan includes ${AppPlanLimits.freeMaxCardDesigns} built-in card designs.',
                    ),
                  );
                  return;
                }
                if (pickingGallery) return;
                setSheetState(() => pickingGallery = true);
                try {
                  String? sourcePath;
                  var bytes = await PrivacyShieldGuard.runWithoutShield(() async {
                    if (!kIsWeb &&
                        (defaultTargetPlatform == TargetPlatform.android ||
                            defaultTargetPlatform == TargetPlatform.iOS)) {
                      final xFile = await ImagePicker().pickImage(
                        source: ImageSource.gallery,
                        maxWidth: 1600,
                        imageQuality: 90,
                      );
                      if (xFile == null) return null;
                      sourcePath = xFile.path;
                      return xFile.readAsBytes();
                    } else {
                      final picked = await FilePicker.platform.pickFiles(
                        type: FileType.image,
                        withData: true,
                      );
                      if (picked == null || picked.files.isEmpty) return null;
                      final f = picked.files.single;
                      sourcePath = kIsWeb ? null : f.path;
                      return f.bytes;
                    }
                  });

                  if (sourcePath == null && (bytes == null || bytes.isEmpty)) {
                    return;
                  }

                  final saved = await CardStyleCatalog.persistCustomCardImage(
                    sourcePath: sourcePath,
                    bytes: bytes,
                  );
                  if (saved == null) {
                    if (ctx.mounted) {
                      ScaffoldMessenger.of(ctx).showSnackBar(
                        const SnackBar(
                          content: Text(
                            'Gagal membaca file gambar dari galeri. Coba pilih gambar lain.',
                          ),
                        ),
                      );
                    }
                    return;
                  }

                  final defaultDesignName =
                      customDesignNameCtrl.text.trim().isNotEmpty
                          ? customDesignNameCtrl.text.trim()
                          : 'Desain Custom ${savedCustomDesigns.length + 1}';
                  final chosenName = ctx.mounted
                      ? (await askCustomDesignName(defaultDesignName) ??
                          defaultDesignName)
                      : defaultDesignName;

                  await sheetRef
                      .read(customCardDesignsProvider.notifier)
                      .addOrUpdateDesign(
                        name: chosenName,
                        imagePath: saved,
                        defaultTopLabel: topLabelCtrl.text.trim().isEmpty
                            ? null
                            : topLabelCtrl.text.trim(),
                        defaultBadgeLabel: badgeLabelCtrl.text.trim().isEmpty
                            ? null
                            : badgeLabelCtrl.text.trim(),
                      );

                  if (!ctx.mounted) return;
                  setSheetState(() {
                    customImagePath = saved;
                    selectedStyle = 'custom';
                    customDesignNameCtrl.text = chosenName;
                    clearedCustomImage = false;
                  });
                } catch (e) {
                  if (ctx.mounted) {
                    ScaffoldMessenger.of(ctx).showSnackBar(
                      SnackBar(content: Text('Gagal memuat gambar: $e')),
                    );
                  }
                } finally {
                  if (ctx.mounted) {
                    setSheetState(() => pickingGallery = false);
                  }
                }
              }

              // Daftar custom design yang tampil di carousel (gabungkan prefs + gambar aktif jika belum tersimpan)
              final hasCurrentInSaved = customImagePath != null &&
                  savedCustomDesigns
                      .any((d) => d.imagePath == customImagePath);
              final carouselCustomDesigns = <CustomCardDesign>[
                if (customImagePath != null && !hasCurrentInSaved)
                  CustomCardDesign(
                    id: 'active_unsaved',
                    name: customDesignNameCtrl.text.trim().isEmpty
                        ? 'Kartu Custom'
                        : customDesignNameCtrl.text.trim(),
                    imagePath: customImagePath!,
                    defaultTopLabel: topLabelCtrl.text.trim().isEmpty
                        ? null
                        : topLabelCtrl.text.trim(),
                    defaultBadgeLabel: badgeLabelCtrl.text.trim().isEmpty
                        ? null
                        : badgeLabelCtrl.text.trim(),
                  ),
                ...savedCustomDesigns,
              ];

              bool hasWalletChanges() {
                return nameCtrl.text.trim() != initialName ||
                    Formatters.parseRupiah(initBalCtrl.text) != initialBal ||
                    Formatters.isoDate(initDate) != initialDateIso ||
                    selectedIcon != initialIcon ||
                    selectedStyle != initialStyle ||
                    selectedType != initialType ||
                    customImagePath != initialCustomImage ||
                    topLabelCtrl.text.trim() != initialTopLabel ||
                    badgeLabelCtrl.text.trim() != initialBadgeLabel ||
                    customDesignNameCtrl.text.trim() !=
                        initialCustomDesignName ||
                    markAsDefault != initialMarkAsDefault;
              }

              Future<void> saveWallet() async {
                if (!formKey.currentState!.validate()) return;
                final repo = ref.read(financeRepositoryProvider);
                final initBal = Formatters.parseRupiah(initBalCtrl.text);
                final colorHex = previewPreset.secondaryColor.toARGB32();
                final cleanTop = topLabelCtrl.text.trim();
                final cleanBadge = badgeLabelCtrl.text.trim();
                final cleanDesignName = customDesignNameCtrl.text.trim();

                if (customImagePath != null) {
                  await sheetRef
                      .read(customCardDesignsProvider.notifier)
                      .addOrUpdateDesign(
                        name: cleanDesignName.isEmpty
                            ? 'Kartu Custom'
                            : cleanDesignName,
                        imagePath: customImagePath!,
                        defaultTopLabel: cleanTop.isEmpty ? null : cleanTop,
                        defaultBadgeLabel:
                            cleanBadge.isEmpty ? null : cleanBadge,
                      );
                }

                int savedWalletId;
                if (existing == null) {
                  final existingMethods = await repo.getPaymentMethods();
                  if (!AppPlanLimits.canAddWallet(
                    existingMethods.length,
                    isPro: isPro,
                  )) {
                    if (ctx.mounted) {
                      await showProUpgradeSheet(
                        ctx,
                        sheetRef,
                        reason: s.tr(
                          'Paket Free maksimal ${AppPlanLimits.freeMaxWallets} dompet keuangan. Upgrade ke fimo Pro untuk menambah dompet tanpa batas.',
                          'Free plan allows up to ${AppPlanLimits.freeMaxWallets} wallets. Upgrade to fimo Pro for unlimited wallets.',
                        ),
                      );
                    }
                    return;
                  }
                  savedWalletId = await repo.createPaymentMethod(
                    name: nameCtrl.text,
                    initialBalance: initBal,
                    initialBalanceDate: initDate,
                    iconName: selectedIcon,
                    colorHex: colorHex,
                    cardStyle: selectedStyle,
                    cardType: selectedType,
                    customImagePath: customImagePath,
                    cardTopLabel: cleanTop.isEmpty ? null : cleanTop,
                    cardBadgeLabel: cleanBadge.isEmpty ? null : cleanBadge,
                    customDesignName: customImagePath == null
                        ? null
                        : (cleanDesignName.isEmpty
                            ? 'Kartu Custom'
                            : cleanDesignName),
                  );
                } else {
                  savedWalletId = existing.id;
                  await repo.updatePaymentMethod(
                    id: existing.id,
                    name: nameCtrl.text,
                    initialBalance: initBal,
                    initialBalanceDate: initDate,
                    iconName: selectedIcon,
                    colorHex: colorHex,
                    cardStyle: selectedStyle,
                    cardType: selectedType,
                    customImagePath: customImagePath,
                    clearCustomImage:
                        clearedCustomImage && customImagePath == null,
                    cardTopLabel: cleanTop,
                    clearCardTopLabel: cleanTop.isEmpty,
                    cardBadgeLabel: cleanBadge,
                    clearCardBadgeLabel: cleanBadge.isEmpty,
                    customDesignName: cleanDesignName,
                    clearCustomDesignName: customImagePath == null,
                    carryOverBalanceOnDateAdvance:
                        !autoCarriedBalance && !userEditedInitBalance,
                  );
                }
                if (markAsDefault) {
                  await ref
                      .read(defaultWalletIdProvider.notifier)
                      .setDefaultWalletId(savedWalletId);
                } else if (existing != null &&
                    ref.read(defaultWalletIdProvider) == existing.id) {
                  await ref
                      .read(defaultWalletIdProvider.notifier)
                      .setDefaultWalletId(null);
                }
                notifyDataChanged(
                  ref,
                  message: ref.read(appStringsProvider).tr(
                        existing == null
                            ? 'Dompet "${nameCtrl.text.trim()}" berhasil ditambahkan'
                            : 'Perubahan dompet berhasil disimpan',
                        existing == null
                            ? 'Wallet "${nameCtrl.text.trim()}" added'
                            : 'Wallet changes saved',
                      ),
                );
                final tourNotifier = ref.read(appTourProvider.notifier);
                tourNotifier.notifyActionAfterPop(FimoTourEvents.savedWallet);
                if (ctx.mounted) Navigator.pop(ctx);
              }

              return UnsavedChangesScope(
                hasUnsavedChanges: hasWalletChanges,
                strings: s,
                isEdit: existing != null,
                onSave: saveWallet,
                child: DraggableScrollableSheet(
                  expand: false,
                  initialChildSize: 0.9,
                  maxChildSize: 0.96,
                  builder: (ctx, scrollCtrl) => KeyboardInsetPadding(
                    horizontal: 18,
                    top: 12,
                    extraBottom: 18,
                    child: RepaintBoundary(
                      child: Form(
                      key: formKey,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Expanded(
                                child: Text(
                                  existing == null
                                      ? s.tr('Tambah Dompet Keuangan', 'Add Wallet')
                                      : s.tr('Edit Dompet Keuangan', 'Edit Wallet'),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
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
                        const SizedBox(height: 8),

                        // LIVE PREVIEW KARTU REKENING
                        PaymentBankCard(
                          name: previewName,
                          cardStyleId: selectedStyle,
                          cardType: selectedType,
                          customImagePath: customImagePath,
                          topLabel: topLabelCtrl.text,
                          badgeLabel: badgeLabelCtrl.text,
                          iconName: selectedIcon,
                          realBalance: previewRealBalance,
                          savingAllocated: previewSavingAllocated,
                          compact: true,
                        ),
                        const SizedBox(height: 14),

                        Expanded(
                          child: ListView(
                            controller: scrollCtrl,
                            cacheExtent: 1600,
                            children: [
                              // 1. Pilih Desain Template Kartu + Desain Custom Galeri
                              Column(
                                key: FimoTourKeys.walletDesignSection,
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  Row(
                                    mainAxisAlignment:
                                        MainAxisAlignment.spaceBetween,
                                    children: [
                                      Expanded(
                                        child: Text(
                                          s.tr(
                                            'Pilih Desain Kartu',
                                            'Select Card Design',
                                          ),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 6),
                                      TextButton.icon(
                                        key: const Key('wallet_card_gallery_btn'),
                                        style: TextButton.styleFrom(
                                          visualDensity: VisualDensity.compact,
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 6,
                                            vertical: 4,
                                          ),
                                          tapTargetSize:
                                              MaterialTapTargetSize.shrinkWrap,
                                        ),
                                        onPressed: pickingGallery
                                            ? null
                                            : pickCustomGalleryImage,
                                        icon: pickingGallery
                                            ? const SizedBox(
                                                width: 15,
                                                height: 15,
                                                child:
                                                    CircularProgressIndicator(
                                                  strokeWidth: 2,
                                                ),
                                              )
                                            : const Icon(
                                                Icons
                                                    .add_photo_alternate_outlined,
                                                size: 16,
                                              ),
                                        label: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Text(
                                              pickingGallery
                                                  ? s.tr(
                                                      'Memuat...', 'Loading...')
                                                  : s.tr('Galeri', 'Gallery'),
                                            ),
                                            if (!isPro) ...[
                                              const SizedBox(width: 5),
                                              const ProLockBadge(compact: true),
                                            ],
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 4),
                                  SizedBox(
                                    height: 92,
                                    child: ListView.separated(
                                      scrollDirection: Axis.horizontal,
                                      itemCount: carouselCustomDesigns.length +
                                          CardStyleCatalog.presets.length,
                                      separatorBuilder: (_, _) =>
                                          const SizedBox(width: 8),
                                      itemBuilder: (_, i) {
                                        if (i < carouselCustomDesigns.length) {
                                          final cd = carouselCustomDesigns[i];
                                          final isSel =
                                              customImagePath == cd.imagePath;
                                          final isCustomLocked =
                                              !isPro && !isSel;
                                          return CustomCardStyleThumbnail(
                                            name: cd.name,
                                            imagePath: cd.imagePath,
                                            selected: isSel,
                                            locked: isCustomLocked,
                                            onTap: () {
                                              if (isCustomLocked) {
                                                showProUpgradeSheet(
                                                  ctx,
                                                  sheetRef,
                                                  reason: s.tr(
                                                    'Desain kartu custom khusus pengguna fimo Pro. Paket Free menyediakan ${AppPlanLimits.freeMaxCardDesigns} desain kartu bawaan.',
                                                    'Custom card designs are exclusive to fimo Pro. Free plan includes ${AppPlanLimits.freeMaxCardDesigns} built-in card designs.',
                                                  ),
                                                );
                                                return;
                                              }
                                              setSheetState(() {
                                                customImagePath = cd.imagePath;
                                                selectedStyle = 'custom';
                                                customDesignNameCtrl.text =
                                                    cd.name;
                                                clearedCustomImage = false;
                                                if (cd.defaultTopLabel !=
                                                        null &&
                                                    cd.defaultTopLabel!
                                                        .isNotEmpty) {
                                                  topLabelCtrl.text =
                                                      cd.defaultTopLabel!;
                                                }
                                                if (cd.defaultBadgeLabel !=
                                                        null &&
                                                    cd.defaultBadgeLabel!
                                                        .isNotEmpty) {
                                                  badgeLabelCtrl.text =
                                                      cd.defaultBadgeLabel!;
                                                }
                                              });
                                            },
                                            onDelete: cd.id == 'active_unsaved'
                                                ? null
                                                : () async {
                                                    await sheetRef
                                                        .read(
                                                          customCardDesignsProvider
                                                              .notifier,
                                                        )
                                                        .removeDesign(cd.id);
                                                    if (customImagePath ==
                                                        cd.imagePath) {
                                                      setSheetState(() {
                                                        customImagePath = null;
                                                        clearedCustomImage =
                                                            true;
                                                        selectedStyle =
                                                            CardStyleCatalog
                                                                .presets
                                                                .first
                                                                .id;
                                                      });
                                                    }
                                                  },
                                          );
                                        }
                                        final p = CardStyleCatalog.presets[
                                            i - carouselCustomDesigns.length];
                                        final isSelectedPreset =
                                            customImagePath == null &&
                                                selectedStyle == p.id;
                                        final isPresetLocked =
                                            !AppPlanLimits.isCardDesignUnlocked(
                                          p.id,
                                          isPro: isPro,
                                        );
                                        return CardStyleThumbnail(
                                          key: Key('card_style_thumb_${p.id}'),
                                          preset: p,
                                          selected: isSelectedPreset,
                                          locked: isPresetLocked,
                                          onTap: () {
                                            if (isPresetLocked) {
                                              showProUpgradeSheet(
                                                ctx,
                                                sheetRef,
                                                reason: s.tr(
                                                  'Paket Free menyediakan ${AppPlanLimits.freeMaxCardDesigns} desain kartu pilihan. Upgrade ke fimo Pro untuk membuka semua 12 desain kartu & gambar galeri.',
                                                  'Free plan includes ${AppPlanLimits.freeMaxCardDesigns} selected card designs. Upgrade to fimo Pro to unlock all 12 card designs & gallery photos.',
                                                ),
                                              );
                                              return;
                                            }
                                            setSheetState(() {
                                              selectedStyle = p.id;
                                              customImagePath = null;
                                              customDesignNameCtrl.clear();
                                              clearedCustomImage = true;
                                              if (existing == null) {
                                                selectedType = p.defaultType;
                                              }
                                            });
                                          },
                                        );
                                      },
                                    ),
                                  ),
                                ],
                              ),
                              if (customImagePath != null) ...[
                                const SizedBox(height: 10),
                                TextFormField(
                                  controller: customDesignNameCtrl,
                                  textCapitalization: TextCapitalization.words,
                                  decoration: InputDecoration(
                                    labelText: 'Nama Desain Custom',
                                    hintText:
                                        'Contoh: Kartu Custom, BCA Gold Edition',
                                    prefixIcon:
                                        const Icon(Icons.palette_outlined),
                                    suffixIcon: IconButton(
                                      tooltip: 'Kembali ke Template Bawaan',
                                      icon: const Icon(Icons.close_rounded),
                                      onPressed: () {
                                        setSheetState(() {
                                          customImagePath = null;
                                          customDesignNameCtrl.clear();
                                          clearedCustomImage = true;
                                          if (selectedStyle == 'custom') {
                                            selectedStyle = CardStyleCatalog
                                                .presets.first.id;
                                          }
                                        });
                                      },
                                    ),
                                  ),
                                  onChanged: (_) => setSheetState(() {}),
                                ),
                              ],
                              const SizedBox(height: 14),

                              // 2. Jenis Kartu (Debit, Tabungan, E-Wallet, Tunai, Kredit, Investasi)
                              Text(
                                s.tr('Jenis Kartu / Akun', 'Wallet / Card Type'),
                                style: const TextStyle(
                                    fontWeight: FontWeight.w700),
                              ),
                              const SizedBox(height: 6),
                              Wrap(
                                spacing: 6,
                                runSpacing: 6,
                                children: CardStyleCatalog.cardTypes.map((t) {
                                  return ChoiceChip(
                                    label: Text(
                                      CardStyleCatalog.localizedCardType(
                                        t,
                                        isEn: s.isEn,
                                      ),
                                    ),
                                    selected: selectedType == t,
                                    onSelected: (_) =>
                                        setSheetState(() => selectedType = t),
                                  );
                                }).toList(),
                              ),
                              const SizedBox(height: 14),

                              // 3. Kustomisasi Logo / Tulisan Pojok Kanan Bawah (berlaku untuk SEMUA kartu)
                              Text(
                                s.tr(
                                  'Logo / Tulisan Pojok Kanan Bawah (Opsional)',
                                  'Bottom-Right Logo / Text (Optional)',
                                ),
                                style: const TextStyle(
                                    fontWeight: FontWeight.w700),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                s.tr(
                                  'Pilih VISA, Mastercard, DEBIT, nama e-wallet, atau ketik label sendiri.',
                                  'Pick VISA, Mastercard, DEBIT, e-wallet name, or type your own label.',
                                ),
                                style: Theme.of(ctx)
                                    .textTheme
                                    .bodySmall
                                    ?.copyWith(fontSize: 11.5),
                              ),
                              const SizedBox(height: 6),
                              SizedBox(
                                height: 34,
                                child: ListView(
                                  scrollDirection: Axis.horizontal,
                                  children: [
                                    Padding(
                                      padding: const EdgeInsets.only(right: 6),
                                      child: ChoiceChip(
                                        label: Text(
                                          s.tr(
                                            'Ikuti Template',
                                            'Follow Template',
                                          ),
                                        ),
                                        visualDensity: VisualDensity.compact,
                                        selected:
                                            badgeLabelCtrl.text.trim().isEmpty,
                                        onSelected: (_) => setSheetState(
                                            () => badgeLabelCtrl.clear()),
                                      ),
                                    ),
                                    ...CardStyleCatalog.badgeLabelSuggestions
                                        .map((badge) {
                                      final sel = badgeLabelCtrl.text
                                              .trim()
                                              .toUpperCase() ==
                                          badge;
                                      return Padding(
                                        padding:
                                            const EdgeInsets.only(right: 6),
                                        child: ChoiceChip(
                                          label: Text(badge),
                                          visualDensity: VisualDensity.compact,
                                          selected: sel,
                                          onSelected: (_) => setSheetState(
                                              () => badgeLabelCtrl.text = badge),
                                        ),
                                      );
                                    }),
                                    Padding(
                                      padding: const EdgeInsets.only(right: 6),
                                      child: ChoiceChip(
                                        label: Text(
                                          s.tr('Tanpa Badge', 'No Badge'),
                                        ),
                                        visualDensity: VisualDensity.compact,
                                        selected: badgeLabelCtrl.text
                                                .trim()
                                                .toUpperCase() ==
                                            'NONE',
                                        onSelected: (_) => setSheetState(
                                            () => badgeLabelCtrl.text = 'NONE'),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(height: 8),
                              TextFormField(
                                controller: badgeLabelCtrl,
                                textCapitalization:
                                    TextCapitalization.characters,
                                decoration: InputDecoration(
                                  labelText: s.tr(
                                    'Teks / Logo Kanan Bawah Custom',
                                    'Custom Bottom-Right Text / Logo',
                                  ),
                                  hintText: s.tr(
                                    'VISA, MASTERCARD, DEBIT, OVO, DANA, atau lainnya',
                                    'VISA, MASTERCARD, DEBIT, OVO, DANA, or custom',
                                  ),
                                  suffixIcon: badgeLabelCtrl.text.isEmpty
                                      ? null
                                      : IconButton(
                                          icon: const Icon(Icons.clear_rounded),
                                          onPressed: () => setSheetState(
                                              () => badgeLabelCtrl.clear()),
                                        ),
                                ),
                                onChanged: (_) => setSheetState(() {}),
                              ),
                              const SizedBox(height: 14),

                              // 4. Nama, Saldo Awal, Tanggal Saldo Awal
                              TextFormField(
                                key: FimoTourKeys.walletNameField,
                                controller: nameCtrl,
                                textCapitalization: TextCapitalization.words,
                                decoration: InputDecoration(
                                  labelText: s.tr(
                                    'Nama Dompet Keuangan',
                                    'Wallet Name',
                                  ),
                                  hintText: s.tr(
                                    'Contoh: blu by BCA, Bank BCA, GoPay',
                                    'e.g. Bank BCA, Mandiri, GoPay',
                                  ),
                                ),
                                onChanged: (_) => setSheetState(() {}),
                                validator: (v) => v == null || v.trim().isEmpty
                                    ? s.tr('Wajib diisi', 'Required')
                                    : null,
                              ),
                              const SizedBox(height: 12),
                              TextFormField(
                                key: FimoTourKeys.walletBalanceField,
                                controller: initBalCtrl,
                                keyboardType: TextInputType.number,
                                inputFormatters: [
                                  ThousandsSeparatorInputFormatter(),
                                ],
                                decoration: InputDecoration(
                                  labelText:
                                      s.tr('Saldo Awal', 'Opening Balance'),
                                  prefixText: 'Rp ',
                                ),
                                onChanged: (_) => setSheetState(() {
                                  userEditedInitBalance = true;
                                  autoCarriedBalance = false;
                                }),
                              ),
                              const SizedBox(height: 12),
                              InkWell(
                                key: FimoTourKeys.walletDateField,
                                borderRadius: BorderRadius.circular(14),
                                onTap: () async {
                                  final picked = await showDatePicker(
                                    context: ctx,
                                    initialDate: initDate,
                                    firstDate: DateTime(2000),
                                    lastDate: DateTime(2100),
                                    locale: s.locale,
                                  );
                                  if (picked != null) {
                                    await applyPickedInitDate(picked);
                                  }
                                },
                                child: InputDecorator(
                                  decoration: InputDecoration(
                                    labelText: s.tr(
                                      'Tanggal Acuan Saldo Awal',
                                      'Opening Balance Date',
                                    ),
                                    prefixIcon: const Icon(
                                      Icons.calendar_today_rounded,
                                    ),
                                  ),
                                  child: Text(
                                    Formatters.dateShort(
                                      initDate,
                                      isEn: s.isEn,
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(height: 6),
                              Text(
                                s.tr(
                                  'Saldo dompet otomatis berlanjut saat ganti bulan/tahun, jadi tanggal ini tidak perlu diubah tiap bulan.',
                                  'Wallet balance carries over automatically across months/years, so you do not need to change this date each month.',
                                ),
                                style: Theme.of(ctx).textTheme.bodySmall?.copyWith(
                                      fontSize: 11.5,
                                      color: Theme.of(ctx)
                                          .colorScheme
                                          .onSurfaceVariant,
                                    ),
                              ),
                              if (existing != null &&
                                  dateProjection != null &&
                                  autoCarriedBalance &&
                                  dateProjection!.carriedDelta != 0) ...[
                                const SizedBox(height: 8),
                                Container(
                                  key: const Key('wallet_date_carryover_banner'),
                                  padding: const EdgeInsets.all(11),
                                  decoration: BoxDecoration(
                                    color: AppColors.income
                                        .withValues(alpha: 0.10),
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(
                                      color: AppColors.income
                                          .withValues(alpha: 0.32),
                                    ),
                                  ),
                                  child: Row(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      const Icon(
                                        Icons.auto_fix_high_rounded,
                                        size: 18,
                                        color: AppColors.income,
                                      ),
                                      const SizedBox(width: 8),
                                      Expanded(
                                        child: Text(
                                          s.tr(
                                            'Saldo sebelum ${Formatters.dateShort(initDate, isEn: false)} (${Formatters.rupiah(dateProjection!.carriedDelta, showSign: true)}) otomatis dibawa ke Saldo Awal agar saldo berjalan tetap ${Formatters.rupiah(previewRealBalance)}.',
                                            'Balance prior to ${Formatters.dateShort(initDate, isEn: true)} (${Formatters.rupiah(dateProjection!.carriedDelta, showSign: true)}) is automatically carried into Opening Balance so current balance stays ${Formatters.rupiah(previewRealBalance)}.',
                                          ),
                                          style: const TextStyle(
                                            fontSize: 11.8,
                                            fontWeight: FontWeight.w600,
                                            color: AppColors.income,
                                            height: 1.35,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ] else if (existing != null &&
                                  dateProjection != null &&
                                  dateProjection!.beforeCandidateCount > 0 &&
                                  dateProjection!.earliestMovementDateIso !=
                                      null &&
                                  ((previewBal == 0 &&
                                          dateProjection!.beforeCandidateNet !=
                                              0) ||
                                      (dateProjection!.beforeCandidateNet > 0 &&
                                          previewBal <
                                              dateProjection!
                                                  .beforeCandidateNet))) ...[
                                const SizedBox(height: 8),
                                Container(
                                  key: const Key(
                                    'wallet_excluded_history_banner',
                                  ),
                                  padding: const EdgeInsets.all(11),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFF59E0B)
                                        .withValues(alpha: 0.12),
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(
                                      color: const Color(0xFFF59E0B)
                                          .withValues(alpha: 0.38),
                                    ),
                                  ),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          const Icon(
                                            Icons.info_outline_rounded,
                                            size: 18,
                                            color: Color(0xFFD97706),
                                          ),
                                          const SizedBox(width: 8),
                                          Expanded(
                                            child: Text(
                                              s.tr(
                                                'Ada ${dateProjection!.beforeCandidateCount} mutasi sebelum ${Formatters.dateShort(initDate, isEn: false)} (sejak ${Formatters.dateShort(DateTime.parse(dateProjection!.earliestMovementDateIso!), isEn: false)}, selisih bersih ${Formatters.rupiah(dateProjection!.beforeCandidateNet, showSign: true)}) yang belum masuk saldo.',
                                                'There are ${dateProjection!.beforeCandidateCount} movements before ${Formatters.dateShort(initDate, isEn: true)} (since ${Formatters.dateShort(DateTime.parse(dateProjection!.earliestMovementDateIso!), isEn: true)}, net ${Formatters.rupiah(dateProjection!.beforeCandidateNet, showSign: true)}) excluded from balance.',
                                              ),
                                              style: TextStyle(
                                                fontSize: 11.8,
                                                fontWeight: FontWeight.w600,
                                                color: Theme.of(ctx)
                                                            .brightness ==
                                                        Brightness.dark
                                                    ? const Color(0xFFFCD34D)
                                                    : const Color(0xFF92400E),
                                                height: 1.35,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 8),
                                      Wrap(
                                        spacing: 8,
                                        runSpacing: 6,
                                        children: [
                                          OutlinedButton.icon(
                                            key: const Key(
                                              'wallet_restore_earliest_date_btn',
                                            ),
                                            style: OutlinedButton.styleFrom(
                                              visualDensity:
                                                  VisualDensity.compact,
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                horizontal: 10,
                                                vertical: 6,
                                              ),
                                            ),
                                            onPressed: () async {
                                              final earliest = DateTime.parse(
                                                dateProjection!
                                                    .earliestMovementDateIso!,
                                              );
                                              await applyPickedInitDate(
                                                earliest,
                                              );
                                            },
                                            icon: const Icon(
                                              Icons.history_rounded,
                                              size: 15,
                                            ),
                                            label: Text(
                                              s.tr(
                                                'Pulihkan ke ${Formatters.dateShort(DateTime.parse(dateProjection!.earliestMovementDateIso!), isEn: false)}',
                                                'Restore to ${Formatters.dateShort(DateTime.parse(dateProjection!.earliestMovementDateIso!), isEn: true)}',
                                              ),
                                              style:
                                                  const TextStyle(fontSize: 11.5),
                                            ),
                                          ),
                                          if (dateProjection!
                                                      .beforeCandidateNet >
                                                  0 &&
                                              previewBal == 0)
                                            FilledButton.tonalIcon(
                                              key: const Key(
                                                'wallet_carry_excluded_net_btn',
                                              ),
                                              style: FilledButton.styleFrom(
                                                visualDensity:
                                                    VisualDensity.compact,
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                  horizontal: 10,
                                                  vertical: 6,
                                                ),
                                              ),
                                              onPressed: () {
                                                setSheetState(() {
                                                  initBalCtrl.text =
                                                      Formatters.plainNumber(
                                                    dateProjection!
                                                        .beforeCandidateNet,
                                                  );
                                                  userEditedInitBalance = true;
                                                  autoCarriedBalance = false;
                                                });
                                              },
                                              icon: const Icon(
                                                Icons.savings_outlined,
                                                size: 15,
                                              ),
                                              label: Text(
                                                s.tr(
                                                  'Bawa ${Formatters.rupiah(dateProjection!.beforeCandidateNet)} ke ${Formatters.dateShort(initDate, isEn: false)}',
                                                  'Carry ${Formatters.rupiah(dateProjection!.beforeCandidateNet)} to ${Formatters.dateShort(initDate, isEn: true)}',
                                                ),
                                                style: const TextStyle(
                                                  fontSize: 11.5,
                                                ),
                                              ),
                                            ),
                                        ],
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                              const SizedBox(height: 14),

                              // 5. Ikon Kecil di Pojok Kartu
                              Text(
                                s.tr('Ikon Kartu', 'Card Icon'),
                                style: const TextStyle(
                                    fontWeight: FontWeight.w700),
                              ),
                              const SizedBox(height: 6),
                              Wrap(
                                spacing: 8,
                                children: methodIcons.map((key) {
                                  final sel = key == selectedIcon;
                                  return ChoiceChip(
                                    label: IconCatalog.buildIcon(
                                      key,
                                      size: 18,
                                      color: sel ? Colors.white : null,
                                    ),
                                    selected: sel,
                                    onSelected: (_) =>
                                        setSheetState(() => selectedIcon = key),
                                  );
                                }).toList(),
                              ),
                              const SizedBox(height: 14),
                              Material(
                                color: Theme.of(ctx)
                                    .colorScheme
                                    .surfaceContainerHighest
                                    .withValues(alpha: 0.45),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(14),
                                  side: BorderSide(
                                    color: markAsDefault
                                        ? Theme.of(ctx)
                                            .colorScheme
                                            .primary
                                            .withValues(alpha: 0.55)
                                        : Theme.of(ctx)
                                            .dividerColor
                                            .withValues(alpha: 0.45),
                                  ),
                                ),
                                clipBehavior: Clip.antiAlias,
                                child: SwitchListTile.adaptive(
                                  key: const Key('wallet_form_default_switch'),
                                  contentPadding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                    vertical: 2,
                                  ),
                                  secondary: Icon(
                                    Icons.account_balance_wallet_rounded,
                                    color: markAsDefault
                                        ? Theme.of(ctx).colorScheme.primary
                                        : Theme.of(ctx)
                                            .colorScheme
                                            .onSurfaceVariant,
                                  ),
                                  title: Text(
                                    s.tr(
                                      'Jadikan Dompet Default Input',
                                      'Set as Default Input Wallet',
                                    ),
                                    style: const TextStyle(
                                      fontSize: 13.5,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  subtitle: Text(
                                    s.tr(
                                      'Otomatis terpilih saat catat Pemasukan, Pengeluaran, Pindah Saldo & Tabungan.',
                                      'Auto-selected when adding Income, Expense, Transfer & Savings.',
                                    ),
                                    style: const TextStyle(fontSize: 11.5),
                                  ),
                                  value: markAsDefault,
                                  onChanged: (v) =>
                                      setSheetState(() => markAsDefault = v),
                                ),
                              ),
                              const SizedBox(height: 16),
                            ],
                          ),
                        ),

                        Row(
                          children: [
                            if (existing != null) ...[
                              OutlinedButton.icon(
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: AppColors.expense,
                                ),
                                onPressed: () async {
                                  await ref
                                      .read(financeRepositoryProvider)
                                      .deleteOrArchivePaymentMethod(
                                          existing.id);
                                  await ref
                                      .read(walletOrderIdsProvider.notifier)
                                      .removeId(existing.id);
                                  await ref
                                      .read(defaultWalletIdProvider.notifier)
                                      .clearIfMatches(existing.id);
                                  notifyDataChanged(
                                    ref,
                                    message: ref.read(appStringsProvider).tr(
                                          'Dompet "${existing.name}" berhasil dihapus',
                                          'Wallet "${existing.name}" deleted',
                                        ),
                                    type: ActionFeedbackType.deleted,
                                  );
                                  if (ctx.mounted) Navigator.pop(ctx);
                                },
                                icon: const Icon(Icons.delete_outline_rounded,
                                    size: 18),
                                label: Text(s.tr('Hapus', 'Delete')),
                              ),
                              const SizedBox(width: 10),
                            ],
                            Expanded(
                              child: KeyedSubtree(
                                key: FimoTourKeys.walletSaveBtn,
                                child: FilledButton.icon(
                                  onPressed: saveWallet,
                                  icon: const Icon(Icons.check_rounded),
                                  label: Text(
                                    existing == null
                                        ? s.tr('Simpan Kartu', 'Save Wallet')
                                        : s.tr(
                                            'Simpan Perubahan', 'Save Changes'),
                                  ),
                                ),
                              ),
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
            },
          );
        },
      ),
    );

    Future.delayed(const Duration(milliseconds: 350), () {
      nameCtrl.dispose();
      initBalCtrl.dispose();
      topLabelCtrl.dispose();
      badgeLabelCtrl.dispose();
      customDesignNameCtrl.dispose();
    });
  }
}

class _ManagedCardItem extends ConsumerWidget {
  const _ManagedCardItem({
    required this.summary,
    required this.index,
    required this.totalCount,
    required this.isDefault,
    required this.enableDragReorder,
    required this.hideBalances,
    required this.onEdit,
    required this.onSetDefault,
    this.onMoveUp,
    this.onMoveDown,
  });

  final PaymentMethodBalanceSummary summary;
  final int index;
  final int totalCount;
  final bool isDefault;
  final bool enableDragReorder;
  final bool hideBalances;
  final VoidCallback onEdit;
  final VoidCallback onSetDefault;
  final VoidCallback? onMoveUp;
  final VoidCallback? onMoveDown;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(appStringsProvider);
    final pm = summary.paymentMethod;
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    final cardWidget = PaymentBankCard(
      name: pm.name,
      cardStyleId: pm.cardStyle,
      cardType: pm.cardType,
      customImagePath: pm.customImagePath,
      topLabel: pm.cardTopLabel,
      badgeLabel: pm.cardBadgeLabel,
      iconName: pm.iconName,
      realBalance: summary.realBalance,
      savingAllocated: summary.totalSavingAllocated,
      hideBalance: hideBalances,
      onTap: onEdit,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (enableDragReorder)
          ReorderableDragStartListener(
            index: index,
            child: cardWidget,
          )
        else
          cardWidget,
        const SizedBox(height: 8),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Row(
                      children: [
                        if (enableDragReorder)
                          ReorderableDragStartListener(
                            index: index,
                            child: Container(
                              key: Key('wallet_drag_handle_${pm.id}'),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 4.5,
                              ),
                              decoration: BoxDecoration(
                                color: theme
                                    .colorScheme.surfaceContainerHighest
                                    .withValues(alpha: isDark ? 0.65 : 0.72),
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(
                                  color: theme.dividerColor
                                      .withValues(alpha: 0.45),
                                ),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.drag_indicator_rounded,
                                    size: 16,
                                    color: theme.colorScheme.onSurfaceVariant,
                                  ),
                                  const SizedBox(width: 2),
                                  Text(
                                    '#${index + 1}',
                                    style: theme.textTheme.labelSmall?.copyWith(
                                      fontWeight: FontWeight.w800,
                                      color: theme.colorScheme.onSurfaceVariant,
                                      fontFeatures: const [
                                        FontFeature.tabularFigures(),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          )
                        else if (totalCount > 1)
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 7,
                                  vertical: 4,
                                ),
                                decoration: BoxDecoration(
                                  color: theme
                                      .colorScheme.surfaceContainerHighest
                                      .withValues(alpha: 0.6),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Text(
                                  '#${index + 1}',
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    fontWeight: FontWeight.w800,
                                    color: theme.colorScheme.onSurfaceVariant,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 2),
                              IconButton(
                                key: Key('wallet_move_up_${pm.id}'),
                                tooltip: s.tr('Naikkan urutan', 'Move up'),
                                visualDensity: VisualDensity.compact,
                                constraints: const BoxConstraints(
                                  minWidth: 28,
                                  minHeight: 28,
                                ),
                                padding: EdgeInsets.zero,
                                iconSize: 16,
                                onPressed: onMoveUp,
                                icon: const Icon(Icons.arrow_upward_rounded),
                              ),
                              IconButton(
                                key: Key('wallet_move_down_${pm.id}'),
                                tooltip: s.tr('Turunkan urutan', 'Move down'),
                                visualDensity: VisualDensity.compact,
                                constraints: const BoxConstraints(
                                  minWidth: 28,
                                  minHeight: 28,
                                ),
                                padding: EdgeInsets.zero,
                                iconSize: 16,
                                onPressed: onMoveDown,
                                icon: const Icon(Icons.arrow_downward_rounded),
                              ),
                            ],
                          ),
                        if (enableDragReorder || totalCount > 1)
                          const SizedBox(width: 6),
                        if (isDefault)
                          Flexible(
                            child: Container(
                              key: Key('wallet_default_badge_${pm.id}'),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 4.5,
                              ),
                              decoration: BoxDecoration(
                                color: theme.colorScheme.primary
                                    .withValues(alpha: isDark ? 0.22 : 0.12),
                                borderRadius: BorderRadius.circular(999),
                                border: Border.all(
                                  color: theme.colorScheme.primary
                                      .withValues(alpha: isDark ? 0.48 : 0.34),
                                ),
                              ),
                              child: Text(
                                s.tr('Default Input', 'Default'),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.labelSmall?.copyWith(
                                  fontWeight: FontWeight.w800,
                                  color: theme.colorScheme.primary,
                                ),
                              ),
                            ),
                          )
                        else
                          Flexible(
                            child: InkWell(
                              key: Key('wallet_set_default_btn_${pm.id}'),
                              borderRadius: BorderRadius.circular(999),
                              onTap: onSetDefault,
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 4.5,
                                ),
                                decoration: BoxDecoration(
                                  color: theme
                                      .colorScheme.surfaceContainerHighest
                                      .withValues(alpha: isDark ? 0.55 : 0.58),
                                  borderRadius: BorderRadius.circular(999),
                                  border: Border.all(
                                    color: theme.dividerColor
                                        .withValues(alpha: 0.5),
                                  ),
                                ),
                                child: Text(
                                  s.tr('Jadikan Default', 'Set Default'),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    fontWeight: FontWeight.w700,
                                    color: theme.colorScheme.onSurfaceVariant,
                                  ),
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 6),
                  InkWell(
                    borderRadius: BorderRadius.circular(8),
                    onTap: onEdit,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 4,
                      ),
                      child: Text(
                        s.tr('Ubah Desain', 'Edit Design'),
                        style: theme.textTheme.labelSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                          color: theme.colorScheme.primary,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 2),
                child: Text(
                  s.tr(
                    'Saldo awal ${Formatters.rupiah(pm.initialBalance)} (${Formatters.dateSlashFromIso(pm.initialBalanceDate)})',
                    'Opening balance ${Formatters.rupiah(pm.initialBalance)} (${Formatters.dateSlashFromIso(pm.initialBalanceDate)})',
                  ),
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Proxy ringan saat drag kartu: hanya GPU matrix `ScaleTransition` (tanpa rebuild
/// widget dan tanpa rasterisasi shadow `PhysicalModel` dinamis tiap frame).
class _WalletDragProxy extends StatelessWidget {
  const _WalletDragProxy({
    required this.animation,
    required this.child,
  });

  static final Animatable<double> _scaleTween = Tween<double>(
    begin: 1.0,
    end: 1.02,
  ).chain(CurveTween(curve: Curves.easeOutCubic));

  final Animation<double> animation;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return ScaleTransition(
      scale: animation.drive(_scaleTween),
      child: Material(
        type: MaterialType.transparency,
        child: child,
      ),
    );
  }
}

// =============================================================================
// SUB-PAGE 2: KELOLA KATEGORI (3 SUB: INCOME, NEEDS, WANTS)
// =============================================================================

class _CategoriesManagerPage extends ConsumerStatefulWidget {
  const _CategoriesManagerPage();

  @override
  ConsumerState<_CategoriesManagerPage> createState() =>
      _CategoriesManagerPageState();
}

class _CategoriesManagerPageState extends ConsumerState<_CategoriesManagerPage>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
    _tabController.addListener(() {
      if (mounted) setState(() {});
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      ref
          .read(appTourProvider.notifier)
          .triggerContextualTourIfNeeded(FimoMiniTourIds.categories);
    });
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(appStringsProvider);
    final isPro = ref.watch(isProPlanProvider);
    final incomeCatsAsync = ref.watch(incomeCategoriesProvider);
    final needsCatsAsync = ref.watch(needsCategoriesProvider);
    final wantsCatsAsync = ref.watch(wantsCategoriesProvider);
    final tabIdx = _tabController.index;
    final currentType = tabIdx == 0 ? 'income' : 'expense';
    final currentSub = tabIdx == 0 ? null : (tabIdx == 1 ? 'needs' : 'wants');
    final currentTabCount = tabIdx == 0
        ? (incomeCatsAsync.valueOrNull?.length ?? 0)
        : (tabIdx == 1
            ? (needsCatsAsync.valueOrNull?.length ?? 0)
            : (wantsCatsAsync.valueOrNull?.length ?? 0));
    final label = tabIdx == 0
        ? s.tr('Kategori Pemasukan', 'Income Category')
        : (tabIdx == 1
            ? s.tr('Kategori Kebutuhan', 'Needs Category')
            : s.tr('Kategori Keinginan', 'Wants Category'));

    return Scaffold(
      appBar: AppBar(
        title: Text(s.tr('Kelola Kategori', 'Manage Categories')),
        bottom: TabBar(
          controller: _tabController,
          tabs: [
            Tab(text: s.tr('Pemasukan', 'Income')),
            Tab(text: s.tr('Kebutuhan', 'Needs')),
            Tab(text: s.tr('Keinginan', 'Wants')),
          ],
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        key: const Key('categories_add_fab'),
        onPressed: () {
          final canAdd = AppPlanLimits.canAddCategory(
            type: currentType,
            expenseSubType: currentSub,
            currentCount: currentTabCount,
            isPro: isPro,
          );
          if (!canAdd) {
            final maxLimit = currentSub == 'needs'
                ? AppPlanLimits.freeMaxNeedsCategories
                : AppPlanLimits.freeMaxWantsCategories;
            showProUpgradeSheet(
              context,
              ref,
              reason: s.tr(
                'Paket Free maksimal $maxLimit $label. Upgrade ke fimo Pro untuk menambah kategori tanpa batas.',
                'Free plan allows up to $maxLimit $label items. Upgrade to fimo Pro for unlimited categories.',
              ),
            );
            return;
          }
          _openCategoryForm(
            context,
            type: currentType,
            expenseSubType: currentSub,
          );
        },
        icon: const Icon(Icons.add_rounded),
        label: Text(s.tr('Tambah $label', 'Add $label')),
      ),
      body: TabBarView(
        controller: _tabController,
        children: [
          _buildCategoryList(incomeCatsAsync, 'income', null),
          _buildCategoryList(needsCatsAsync, 'expense', 'needs'),
          _buildCategoryList(wantsCatsAsync, 'expense', 'wants'),
        ],
      ),
    );
  }

  Widget _buildCategoryList(
    AsyncValue<List<Category>> asyncCats,
    String type,
    String? subType,
  ) {
    final isPro = ref.watch(isProPlanProvider);
    final s = ref.watch(appStringsProvider);
    final int? freeLimit = (!isPro && type == 'expense')
        ? (subType == 'needs'
            ? AppPlanLimits.freeMaxNeedsCategories
            : (subType == 'wants'
                ? AppPlanLimits.freeMaxWantsCategories
                : null))
        : null;

    return asyncCats.when(
      data: (list) {
        if (list.isEmpty) {
          return Center(
            child: Text(
              s.tr('Belum ada kategori.', 'No categories yet.'),
            ),
          );
        }
        final showQuotaBanner = freeLimit != null;
        return ListView.separated(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 88),
          itemCount: list.length + (showQuotaBanner ? 1 : 0),
          separatorBuilder: (_, _) => const SizedBox(height: 8),
          itemBuilder: (context, idx) {
            if (showQuotaBanner && idx == 0) {
              final reached = list.length >= freeLimit;
              return Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 9,
                ),
                decoration: BoxDecoration(
                  color: reached
                      ? AppColors.wants.withValues(alpha: 0.12)
                      : Theme.of(context)
                          .colorScheme
                          .primary
                          .withValues(alpha: 0.09),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: reached
                        ? AppColors.wants.withValues(alpha: 0.35)
                        : Theme.of(context)
                            .colorScheme
                            .primary
                            .withValues(alpha: 0.25),
                  ),
                ),
                child: Row(
                  children: [
                    Icon(
                      reached
                          ? Icons.lock_outline_rounded
                          : Icons.info_outline_rounded,
                      size: 16,
                      color: reached
                          ? AppColors.wants
                          : Theme.of(context).colorScheme.primary,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        s.tr(
                          'Kuota Free: ${list.length}/$freeLimit kategori ${subType == 'needs' ? 'Kebutuhan' : 'Keinginan'}',
                          'Free Quota: ${list.length}/$freeLimit ${subType == 'needs' ? 'Needs' : 'Wants'} categories',
                        ),
                        style: Theme.of(context).textTheme.labelSmall?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                      ),
                    ),
                    InkWell(
                      onTap: () => showProUpgradeSheet(context, ref),
                      child: Text(
                        s.tr('Upgrade Pro', 'Upgrade Pro'),
                        style: Theme.of(context).textTheme.labelSmall?.copyWith(
                              color: Theme.of(context).colorScheme.primary,
                              fontWeight: FontWeight.w800,
                            ),
                      ),
                    ),
                  ],
                ),
              );
            }
            final cat = list[showQuotaBanner ? idx - 1 : idx];
            return Card(
              child: ListTile(
                leading: CircleAvatar(
                  backgroundColor: Color(cat.colorHex).withValues(alpha: 0.16),
                  child: Icon(
                    IconCatalog.fromName(cat.iconName),
                    color: Color(cat.colorHex),
                  ),
                ),
                title: Text(
                  cat.name,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                trailing: IconButton(
                  icon: const Icon(Icons.edit_outlined),
                  onPressed: () => _openCategoryForm(
                    context,
                    type: type,
                    expenseSubType: subType,
                    existing: cat,
                  ),
                ),
              ),
            );
          },
        );
      },
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => Center(child: Text('Error: $e')),
    );
  }

  Future<void> _openCategoryForm(
    BuildContext context, {
    required String type,
    String? expenseSubType,
    Category? existing,
  }) async {
    final formKey = GlobalKey<FormState>();
    final nameCtrl = TextEditingController(text: existing?.name ?? '');
    var selectedIcon = existing?.iconName ?? 'category';
    var selectedColor = existing?.colorHex ??
        (type == 'income'
            ? 0xFF10B981
            : (expenseSubType == 'needs' ? 0xFF2563EB : 0xFFF59E0B));

    final s = ref.read(appStringsProvider);
    final initialCatName = (existing?.name ?? '').trim();
    final initialCatIcon = selectedIcon;
    final initialCatColor = selectedColor;
    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          bool hasCatChanges() =>
              nameCtrl.text.trim() != initialCatName ||
              selectedIcon != initialCatIcon ||
              selectedColor != initialCatColor;

          Future<void> saveCat() async {
            if (!formKey.currentState!.validate()) return;
            final repo = ref.read(financeRepositoryProvider);
            if (existing == null) {
              final isPro = ref.read(isProPlanProvider);
              final currentList = await repo.getCategories(
                type: type,
                expenseSubType: expenseSubType,
              );
              if (!AppPlanLimits.canAddCategory(
                type: type,
                expenseSubType: expenseSubType,
                currentCount: currentList.length,
                isPro: isPro,
              )) {
                final maxLimit = expenseSubType == 'needs'
                    ? AppPlanLimits.freeMaxNeedsCategories
                    : AppPlanLimits.freeMaxWantsCategories;
                if (ctx.mounted) {
                  await showProUpgradeSheet(
                    ctx,
                    ref,
                    reason: s.tr(
                      'Paket Free maksimal $maxLimit kategori ${expenseSubType == 'needs' ? 'Kebutuhan' : 'Keinginan'}. Upgrade ke fimo Pro untuk menambah kategori tanpa batas.',
                      'Free plan allows up to $maxLimit ${expenseSubType == 'needs' ? 'Needs' : 'Wants'} categories. Upgrade to fimo Pro for unlimited categories.',
                    ),
                  );
                }
                return;
              }
              await repo.createCategory(
                name: nameCtrl.text,
                type: type,
                expenseSubType: expenseSubType,
                iconName: selectedIcon,
                colorHex: selectedColor,
              );
            } else {
              await repo.updateCategory(
                id: existing.id,
                name: nameCtrl.text,
                iconName: selectedIcon,
                colorHex: selectedColor,
                expenseSubType: expenseSubType,
              );
            }
            notifyDataChanged(
              ref,
              message: ref.read(appStringsProvider).tr(
                    existing == null
                        ? 'Kategori "${nameCtrl.text.trim()}" berhasil ditambahkan'
                        : 'Perubahan kategori berhasil disimpan',
                    existing == null
                        ? 'Category "${nameCtrl.text.trim()}" created'
                        : 'Category changes saved',
                  ),
            );
            if (ctx.mounted) Navigator.pop(ctx);
          }

          return UnsavedChangesScope(
            hasUnsavedChanges: hasCatChanges,
            strings: s,
            isEdit: existing != null,
            onSave: saveCat,
            child: AlertDialog(
              title: Text(
                existing == null
                    ? s.tr('Tambah Kategori', 'Add Category')
                    : s.tr('Edit Kategori', 'Edit Category'),
              ),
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
                    decoration: InputDecoration(
                      labelText: s.tr('Nama Kategori', 'Category Name'),
                    ),
                    validator: (v) => v == null || v.trim().isEmpty
                        ? s.tr('Wajib diisi', 'Required')
                        : null,
                  ),
                  const SizedBox(height: 14),
                  Text(
                    s.tr('Pilih Ikon:', 'Select Icon:'),
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: IconCatalog.icons.keys.map((key) {
                      final sel = key == selectedIcon;
                      return InkWell(
                        borderRadius: BorderRadius.circular(8),
                        onTap: () => setDialogState(() => selectedIcon = key),
                        child: Container(
                          width: 36,
                          height: 36,
                          decoration: BoxDecoration(
                            color: sel
                                ? Color(selectedColor).withValues(alpha: 0.2)
                                : null,
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(
                              color: sel
                                  ? Color(selectedColor)
                                  : Theme.of(ctx).dividerColor,
                            ),
                          ),
                          child: IconCatalog.buildIcon(
                            key,
                            size: 18,
                            color: sel ? Color(selectedColor) : null,
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 14),
                  Text(
                    s.tr('Pilih Warna:', 'Select Color:'),
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: IconCatalog.colorPalette.map((hex) {
                      final sel = hex == selectedColor;
                      return GestureDetector(
                        onTap: () => setDialogState(() => selectedColor = hex),
                        child: Container(
                          width: 28,
                          height: 28,
                          decoration: BoxDecoration(
                            color: Color(hex),
                            shape: BoxShape.circle,
                            border: sel
                                ? Border.all(
                                    color: Theme.of(ctx).colorScheme.onSurface,
                                    width: 2.5,
                                  )
                                : null,
                          ),
                          child: sel
                              ? const Icon(Icons.check,
                                  color: Colors.white, size: 14)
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
                style: TextButton.styleFrom(foregroundColor: AppColors.expense),
                onPressed: () async {
                  await ref
                      .read(financeRepositoryProvider)
                      .deleteOrArchiveCategory(existing.id);
                  notifyDataChanged(
                    ref,
                    message: ref.read(appStringsProvider).tr(
                          'Kategori "${existing.name}" berhasil dihapus',
                          'Category "${existing.name}" deleted',
                        ),
                    type: ActionFeedbackType.deleted,
                  );
                  if (ctx.mounted) Navigator.pop(ctx);
                },
                child: Text(s.tr('Hapus', 'Delete')),
              ),
            TextButton(
              onPressed: () => Navigator.maybePop(ctx),
              child: Text(s.tr('Batal', 'Cancel')),
            ),
            FilledButton(
              onPressed: saveCat,
              child: Text(s.tr('Simpan', 'Save')),
            ),
          ],
        ),
      );
      },
      ),
    );
  }
}

class _SettingsIconBadge extends StatelessWidget {
  const _SettingsIconBadge({
    required this.icon,
    required this.color,
    this.size = 40,
    this.iconSize = 21,
  });

  final IconData icon;
  final Color color;
  final double size;
  final double iconSize;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(size * 0.32),
      ),
      child: Icon(icon, color: color, size: iconSize),
    );
  }
}
