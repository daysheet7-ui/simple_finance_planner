import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../platform/ios_ui.dart';

/// Palet tema warna aplikasi fimo by daysheet.
/// Masing-masing mendukung mode Terang (Light) dan Gelap (Dark).
enum AppThemePalette {
  oceanMint,
  neonWave,
}

class AppColors {
  AppColors._();

  static AppThemePalette _palette = AppThemePalette.oceanMint;

  static AppThemePalette get palette => _palette;
  static bool get isNeonWave => _palette == AppThemePalette.neonWave;
  static void setPalette(AppThemePalette value) => _palette = value;

  // Signature 3-Color Brand Palette (Ocean Mint vs Neon Wave)
  static Color get brandLeft => isNeonWave
      ? const Color(0xFF3B82F6) // Electric Azure
      : const Color(0xFF34D399); // Fresh Mint Emerald
  static Color get brandMid => isNeonWave
      ? const Color(0xFF5B5BF7) // Vivid Electric Indigo
      : const Color(0xFF10B981); // Vivid Emerald
  static Color get brandRight => isNeonWave
      ? const Color(0xFF8B5CF6) // Luminous Neon Violet
      : const Color(0xFF0EA5E9); // Bright Sky Blue

  // Primary & Accent colors (adaptif Ocean Mint / Neon Wave)
  static Color get primary => isNeonWave
      ? const Color(0xFF4F46E5) // Electric Royal Indigo
      : const Color(0xFF0FA378); // Crisp DaySheet Emerald
  static Color get primaryLight => isNeonWave
      ? const Color(0xFF818CF8) // Luminous Neon Indigo (Dark)
      : const Color(0xFF34D399); // Luminous Mint Emerald (Dark)
  static Color get primaryDeep => isNeonWave
      ? const Color(0xFF3730A3) // Deep Cobalt Indigo
      : const Color(0xFF0A7D5C); // Deep Emerald
  static Color get skyAccent => isNeonWave
      ? const Color(0xFF06B6D4) // Neon Cyan Accent
      : const Color(0xFF0EA5E9); // Sky Blue Accent
  static Color get violetAccent => isNeonWave
      ? const Color(0xFF8B5CF6) // Neon Violet Accent
      : const Color(0xFF10B981); // Secondary Emerald Accent
  static const Color gold = Color(0xFFF59E0B); // Warm Amber Highlight
  static const Color goldSoft = Color(0xFFFFF5DC);

  // Vivid clean semantic colors (dengan aksen adaptif agar ikon ikut berubah sesuai tema)
  static const Color income = Color(0xFF10B981); // Fresh Emerald Mint
  static const Color expense = Color(0xFFF43F5E); // Vivid Coral Pink
  static const Color needs = Color(0xFF0284C7); // Crisp Ocean Blue
  static const Color wants = Color(0xFFF59E0B); // Warm Amber
  static Color get saving => isNeonWave
      ? const Color(0xFF7C3AED) // Neon Violet
      : const Color(0xFF0D9488); // Deep Emerald Teal
  static const Color warning = Color(0xFFF59E0B);
  static Color get cyan => isNeonWave
      ? const Color(0xFF06B6D4) // Electric Neon Cyan
      : const Color(0xFF0EA5E9);
  static Color get transfer => isNeonWave
      ? const Color(0xFF3B82F6) // Electric Azure Blue
      : const Color(0xFF0284C7); // Crisp Ocean Blue

  // Clean Light mode surfaces
  static Color get lightBackground => isNeonWave
      ? const Color(0xFFF1F4FF) // Crisp Cool Periwinkle-White
      : const Color(0xFFEAF8F3);
  static const Color lightSurface = Color(0xFFFFFFFF);
  static Color get lightBorder => isNeonWave
      ? const Color(0xFFDCE3FA) // Soft Indigo-Slate Border
      : const Color(0xFFD5EDE4);
  static Color get skyTint => isNeonWave
      ? const Color(0xFFE9EEFF) // Soft Neon-Indigo Pill Fill
      : const Color(0xFFE3F7F0); // Soft Emerald-Mint Pill Fill
  static Color get skySoftCard => isNeonWave
      ? const Color(0xFFF4F6FF)
      : const Color(0xFFF1FBF7);

