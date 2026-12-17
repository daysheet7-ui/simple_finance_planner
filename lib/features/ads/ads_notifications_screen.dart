import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/responsive/responsive_layout.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/fimo_logo_loader.dart';
import '../../providers/ads_providers.dart';
import '../../providers/app_providers.dart';
import '../../services/ads_service.dart';
import 'promo_banner_carousel.dart';

/// Halaman Notifikasi Iklan & Info Promo dari `wms.daysheet.id`.
/// - Hanya tampil saat perangkat online (menampilkan info ramah jika offline).
/// - Diurutkan dari TERBESAR/TERBARU ke TERKECIL/TERLAMA beserta tanggal publikasi.
class AdsNotificationsScreen extends ConsumerStatefulWidget {
  const AdsNotificationsScreen({super.key});

  @override
  ConsumerState<AdsNotificationsScreen> createState() =>
      _AdsNotificationsScreenState();
}

class _AdsNotificationsScreenState
    extends ConsumerState<AdsNotificationsScreen> {
  void _markLoadedAsSeen(AdsFeedResult? feed) {
    if (feed == null || !feed.isOnline || feed.notificationItems.isEmpty) {
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      ref
          .read(seenAdIdsProvider.notifier)
          .markAllSeen(feed.notificationItems.map((e) => e.id));
    });
  }

  Future<void> _refresh() async {
    ref.read(adsRefreshRevisionProvider.notifier).state++;
    await ref.read(promoAdsProvider.future);
  }

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(appStringsProvider);
    final adsAsync = ref.watch(promoAdsProvider);
    final hPad = ResponsiveLayout.horizontalPadding(context);

    adsAsync.whenData(_markLoadedAsSeen);

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: AppColors.pageBackdropGradient(context),
        ),
        child: Scaffold(
          backgroundColor: Colors.transparent,
          appBar: AppBar(
            backgroundColor: Colors.transparent,
            foregroundColor: Colors.white,
            iconTheme: const IconThemeData(color: Colors.white),
            titleTextStyle: const TextStyle(
              fontFamily: 'Inter',
              fontSize: 20,
              fontWeight: FontWeight.w800,
              color: Colors.white,
              letterSpacing: -0.4,
            ),
            title: Text(s.tr('Notifikasi & Promo', 'Notifications & Promos')),
            actions: [
              IconButton(
                tooltip: s.tr('Muat ulang', 'Refresh'),
                onPressed: _refresh,
                icon: const Icon(Icons.refresh_rounded),
              ),
            ],
          ),
          body: RefreshIndicator(
            onRefresh: _refresh,
            child: adsAsync.when(
              loading: () => Center(
                child: FimoLogoLoader(
                  width: 92,
                  color: Colors.white,
                  message: s.tr('Memuat info terbaru...', 'Loading updates...'),
                ),
              ),
              error: (_, _) => _EmptyStateCard(
                icon: Icons.wifi_off_rounded,
                title: s.tr(
                  'Tidak dapat memuat notifikasi',
                  'Unable to load notifications',
                ),
                subtitle: s.tr(
                  'Periksa koneksi internet Anda lalu tarik ke bawah untuk mencoba lagi.',
                  'Check your internet connection and pull down to retry.',
                ),
              ),
              data: (feed) {
                if (!feed.isOnline) {
                  return _EmptyStateCard(
                    icon: Icons.cloud_off_rounded,
                    title: s.tr('Sedang Offline', 'You are Offline'),
                    subtitle: s.tr(
                      'Notifikasi promo & info hanya muncul saat internet / data seluler aktif.',
                      'Promos & notifications only appear when Wi-Fi or mobile data is active.',
                    ),
                  );
                }

                final items = feed.notificationItems;
                if (items.isEmpty) {
                  return _EmptyStateCard(
                    icon: Icons.notifications_none_rounded,
                    title: s.tr(
                      'Belum Ada Info & Promo',
                      'No Promos Yet',
                    ),
                    subtitle: s.tr(
                      'Info terbaru dan penawaran menarik dari fimo by daysheet akan muncul di sini.',
                      'Latest updates and offers from fimo by daysheet will appear here.',
                    ),
                  );
                }

                return ListView.separated(
                  physics: const AlwaysScrollableScrollPhysics(
                    parent: ClampingScrollPhysics(),
                  ),
                  padding: EdgeInsets.fromLTRB(hPad, 8, hPad, 32),
                  itemCount: items.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 12),
                  itemBuilder: (context, idx) {
                    final ad = items[idx];
                    return Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 760),
                        child: _AdNotificationCard(
                          ad: ad,
                          onTap: () async {
                            if (ad.actionUrl != null) {
                              await AdsService.openAdUrl(ad.actionUrl);
                            } else {
                              await showPromoAdDetailSheet(context, ref, ad);
                            }
                          },
                        ),
                      ),
                    );
                  },
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

class _AdNotificationCard extends ConsumerWidget {
  const _AdNotificationCard({
    required this.ad,
    required this.onTap,
  });

  final PromoAdItem ad;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(appStringsProvider);
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Baris Tanggal Publish & Badge Promo
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 3.5,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.primary.withValues(
                        alpha: isDark ? 0.24 : 0.12,
                      ),
                      borderRadius: BorderRadius.circular(99),
                    ),
                    child: Text(
                      ad.badge ?? s.tr('Promo', 'Promo'),
                      style: TextStyle(
                        color: isDark
                            ? AppColors.primaryLight
                            : AppColors.primaryDeep,
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  const Spacer(),
                  Icon(
                    Icons.calendar_today_rounded,
                    size: 13,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                  const SizedBox(width: 5),
                  Text(
                    Formatters.dateShort(ad.publishedAt),
                    style: TextStyle(
                      fontSize: 11.8,
                      fontWeight: FontWeight.w700,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
              if (ad.bannerImageUrl != null) ...[
                const SizedBox(height: 11),
                ClipRRect(
                  borderRadius: BorderRadius.circular(14),
                  child: AspectRatio(
                    aspectRatio: 2.35,
                    child: Image.network(
                      ad.bannerImageUrl!,
                      fit: BoxFit.cover,
                      filterQuality: FilterQuality.high,
                      errorBuilder: (_, _, _) => const SizedBox.shrink(),
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 11),
              Text(
                ad.title,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.25,
                ),
              ),
              if (ad.description.isNotEmpty) ...[
                const SizedBox(height: 5),
                Text(
                  ad.description,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                    height: 1.4,
                    fontSize: 13,
                  ),
                ),
              ],
              if (ad.actionUrl != null) ...[
                const SizedBox(height: 12),
                Align(
                  alignment: Alignment.centerRight,
                  child: FilledButton.tonalIcon(
                    style: FilledButton.styleFrom(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 8,
                      ),
                      visualDensity: VisualDensity.compact,
                    ),
                    onPressed: onTap,
                    icon: const Icon(Icons.open_in_new_rounded, size: 15),
                    label: Text(
                      ad.actionLabel ?? s.tr('Cek di sini', 'Learn more'),
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _EmptyStateCard extends StatelessWidget {
  const _EmptyStateCard({
    required this.icon,
    required this.title,
    required this.subtitle,
  });

  final IconData icon;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.all(24),
      children: [
        const SizedBox(height: 60),
        Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Card(
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 22,
                  vertical: 28,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 56,
                      height: 56,
                      decoration: BoxDecoration(
                        color: AppColors.primary.withValues(alpha: 0.12),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(icon, color: AppColors.primary, size: 28),
                    ),
                    const SizedBox(height: 14),
                    Text(
                      title,
                      textAlign: TextAlign.center,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      subtitle,
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                        height: 1.45,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
