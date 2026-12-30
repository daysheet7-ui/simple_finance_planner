import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../providers/ads_providers.dart';
import '../../providers/app_providers.dart';
import '../../services/ads_service.dart';

/// Carousel banner iklan otomatis ala Shopee untuk halaman Profil:
/// - Hanya tampil ketika perangkat ONLINE dan server `wms.daysheet.id` mengirim iklan aktif.
/// - Urutan: dari KIRI terbesar/terbaru hingga ke KANAN terlama.
/// - Mode Portrait (`portraitMode: true`, default): kartu vertikal di sebelah kiri Data Utama,
///   bergeser otomatis (auto-slide), mulus menyambung tanpa celah/pembatas antar gambar,
///   dan indikator titik mungil di bagian bawah.
class PromoBannerCarousel extends ConsumerStatefulWidget {
  const PromoBannerCarousel({
    super.key,
    this.portraitMode = true,
    this.height,
    this.autoSlideInterval = const Duration(seconds: 4),
  });

  final bool portraitMode;
  final double? height;
  final Duration autoSlideInterval;

  @override
  ConsumerState<PromoBannerCarousel> createState() =>
      _PromoBannerCarouselState();
}

class _PromoBannerCarouselState extends ConsumerState<PromoBannerCarousel>
    with WidgetsBindingObserver {
  static const int _loopBaseMultiplier = 500;

  PageController? _pageCtrl;
  Timer? _autoSlideTimer;
  int _activeRealIndex = 0;
  int _trackedBannerCount = 0;
  bool _userDragging = false;
  bool _appResumed = true;
  bool _isVisibleTab = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final resumed = state == AppLifecycleState.resumed;
    if (_appResumed == resumed) return;
    _appResumed = resumed;
    if (resumed && _isVisibleTab && _trackedBannerCount > 1) {
      _restartAutoSlide(_trackedBannerCount);
    } else {
      _stopAutoSlide();
    }
  }

  void _ensureController(int count, {required bool isVisibleTab}) {
    final visibilityChanged = _isVisibleTab != isVisibleTab;
    _isVisibleTab = isVisibleTab;

    if (count == _trackedBannerCount && _pageCtrl != null) {
      if (visibilityChanged) {
        if (isVisibleTab && _appResumed && count > 1) {
          _restartAutoSlide(count);
        } else {
          _stopAutoSlide();
        }
      }
      return;
    }
    _trackedBannerCount = count;
    _activeRealIndex = 0;
    _pageCtrl?.dispose();
    if (count <= 0) {
      _pageCtrl = null;
      _stopAutoSlide();
      return;
    }
    final initialPage = count > 1 ? count * _loopBaseMultiplier : 0;
    _pageCtrl = PageController(
      initialPage: initialPage,
      viewportFraction: 1.0,
    );
    if (isVisibleTab && _appResumed) {
      _restartAutoSlide(count);
    } else {
      _stopAutoSlide();
    }
  }

  void _restartAutoSlide(int count) {
    _stopAutoSlide();
    if (count <= 1 || !_appResumed || !_isVisibleTab) return;
    _autoSlideTimer = Timer.periodic(widget.autoSlideInterval, (_) {
      if (!mounted || _userDragging || !_appResumed || !_isVisibleTab) return;
      final ctrl = _pageCtrl;
      if (ctrl == null || !ctrl.hasClients) return;
      final currentPage =
          ctrl.page?.round() ?? ctrl.initialPage;
      ctrl.animateToPage(
        currentPage + 1,
        duration: const Duration(milliseconds: 460),
        curve: Curves.easeInOutCubic,
      );
    });
  }

  void _stopAutoSlide() {
    _autoSlideTimer?.cancel();
    _autoSlideTimer = null;
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _stopAutoSlide();
    _pageCtrl?.dispose();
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
    final isProfileTabActive = ref.watch(selectedNavIndexProvider) == 3;
    final adsAsync = ref.watch(promoAdsProvider);
    final feed = adsAsync.valueOrNull;
    if (feed == null || !feed.isOnline) {
      _ensureController(0, isVisibleTab: isProfileTabActive);
      return const SizedBox.shrink();
    }
    final banners = feed.bannerItems;
    if (banners.isEmpty) {
      _ensureController(0, isVisibleTab: isProfileTabActive);
      return const SizedBox.shrink();
    }

    _ensureController(banners.length, isVisibleTab: isProfileTabActive);
    final ctrl = _pageCtrl!;
    final safeIndex = _activeRealIndex.clamp(0, banners.length - 1);
    final resolvedHeight = widget.height ??
        (widget.portraitMode
            ? 232.0
            : (MediaQuery.sizeOf(context).width * 0.34).clamp(124.0, 168.0));

    return Listener(
      onPointerDown: (_) => _userDragging = true,
      onPointerUp: (_) => _userDragging = false,
      onPointerCancel: (_) => _userDragging = false,
      child: Container(
        height: resolvedHeight,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(20),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.14),
              blurRadius: 12,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(20),
          child: Stack(
            fit: StackFit.expand,
            children: [
              // Seamless edge-to-edge PageView: ZERO gap/border/pembatas antar slide ala Shopee
              // itemCount: null saat >1 banner memakai infinite PageView tanpa galat floating-point itemExtent*count
              PageView.builder(
                controller: ctrl,
                padEnds: false,
                itemCount: banners.length > 1 ? null : 1,
                onPageChanged: (pageIdx) {
                  final realIdx = pageIdx % banners.length;
                  if (realIdx != _activeRealIndex && mounted) {
                    setState(() => _activeRealIndex = realIdx);
                  }
                },
                itemBuilder: (context, pageIdx) {
                  final ad = banners[pageIdx % banners.length];
                  return _PromoBannerSlide(
                    ad: ad,
                    portraitMode: widget.portraitMode,
                    onTap: () => _onTapAd(ad),
                  );
                },
              ),

              // Indikator titik mungil di bawah (menyatu di atas gambar ala Shopee)
              if (banners.length > 1)
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  child: IgnorePointer(
                    child: Container(
                      padding: const EdgeInsets.only(top: 18, bottom: 8),
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [
                            Colors.transparent,
                            Colors.black.withValues(alpha: 0.36),
                          ],
                        ),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: List<Widget>.generate(banners.length, (i) {
                          final selected = i == safeIndex;
                          return AnimatedContainer(
                            duration: const Duration(milliseconds: 220),
                            margin: const EdgeInsets.symmetric(horizontal: 2.5),
                            height: 5.5,
                            width: selected ? 14 : 5.5,
                            decoration: BoxDecoration(
                              color: selected
                                  ? Colors.white
                                  : Colors.white.withValues(alpha: 0.50),
                              borderRadius: BorderRadius.circular(99),
                            ),
                          );
                        }),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PromoBannerSlide extends StatelessWidget {
  const _PromoBannerSlide({
    required this.ad,
    required this.portraitMode,
    required this.onTap,
  });

  final PromoAdItem ad;
  final bool portraitMode;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final hasImage = ad.bannerImageUrl != null;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        child: Container(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                Color(0xFF0EA67B),
                Color(0xFF14B8A6),
                Color(0xFF0EA5E9),
              ],
            ),
          ),
          child: hasImage
              ? Stack(
                  fit: StackFit.expand,
                  children: [
                    Image.network(
                      ad.bannerImageUrl!,
                      fit: BoxFit.cover,
                      width: double.infinity,
                      height: double.infinity,
                      filterQuality: FilterQuality.high,
                      errorBuilder: (_, _, _) => _FallbackBannerBody(
                        ad: ad,
                        portraitMode: portraitMode,
                      ),
                      loadingBuilder: (context, child, progress) {
                        if (progress == null) return child;
                        return _FallbackBannerBody(
                          ad: ad,
                          portraitMode: portraitMode,
                        );
                      },
                    ),
                    // Label tipis di pojok kanan atas agar jelas ini promo/info
                    Positioned(
                      top: 8,
                      right: 8,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 2.5,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.44),
                          borderRadius: BorderRadius.circular(99),
                        ),
                        child: Text(
                          ad.badge ?? 'Info',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 10.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                  ],
                )
              : _FallbackBannerBody(ad: ad, portraitMode: portraitMode),
        ),
      ),
    );
  }
}