  // Soft Pastel Bento tints (Light mode)
  static const Color bentoCream = Color(0xFFFFF5E0); // Soft Sunny Amber
  static const Color bentoBlush = Color(0xFFFFEBF0); // Soft Coral Pink
  static const Color bentoIce = Color(0xFFE3F4FE); // Soft Sky Blue
  static const Color bentoSage = Color(0xFFE2F9EF); // Soft Emerald Mint
  static const Color bentoLavender = Color(0xFFE2F6F4); // Soft Teal Mist

  // Dark mode surfaces (Deep Emerald-Ocean vs Midnight Neon-Obsidian)
  static Color get darkBackground => isNeonWave
      ? const Color(0xFF0A0D18) // Midnight Obsidian Navy (ProServe style)
      : const Color(0xFF07161B);
  static Color get darkSurface => isNeonWave
      ? const Color(0xFF12182B) // Deep Slate Indigo Card
      : const Color(0xFF0F242B);
  static Color get darkSurfaceElevated => isNeonWave
      ? const Color(0xFF1A223B) // Elevated Neon Navy
      : const Color(0xFF16323B);
  static Color get darkBorder => isNeonWave
      ? const Color(0xFF263154) // Subtle Neon-Blue Border
      : const Color(0xFF204550);

  static Color bentoBg(BuildContext context, Color lightTint) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    if (!isDark) {
      if (isNeonWave && lightTint == bentoLavender) {
        return const Color(0xFFEDE9FE);
      }
      return lightTint;
    }
    if (isNeonWave) {
      if (lightTint == bentoSage) return const Color(0xFF102A2E);
      if (lightTint == bentoBlush) return const Color(0xFF2D1729);
      if (lightTint == bentoIce) return const Color(0xFF112340);
      if (lightTint == bentoCream) return const Color(0xFF2C2319);
      if (lightTint == bentoLavender) return const Color(0xFF1E1A3D);
      return darkSurface;
    }
    if (lightTint == bentoSage) return const Color(0xFF0C2D27);
    if (lightTint == bentoBlush) return const Color(0xFF2C1822);
    if (lightTint == bentoIce) return const Color(0xFF0E283C);
    if (lightTint == bentoCream) return const Color(0xFF2C2418);
    if (lightTint == bentoLavender) return const Color(0xFF0E2D30);
    return darkSurface;
  }

  /// Signature 3-Color Horizontal Brand Gradient
  static LinearGradient brandGradient(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    if (isNeonWave) {
      if (isDark) {
        return const LinearGradient(
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
          colors: [
            Color(0xFF2563EB),
            Color(0xFF4F46E5),
            Color(0xFF7C3AED),
          ],
          stops: [0.0, 0.5, 1.0],
        );
      }
      return const LinearGradient(
        begin: Alignment.centerLeft,
        end: Alignment.centerRight,
        colors: [
          Color(0xFF3B82F6),
          Color(0xFF5B5BF7),
          Color(0xFF8B5CF6),
        ],
        stops: [0.0, 0.5, 1.0],
      );
    }
    if (isDark) {
      return const LinearGradient(
        begin: Alignment.centerLeft,
        end: Alignment.centerRight,
        colors: [
          Color(0xFF0FA378),
          Color(0xFF0D9488),
          Color(0xFF0284C7),
        ],
        stops: [0.0, 0.5, 1.0],
      );
    }
    return const LinearGradient(
      begin: Alignment.centerLeft,
      end: Alignment.centerRight,
      colors: [
        Color(0xFF34D399),
        Color(0xFF10B981),
        Color(0xFF0EA5E9),
      ],
      stops: [0.0, 0.5, 1.0],
    );
  }

  /// Warna teks utama & sekunder pada header atas halaman (adaptif Android vs iOS Apple Finance Clean).
  static Color headerTextColor(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    if (AppPlatform.isIosUi(context) && !isDark) {
      return isNeonWave ? const Color(0xFF111827) : const Color(0xFF0B221D);
    }
    return Colors.white;
  }

  static Color headerSubtextColor(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    if (AppPlatform.isIosUi(context) && !isDark) {
      return isNeonWave ? const Color(0xFF525E7A) : const Color(0xFF47635D);
    }
    return Colors.white.withValues(alpha: 0.86);
  }

  static Color headerPillSurface(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    if (AppPlatform.isIosUi(context)) {
      return isDark
          ? const Color(0xFF1C1C1E).withValues(alpha: 0.86)
          : Colors.white.withValues(alpha: 0.88);
    }
    return Colors.white.withValues(alpha: 0.20);
  }

  static Color headerPillBorder(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    if (AppPlatform.isIosUi(context)) {
      return isDark
          ? Colors.white.withValues(alpha: 0.14)
          : lightBorder.withValues(alpha: 0.90);
    }
    return Colors.white.withValues(alpha: 0.35);
  }

  /// Background utama halaman:
  /// - Android: gradasi penuh vivid khas fimo (1 static LinearGradient = 0 lag)
  /// - iOS: gaya Apple Finance Clean (iOS Grouped Light + mist tipis / Pure OLED Black di Dark)
  static LinearGradient pageBackdropGradient(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    if (AppPlatform.isIosUi(context)) {
      if (isNeonWave) {
        if (isDark) {
          return const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              Color(0xFF0E122B),
              Color(0xFF050712),
              Color(0xFF000000), // Pure OLED Black khas iPhone
            ],
            stops: [0.0, 0.28, 1.0],
          );
        }
        return const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Color(0xFFE9EEFD), // Sentuhan lembut Neon Indigo di puncak
            Color(0xFFF2F3F8),
            Color(0xFFF2F2F7), // Apple System Grouped Gray
          ],
          stops: [0.0, 0.28, 1.0],
        );
      }
      if (isDark) {
        return const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Color(0xFF061B16),
            Color(0xFF020B09),
            Color(0xFF000000), // Pure OLED Black khas iPhone
          ],
          stops: [0.0, 0.28, 1.0],
        );
      }
      return const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          Color(0xFFE3F5EE), // Mist lembut Ocean Mint di puncak
          Color(0xFFF1F6F4),
          Color(0xFFF2F2F7), // Apple System Grouped Gray
        ],
        stops: [0.0, 0.28, 1.0],
      );
    }
    if (isNeonWave) {
      if (isDark) {
        return const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Color(0xFF1B1F4B), // Deep Neon Indigo di atas
            Color(0xFF111630), // Transisi Midnight Blue
            Color(0xFF0A0D18), // Obsidian gelap tenang di bawah
          ],
          stops: [0.0, 0.42, 1.0],
        );
      }
      return const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          Color(0xFF3B5BFF), // Electric Royal Blue di atas
          Color(0xFF5A63FA), // Neon Indigo di tengah-atas
          Color(0xFF7B6DF6), // Soft Neon Violet agar teks putih tetap tajam
          Color(0xFFC5CCFF), // Semburat lavender-biru halus di dasar layar
        ],
        stops: [0.0, 0.36, 0.78, 1.0],
      );
    }
    if (isDark) {
      return const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          Color(0xFF09382E), // Hijau emerald gelap di atas
          Color(0xFF0A2426), // Transisi teal gelap
          Color(0xFF07161B), // Dasar gelap tenang di bawah
        ],
        stops: [0.0, 0.42, 1.0],
      );
    }
    return const LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: [
        Color(0xFF0EA67B), // Hijau emerald vivid di atas (mirip Livin')
        Color(0xFF1FB98C), // Hijau emerald segar di bagian tengah-atas
        Color(0xFF3FD0A5), // Hijau cerah lembut sehingga judul putih tetap tajam terbaca
        Color(0xFF8BE2C6), // Semburat hijau keputihan halus di dasar layar
      ],
      stops: [0.0, 0.36, 0.78, 1.0],
    );
  }

  /// Gradasi header kartu (Savings Information, Rekening Koran, dsb.)
  static LinearGradient emeraldHeaderGradient(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    if (isNeonWave) {
      if (isDark) {
        return const LinearGradient(
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
          colors: [
            Color(0xFF3730A3),
            Color(0xFF6D28D9),
          ],
        );
      }
      return const LinearGradient(
        begin: Alignment.centerLeft,
        end: Alignment.centerRight,
        colors: [
          Color(0xFF3B5BFF),
          Color(0xFF7C3AED),
        ],
      );
    }
    if (isDark) {
      return const LinearGradient(
        begin: Alignment.centerLeft,
        end: Alignment.centerRight,
        colors: [
          Color(0xFF0C6E54),
          Color(0xFF109671),
        ],
      );
    }
    return const LinearGradient(
      begin: Alignment.centerLeft,
      end: Alignment.centerRight,
      colors: [
        Color(0xFF0EA67B),
        Color(0xFF22C393),
      ],
    );
  }

  /// Gradasi khusus kartu & sheet fimo Pro yang selaras dengan palet aktif
  static LinearGradient proHeaderGradient(BuildContext context) {
    if (isNeonWave) {
      return const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [
          Color(0xFF1E1B4B),
          Color(0xFF4338CA),
          Color(0xFF7C3AED),
        ],
      );
    }
    return const LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: [
        Color(0xFF0A4F3B),
        Color(0xFF0F9D75),
      ],
    );
  }

  /// Alias untuk header gradient
  static LinearGradient headerGradient(BuildContext context) =>
      brandGradient(context);

  /// Alias untuk kartu accent gradient
  static LinearGradient appBarGradient(BuildContext context) =>
      brandGradient(context);

  static List<BoxShadow> floatingCardShadow(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return [
      BoxShadow(
        color: isDark
            ? Colors.black.withValues(alpha: 0.26)
            : (isNeonWave ? const Color(0xFF3B5BFF) : const Color(0xFF0A6E51))
                .withValues(alpha: 0.09),
        blurRadius: 10,
        offset: const Offset(0, 4),
      ),
    ];
  }

  static List<BoxShadow> brandGlowShadow(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return [
      BoxShadow(
        color: (isNeonWave ? const Color(0xFF5B5BF7) : const Color(0xFF10B981))
            .withValues(alpha: isDark ? 0.30 : 0.22),
        blurRadius: 12,
        spreadRadius: -2,
        offset: const Offset(0, 5),
      ),
    ];
  }
}

