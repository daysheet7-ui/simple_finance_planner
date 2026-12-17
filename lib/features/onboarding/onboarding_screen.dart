import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/theme/app_theme.dart';
import '../../providers/app_providers.dart';

/// Onboarding 2 tahap yang tampil 1x saat aplikasi pertama kali dibuka pasca-install:
/// - Tahap 1: Story carousel modern 3 slide (gaya clean white fintech + toggle bahasa ID/EN + progress bar cerita)
/// - Tahap 2: Layar personalisasi nama panggilan (tema hijau-teal fimo penuh, bisa isi nama atau langsung Lewati)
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
    final next = (_currentSlide + 1) % _slideCount;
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

    final slides = <_OnboardingSlideData>[
      _OnboardingSlideData(
        title: s.tr(
          'Atur keuangan makin rapi bareng fimo!',
          'Stay on top of your money with fimo!',
        ),
        subtitle: s.tr(
          'Catat pemasukan, pengeluaran, dan pantau semua dompet secara real-time dalam satu aplikasi.',
          'Track every wallet, income, and expense in real time — all in one clean app.',
        ),
        imageAsset: 'assets/images/onboard_wallet.jpg',
      ),
      _OnboardingSlideData(
        title: s.tr(
          'Jaga anggaran & target tabungan makin mudah',
          'Smart budgeting & savings goals made easy',
        ),
        subtitle: s.tr(
          'Atur plafon Kebutuhan & Keinginan tiap bulan, lalu pantau progres target tabunganmu secara langsung.',
          'Plan your monthly Needs & Wants budgets and track every savings goal in real time.',
        ),
        imageAsset: 'assets/images/onboard_budget_saving.jpg',
      ),
      _OnboardingSlideData(
        title: s.tr(
          '100% offline, aman, siap ekspor kapan saja',
          '100% offline, private, ready to export',
        ),
        subtitle: s.tr(
          'Data tersimpan aman di HP kamu. Unduh Rekening Koran PDF & Excel layaknya ATM bank.',
          'All data stays privately on your phone. Download bank-grade PDF & Excel statements anytime.',
        ),
        imageAsset: 'assets/images/onboard_offline_report.jpg',
      ),
    ];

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
                        // Brand wordmark fimo by daysheet berwarna teal-mint
                        ShaderMask(
                          blendMode: BlendMode.srcIn,
                          shaderCallback: (bounds) => const LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: [
                              Color(0xFF14B8A6),
                              Color(0xFF0D9488),
                              Color(0xFF0F766E),
                            ],
                          ).createShader(bounds),
                          child: Image.asset(
                            'assets/images/fimo_logotype.png',
                            height: isCompact ? 30 : 35,
                            fit: BoxFit.contain,
                            filterQuality: FilterQuality.high,
                          ),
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
                                      color: const Color(0xFFDDF5F0),
                                      alignment: Alignment.centerLeft,
                                      child: FractionallySizedBox(
                                        widthFactor: progress,
                                        child: Container(
                                          decoration: BoxDecoration(
                                            color: const Color(0xFF169E8E),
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

                  SizedBox(height: isCompact ? 16 : 28),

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
                              SizedBox(height: isCompact ? 16 : 26),
                              Expanded(
                                child: Center(
                                  child: AspectRatio(
                                    aspectRatio: 4 / 3,
                                    child: Container(
                                      decoration: BoxDecoration(
                                        color: const Color(0xFFE4F8F4),
                                        borderRadius: BorderRadius.circular(24),
                                      ),
                                      clipBehavior: Clip.antiAlias,
                                      child: Image.asset(
                                        slide.imageAsset,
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

                  // Bottom CTA: Tombol Kapsul Mint "Mulai Sekarang" + Link Lewati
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
                              backgroundColor: const Color(0xFF6FE0CC),
                              foregroundColor: const Color(0xFF0A2422),
                              elevation: 0,
                              shape: const StadiumBorder(),
                              textStyle: const TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w800,
                                letterSpacing: -0.2,
                              ),
                            ),
                            onPressed: _goToNameStep,
                            child: Text(
                              s.tr('Mulai Sekarang', 'Get Started'),
                            ),
                          ),
                        ),
                        SizedBox(height: isCompact ? 10 : 14),
                        Wrap(
                          alignment: WrapAlignment.center,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text(
                              s.tr(
                                'Ingin langsung masuk? ',
                                'Want to jump right in? ',
                              ),
                              style: const TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w600,
                                color: Color(0xFF1E293B),
                              ),
                            ),
                            GestureDetector(
                              key: const Key('onboarding_slides_skip_btn'),
                              behavior: HitTestBehavior.opaque,
                              onTap: () => _finishOnboarding(saveName: false),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 4,
                                  vertical: 4,
                                ),
                                child: Text(
                                  s.tr('Lewati', 'Skip'),
                                  style: const TextStyle(
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w800,
                                    color: Color(0xFF0D9488),
                                    decoration: TextDecoration.underline,
                                    decorationColor: Color(0xFF0D9488),
                                    decorationThickness: 1.6,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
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
  // TAHAP 2: PERSONALISASI NAMA PANGGILAN (Selaras dengan tema hijau-mint apk)
  // ===========================================================================
  Widget _buildNameStep(BuildContext context, AppStrings s) {
    final size = MediaQuery.sizeOf(context);
    final isCompact = size.width < 360 || size.height < 640;
    final hasTypedName = _nameCtrl.text.trim().isNotEmpty;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final promptColor =
        isDark ? Colors.white.withValues(alpha: 0.92) : const Color(0xFF063B2D);
    final helperColor =
        isDark ? Colors.white.withValues(alpha: 0.72) : const Color(0xFF084B3A);
    final inputFillColor = isDark
        ? Colors.white.withValues(alpha: 0.14)
        : Colors.white.withValues(alpha: 0.94);
    final inputTextColor = isDark ? Colors.white : const Color(0xFF063B2D);
    final inputHintColor = isDark
        ? Colors.white.withValues(alpha: 0.48)
        : const Color(0xFF5D8C7D);
    final inputEnabledBorderColor = isDark
        ? Colors.white.withValues(alpha: 0.22)
        : Colors.white;
    final inputFocusedBorderColor =
        isDark ? AppColors.primaryLight : AppColors.primaryDeep;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      key: const ValueKey<String>('onboarding_name_stage'),
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        resizeToAvoidBottomInset: true,
        backgroundColor: isDark ? AppColors.darkBackground : AppColors.primary,
        body: DecoratedBox(
          decoration: BoxDecoration(
            gradient: AppColors.pageBackdropGradient(context),
          ),
          child: SafeArea(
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
                                    backgroundColor:
                                        Colors.white.withValues(alpha: 0.20),
                                    foregroundColor: Colors.white,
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
                                    foregroundColor: Colors.white,
                                    backgroundColor:
                                        Colors.white.withValues(alpha: 0.20),
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 16,
                                      vertical: 8,
                                    ),
                                    shape: const StadiumBorder(),
                                  ),
                                  onPressed: _submitting
                                      ? null
                                      : () =>
                                          _finishOnboarding(saveName: false),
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

                            // Logo putih fimo by daysheet di kiri atas
                            Image.asset(
                              'assets/images/fimo_logotype.png',
                              height: isCompact ? 34 : 42,
                              fit: BoxFit.contain,
                              filterQuality: FilterQuality.high,
                            ),

                            SizedBox(height: isCompact ? 14 : 20),

                            // Headline tegas & hangat
                            Text(
                              s.tr(
                                'Kelola uang,\nlebih tenang di fimo',
                                'Smart finance,\nsimpler with fimo',
                              ),
                              style: TextStyle(
                                color: Colors.white,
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
                              style: TextStyle(
                                color: promptColor,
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
                                color: inputTextColor,
                                fontSize: isCompact ? 19 : 22,
                                fontWeight: FontWeight.w700,
                                letterSpacing: -0.3,
                              ),
                              cursorColor: inputFocusedBorderColor,
                              decoration: InputDecoration(
                                counterText: '',
                                hintText: s.tr('Nama kamu', 'Your name'),
                                hintStyle: TextStyle(
                                  color: inputHintColor,
                                  fontSize: isCompact ? 19 : 22,
                                  fontWeight: FontWeight.w700,
                                ),
                                filled: true,
                                fillColor: inputFillColor,
                                contentPadding: EdgeInsets.symmetric(
                                  horizontal: 22,
                                  vertical: isCompact ? 16 : 20,
                                ),
                                enabledBorder: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(24),
                                  borderSide: BorderSide(
                                    color: inputEnabledBorderColor,
                                    width: 1.4,
                                  ),
                                ),
                                focusedBorder: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(24),
                                  borderSide: BorderSide(
                                    color: inputFocusedBorderColor,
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
                              style: TextStyle(
                                color: helperColor,
                                fontSize: 12.5,
                                height: 1.4,
                                fontWeight: FontWeight.w600,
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
                                      ? (isDark
                                          ? AppColors.primaryLight
                                          : AppColors.primaryDeep)
                                      : (isDark
                                          ? Colors.white.withValues(alpha: 0.22)
                                          : Colors.white
                                              .withValues(alpha: 0.86)),
                                  foregroundColor: hasTypedName
                                      ? (isDark
                                          ? const Color(0xFF062328)
                                          : Colors.white)
                                      : (isDark
                                          ? Colors.white
                                          : AppColors.primaryDeep),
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
      ),
    );
  }
}

class _OnboardingSlideData {
  const _OnboardingSlideData({
    required this.title,
    required this.subtitle,
    required this.imageAsset,
  });

  final String title;
  final String subtitle;
  final String imageAsset;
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
            color: const Color(0xFF72DFCE),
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
                    color: Color(0xFF0A2422),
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
