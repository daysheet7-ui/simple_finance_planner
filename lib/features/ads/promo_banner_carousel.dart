import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../providers/ads_providers.dart';
import '../../providers/app_providers.dart';
import '../../services/ads_service.dart';

/// Carousel banner iklan horizontal untuk halaman Profil:
/// - Hanya tampil ketika perangkat ONLINE dan server `wms.daysheet.id` mengirim iklan aktif.
/// - Urutan: dari KIRI terbesar/terbaru hingga ke KANAN terlama.
/// - Gaya modern dengan kartu berikutnya sedikit mengintip di tepi kiri-kanan (viewportFraction 0.88).
class PromoBannerCarousel extends ConsumerStatefulWidget {
  const PromoBannerCarousel({super.key});

  @override
  ConsumerState<PromoBannerCarousel> createState() =>
      _PromoBannerCarouselState();
}

class _PromoBannerCarouselState extends ConsumerState<PromoBannerCarousel> {
  late final PageController _pageCtrl;
  int _activeIndex = 0;

  @override
  void initState() {
    super.initState();
    _pageCtrl = PageController(viewportFraction: 0.88);
  }

  @override
  void dispose() {
    _pageCtrl.dispose();
    super.dispose();
  }

  Future<void> _onTapAd(PromoAdItem ad) async {
    if (ad.actionUrl != null) {
      await AdsService.openAdUrl(ad.actionUrl);
      return;
    }
    if (!mounted) return;
    await showPromoAdDetailSheet(context, ref, ad);
  }

  @override
  Widget build(BuildContext context) {
    final adsAsync = ref.watch(promoAdsProvider);
    final feed = adsAsync.valueOrNull;
    if (feed == null || !feed.isOnline) {
      return const SizedBox.shrink();
    }
    final banners = feed.bannerItems;
    if (banners.isEmpty) {
      return const SizedBox.shrink();
    }

    final safeIndex = _activeIndex.clamp(0, banners.length - 1);
    final screenW = MediaQuery.sizeOf(context).width;
    final bannerHeight = (screenW * 0.34).clamp(124.0, 168.0);

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          height: bannerHeight,
          child: PageView.builder(
            controller: _pageCtrl,
            itemCount: banners.length,
            onPageChanged: (idx) => setState(() => _activeIndex = idx),
            itemBuilder: (context, idx) {
              final ad = banners[idx];
              return Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6),
                child: _PromoBannerCard(
                  ad: ad,
                  onTap: () => _onTapAd(ad),
                ),
              );
            },
          ),
        ),
        if (banners.length > 1) ...[
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: List<Widget>.generate(banners.length, (i) {
              final selected = i == safeIndex;
              return AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                margin: const EdgeInsets.symmetric(horizontal: 3),
                height: 5.5,
                width: selected ? 18 : 5.5,
                decoration: BoxDecoration(
                  color: selected
                      ? Colors.white
                      : Colors.white.withValues(alpha: 0.45),
                  borderRadius: BorderRadius.circular(99),
                ),
              );
            }),
          ),
        ],
      ],
    );
  }
}

class _PromoBannerCard extends StatelessWidget {
  const _PromoBannerCard({
    required this.ad,
    required this.onTap,
  });

  final PromoAdItem ad;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final hasImage = ad.bannerImageUrl != null;
    return Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(20),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                Color(0xFF0EA67B),
                Color(0xFF14B8A6),
                Color(0xFF0EA5E9),
              ],
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.14),
                blurRadius: 12,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: hasImage
              ? Stack(
                  fit: StackFit.expand,
                  children: [
                    Image.network(
                      ad.bannerImageUrl!,
                      fit: BoxFit.cover,
                      filterQuality: FilterQuality.high,
                      errorBuilder: (_, _, _) => _FallbackBannerBody(ad: ad),
                      loadingBuilder: (context, child, progress) {
                        if (progress == null) return child;
                        return _FallbackBannerBody(ad: ad);
                      },
                    ),
                    // Label tipis di pojok kanan atas agar tetap jelas ini info promo
                    Positioned(
                      top: 8,
                      right: 10,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 2.5,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.42),
                          borderRadius: BorderRadius.circular(99),
                        ),
                        child: Text(
                          ad.badge ?? 'Info',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 9.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                  ],
                )
              : _FallbackBannerBody(ad: ad),
        ),
      ),
    );
  }
}

class _FallbackBannerBody extends StatelessWidget {
  const _FallbackBannerBody({required this.ad});

  final PromoAdItem ad;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.24),
                  borderRadius: BorderRadius.circular(99),
                ),
                child: Text(
                  ad.badge ?? 'Promo',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              const Spacer(),
              Text(
                Formatters.dateShort(ad.publishedAt),
                style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.85),
                  fontSize: 10.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            ad.title,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 15,
              fontWeight: FontWeight.w800,
              height: 1.2,
            ),
          ),
          if (ad.description.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              ad.description,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: Colors.white.withValues(alpha: 0.90),
                fontSize: 11.5,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Bottom sheet detail iklan ketika banner tanpa tautan luar diklik.
Future<void> showPromoAdDetailSheet(
  BuildContext context,
  WidgetRef ref,
  PromoAdItem ad,
) async {
  final s = ref.read(appStringsProvider);
  final isDark = Theme.of(context).brightness == Brightness.dark;

  await showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    backgroundColor: isDark ? AppColors.darkSurface : Colors.white,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
    ),
    builder: (ctx) => SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (ad.bannerImageUrl != null) ...[
              ClipRRect(
                borderRadius: BorderRadius.circular(18),
                child: AspectRatio(
                  aspectRatio: 2.35,
                  child: Image.network(
                    ad.bannerImageUrl!,
                    fit: BoxFit.cover,
                    errorBuilder: (_, _, _) => const SizedBox.shrink(),
                  ),
                ),
              ),
              const SizedBox(height: 14),
            ],
            Row(
              children: [
                if (ad.badge != null) ...[
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                    decoration: BoxDecoration(
                      color: AppColors.primary.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(99),
                    ),
                    child: Text(
                      ad.badge!,
                      style: const TextStyle(
                        color: AppColors.primary,
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                ],
                Icon(
                  Icons.calendar_today_rounded,
                  size: 13,
                  color: Theme.of(ctx).colorScheme.onSurfaceVariant,
                ),
                const SizedBox(width: 5),
                Text(
                  s.tr(
                    'Dipublikasikan ${Formatters.dateShort(ad.publishedAt)}',
                    'Published ${Formatters.dateShort(ad.publishedAt)}',
                  ),
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: Theme.of(ctx).colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              ad.title,
              style: const TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w800,
                letterSpacing: -0.3,
              ),
            ),
            if (ad.description.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(
                ad.description,
                style: TextStyle(
                  fontSize: 13.5,
                  height: 1.45,
                  color: Theme.of(ctx).colorScheme.onSurfaceVariant,
                ),
              ),
            ],
            const SizedBox(height: 18),
            if (ad.actionUrl != null)
              FilledButton.icon(
                onPressed: () async {
                  Navigator.pop(ctx);
                  await AdsService.openAdUrl(ad.actionUrl);
                },
                icon: const Icon(Icons.open_in_new_rounded, size: 18),
                label: Text(
                  ad.actionLabel ?? s.tr('Cek di sini', 'Check it out'),
                ),
              )
            else
              FilledButton(
                onPressed: () => Navigator.pop(ctx),
                child: Text(s.tr('Tutup', 'Close')),
              ),
          ],
        ),
      ),
    ),
  );
}
