import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../utils/formatters.dart';
import '../utils/icon_catalog.dart';
import 'card_image_helper.dart' as card_img;
import 'fimo_motion_widgets.dart';

enum CardArtworkPattern {
  layeredWave,
  royalGloss,
  goldRibbon,
  geometricLines,
  sunsetArc,
  coralWave,
  diagonalSplit,
  minimalGlow,
  matteBrushed,
}

class CardStylePreset {
  const CardStylePreset({
    required this.id,
    required this.label,
    required this.defaultType,
    required this.baseColor,
    required this.secondaryColor,
    required this.accentColor,
    required this.pattern,
    required this.badgeLabel,
    this.showChip = true,
    this.showMasterCircles = true,
  });

  final String id;
  final String label;
  final String defaultType;
  final Color baseColor;
  final Color secondaryColor;
  final Color accentColor;
  final CardArtworkPattern pattern;
  final String badgeLabel;
  final bool showChip;
  final bool showMasterCircles;
}

class CardStyleCatalog {
  CardStyleCatalog._();

  static const List<String> cardTypes = [
    'Debit',
    'Tabungan',
    'E-Wallet',
    'Tunai',
    'Kredit',
    'Investasi',
  ];

  static const List<CardStylePreset> presets = [
    CardStylePreset(
      id: 'blu_wave',
      label: 'Blu Wave',
      defaultType: 'Debit',
      baseColor: Color(0xFF14161A),
      secondaryColor: Color(0xFF0EA5E9),
      accentColor: Color(0xFF38BDF8),
      pattern: CardArtworkPattern.layeredWave,
      badgeLabel: 'DEBIT',
    ),
    CardStylePreset(
      id: 'bca_royal',
      label: 'BCA Royal',
      defaultType: 'Debit',
      baseColor: Color(0xFF0F3D75),
      secondaryColor: Color(0xFF1E64B5),
      accentColor: Color(0xFF60A5FA),
      pattern: CardArtworkPattern.royalGloss,
      badgeLabel: 'BCA',
    ),
    CardStylePreset(
      id: 'cash_matte',
      label: 'Dompet Tunai',
      defaultType: 'Tunai',
      baseColor: Color(0xFF1F332B),
      secondaryColor: Color(0xFF2A453B),
      accentColor: Color(0xFF6EE7B7),
      pattern: CardArtworkPattern.matteBrushed,
      badgeLabel: 'TUNAI',
      showChip: false,
      showMasterCircles: false,
    ),
    CardStylePreset(
      id: 'mandiri_navy',
      label: 'Mandiri Gold',
      defaultType: 'Tabungan',
      baseColor: Color(0xFF0C244D),
      secondaryColor: Color(0xFF173D7A),
      accentColor: Color(0xFFF5B727),
      pattern: CardArtworkPattern.goldRibbon,
      badgeLabel: 'MANDIRI',
    ),
    CardStylePreset(
      id: 'bri_ocean',
      label: 'BRI Cobalt',
      defaultType: 'Debit',
      baseColor: Color(0xFF0A4DA2),
      secondaryColor: Color(0xFF00529C),
      accentColor: Color(0xFFF97316),
      pattern: CardArtworkPattern.geometricLines,
      badgeLabel: 'BRI',
    ),
    CardStylePreset(
      id: 'bni_sunset',
      label: 'BNI Teal',
      defaultType: 'Debit',
      baseColor: Color(0xFF065F5B),
      secondaryColor: Color(0xFF0D7D77),
      accentColor: Color(0xFFF97316),
      pattern: CardArtworkPattern.sunsetArc,
      badgeLabel: 'BNI',
    ),
    CardStylePreset(
      id: 'seabank_coral',
      label: 'SeaBank Coral',
      defaultType: 'Tabungan',
      baseColor: Color(0xFFDF4E18),
      secondaryColor: Color(0xFFF46B25),
      accentColor: Color(0xFFFDBA74),
      pattern: CardArtworkPattern.coralWave,
      badgeLabel: 'SEABANK',
    ),
    CardStylePreset(
      id: 'jago_gold',
      label: 'Jago Amber',
      defaultType: 'Debit',
      baseColor: Color(0xFF1E1D24),
      secondaryColor: Color(0xFFF59E0B),
      accentColor: Color(0xFFFCD34D),
      pattern: CardArtworkPattern.diagonalSplit,
      badgeLabel: 'JAGO',
    ),
    CardStylePreset(
      id: 'gopay_sky',
      label: 'GoPay Sky',
      defaultType: 'E-Wallet',
      baseColor: Color(0xFF0088B8),
      secondaryColor: Color(0xFF00AED6),
      accentColor: Color(0xFF67E8F9),
      pattern: CardArtworkPattern.minimalGlow,
      badgeLabel: 'GOPAY',
      showChip: false,
      showMasterCircles: false,
    ),
    CardStylePreset(
      id: 'ovo_plum',
      label: 'OVO Matte',
      defaultType: 'E-Wallet',
      baseColor: Color(0xFF3B1E6E),
      secondaryColor: Color(0xFF552D9C),
      accentColor: Color(0xFFA78BFA),
      pattern: CardArtworkPattern.minimalGlow,
      badgeLabel: 'OVO',
      showChip: false,
      showMasterCircles: false,
    ),
    CardStylePreset(
      id: 'dana_azure',
      label: 'DANA Azure',
      defaultType: 'E-Wallet',
      baseColor: Color(0xFF0B7CE3),
      secondaryColor: Color(0xFF2693F5),
      accentColor: Color(0xFF93C5FD),
      pattern: CardArtworkPattern.sunsetArc,
      badgeLabel: 'DANA',
      showChip: false,
      showMasterCircles: false,
    ),
    CardStylePreset(
      id: 'platinum_black',
      label: 'Titanium Black',
      defaultType: 'Kredit',
      baseColor: Color(0xFF121418),
      secondaryColor: Color(0xFF232730),
      accentColor: Color(0xFFCBD5E1),
      pattern: CardArtworkPattern.matteBrushed,
      badgeLabel: 'PLATINUM',
    ),
  ];