class _FallbackBannerBody extends StatelessWidget {
  const _FallbackBannerBody({
    required this.ad,
    required this.portraitMode,
  });

  final PromoAdItem ad;
  final bool portraitMode;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(
        portraitMode ? 12 : 16,
        portraitMode ? 12 : 14,
        portraitMode ? 12 : 16,
        portraitMode ? 24 : 14,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment:
            portraitMode ? MainAxisAlignment.spaceBetween : MainAxisAlignment.center,
        children: [
          Row(
            children: [
              Flexible(
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.24),
                    borderRadius: BorderRadius.circular(99),
                  ),
                    child: Text(
                      ad.badge ?? 'Promo',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 10.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ),
                if (!portraitMode) ...[
                  const Spacer(),
                  Text(
                    Formatters.dateShort(ad.publishedAt),
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.85),
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ],
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  ad.title,
                  maxLines: portraitMode ? 4 : 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                    height: 1.25,
                  ),
                ),
                if (ad.description.isNotEmpty) ...[
                  const SizedBox(height: 5),
                  Text(
                    ad.description,
                    maxLines: portraitMode ? 3 : 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.90),
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                      height: 1.3,
                    ),
                  ),
                ],
              if (portraitMode) ...[
                const SizedBox(height: 6),
                Text(
                  Formatters.dateShort(ad.publishedAt),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.80),
                    fontSize: 9.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ],
          ),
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
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 340),
                  child: Image.network(
                    ad.bannerImageUrl!,
                    fit: BoxFit.contain,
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
                      style: TextStyle(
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
                    'Dipublikasikan ${Formatters.dateShort(ad.publishedAt, isEn: false)}',
                    'Published ${Formatters.dateShort(ad.publishedAt, isEn: true)}',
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
