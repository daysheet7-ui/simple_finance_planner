import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/config/app_plan.dart';
import '../../core/l10n/app_strings.dart';
import '../../core/widgets/pro_upgrade_sheet.dart';
import '../../providers/app_providers.dart';
import '../../services/reset_undo_service.dart';

/// Onboarding 2 tahap yang tampil 1x saat aplikasi pertama kali dibuka pasca-install:
/// - Tahap 1: Story carousel modern 2 slide (gaya clean white fintech + toggle bahasa ID/EN + progress bar cerita)
/// - Tahap 2: Layar personalisasi nama panggilan (putih bersih kontras tinggi, bisa isi nama atau langsung Lewati)
class OnboardingScreen extends ConsumerStatefulWidget {
  const OnboardingScreen({
    super.key,
    required this.onCompleted,
    this.isActive = true,
  });

  final VoidCallback onCompleted;
  final bool isActive;

  @override
  ConsumerState<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends ConsumerState<OnboardingScreen>
    with SingleTickerProviderStateMixin {
  static const int _slideCount = 3;
  static const Duration _storyDuration = Duration(milliseconds: 5200);

  // Palet Ocean Mint resmi (solid & selalu konsisten saat Onboarding / Reset Awal)
  static const Color _oceanPrimary = Color(0xFF0FA378);
  static const Color _oceanDeep = Color(0xFF0A7D5C);
  static const Color _oceanTint = Color(0xFFE3F7F0);
  static const Color _oceanSoftBg = Color(0xFFEAF8F3);
  static const Color _oceanBorder = Color(0xFFD5EDE4);

  late final PageController _pageCtrl;
  late final AnimationController _storyCtrl;
  late final TextEditingController _nameCtrl;
  late final FocusNode _nameFocusNode;

  int _currentSlide = 0;
  bool _showNameStep = false;
  bool _submitting = false;

  @override
  void initState() {
    super.initState();
    _pageCtrl = PageController();
    _storyCtrl = AnimationController(vsync: this, duration: _storyDuration)
      ..addStatusListener(_handleStoryCompleted);
    _nameFocusNode = FocusNode();

    final existingName = ref.read(userProfileProvider).displayName.trim();
    final initialText =
        (existingName.isNotEmpty && existingName != 'fimo by daysheet')
            ? existingName
            : '';
    _nameCtrl = TextEditingController(text: initialText)
      ..addListener(() {
        if (mounted) setState(() {});
      });

    if (widget.isActive) {
      _storyCtrl.forward();
    }
  }

  @override
  void didUpdateWidget(covariant OnboardingScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!oldWidget.isActive && widget.isActive && !_showNameStep) {
      _storyCtrl.forward(from: 0.0);
    } else if (oldWidget.isActive && !widget.isActive) {
      _storyCtrl.stop();
    }
  }

  void _handleStoryCompleted(AnimationStatus status) {
    if (status != AnimationStatus.completed || !mounted || _showNameStep) {
      return;
    }
    if (_currentSlide >= _slideCount - 1) {
      return;
    }
    final next = _currentSlide + 1;
    if (_pageCtrl.hasClients) {
      _pageCtrl.animateToPage(
        next,
        duration: const Duration(milliseconds: 360),
        curve: Curves.easeOutCubic,
      );
    }
  }

  void _onSlideChanged(int index) {
    if (!mounted) return;
    setState(() => _currentSlide = index);
    if (!_showNameStep) {
      _storyCtrl.forward(from: 0.0);
    }
  }

  void _jumpToSlide(int index) {
    final target = index.clamp(0, _slideCount - 1);
    if (_pageCtrl.hasClients) {
      _pageCtrl.animateToPage(
        target,
        duration: const Duration(milliseconds: 320),
        curve: Curves.easeOutCubic,
      );
    }
  }

  void _goToNameStep() {
    _storyCtrl.stop();
    setState(() => _showNameStep = true);
  }

  void _backToSlides() {
    _nameFocusNode.unfocus();
    setState(() => _showNameStep = false);
    _storyCtrl.forward(from: 0.0);
  }