  static const List<String> topLabelSuggestions = [
    'MANDIRI',
    'BCA',
    'BRI',
    'BNI',
    'SEABANK',
    'JAGO',
    'OVO',
    'DANA',
    'GOPAY',
    'TUNAI',
    'PRIORITAS',
    'SYARIAH',
  ];

  static const List<String> badgeLabelSuggestions = [
    'VISA',
    'MASTERCARD',
    'DEBIT',
    'GPN',
    'QRIS',
    'JCB',
    'OVO',
    'DANA',
    'GOPAY',
    'MANDIRI',
    'BCA',
    'TUNAI',
    'PLATINUM',
  ];

  static CardStylePreset byId(String? id) {
    if (id == null) return presets.first;
    for (final p in presets) {
      if (p.id == id) return p;
    }
    return presets.first;
  }

  static String localizedCardType(String cardType, {required bool isEn}) {
    if (!isEn) return cardType;
    switch (cardType.trim().toLowerCase()) {
      case 'semua':
        return 'All';
      case 'debit':
        return 'Debit';
      case 'tabungan':
        return 'Savings';
      case 'e-wallet':
      case 'dompet digital':
        return 'E-Wallet';
      case 'tunai':
        return 'Cash';
      case 'kredit':
        return 'Credit';
      case 'investasi':
        return 'Investment';
      default:
        return cardType;
    }
  }

  static String resolveTopLabel({
    required String cardType,
    String? customTopLabel,
    bool isEn = false,
  }) {
    final custom = customTopLabel?.trim() ?? '';
    if (custom.isNotEmpty) return custom;
    return localizedCardType(cardType, isEn: isEn);
  }

  static String resolveBadgeLabel({
    required CardStylePreset preset,
    required String cardType,
    String? customBadgeLabel,
    bool hasCustomImage = false,
    bool isEn = false,
  }) {
    final custom = customBadgeLabel?.trim() ?? '';
    if (custom.isNotEmpty) return custom.toUpperCase();
    if (hasCustomImage) {
      return cardType.trim().isEmpty
          ? 'CUSTOM'
          : localizedCardType(cardType, isEn: isEn).toUpperCase();
    }
    final showNetworkCircles = preset.showMasterCircles &&
        preset.showChip &&
        cardType.toLowerCase() != 'tunai' &&
        cardType.toLowerCase() != 'e-wallet';
    if (showNetworkCircles) return 'MASTERCARD';
    if (isEn && preset.badgeLabel.toUpperCase() == 'TUNAI') {
      return 'CASH';
    }
    return preset.badgeLabel;
  }