class AppTheme {
  AppTheme._();

  static ThemeData light({
    AppThemePalette palette = AppThemePalette.oceanMint,
  }) {
    AppColors.setPalette(palette);
    final isNeon = palette == AppThemePalette.neonWave;
    final onSurface = isNeon ? const Color(0xFF111827) : const Color(0xFF0E211E);
    final onSurfaceVariant =
        isNeon ? const Color(0xFF525E7A) : const Color(0xFF4F6B66);
    final onPrimaryContainer =
        isNeon ? const Color(0xFF1E1B4B) : const Color(0xFF074938);
    final onSecondaryContainer =
        isNeon ? const Color(0xFF2E1065) : const Color(0xFF084A39);

    final colorScheme = ColorScheme.light(
      primary: AppColors.primary,
      onPrimary: Colors.white,
      primaryContainer: AppColors.skyTint,
      onPrimaryContainer: onPrimaryContainer,
      secondary: AppColors.brandMid,
      onSecondary: Colors.white,
      secondaryContainer: AppColors.skyTint,
      onSecondaryContainer: onSecondaryContainer,
      tertiary: AppColors.brandRight,
      onTertiary: Colors.white,
      surface: AppColors.lightSurface,
      onSurface: onSurface,
      onSurfaceVariant: onSurfaceVariant,
      outline: AppColors.lightBorder,
      outlineVariant: AppColors.lightBorder,
      surfaceContainerHighest: AppColors.skyTint,
    );

    return ThemeData(
      useMaterial3: true,
      fontFamily: 'Inter',
      colorScheme: colorScheme,
      scaffoldBackgroundColor: AppColors.lightBackground,
      iconTheme: IconThemeData(color: onSurface),
      listTileTheme: ListTileThemeData(iconColor: onSurfaceVariant),
      appBarTheme: AppBarTheme(
        backgroundColor: AppColors.lightBackground,
        foregroundColor: onSurface,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: TextStyle(
          fontFamily: 'Inter',
          fontSize: 21,
          fontWeight: FontWeight.w800,
          color: onSurface,
          letterSpacing: -0.5,
        ),
        iconTheme: IconThemeData(color: onSurface),
      ),
      datePickerTheme: DatePickerThemeData(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        headerBackgroundColor: AppColors.primary,
        headerForegroundColor: Colors.white,
        rangePickerBackgroundColor: Colors.white,
        rangePickerSurfaceTintColor: Colors.transparent,
        rangePickerHeaderBackgroundColor: AppColors.primary,
        rangePickerHeaderForegroundColor: Colors.white,
        rangePickerHeaderHeadlineStyle: const TextStyle(
          fontFamily: 'Inter',
          fontSize: 21,
          fontWeight: FontWeight.w800,
          color: Colors.white,
        ),
        rangePickerHeaderHelpStyle: TextStyle(
          fontFamily: 'Inter',
          fontSize: 12.5,
          fontWeight: FontWeight.w600,
          color: isNeon ? const Color(0xFFE0E7FF) : const Color(0xFFE0FBF1),
        ),
        rangeSelectionBackgroundColor:
            isNeon ? const Color(0xFFDCE4FF) : const Color(0xFFC8F2E3),
        rangeSelectionOverlayColor: WidgetStateProperty.all(
          AppColors.primary.withValues(alpha: 0.14),
        ),
        dayForegroundColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) return Colors.white;
          if (states.contains(WidgetState.disabled)) {
            return isNeon ? const Color(0xFF9EA8C4) : const Color(0xFF9EB5AE);
          }
          return onSurface;
        }),
        dayBackgroundColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) return AppColors.primary;
          return null;
        }),
        todayForegroundColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) return Colors.white;
          return AppColors.primaryDeep;
        }),
        todayBorder: BorderSide(color: AppColors.primary, width: 1.4),
        weekdayStyle: TextStyle(
          fontFamily: 'Inter',
          fontSize: 12,
          fontWeight: FontWeight.w700,
          color: onSurfaceVariant,
        ),
        dayStyle: const TextStyle(
          fontFamily: 'Inter',
          fontSize: 13.5,
          fontWeight: FontWeight.w600,
        ),
        yearForegroundColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) return Colors.white;
          return onSurface;
        }),
        yearBackgroundColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) return AppColors.primary;
          return null;
        }),
        confirmButtonStyle: TextButton.styleFrom(
          foregroundColor: AppColors.primary,
          textStyle: const TextStyle(
            fontFamily: 'Inter',
            fontWeight: FontWeight.w800,
          ),
        ),
        cancelButtonStyle: TextButton.styleFrom(
          foregroundColor: onSurfaceVariant,
          textStyle: const TextStyle(
            fontFamily: 'Inter',
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      cardTheme: CardThemeData(
        color: AppColors.lightSurface,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(22),
          side: BorderSide(color: AppColors.lightBorder, width: 1),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: AppColors.lightSurface,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide(color: AppColors.lightBorder),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide(color: AppColors.lightBorder),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide(color: AppColors.primary, width: 1.8),
        ),
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      ),
      chipTheme: ChipThemeData(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        side: BorderSide(color: AppColors.lightBorder),
        backgroundColor: AppColors.lightSurface,
        selectedColor: AppColors.primary,
        checkmarkColor: Colors.white,
        labelStyle: TextStyle(
          color: onSurface,
          fontWeight: FontWeight.w600,
        ),
        secondaryLabelStyle: const TextStyle(
          color: Colors.white,
          fontWeight: FontWeight.w700,
        ),
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: ButtonStyle(
          backgroundColor: WidgetStateProperty.resolveWith((states) {
            if (states.contains(WidgetState.selected)) {
              return AppColors.primary;
            }
            return AppColors.lightSurface;
          }),
          foregroundColor: WidgetStateProperty.resolveWith((states) {
            if (states.contains(WidgetState.selected)) {
              return Colors.white;
            }
            return onSurfaceVariant;
          }),
          side: WidgetStateProperty.all(
            BorderSide(color: AppColors.lightBorder),
          ),
          shape: WidgetStateProperty.all(
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
          ),
          textStyle: WidgetStateProperty.all(
            const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
          ),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: AppColors.primary,
          foregroundColor: Colors.white,
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
          textStyle:
              const TextStyle(fontWeight: FontWeight.w700, fontSize: 14.5),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: AppColors.primary,
          side: BorderSide(
            color: isNeon ? const Color(0xFFC7D2FE) : const Color(0xFFA7E3CF),
          ),
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
        ),
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        elevation: 3,
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith((_) => Colors.white),
        trackColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) return AppColors.primary;
          return isNeon ? const Color(0xFFC5CCE6) : const Color(0xFFB4CEC5);
        }),
      ),
      dividerTheme: DividerThemeData(
        color: AppColors.lightBorder,
        thickness: 1,
        space: 1,
      ),
      cupertinoOverrideTheme: CupertinoThemeData(
        brightness: Brightness.light,
        primaryColor: AppColors.primary,
      ),
      pageTransitionsTheme: const PageTransitionsTheme(
        builders: {
          TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
          TargetPlatform.macOS: CupertinoPageTransitionsBuilder(),
        },
      ),
    );
  }

  static ThemeData dark({
    AppThemePalette palette = AppThemePalette.oceanMint,
  }) {
    AppColors.setPalette(palette);
    final isNeon = palette == AppThemePalette.neonWave;
    final onPrimary = isNeon ? const Color(0xFF0A0D18) : const Color(0xFF06211A);
    final primaryContainer =
        isNeon ? const Color(0xFF232B5B) : const Color(0xFF11463A);
    final onPrimaryContainer =
        isNeon ? const Color(0xFFE0E7FF) : const Color(0xFFD6F7EC);
    final secondaryContainer =
        isNeon ? const Color(0xFF2B245A) : const Color(0xFF13483C);
    final onSurface =
        isNeon ? const Color(0xFFF1F5FF) : const Color(0xFFEFFAF7);
    final onSurfaceVariant =
        isNeon ? const Color(0xFF94A3C8) : const Color(0xFF93B3AC);

    final colorScheme = ColorScheme.dark(
      primary: AppColors.primaryLight,
      onPrimary: onPrimary,
      primaryContainer: primaryContainer,
      onPrimaryContainer: onPrimaryContainer,
      secondary: AppColors.brandMid,
      onSecondary: Colors.white,
      secondaryContainer: secondaryContainer,
      onSecondaryContainer: onPrimaryContainer,
      tertiary: AppColors.brandRight,
      onTertiary: Colors.white,
      surface: AppColors.darkSurface,
      onSurface: onSurface,
      onSurfaceVariant: onSurfaceVariant,
      outline: AppColors.darkBorder,
      outlineVariant: AppColors.darkBorder,
      surfaceContainerHighest: AppColors.darkSurfaceElevated,
    );

    return ThemeData(
      useMaterial3: true,
      fontFamily: 'Inter',
      colorScheme: colorScheme,
      scaffoldBackgroundColor: AppColors.darkBackground,
      iconTheme: IconThemeData(color: onSurface),
      listTileTheme: ListTileThemeData(iconColor: onSurfaceVariant),
      appBarTheme: AppBarTheme(
        backgroundColor: AppColors.darkBackground,
        foregroundColor: onSurface,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: TextStyle(
          fontFamily: 'Inter',
          fontSize: 21,
          fontWeight: FontWeight.w800,
          color: onSurface,
          letterSpacing: -0.5,
        ),
      ),
      datePickerTheme: DatePickerThemeData(
        backgroundColor: AppColors.darkSurface,
        surfaceTintColor: Colors.transparent,
        headerBackgroundColor: AppColors.primaryDeep,
        headerForegroundColor: Colors.white,
        rangePickerBackgroundColor: AppColors.darkSurface,
        rangePickerSurfaceTintColor: Colors.transparent,
        rangePickerHeaderBackgroundColor: AppColors.primaryDeep,
        rangePickerHeaderForegroundColor: Colors.white,
        rangePickerHeaderHeadlineStyle: const TextStyle(
          fontFamily: 'Inter',
          fontSize: 21,
          fontWeight: FontWeight.w800,
          color: Colors.white,
        ),
        rangePickerHeaderHelpStyle: TextStyle(
          fontFamily: 'Inter',
          fontSize: 12.5,
          fontWeight: FontWeight.w600,
          color: onPrimaryContainer,
        ),
        rangeSelectionBackgroundColor: primaryContainer,
        rangeSelectionOverlayColor: WidgetStateProperty.all(
          AppColors.primaryLight.withValues(alpha: 0.16),
        ),
        dayForegroundColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) return onPrimary;
          if (states.contains(WidgetState.disabled)) {
            return isNeon ? const Color(0xFF4F5A7B) : const Color(0xFF4F6E68);
          }
          return onSurface;
        }),
        dayBackgroundColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return AppColors.primaryLight;
          }
          return null;
        }),
        todayForegroundColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) return onPrimary;
          return AppColors.primaryLight;
        }),
        todayBorder: BorderSide(color: AppColors.primaryLight, width: 1.4),
        weekdayStyle: TextStyle(
          fontFamily: 'Inter',
          fontSize: 12,
          fontWeight: FontWeight.w700,
          color: onSurfaceVariant,
        ),
        dayStyle: const TextStyle(
          fontFamily: 'Inter',
          fontSize: 13.5,
          fontWeight: FontWeight.w600,
        ),
        confirmButtonStyle: TextButton.styleFrom(
          foregroundColor: AppColors.primaryLight,
          textStyle: const TextStyle(
            fontFamily: 'Inter',
            fontWeight: FontWeight.w800,
          ),
        ),
        cancelButtonStyle: TextButton.styleFrom(
          foregroundColor: onSurfaceVariant,
          textStyle: const TextStyle(
            fontFamily: 'Inter',
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      cardTheme: CardThemeData(
        color: AppColors.darkSurface,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(22),
          side: BorderSide(color: AppColors.darkBorder, width: 1),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: AppColors.darkSurface,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide(color: AppColors.darkBorder),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide(color: AppColors.darkBorder),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide(color: AppColors.primaryLight, width: 1.8),
        ),
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      ),
      chipTheme: ChipThemeData(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        side: BorderSide(color: AppColors.darkBorder),
        backgroundColor: AppColors.darkSurface,
        selectedColor: AppColors.primary,
        checkmarkColor: Colors.white,
        labelStyle: TextStyle(
          color: onSurface,
          fontWeight: FontWeight.w600,
        ),
        secondaryLabelStyle: const TextStyle(
          color: Colors.white,
          fontWeight: FontWeight.w700,
        ),
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: ButtonStyle(
          backgroundColor: WidgetStateProperty.resolveWith((states) {
            if (states.contains(WidgetState.selected)) {
              return AppColors.primary;
            }
            return AppColors.darkSurface;
          }),
          foregroundColor: WidgetStateProperty.resolveWith((states) {
            if (states.contains(WidgetState.selected)) {
              return Colors.white;
            }
            return onSurfaceVariant;
          }),
          side: WidgetStateProperty.all(
            BorderSide(color: AppColors.darkBorder),
          ),
          shape: WidgetStateProperty.all(
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
          ),
          textStyle: WidgetStateProperty.all(
            const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
          ),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: AppColors.primary,
          foregroundColor: Colors.white,
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
          textStyle:
              const TextStyle(fontWeight: FontWeight.w700, fontSize: 14.5),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: AppColors.primaryLight,
          side: BorderSide(color: AppColors.darkBorder),
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
        ),
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        elevation: 3,
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith((_) => Colors.white),
        trackColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return AppColors.primaryLight;
          }
          return isNeon ? const Color(0xFF283359) : const Color(0xFF21434A);
        }),
      ),
      dividerTheme: DividerThemeData(
        color: AppColors.darkBorder,
        thickness: 1,
        space: 1,
      ),
      cupertinoOverrideTheme: CupertinoThemeData(
        brightness: Brightness.dark,
        primaryColor: AppColors.primaryLight,
      ),
      pageTransitionsTheme: const PageTransitionsTheme(
        builders: {
          TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
          TargetPlatform.macOS: CupertinoPageTransitionsBuilder(),
        },
      ),
    );
  }
}