  Future<void> _finishOnboarding({required bool saveName}) async {
    if (_submitting) return;
    setState(() => _submitting = true);
    _storyCtrl.stop();
    _nameFocusNode.unfocus();

    try {
      final typedName = _nameCtrl.text.trim();
      if (saveName && typedName.isNotEmpty) {
        await ref
            .read(userProfileProvider.notifier)
            .updateProfile(displayName: typedName);
      }
      await ref.read(onboardingCompletedProvider.notifier).markCompleted();
    } finally {
      if (mounted) {
        widget.onCompleted();
      }
    }
  }

  Future<void> _handleUndoReset(ResetUndoMeta meta) async {
    if (_submitting) return;
    _storyCtrl.stop();
    setState(() => _submitting = true);
    try {
      final restored = await showResetUndoRestoreDialog(
        context,
        ref,
        meta: meta,
      );
      if (!restored && mounted && !_showNameStep && widget.isActive) {
        _storyCtrl.forward(from: _storyCtrl.value);
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  Widget _buildUndoResetBanner(
    AppStrings s,
    ResetUndoMeta meta, {
    required bool isCompact,
  }) {
    final daysLeft = meta.remainingDaysAt(DateTime.now());
    return Padding(
      padding: EdgeInsets.fromLTRB(24, isCompact ? 8 : 12, 24, 0),
      child: Container(
        key: const Key('onboarding_undo_reset_banner'),
        padding: EdgeInsets.symmetric(
          horizontal: isCompact ? 10 : 12,
          vertical: isCompact ? 7 : 9,
        ),
        decoration: BoxDecoration(
          color: _oceanSoftBg,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: _oceanBorder),
        ),
        child: Row(
          children: [
            Container(
              width: 28,
              height: 28,
              decoration: BoxDecoration(
                color: _oceanPrimary.withValues(alpha: 0.14),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.history_rounded,
                size: 16,
                color: _oceanDeep,
              ),
            ),
            const SizedBox(width: 9),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    s.tr('Baru saja reset data?', 'Just reset your data?'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                      color: Color(0xFF0E1726),
                    ),
                  ),
                  Text(
                    s.tr(
                      '${meta.walletCount} dompet • ${meta.transactionCount} transaksi • $daysLeft hari',
                      '${meta.walletCount} wallets • ${meta.transactionCount} tx • ${daysLeft}d left',
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFF475569),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            FilledButton(
              key: const Key('onboarding_undo_reset_btn'),
              style: FilledButton.styleFrom(
                backgroundColor: _oceanPrimary,
                foregroundColor: Colors.white,
                visualDensity: VisualDensity.compact,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                padding: const EdgeInsets.symmetric(
                  horizontal: 11,
                  vertical: 7,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              onPressed: _submitting ? null : () => _handleUndoReset(meta),
              child: Text(
                s.tr('Undo', 'Undo'),
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  void dispose() {
    _storyCtrl.removeStatusListener(_handleStoryCompleted);
    _storyCtrl.dispose();
    _pageCtrl.dispose();
    _nameCtrl.dispose();
    _nameFocusNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(appStringsProvider);
    final lang = ref.watch(appLanguageProvider);

    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 360),
      switchInCurve: Curves.easeOutCubic,
      switchOutCurve: Curves.easeInCubic,
      transitionBuilder: (child, anim) {
        final offsetTween = Tween<Offset>(
          begin: const Offset(0.06, 0),
          end: Offset.zero,
        ).animate(anim);
        return FadeTransition(
          opacity: anim,
          child: SlideTransition(position: offsetTween, child: child),
        );
      },
      child: _showNameStep
          ? _buildNameStep(context, s)
          : _buildSlidesStep(context, s, lang),
    );
  }

  // ===========================================================================
  // TAHAP 1: STORY CAROUSEL FITUR (Clean White + ID/EN Toggle + Progress Bar)
  // ===========================================================================
  Widget _buildSlidesStep(
    BuildContext context,
    AppStrings s,
    AppLanguage lang,
  ) {
    final size = MediaQuery.sizeOf(context);
    final isCompact = size.width < 360 || size.height < 640;
    final undoMeta = ref.watch(resetUndoMetaProvider);

    final slides = <_OnboardingSlideData>[
      _OnboardingSlideData(
        title: s.tr(
          'Semua dompet, satu layar.',
          'All wallets, one screen.',
        ),
        subtitle: s.tr(
          'Pantau keluar-masuk uang dan cek semua saldomu kapan saja tanpa perlu pindah-pindah aplikasi.',
          'Track your cash flow and check every balance anytime without switching apps.',
        ),
        imageAsset: 'assets/images/onboard_wallet.jpg',
      ),
      _OnboardingSlideData(
        title: s.tr(
          'Data aman di HP, ekspor rekap mudah.',
          'Data safe on phone, easy statement export.',
        ),
        subtitle: s.tr(
          'Bisa digunakan meski tanpa koneksi internet. Mau simpan arsip? Cukup unduh PDF atau Excel.',
          'Works even without an internet connection. Need an archive? Simply download PDF or Excel.',
        ),
        imageAsset: 'assets/images/onboard_offline_report.jpg',
      ),
      _OnboardingSlideData(
        title: s.tr(
          'Coba gratis, atau naik ke Pro.',
          'Try for free, or upgrade to Pro.',
        ),
        subtitle: s.tr(
          'Paket Free gratis tanpa batas waktu dengan pembatasan di beberapa fitur. Upgrade ke Pro kapan saja untuk membuka semuanya.',
          'Free plan has no time limit with a few feature caps. Upgrade to Pro anytime to unlock everything.',
        ),
        isPlanSlide: true,
      ),
    ];
    final isLastSlide = _currentSlide >= _slideCount - 1;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      key: const ValueKey<String>('onboarding_slides_stage'),
      value: SystemUiOverlayStyle.dark,
      child: Scaffold(
        backgroundColor: Colors.white,
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 520),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Header: Logo fimo by daysheet + Toggle Bahasa ID/EN
                  Padding(
                    padding: EdgeInsets.fromLTRB(
                      24,
                      isCompact ? 12 : 18,
                      24,
                      isCompact ? 12 : 16,
                    ),
                    child: Row(
                      children: [
                        // Brand wordmark fimo by daysheet solid hijau Ocean Mint (tanpa gradasi)
                        Image.asset(
                          'assets/images/fimo_logotype.png',
                          key: const Key('onboarding_brand_logo'),
                          height: isCompact ? 30 : 35,
                          fit: BoxFit.contain,
                          color: _oceanPrimary,
                          colorBlendMode: BlendMode.srcIn,
                          filterQuality: FilterQuality.high,
                        ),
                        const Spacer(),
                        // Toggle Bahasa Pill ID / EN
                        _LanguagePillToggle(
                          language: lang,
                          onToggle: () {
                            final next = lang == AppLanguage.id
                                ? AppLanguage.en
                                : AppLanguage.id;
                            ref
                                .read(appLanguageProvider.notifier)
                                .setLanguage(next);
                          },
                        ),
                      ],
                    ),
                  ),

                  // Segmented Story Progress Bars
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 24),
                    child: AnimatedBuilder(
                      animation: _storyCtrl,
                      builder: (context, _) {
                        return Row(
                          children: List<Widget>.generate(_slideCount, (i) {
                            final double progress;
                            if (i < _currentSlide) {
                              progress = 1.0;
                            } else if (i == _currentSlide) {
                              progress = _storyCtrl.value.clamp(0.0, 1.0);
                            } else {
                              progress = 0.0;
                            }
                            return Expanded(
                              child: GestureDetector(
                                behavior: HitTestBehavior.opaque,
                                onTap: () => _jumpToSlide(i),
                                child: Padding(
                                  padding: EdgeInsets.only(
                                    right: i == _slideCount - 1 ? 0 : 8,
                                    top: 4,
                                    bottom: 4,
                                  ),
                                  child: ClipRRect(
                                    borderRadius: BorderRadius.circular(99),
                                    child: Container(
                                      height: 4.5,
                                      color: _oceanTint,
                                      alignment: Alignment.centerLeft,
                                      child: FractionallySizedBox(
                                        widthFactor: progress,
                                        child: Container(
                                          decoration: BoxDecoration(
                                            color: _oceanPrimary,
                                            borderRadius:
                                                BorderRadius.circular(99),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            );
                          }),
                        );
                      },
                    ),
                  ),

                  if (undoMeta != null)
                    _buildUndoResetBanner(s, undoMeta, isCompact: isCompact),

                  SizedBox(height: isCompact ? 12 : (undoMeta != null ? 16 : 28)),

                  // Carousel Konten 3 Slide
                  Expanded(
                    child: PageView.builder(
                      controller: _pageCtrl,
                      itemCount: slides.length,
                      onPageChanged: _onSlideChanged,
                      itemBuilder: (context, idx) {
                        final slide = slides[idx];
                        return Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 24),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                slide.title,
                                style: TextStyle(
                                  fontSize: isCompact ? 24 : 29,
                                  fontWeight: FontWeight.w800,
                                  color: const Color(0xFF0E1726),
                                  height: 1.18,
                                  letterSpacing: -0.7,
                                ),
                              ),
                              SizedBox(height: isCompact ? 10 : 14),
                              Text(
                                slide.subtitle,
                                style: TextStyle(
                                  fontSize: isCompact ? 13.5 : 15,
                                  fontWeight: FontWeight.w600,
                                  color: const Color(0xFF334155),
                                  height: 1.44,
                                ),
                              ),
                              SizedBox(height: isCompact ? 14 : 22),
                              Expanded(
                                child: slide.isPlanSlide
                                    ? _buildOnboardingPlanCards(
                                        s,
                                        isCompact: isCompact,
                                      )
                                    : Center(
                                        child: AspectRatio(
                                          aspectRatio: 4 / 3,
                                          child: Container(
                                            decoration: BoxDecoration(
                                              color: _oceanSoftBg,
                                              borderRadius:
                                                  BorderRadius.circular(24),
                                            ),
                                            clipBehavior: Clip.antiAlias,
                                            child: Image.asset(
                                              slide.imageAsset!,
                                              fit: BoxFit.cover,
                                              filterQuality: FilterQuality.high,
                                              gaplessPlayback: true,
                                            ),
                                          ),
                                        ),
                                      ),
                              ),
                              SizedBox(height: isCompact ? 12 : 20),
                            ],
                          ),
                        );
                      },
                    ),
                  ),

                  // Bottom CTA: Slide 1 = "Mulai" + "Lewati", Slide Terakhir = "Coba Gratis"
                  Padding(
                    padding: EdgeInsets.fromLTRB(
                      24,
                      4,
                      24,
                      isCompact ? 14 : 22,
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        SizedBox(
                          width: double.infinity,
                          height: isCompact ? 48 : 54,
                          child: FilledButton(
                            key: const Key('onboarding_start_btn'),
                            style: FilledButton.styleFrom(
                              backgroundColor: _oceanPrimary,
                              foregroundColor: Colors.white,
                              elevation: 0,
                              shape: const StadiumBorder(),
                              textStyle: const TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w800,
                                letterSpacing: -0.2,
                              ),
                            ),
                            onPressed: isLastSlide
                                ? _goToNameStep
                                : (_currentSlide == 0
                                    ? _goToNameStep
                                    : () => _jumpToSlide(_currentSlide + 1)),
                            child: Text(
                              isLastSlide
                                  ? s.tr(
                                      'Coba Gratis',
                                      'Try Free',
                                    )
                                  : (_currentSlide == 0
                                      ? s.tr('Mulai', 'Start')
                                      : s.tr('Lanjut', 'Next')),
                            ),
                          ),
                        ),
                        if (!isLastSlide) ...[
                          SizedBox(height: isCompact ? 10 : 14),
                          GestureDetector(
                            key: const Key('onboarding_slides_skip_btn'),
                            behavior: HitTestBehavior.opaque,
                            onTap: () => _finishOnboarding(saveName: false),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 4,
                              ),
                              child: Text(
                                s.tr('Lewati', 'Skip'),
                                style: const TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w800,
                                  color: _oceanPrimary,
                                ),
                              ),
                            ),
                          ),
                        ] else ...[
                          SizedBox(height: isCompact ? 8 : 12),
                          GestureDetector(
                            key: const Key('onboarding_view_pro_btn'),
                            behavior: HitTestBehavior.opaque,
                            onTap: () async {
                              _storyCtrl.stop();
                              await showProUpgradeSheet(context, ref);
                            },
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 4,
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(
                                    Icons.workspace_premium_rounded,
                                    size: 16,
                                    color: Color(0xFFD97706),
                                  ),
                                  const SizedBox(width: 5),
                                  Flexible(
                                    child: Text(
                                      s.tr(
                                        'Lihat Detail Paket Pro',
                                        'View Pro Plan Details',
                                      ),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontSize: 13.5,
                                        fontWeight: FontWeight.w800,
                                        color: _oceanPrimary,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  // ===========================================================================
  // TAHAP 2: PERSONALISASI NAMA PANGGILAN (Putih bersih, selaras & kontras tinggi)
  // ===========================================================================
  Widget _buildNameStep(BuildContext context, AppStrings s) {
    final size = MediaQuery.sizeOf(context);
    final isCompact = size.width < 360 || size.height < 640;
    final hasTypedName = _nameCtrl.text.trim().isNotEmpty;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      key: const ValueKey<String>('onboarding_name_stage'),
      value: SystemUiOverlayStyle.dark,
      child: Scaffold(
        resizeToAvoidBottomInset: true,
        backgroundColor: Colors.white,
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 520),
              child: CustomScrollView(
                physics: const ClampingScrollPhysics(),
                slivers: [
                  SliverFillRemaining(
                    hasScrollBody: false,
                    child: Padding(
                      padding: EdgeInsets.fromLTRB(
                        24,
                        isCompact ? 10 : 16,
                        24,
                        isCompact ? 16 : 24,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          // Baris Atas: Kembali ke slide + Tombol Lewati di kanan atas
                          Row(
                            children: [
                              IconButton(
                                tooltip: s.tr('Kembali', 'Back'),
                                style: IconButton.styleFrom(
                                  backgroundColor: _oceanSoftBg,
                                  foregroundColor: _oceanDeep,
                                ),
                                onPressed: _backToSlides,
                                icon: const Icon(
                                  Icons.arrow_back_ios_new_rounded,
                                  size: 18,
                                ),
                              ),
                              const Spacer(),
                              TextButton(
                                key: const Key('onboarding_name_skip_btn'),
                                style: TextButton.styleFrom(
                                  foregroundColor: _oceanDeep,
                                  backgroundColor: _oceanSoftBg,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 16,
                                    vertical: 8,
                                  ),
                                  shape: const StadiumBorder(),
                                ),
                                onPressed: _submitting
                                    ? null
                                    : () => _finishOnboarding(saveName: false),
                                child: Text(
                                  s.tr('Lewati', 'Skip'),
                                  style: const TextStyle(
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ],
                          ),

                          SizedBox(height: isCompact ? 18 : 28),

                          // Logo fimo by daysheet solid hijau Ocean Mint (tanpa gradasi)
                          Image.asset(
                            'assets/images/fimo_logotype.png',
                            key: const Key('onboarding_name_brand_logo'),
                            height: isCompact ? 34 : 42,
                            fit: BoxFit.contain,
                            color: _oceanPrimary,
                            colorBlendMode: BlendMode.srcIn,
                            filterQuality: FilterQuality.high,
                          ),

                          SizedBox(height: isCompact ? 14 : 20),

                          // Headline tegas kontras tinggi di atas latar putih bersih
                          Text(
                            s.tr(
                              'Atur batas belanja,\ncapai targetmu.',
                              'Set spending limits,\nreach your goals.',
                            ),
                            style: TextStyle(
                              color: const Color(0xFF0E1726),
                              fontSize: isCompact ? 27 : 33,
                              fontWeight: FontWeight.w800,
                              height: 1.15,
                              letterSpacing: -0.9,
                            ),
                          ),

                          const Spacer(),
                          SizedBox(height: isCompact ? 24 : 36),

                          // Bagian input nama panggilan di bawah (responsif saat keyboard muncul)
                          Text(
                            s.tr(
                              'Siapa nama panggilan kamu?',
                              'What should we call you?',
                            ),
                            style: const TextStyle(
                              color: Color(0xFF0E1726),
                              fontSize: 15.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 12),

                          TextField(
                            key: const Key('onboarding_name_input'),
                            controller: _nameCtrl,
                            focusNode: _nameFocusNode,
                            textCapitalization: TextCapitalization.words,
                            textInputAction: TextInputAction.done,
                            maxLength: 36,
                            style: TextStyle(
                              color: const Color(0xFF0E1726),
                              fontSize: isCompact ? 19 : 21,
                              fontWeight: FontWeight.w700,
                              letterSpacing: -0.3,
                            ),
                            cursorColor: _oceanPrimary,
                            decoration: InputDecoration(
                              counterText: '',
                              hintText: s.tr('Nama kamu', 'Your name'),
                              hintStyle: TextStyle(
                                color: const Color(0xFF64748B),
                                fontSize: isCompact ? 19 : 21,
                                fontWeight: FontWeight.w600,
                              ),
                              filled: true,
                              fillColor: _oceanSoftBg,
                              contentPadding: EdgeInsets.symmetric(
                                horizontal: 22,
                                vertical: isCompact ? 16 : 20,
                              ),
                              enabledBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(24),
                                borderSide: const BorderSide(
                                  color: _oceanBorder,
                                  width: 1.5,
                                ),
                              ),
                              focusedBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(24),
                                borderSide: const BorderSide(
                                  color: _oceanPrimary,
                                  width: 2.0,
                                ),
                              ),
                            ),
                            onSubmitted: (_) => _finishOnboarding(
                              saveName: _nameCtrl.text.trim().isNotEmpty,
                            ),
                          ),

                          const SizedBox(height: 12),

                          Text(
                            s.tr(
                              'Nama ini tampil di sapaan Beranda & profil kamu. Kamu bisa mengubahnya kapan saja di Pengaturan.',
                              'Shown on your Home greeting & profile. You can change it anytime in Settings.',
                            ),
                            style: const TextStyle(
                              color: Color(0xFF475569),
                              fontSize: 13,
                              height: 1.45,
                              fontWeight: FontWeight.w500,
                            ),
                          ),

                          SizedBox(height: isCompact ? 20 : 28),

                          // Tombol Lanjut (simpan nama) / Lewati jika kosong
                          SizedBox(
                            width: double.infinity,
                            height: isCompact ? 48 : 54,
                            child: FilledButton(
                              key: const Key('onboarding_continue_btn'),
                              style: FilledButton.styleFrom(
                                backgroundColor: hasTypedName
                                    ? _oceanPrimary
                                    : _oceanSoftBg,
                                foregroundColor: hasTypedName
                                    ? Colors.white
                                    : _oceanDeep,
                                side: hasTypedName
                                    ? null
                                    : const BorderSide(
                                        color: _oceanBorder,
                                        width: 1.2,
                                      ),
                                elevation: 0,
                                shape: const StadiumBorder(),
                                textStyle: const TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: -0.2,
                                ),
                              ),
                              onPressed: _submitting
                                  ? null
                                  : () => _finishOnboarding(
                                        saveName: hasTypedName,
                                      ),
                              child: Text(
                                hasTypedName
                                    ? s.tr('Lanjut', 'Next')
                                    : s.tr(
                                        'Lewati dulu',
                                        'Skip for now',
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
            ),
          ),
        ),
      ),
    );
  }
  Widget _buildOnboardingPlanCards(AppStrings s, {required bool isCompact}) {
    return SingleChildScrollView(
      physics: const ClampingScrollPhysics(),
      child: Column(
        key: const Key('onboarding_plan_cards'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Kartu Paket Gratis (Ocean Mint)
          Container(
            padding: EdgeInsets.all(isCompact ? 12 : 14),
            decoration: BoxDecoration(
              color: _oceanSoftBg,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(
                color: _oceanBorder,
                width: 1.2,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: _oceanPrimary,
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        s.tr('PAKET GRATIS', 'FREE PLAN'),
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 10,
                          fontWeight: FontWeight.w900,
                          letterSpacing: 0.4,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        s.tr('Tanpa batas waktu', 'No time limit'),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: _oceanDeep,
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  s.tr(
                    'Bebas pakai selamanya dengan batas: maks. ${AppPlanLimits.freeMaxWallets} dompet, ${AppPlanLimits.freeMaxSavingGoals} target tabungan, ${AppPlanLimits.freeMaxCardDesigns} desain kartu, avatar bawaan, serta ${AppPlanLimits.freeMaxNeedsCategories} Needs & ${AppPlanLimits.freeMaxWantsCategories} Wants.',
                    'Use free forever with caps: max ${AppPlanLimits.freeMaxWallets} wallets, ${AppPlanLimits.freeMaxSavingGoals} saving goals, ${AppPlanLimits.freeMaxCardDesigns} card designs, built-in avatars, and ${AppPlanLimits.freeMaxNeedsCategories} Needs & ${AppPlanLimits.freeMaxWantsCategories} Wants.',
                  ),
                  style: TextStyle(
                    color: const Color(0xFF1E293B),
                    fontSize: isCompact ? 11.8 : 12.5,
                    height: 1.38,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
          SizedBox(height: isCompact ? 10 : 12),
          // Kartu Paket fimo Pro
          Container(
            padding: EdgeInsets.all(isCompact ? 12 : 14),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [Color(0xFF0A4F3B), Color(0xFF0F8A68)],
              ),
              borderRadius: BorderRadius.circular(18),
              border: Border.all(
                color: const Color(0xFFF59E0B).withValues(alpha: 0.7),
                width: 1.2,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          colors: [Color(0xFFF59E0B), Color(0xFFD97706)],
                        ),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.workspace_premium_rounded,
                            size: 11,
                            color: Colors.white,
                          ),
                          SizedBox(width: 4),
                          Text(
                            'FIMO PRO',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 10,
                              fontWeight: FontWeight.w900,
                              letterSpacing: 0.4,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        s.tr('Buka semua tanpa batas', 'Unlock everything'),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Color(0xFFFDE68A),
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  s.tr(
                    'Dompet, target tabungan, & kategori tanpa batas, 12+ desain kartu & gambar galeri, upload foto profil sendiri, serta grafik Pengeluaran Terboros & Pendapatan Terbesar.',
                    'Unlimited wallets, saving goals & categories, 12+ card designs & gallery photos, custom profile photo upload, plus Top Expenses & Top Income charts.',
                  ),
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.94),
                    fontSize: isCompact ? 11.8 : 12.5,
                    height: 1.38,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _OnboardingSlideData {
  const _OnboardingSlideData({
    required this.title,
    required this.subtitle,
    this.imageAsset,
    this.isPlanSlide = false,
  });

  final String title;
  final String subtitle;
  final String? imageAsset;
  final bool isPlanSlide;
}

/// Toggle pill bahasa ID / EN modern (mint capsule dengan thumb putih geser mulus).
class _LanguagePillToggle extends StatelessWidget {
  const _LanguagePillToggle({
    required this.language,
    required this.onToggle,
  });

  final AppLanguage language;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    final isEn = language == AppLanguage.en;
    return Semantics(
      button: true,
      label: isEn ? 'Switch language to Indonesian' : 'Ganti bahasa ke English',
      child: GestureDetector(
        key: const Key('onboarding_lang_toggle'),
        onTap: onToggle,
        child: Container(
          width: 74,
          height: 34,
          padding: const EdgeInsets.all(3),
          decoration: BoxDecoration(
            color: const Color(0xFF0FA378),
            borderRadius: BorderRadius.circular(99),
          ),
          child: Stack(
            alignment: Alignment.center,
            children: [
              Align(
                alignment:
                    isEn ? const Alignment(0.62, 0) : const Alignment(-0.62, 0),
                child: Text(
                  isEn ? 'EN' : 'ID',
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w800,
                    color: Colors.white,
                    letterSpacing: 0.3,
                  ),
                ),
              ),
              AnimatedAlign(
                duration: const Duration(milliseconds: 220),
                curve: Curves.easeOutCubic,
                alignment: isEn ? Alignment.centerLeft : Alignment.centerRight,
                child: Container(
                  width: 28,
                  height: 28,
                  decoration: const BoxDecoration(
                    color: Colors.white,
                    shape: BoxShape.circle,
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
