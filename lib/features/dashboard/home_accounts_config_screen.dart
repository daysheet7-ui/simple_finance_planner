import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../core/utils/icon_catalog.dart';
import '../../core/widgets/fimo_logo_loader.dart';
import '../../core/widgets/payment_bank_card.dart';
import '../../data/models/finance_models.dart';
import '../../providers/app_providers.dart';

/// Layar "Atur Rekening di Beranda" ala Livin' Mandiri:
/// - Toggle "Tampilkan Saldo" global
/// - Tab kategori kartu dengan garis bawah emas
/// - Checkbox pemilihan rekening yang ingin ditampilkan di kartu Beranda + preview kartu mini
class HomeAccountsConfigScreen extends ConsumerStatefulWidget {
  const HomeAccountsConfigScreen({super.key});

  @override
  ConsumerState<HomeAccountsConfigScreen> createState() =>
      _HomeAccountsConfigScreenState();
}

class _HomeAccountsConfigScreenState
    extends ConsumerState<HomeAccountsConfigScreen> {
  String _selectedTab = 'Semua';
  Set<int>? _draftSelectedIds;
  bool _initialized = false;

  static const _tabs = [
    ('Semua', 'wallet', Color(0xFF0EA5E9)),
    ('Debit', 'card', Color(0xFF0284C7)),
    ('Tabungan', 'savings', Color(0xFF10B981)),
    ('E-Wallet', 'ewallet', Color(0xFF0D9488)),
    ('Tunai', 'cash', Color(0xFFF59E0B)),
  ];

  void _initDraftIfNeeded(List<PaymentMethodBalanceSummary> balances) {
    if (_initialized) return;
    _initialized = true;
    final currentPinned = ref.read(pinnedHomeAccountIdsProvider);
    if (currentPinned == null) {
      _draftSelectedIds = balances.map((b) => b.paymentMethod.id).toSet();
    } else {
      final validIds = balances.map((b) => b.paymentMethod.id).toSet();
      _draftSelectedIds = currentPinned.intersection(validIds);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(appStringsProvider);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final balancesAsync = ref.watch(orderedPaymentMethodBalancesAsyncProvider);
    final hideBalances = ref.watch(hideBalancesProvider);

    return Scaffold(
      appBar: AppBar(
        title: Text(
          s.tr('Atur Dompet Keuangan di Beranda', 'Manage Home Wallets'),
        ),
      ),
      body: balancesAsync.when(
        data: (balances) {
          _initDraftIfNeeded(balances);
          final selected = _draftSelectedIds ?? <int>{};

          final filtered = _selectedTab == 'Semua'
              ? balances
              : balances
                  .where((b) =>
                      b.paymentMethod.cardType.toLowerCase() ==
                      _selectedTab.toLowerCase())
                  .toList();

          return Column(
            children: [
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
                  children: [
                    // 1. Toggle Tampilkan Saldo (persis referensi Livin' #3)
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 16, vertical: 14),
                      decoration: BoxDecoration(
                        color: isDark ? AppColors.darkSurface : Colors.white,
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(
                          color: isDark
                              ? AppColors.darkBorder
                              : AppColors.lightBorder,
                        ),
                        boxShadow: AppColors.floatingCardShadow(context),
                      ),
                      child: Row(
                        children: [
                          Container(
                            width: 40,
                            height: 40,
                            decoration: BoxDecoration(
                              color: AppColors.primary.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Icon(
                              hideBalances
                                  ? Icons.visibility_off_rounded
                                  : Icons.visibility_rounded,
                              color: isDark
                                  ? AppColors.primaryLight
                                  : AppColors.primary,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  s.tr('Tampilkan Saldo', 'Show Balance'),
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w800,
                                    fontSize: 15,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  s.tr(
                                    'Berlaku untuk semua dompet & kartu Anda',
                                    'Applies to all your wallets & cards',
                                  ),
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: Theme.of(context)
                                        .colorScheme
                                        .onSurfaceVariant,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Switch(
                            value: !hideBalances,
                            onChanged: (show) => ref
                                .read(hideBalancesProvider.notifier)
                                .state = !show,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),

                    // 2. Category Icon Tabs with Gold Underline
                    Container(
                      padding: const EdgeInsets.only(top: 10),
                      decoration: BoxDecoration(
                        color: isDark ? AppColors.darkSurface : Colors.white,
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(
                          color: isDark
                              ? AppColors.darkBorder
                              : AppColors.lightBorder,
                        ),
                      ),
                      child: SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                        child: Row(
                          children: _tabs.map((tab) {
                            final active = _selectedTab == tab.$1;
                            return InkWell(
                              onTap: () =>
                                  setState(() => _selectedTab = tab.$1),
                              borderRadius: BorderRadius.circular(12),
                              child: Container(
                                width: 74,
                                padding:
                                    const EdgeInsets.fromLTRB(4, 4, 4, 8),
                                decoration: BoxDecoration(
                                  border: Border(
                                    bottom: BorderSide(
                                      color: active
                                          ? AppColors.gold
                                          : Colors.transparent,
                                      width: 3,
                                    ),
                                  ),
                                ),
                                child: Column(
                                  children: [
                                    Container(
                                      width: 38,
                                      height: 38,
                                      decoration: BoxDecoration(
                                        color: active
                                            ? tab.$3.withValues(alpha: 0.16)
                                            : (isDark
                                                ? AppColors.darkSurfaceElevated
                                                : const Color(0xFFF0F5FB)),
                                        borderRadius: BorderRadius.circular(12),
                                      ),
                                      child: Center(
                                        child: IconCatalog.buildIcon(
                                          tab.$2,
                                          size: 20,
                                          color: active
                                              ? tab.$3
                                              : Theme.of(context)
                                                  .colorScheme
                                                  .onSurfaceVariant,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(height: 6),
                                    Text(
                                      CardStyleCatalog.localizedCardType(
                                        tab.$1,
                                        isEn: s.isEn,
                                      ),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 11.5,
                                        fontWeight: active
                                            ? FontWeight.w800
                                            : FontWeight.w600,
                                        color: active
                                            ? (isDark
                                                ? Colors.white
                                                : const Color(0xFF0E223D))
                                            : Theme.of(context)
                                                .colorScheme
                                                .onSurfaceVariant,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            );
                          }).toList(),
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),

                    // 3. Info jumlah terpilih + Pilih Semua
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            s.tr(
                              '${selected.length} dompet yang Anda pilih akan ditampilkan di Beranda.',
                              '${selected.length} selected wallets will appear on Home.',
                            ),
                            style: TextStyle(
                              fontSize: 12.5,
                              color: Theme.of(context)
                                  .colorScheme
                                  .onSurfaceVariant,
                            ),
                          ),
                        ),
                        TextButton(
                          onPressed: () {
                            setState(() {
                              if (selected.length == balances.length) {
                                _draftSelectedIds = balances.isNotEmpty
                                    ? {balances.first.paymentMethod.id}
                                    : <int>{};
                              } else {
                                _draftSelectedIds = balances
                                    .map((b) => b.paymentMethod.id)
                                    .toSet();
                              }
                            });
                          },
                          child: Text(
                            selected.length == balances.length
                                ? s.tr('Sisakan 1', 'Keep 1')
                                : s.tr('Pilih Semua', 'Select All'),
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      _selectedTab == 'Semua'
                          ? s.tr('Semua Dompet Keuangan', 'All Wallets')
                          : s.tr(
                              'Kategori $_selectedTab',
                              '${CardStyleCatalog.localizedCardType(_selectedTab, isEn: true)} Category',
                            ),
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 15,
                      ),
                    ),
                    const SizedBox(height: 10),

                    if (filtered.isEmpty)
                      Container(
                        padding: const EdgeInsets.all(24),
                        decoration: BoxDecoration(
                          color: isDark ? AppColors.darkSurface : Colors.white,
                          borderRadius: BorderRadius.circular(18),
                          border: Border.all(
                            color: isDark
                                ? AppColors.darkBorder
                                : AppColors.lightBorder,
                          ),
                        ),
                        child: Center(
                          child: Text(
                            s.tr(
                              'Belum ada dompet bertipe $_selectedTab.',
                              'No ${CardStyleCatalog.localizedCardType(_selectedTab, isEn: true)} wallets yet.',
                            ),
                            style: TextStyle(
                              color: Theme.of(context)
                                  .colorScheme
                                  .onSurfaceVariant,
                            ),
                          ),
                        ),
                      )
                    else
                      ...filtered.map((b) {
                        final pm = b.paymentMethod;
                        final isChecked = selected.contains(pm.id);
                        return Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: Material(
                            color:
                                isDark ? AppColors.darkSurface : Colors.white,
                            borderRadius: BorderRadius.circular(18),
                            child: InkWell(
                              borderRadius: BorderRadius.circular(18),
                              onTap: () {
                                setState(() {
                                  final next = Set<int>.from(selected);
                                  if (isChecked) {
                                    next.remove(pm.id);
                                  } else {
                                    next.add(pm.id);
                                  }
                                  _draftSelectedIds = next;
                                });
                              },
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 12, vertical: 14),
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(18),
                                  border: Border.all(
                                    color: isChecked
                                        ? AppColors.primary
                                        : (isDark
                                            ? AppColors.darkBorder
                                            : AppColors.lightBorder),
                                    width: isChecked ? 1.5 : 1,
                                  ),
                                ),
                                child: Row(
                                  children: [
                                    Checkbox(
                                      value: isChecked,
                                      activeColor: AppColors.primary,
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(5),
                                      ),
                                      onChanged: (val) {
                                        setState(() {
                                          final next = Set<int>.from(selected);
                                          if (val == true) {
                                            next.add(pm.id);
                                          } else {
                                            next.remove(pm.id);
                                          }
                                          _draftSelectedIds = next;
                                        });
                                      },
                                    ),
                                    const SizedBox(width: 4),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            pm.name,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(
                                              fontWeight: FontWeight.w800,
                                              fontSize: 14.5,
                                            ),
                                          ),
                                          const SizedBox(height: 2),
                                          Text(
                                            s.tr(
                                              '${pm.cardType} • Sejak ${Formatters.dateSlashFromIso(pm.initialBalanceDate)}',
                                              '${CardStyleCatalog.localizedCardType(pm.cardType, isEn: true)} • Since ${Formatters.dateSlashFromIso(pm.initialBalanceDate)}',
                                            ),
                                            style: TextStyle(
                                              fontSize: 11.5,
                                              color: Theme.of(context)
                                                  .colorScheme
                                                  .onSurfaceVariant,
                                            ),
                                          ),
                                          const SizedBox(height: 5),
                                          Text(
                                            hideBalances
                                                ? 'Rp •••••••'
                                                : Formatters.rupiah(
                                                    b.realBalance),
                                            style: TextStyle(
                                              fontWeight: FontWeight.w800,
                                              fontSize: 14,
                                              color: isDark
                                                  ? Colors.white
                                                  : const Color(0xFF0E223D),
                                              fontFeatures: const [
                                                FontFeature.tabularFigures()
                                              ],
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    const SizedBox(width: 10),
                                    PaymentBankCardMini(
                                      cardStyleId: pm.cardStyle,
                                      cardType: pm.cardType,
                                      customImagePath: pm.customImagePath,
                                      topLabel: pm.cardTopLabel,
                                      badgeLabel: pm.cardBadgeLabel,
                                      width: 74,
                                      height: 46,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        );
                      }),
                  ],
                ),
              ),

              // Bottom Sticky Save Button (ala Livin' #3)
              Container(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
                decoration: BoxDecoration(
                  color: isDark ? AppColors.darkSurface : Colors.white,
                  border: Border(
                    top: BorderSide(
                      color: isDark
                          ? AppColors.darkBorder
                          : AppColors.lightBorder,
                    ),
                  ),
                ),
                child: SafeArea(
                  top: false,
                  child: SizedBox(
                    width: double.infinity,
                    height: 50,
                    child: FilledButton(
                      style: FilledButton.styleFrom(
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(25),
                        ),
                      ),
                      onPressed: selected.isEmpty
                          ? null
                          : () async {
                              final saveSet =
                                  selected.length == balances.length
                                      ? null
                                      : selected;
                              await ref
                                  .read(pinnedHomeAccountIdsProvider.notifier)
                                  .setPinnedIds(saveSet);
                                if (context.mounted) {
                                  Navigator.of(context).pop();
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(
                                      content: Text(
                                        s.tr(
                                          'Tampilan dompet di Beranda disimpan',
                                          'Home wallet display saved',
                                        ),
                                      ),
                                    ),
                                  );
                                }
                              },
                        child: Text(s.tr('Simpan', 'Save')),
                      ),
                    ),
                  ),
                ),
              ],
            );
          },
          loading: () => const Center(child: FimoLogoLoader(width: 88)),
          error: (e, _) => Center(
            child: Text(s.tr('Gagal memuat: $e', 'Failed to load: $e')),
          ),
      ),
    );
  }
}