  /// Menyalin gambar kartu pilihan user ke storage lokal (atau base64 saat Web Preview)
  static Future<String?> persistCustomCardImage({
    String? sourcePath,
    Uint8List? bytes,
  }) {
    return card_img.persistCustomCardImage(
      sourcePath: sourcePath,
      bytes: bytes,
    );
  }
}

/// Kartu rekening / e-wallet realistis dengan artwork vector (atau gambar custom)
/// yang dapat dikustomisasi di Pengaturan -> Kelola Payment Method.
class PaymentBankCard extends StatelessWidget {
  const PaymentBankCard({
    super.key,
    required this.name,
    required this.cardStyleId,
    required this.cardType,
    required this.realBalance,
    required this.savingAllocated,
    this.customImagePath,
    this.topLabel,
    this.badgeLabel,
    this.iconName = 'wallet',
    this.hideBalance = false,
    this.compact = false,
    this.onTap,
    this.onTogglePrivacy,
  });

  final String name;
  final String cardStyleId;
  final String cardType;
  final int realBalance;
  final int savingAllocated;
  final String? customImagePath;
  final String? topLabel;
  final String? badgeLabel;
  final String iconName;
  final bool hideBalance;
  final bool compact;
  final VoidCallback? onTap;
  final VoidCallback? onTogglePrivacy;

  @override
  Widget build(BuildContext context) {
    final isEn = Localizations.maybeLocaleOf(context)?.languageCode == 'en' ||
        Formatters.isEnglish;
    final preset = CardStyleCatalog.byId(cardStyleId);
    final customImageWidget = card_img.buildCustomCardImageWidget(
      customImagePath,
      cacheWidth: 720,
    );

    final showChip = preset.showChip &&
        cardType.toLowerCase() != 'tunai' &&
        cardType.toLowerCase() != 'e-wallet';
    final effectiveTopLabel = CardStyleCatalog.resolveTopLabel(
      cardType: cardType,
      customTopLabel: topLabel,
      isEn: isEn,
    );
    final effectiveBadge = CardStyleCatalog.resolveBadgeLabel(
      preset: preset,
      cardType: cardType,
      customBadgeLabel: badgeLabel,
      hasCustomImage: customImageWidget != null,
      isEn: isEn,
    );

    return RepaintBoundary(
      child: GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: Container(
          height: compact ? 168 : 196,
          decoration: BoxDecoration(
            color: preset.baseColor,
            borderRadius: BorderRadius.circular(22),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.12),
                blurRadius: 10,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Stack(
            fit: StackFit.expand,
            children: [
              // 1. Background Artwork (Custom Image di-clip ringan, Vector Painter clip langsung di Canvas tanpa saveLayer)
              if (customImageWidget != null)
                ClipRRect(
                  borderRadius: BorderRadius.circular(22),
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      customImageWidget,
                      // Scrim halus supaya chip & tulisan saldo selalu jelas terbaca
                      DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [
                              Colors.black.withValues(alpha: 0.22),
                              Colors.black.withValues(alpha: 0.12),
                              Colors.black.withValues(alpha: 0.62),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                )
              else
                CustomPaint(
                  isComplex: true,
                  willChange: false,
                  painter: _BankCardArtworkPainter(
                    preset: preset,
                    cornerRadius: 22,
                  ),
                ),

              // 2. Hairline glass border
              DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(22),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.16),
                    width: 1,
                  ),
                ),
              ),

              // 3. Foreground Card Content
              Padding(
                padding: EdgeInsets.all(compact ? 16 : 18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Top Row: Card Type / Bank Pill + Balance Pill
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        Flexible(
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 9,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.15),
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                IconCatalog.buildIcon(
                                  iconName,
                                  size: 13,
                                  color: Colors.white,
                                ),
                                const SizedBox(width: 5),
                                Flexible(
                                  child: Text(
                                    effectiveTopLabel,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 11,
                                      fontWeight: FontWeight.w700,
                                      letterSpacing: 0.2,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Flexible(
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 11,
                              vertical: 5,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.black.withValues(alpha: 0.42),
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(
                                color: Colors.white.withValues(alpha: 0.12),
                              ),
                            ),
                            child: AnimatedCurrencyText(
                              amount: realBalance,
                              masked: hideBalance,
                              maskedText: 'Rp •••••••',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 13.5,
                                fontWeight: FontWeight.w800,
                                fontFeatures: [
                                  FontFeature.tabularFigures(),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),

                    const Spacer(),

                    // Middle Row: Realistic EMV Chip & Contactless NFC Icon
                    if (showChip)
                      Padding(
                        padding: EdgeInsets.only(bottom: compact ? 8 : 12),
                        child: Row(
                          children: [
                            SizedBox(
                              width: compact ? 36 : 42,
                              height: compact ? 27 : 31,
                              child: CustomPaint(painter: _EmvChipPainter()),
                            ),
                            const SizedBox(width: 10),
                            SizedBox(
                              width: 20,
                              height: 22,
                              child: CustomPaint(painter: _NfcWavePainter()),
                            ),
                          ],
                        ),
                      ),

                    // Bottom Row: Account Name + Saving Allocation + Network Mark
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: compact ? 17 : 20,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: -0.4,
                                  shadows: const [
                                    Shadow(
                                      color: Colors.black38,
                                      blurRadius: 6,
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                savingAllocated > 0
                                    ? (isEn
                                        ? (hideBalance
                                            ? 'Includes Savings •••••'
                                            : 'Includes Savings ${Formatters.rupiah(savingAllocated)}')
                                        : (hideBalance
                                            ? 'Termasuk Tabungan •••••'
                                            : 'Termasuk Tabungan ${Formatters.rupiah(savingAllocated)}'))
                                    : (isEn
                                        ? 'Full free balance'
                                        : 'Saldo bebas penuh'),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: Colors.white.withValues(alpha: 0.86),
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 10),
                        _CardBadgeMark(resolvedBadge: effectiveBadge),
                      ],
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

/// Thumbnail mini untuk galeri pilihan template desain kartu di Pengaturan.
class CardStyleThumbnail extends StatelessWidget {
  const CardStyleThumbnail({
    super.key,
    required this.preset,
    required this.selected,
    required this.onTap,
    this.locked = false,
  });

  final CardStylePreset preset;
  final bool selected;
  final VoidCallback onTap;
  final bool locked;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return GestureDetector(
      onTap: onTap,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            width: 104,
            height: 66,
            padding: const EdgeInsets.all(2.5),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: selected
                    ? theme.colorScheme.primary
                    : Colors.transparent,
                width: 2.2,
              ),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(11),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  CustomPaint(
                    painter: _BankCardArtworkPainter(preset: preset),
                  ),
                  if (locked)
                    ColoredBox(
                      color: Colors.black.withValues(alpha: 0.44),
                      child: Center(
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 2.5,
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
                                Icons.lock_rounded,
                                size: 10,
                                color: Colors.white,
                              ),
                              SizedBox(width: 3),
                              Text(
                                'PRO',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 8.5,
                                  fontWeight: FontWeight.w900,
                                  letterSpacing: 0.4,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  if (selected && !locked)
                    Align(
                      alignment: Alignment.topRight,
                      child: Container(
                        margin: const EdgeInsets.all(5),
                        width: 18,
                        height: 18,
                        decoration: const BoxDecoration(
                          color: Colors.white,
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(
                          Icons.check_rounded,
                          size: 13,
                          color: Color(0xFF111318),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 5),
          SizedBox(
            width: 104,
            child: Text(
              preset.label,
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.labelSmall?.copyWith(
                fontWeight: selected ? FontWeight.w800 : FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _CardBadgeMark extends StatelessWidget {
  const _CardBadgeMark({required this.resolvedBadge});

  final String resolvedBadge;

  @override
  Widget build(BuildContext context) {
    final norm = resolvedBadge.trim().toUpperCase();
    if (norm.isEmpty || norm == 'NONE' || norm == 'TANPA') {
      return const SizedBox.shrink();
    }
    if (norm == 'MASTERCARD' || norm == 'MASTER') {
      return const _DualCardMark();
    }
    if (norm == 'VISA') {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.16),
          borderRadius: BorderRadius.circular(8),
        ),
        child: const Text(
          'VISA',
          style: TextStyle(
            color: Colors.white,
            fontSize: 13.5,
            fontWeight: FontWeight.w900,
            fontStyle: FontStyle.italic,
            letterSpacing: 1.2,
          ),
        ),
      );
    }
    return Container(
      constraints: const BoxConstraints(maxWidth: 112),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.18),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        norm,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(
          color: Colors.white,
          fontSize: 10,
          fontWeight: FontWeight.w800,
          letterSpacing: 0.8,
        ),
      ),
    );
  }
}

/// Thumbnail kartu desain custom milik user dari galeri HP.
class CustomCardStyleThumbnail extends StatelessWidget {
  const CustomCardStyleThumbnail({
    super.key,
    required this.name,
    required this.imagePath,
    required this.selected,
    required this.onTap,
    this.onDelete,
    this.locked = false,
  });

  final String name;
  final String imagePath;
  final bool selected;
  final VoidCallback onTap;
  final VoidCallback? onDelete;
  final bool locked;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final imgWidget = card_img.buildCustomCardImageWidget(
      imagePath,
      cacheWidth: 260,
    );
    return GestureDetector(
      onTap: onTap,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            width: 104,
            height: 66,
            padding: const EdgeInsets.all(2.5),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: selected
                    ? theme.colorScheme.primary
                    : Colors.transparent,
                width: 2.2,
              ),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(11),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  imgWidget ??
                      Container(
                        color: const Color(0xFF1E293B),
                        child: const Icon(
                          Icons.image_outlined,
                          color: Colors.white54,
                        ),
                      ),
                  DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          Colors.black.withValues(alpha: 0.12),
                          Colors.black.withValues(alpha: 0.45),
                        ],
                      ),
                    ),
                  ),
                  Align(
                    alignment: Alignment.bottomLeft,
                    child: Container(
                      margin: const EdgeInsets.all(5),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 5,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.52),
                        borderRadius: BorderRadius.circular(5),
                      ),
                      child: const Text(
                        'CUSTOM',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 7.5,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.4,
                        ),
                      ),
                    ),
                  ),
                  if (locked)
                    ColoredBox(
                      color: Colors.black.withValues(alpha: 0.44),
                      child: Center(
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 2.5,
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
                                Icons.lock_rounded,
                                size: 10,
                                color: Colors.white,
                              ),
                              SizedBox(width: 3),
                              Text(
                                'PRO',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 8.5,
                                  fontWeight: FontWeight.w900,
                                  letterSpacing: 0.4,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  if (selected && !locked)
                    Align(
                      alignment: Alignment.topRight,
                      child: Container(
                        margin: const EdgeInsets.all(5),
                        width: 18,
                        height: 18,
                        decoration: const BoxDecoration(
                          color: Colors.white,
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(
                          Icons.check_rounded,
                          size: 13,
                          color: Color(0xFF111318),
                        ),
                      ),
                    )
                  else if (onDelete != null)
                    Align(
                      alignment: Alignment.topRight,
                      child: InkWell(
                        onTap: onDelete,
                        child: Container(
                          margin: const EdgeInsets.all(4),
                          width: 18,
                          height: 18,
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: 0.55),
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(
                            Icons.close_rounded,
                            size: 12,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 5),
          SizedBox(
            width: 104,
            child: Text(
              name,
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.labelSmall?.copyWith(
                fontWeight: selected ? FontWeight.w800 : FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _DualCardMark extends StatelessWidget {
  const _DualCardMark();

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 42,
      height: 26,
      child: Stack(
        children: [
          Positioned(
            left: 0,
            child: Container(
              width: 25,
              height: 25,
              decoration: const BoxDecoration(
                color: Color(0xFFEB001B),
                shape: BoxShape.circle,
              ),
            ),
          ),
          Positioned(
            right: 0,
            child: Container(
              width: 25,
              height: 25,
              decoration: BoxDecoration(
                color: const Color(0xFFF79E1B).withValues(alpha: 0.9),
                shape: BoxShape.circle,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _EmvChipPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final rrect = RRect.fromRectAndRadius(rect, const Radius.circular(6));

    final bgPaint = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [
          Color(0xFFE7E8EC),
          Color(0xFFC2C5CE),
          Color(0xFFDDE0E6),
        ],
      ).createShader(rect);
    canvas.drawRRect(rrect, bgPaint);

    final linePaint = Paint()
      ..color = const Color(0xFF6B7280).withValues(alpha: 0.7)
      ..strokeWidth = 0.9
      ..style = PaintingStyle.stroke;

    canvas.drawRRect(rrect, linePaint);
    // Horizontal circuit lines
    canvas.drawLine(
      Offset(0, size.height * 0.34),
      Offset(size.width, size.height * 0.34),
      linePaint,
    );
    canvas.drawLine(
      Offset(0, size.height * 0.66),
      Offset(size.width, size.height * 0.66),
      linePaint,
    );
    // Center vertical contact pad
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTRB(
          size.width * 0.32,
          size.height * 0.14,
          size.width * 0.68,
          size.height * 0.86,
        ),
        const Radius.circular(3),
      ),
      linePaint,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _NfcWavePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = Colors.white.withValues(alpha: 0.88)
      ..strokeWidth = 2.0
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;

    final center = Offset(0, size.height / 2);
    for (var i = 1; i <= 3; i++) {
      final radius = i * 5.2;
      canvas.drawArc(
        Rect.fromCircle(center: center, radius: radius),
        -math.pi / 3.4,
        (2 * math.pi) / 3.4,
        false,
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _BankCardArtworkPainter extends CustomPainter {
  _BankCardArtworkPainter({
    required this.preset,
    this.cornerRadius = 0,
  });

  final CardStylePreset preset;
  final double cornerRadius;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    if (cornerRadius > 0) {
      canvas.clipRRect(
        RRect.fromRectAndRadius(rect, Radius.circular(cornerRadius)),
      );
    }

    // Base fill
    final basePaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [preset.baseColor, preset.secondaryColor],
      ).createShader(rect);

    switch (preset.pattern) {
      case CardArtworkPattern.layeredWave:
        // Inspired by Blu Platinum Debit: dark top, bright layered ocean waves at bottom
        canvas.drawRect(rect, Paint()..color = preset.baseColor);
        final backWave = Path()
          ..moveTo(0, size.height * 0.66)
          ..quadraticBezierTo(
            size.width * 0.18,
            size.height * 0.44,
            size.width * 0.34,
            size.height * 0.60,
          )
          ..quadraticBezierTo(
            size.width * 0.46,
            size.height * 0.48,
            size.width * 0.56,
            size.height * 0.65,
          )
          ..quadraticBezierTo(
            size.width * 0.78,
            size.height * 0.62,
            size.width,
            size.height * 0.46,
          )
          ..lineTo(size.width, size.height)
          ..lineTo(0, size.height)
          ..close();
        canvas.drawPath(
          backWave,
          Paint()..color = preset.accentColor.withValues(alpha: 0.85),
        );

        final frontWave = Path()
          ..moveTo(0, size.height * 0.78)
          ..quadraticBezierTo(
            size.width * 0.25,
            size.height * 0.58,
            size.width * 0.52,
            size.height * 0.74,
          )
          ..quadraticBezierTo(
            size.width * 0.80,
            size.height * 0.84,
            size.width,
            size.height * 0.60,
          )
          ..lineTo(size.width, size.height)
          ..lineTo(0, size.height)
          ..close();
        canvas.drawPath(
          frontWave,
          Paint()
            ..shader = LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [preset.secondaryColor, const Color(0xFF0284C7)],
            ).createShader(rect),
        );
        break;

      case CardArtworkPattern.royalGloss:
        canvas.drawRect(rect, basePaint);
        canvas.drawCircle(
          Offset(size.width * 0.86, size.height * 0.14),
          size.width * 0.45,
          Paint()..color = preset.accentColor.withValues(alpha: 0.16),
        );
        final sheen = Path()
          ..moveTo(size.width * 0.42, 0)
          ..lineTo(size.width, 0)
          ..lineTo(size.width, size.height * 0.55)
          ..quadraticBezierTo(
            size.width * 0.62,
            size.height * 0.42,
            size.width * 0.42,
            0,
          )
          ..close();
        canvas.drawPath(
          sheen,
          Paint()..color = Colors.white.withValues(alpha: 0.06),
        );
        break;

      case CardArtworkPattern.goldRibbon:
        canvas.drawRect(rect, basePaint);
        final ribbon = Path()
          ..moveTo(0, size.height * 0.72)
          ..cubicTo(
            size.width * 0.35,
            size.height * 0.52,
            size.width * 0.65,
            size.height * 0.86,
            size.width,
            size.height * 0.42,
          )
          ..lineTo(size.width, size.height * 0.56)
          ..cubicTo(
            size.width * 0.65,
            size.height * 0.96,
            size.width * 0.35,
            size.height * 0.64,
            0,
            size.height * 0.82,
          )
          ..close();
        canvas.drawPath(
          ribbon,
          Paint()
            ..shader = LinearGradient(
              colors: [
                preset.accentColor,
                const Color(0xFFFDE68A),
                preset.accentColor,
              ],
            ).createShader(rect),
        );
        break;

      case CardArtworkPattern.geometricLines:
        canvas.drawRect(rect, basePaint);
        final stroke = Paint()
          ..color = Colors.white.withValues(alpha: 0.09)
          ..strokeWidth = 1.4
          ..style = PaintingStyle.stroke;
        for (var i = 0; i < 6; i++) {
          canvas.drawCircle(
            Offset(size.width * 0.92, size.height * 0.15),
            40.0 + i * 28.0,
            stroke,
          );
        }
        final accentBar = Path()
          ..moveTo(size.width * 0.74, size.height)
          ..lineTo(size.width, size.height * 0.62)
          ..lineTo(size.width, size.height)
          ..close();
        canvas.drawPath(
          accentBar,
          Paint()..color = preset.accentColor.withValues(alpha: 0.78),
        );
        break;

      case CardArtworkPattern.sunsetArc:
        canvas.drawRect(rect, basePaint);
        canvas.drawCircle(
          Offset(size.width * 0.88, size.height * 0.88),
          size.height * 0.72,
          Paint()..color = preset.accentColor.withValues(alpha: 0.28),
        );
        canvas.drawCircle(
          Offset(size.width * 0.95, size.height * 0.95),
          size.height * 0.45,
          Paint()..color = preset.accentColor.withValues(alpha: 0.55),
        );
        break;

      case CardArtworkPattern.coralWave:
        canvas.drawRect(rect, basePaint);
        final wave = Path()
          ..moveTo(0, size.height * 0.62)
          ..cubicTo(
            size.width * 0.35,
            size.height * 0.35,
            size.width * 0.65,
            size.height * 0.85,
            size.width,
            size.height * 0.48,
          )
          ..lineTo(size.width, size.height)
          ..lineTo(0, size.height)
          ..close();
        canvas.drawPath(
          wave,
          Paint()..color = Colors.white.withValues(alpha: 0.12),
        );
        break;

      case CardArtworkPattern.diagonalSplit:
        canvas.drawRect(rect, Paint()..color = preset.baseColor);
        final diag = Path()
          ..moveTo(size.width * 0.58, 0)
          ..lineTo(size.width, 0)
          ..lineTo(size.width, size.height)
          ..lineTo(size.width * 0.36, size.height)
          ..close();
        canvas.drawPath(
          diag,
          Paint()
            ..shader = LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [preset.secondaryColor, preset.accentColor],
            ).createShader(rect),
        );
        break;

      case CardArtworkPattern.minimalGlow:
        canvas.drawRect(rect, basePaint);
        canvas.drawCircle(
          Offset(size.width * 0.18, size.height * 0.12),
          size.height * 0.65,
          Paint()..color = preset.accentColor.withValues(alpha: 0.18),
        );
        canvas.drawCircle(
          Offset(size.width * 0.88, size.height * 0.92),
          size.height * 0.55,
          Paint()..color = Colors.black.withValues(alpha: 0.16),
        );
        break;

      case CardArtworkPattern.matteBrushed:
        canvas.drawRect(rect, basePaint);
        final brush = Paint()
          ..color = Colors.white.withValues(alpha: 0.04)
          ..strokeWidth = 1.0;
        for (double y = 0; y < size.height; y += 5) {
          canvas.drawLine(Offset(0, y), Offset(size.width, y), brush);
        }
        final corner = Path()
          ..moveTo(0, size.height * 0.82)
          ..quadraticBezierTo(
            size.width * 0.5,
            size.height * 0.62,
            size.width,
            size.height * 0.85,
          )
          ..lineTo(size.width, size.height)
          ..lineTo(0, size.height)
          ..close();
        canvas.drawPath(
          corner,
          Paint()..color = preset.accentColor.withValues(alpha: 0.12),
        );
        break;
    }
  }

  @override
  bool shouldRepaint(covariant _BankCardArtworkPainter oldDelegate) =>
      oldDelegate.preset.id != preset.id;
}

/// Versi thumbnail kartu debit/rekening mini (ala daftar Rekening Livin' Mandiri).
class PaymentBankCardMini extends StatelessWidget {
  const PaymentBankCardMini({
    super.key,
    required this.cardStyleId,
    required this.cardType,
    this.customImagePath,
    this.topLabel,
    this.badgeLabel,
    this.width = 76,
    this.height = 48,
  });

  final String cardStyleId;
  final String cardType;
  final String? customImagePath;
  final String? topLabel;
  final String? badgeLabel;
  final double width;
  final double height;

  @override
  Widget build(BuildContext context) {
    final preset = CardStyleCatalog.byId(cardStyleId);
    final customImageWidget = card_img.buildCustomCardImageWidget(
      customImagePath,
      cacheWidth: 180,
    );
    final showChip = preset.showChip &&
        cardType.toLowerCase() != 'tunai' &&
        cardType.toLowerCase() != 'e-wallet';
    final effectiveTop = CardStyleCatalog.resolveTopLabel(
      cardType: cardType,
      customTopLabel: topLabel,
    ).toUpperCase();
    final effectiveBadge = CardStyleCatalog.resolveBadgeLabel(
      preset: preset,
      cardType: cardType,
      customBadgeLabel: badgeLabel,
      hasCustomImage: customImageWidget != null,
    );

    return RepaintBoundary(
      child: Container(
        width: width,
        height: height,
      decoration: BoxDecoration(
        color: preset.baseColor,
        borderRadius: BorderRadius.circular(9),
        boxShadow: [
          BoxShadow(
            color: preset.baseColor.withValues(alpha: 0.25),
            blurRadius: 8,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (customImageWidget != null)
            customImageWidget
          else
            CustomPaint(
              painter: _BankCardArtworkPainter(preset: preset),
            ),
          // Subtle gloss & border
          DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(9),
              border: Border.all(
                color: Colors.white.withValues(alpha: 0.28),
                width: 0.8,
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(5),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    if (showChip)
                      Container(
                        width: 11,
                        height: 8,
                        decoration: BoxDecoration(
                          color: const Color(0xFFE8D08B),
                          borderRadius: BorderRadius.circular(2),
                        ),
                      )
                    else
                      const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        effectiveTop,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 6.5,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.3,
                          shadows: [
                            Shadow(color: Colors.black54, blurRadius: 3),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Flexible(
                      child: Text(
                        effectiveBadge == 'NONE' ||
                                effectiveBadge == 'TANPA' ||
                                effectiveBadge == 'MASTERCARD' ||
                                effectiveBadge == 'MASTER'
                            ? cardType.toUpperCase()
                            : effectiveBadge,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.9),
                          fontSize: 5.5,
                          fontWeight: FontWeight.w700,
                          fontStyle: effectiveBadge == 'VISA'
                              ? FontStyle.italic
                              : FontStyle.normal,
                          shadows: const [
                            Shadow(color: Colors.black54, blurRadius: 3),
                          ],
                        ),
                      ),
                    ),
                    if (effectiveBadge == 'MASTERCARD' ||
                        effectiveBadge == 'MASTER')
                      SizedBox(
                        width: 14,
                        height: 9,
                        child: Stack(
                          children: [
                            Positioned(
                              left: 0,
                              child: Container(
                                width: 8,
                                height: 8,
                                decoration: const BoxDecoration(
                                  color: Color(0xFFEB001B),
                                  shape: BoxShape.circle,
                                ),
                              ),
                            ),
                            Positioned(
                              right: 0,
                              child: Container(
                                width: 8,
                                height: 8,
                                decoration: BoxDecoration(
                                  color: const Color(0xFFF79E1B)
                                      .withValues(alpha: 0.9),
                                  shape: BoxShape.circle,
                                ),
                              ),
                            ),
                          ],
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
    );
  }
}
