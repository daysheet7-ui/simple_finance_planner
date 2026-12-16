import 'package:flutter/material.dart';

class AppColors {
  AppColors._();

  // Signature DaySheet.id 3-Color Brand Palette (Kiri: #34D399 • Tengah: #10B981 • Kanan: #0EA5E9)
  static const Color brandLeft = Color(0xFF34D399); // Fresh Mint Emerald
  static const Color brandMid = Color(0xFF10B981); // Vivid Emerald
  static const Color brandRight = Color(0xFF0EA5E9); // Bright Sky Blue

  // Vivid DaySheet Emerald-Green primary (ala Livin' versi hijau fimo by daysheet)
  static const Color primary = Color(0xFF0FA378); // Crisp DaySheet Emerald
  static const Color primaryLight = Color(0xFF34D399); // Luminous Mint Emerald (Dark)
  static const Color primaryDeep = Color(0xFF0A7D5C); // Deep Emerald
  static const Color skyAccent = Color(0xFF0EA5E9); // Sky Blue Accent
  static const Color violetAccent = Color(0xFF10B981); // Secondary Emerald Accent
  static const Color gold = Color(0xFFF59E0B); // Warm Amber Highlight
  static const Color goldSoft = Color(0xFFFFF5DC);

  // Vivid clean semantic colors
  static const Color income = Color(0xFF10B981); // Fresh Emerald Mint
  static const Color expense = Color(0xFFF43F5E); // Vivid Coral Pink
  static const Color needs = Color(0xFF0284C7); // Crisp Ocean Blue
  static const Color wants = Color(0xFFF59E0B); // Warm Amber
  static const Color saving = Color(0xFF0D9488); // Deep Emerald Teal
  static const Color warning = Color(0xFFF59E0B);
  static const Color cyan = Color(0xFF0EA5E9);

  // Clean Light mode surfaces (kartu putih murni kontras di atas bg hijau-keputihan ala Livin')
  static const Color lightBackground = Color(0xFFEAF8F3);
  static const Color lightSurface = Color(0xFFFFFFFF);
  static const Color lightBorder = Color(0xFFD5EDE4);
  static const Color skyTint = Color(0xFFE3F7F0); // Soft emerald-mint pill fill
  static const Color skySoftCard = Color(0xFFF1FBF7);

  // Soft Pastel Bento tints (Light mode)
  static const Color bentoCream = Color(0xFFFFF5E0); // Soft Sunny Amber
  static const Color bentoBlush = Color(0xFFFFEBF0); // Soft Coral Pink
  static const Color bentoIce = Color(0xFFE3F4FE); // Soft Sky Blue
  static const Color bentoSage = Color(0xFFE2F9EF); // Soft Emerald Mint
  static const Color bentoLavender = Color(0xFFE2F6F4); // Soft Teal Mist

  // Dark mode Deep Emerald-Ocean palette
  static const Color darkBackground = Color(0xFF07161B);
  static const Color darkSurface = Color(0xFF0F242B);
  static const Color darkSurfaceElevated = Color(0xFF16323B);
  static const Color darkBorder = Color(0xFF204550);

  static Color bentoBg(BuildContext context, Color lightTint) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    if (!isDark) return lightTint;
    if (lightTint == bentoSage) return const Color(0xFF0C2D27);
    if (lightTint == bentoBlush) return const Color(0xFF2C1822);
    if (lightTint == bentoIce) return const Color(0xFF0E283C);
    if (lightTint == bentoCream) return const Color(0xFF2C2418);
    if (lightTint == bentoLavender) return const Color(0xFF0E2D30);
    return darkSurface;
  }

  /// Signature DaySheet.id 3-Color Horizontal Gradient (#34D399 -> #10B981 -> #0EA5E9)
  static LinearGradient brandGradient(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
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
        brandLeft,
        brandMid,
        brandRight,
      ],
      stops: [0.0, 0.5, 1.0],
    );
  }

  /// Background ala Livin' versi hijau fimo by daysheet:
  /// Hijau emerald vivid di atas yang berpadu lembut dengan semburat putih-mint ke bawah
  /// sehingga kartu putih murni mengapung kontras & bersih (1 static LinearGradient = 0 lag!)
  static LinearGradient pageBackdropGradient(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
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

  /// Gradasi Emerald senada dengan tema utama (untuk Savings Information, dsb.)
  static LinearGradient emeraldHeaderGradient(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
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
            ? Colors.black.withValues(alpha: 0.24)
            : const Color(0xFF0A6E51).withValues(alpha: 0.08),
        blurRadius: 10,
        offset: const Offset(0, 4),
      ),
    ];
  }

  static List<BoxShadow> brandGlowShadow(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return [
      BoxShadow(
        color: const Color(0xFF10B981).withValues(alpha: isDark ? 0.26 : 0.20),
        blurRadius: 12,
        spreadRadius: -2,
        offset: const Offset(0, 5),
      ),
    ];
  }
}

class AppTheme {
  AppTheme._();

  static ThemeData light() {
    const colorScheme = ColorScheme.light(
      primary: AppColors.primary,
      onPrimary: Colors.white,
      primaryContainer: AppColors.skyTint,
      onPrimaryContainer: Color(0xFF074938),
      secondary: AppColors.brandMid,
      onSecondary: Colors.white,
      secondaryContainer: AppColors.skyTint,
      onSecondaryContainer: Color(0xFF084A39),
      tertiary: AppColors.brandLeft,
      onTertiary: Color(0xFF06251F),
      surface: AppColors.lightSurface,
      onSurface: Color(0xFF0E211E),
      onSurfaceVariant: Color(0xFF4F6B66),
      outline: AppColors.lightBorder,
      outlineVariant: AppColors.lightBorder,
      surfaceContainerHighest: AppColors.skyTint,
    );

    return ThemeData(
      useMaterial3: true,
      fontFamily: 'Inter',
      colorScheme: colorScheme,
      scaffoldBackgroundColor: AppColors.lightBackground,
      appBarTheme: const AppBarTheme(
        backgroundColor: AppColors.lightBackground,
        foregroundColor: Color(0xFF0E211E),
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: TextStyle(
          fontFamily: 'Inter',
          fontSize: 21,
          fontWeight: FontWeight.w800,
          color: Color(0xFF0E211E),
          letterSpacing: -0.5,
        ),
        iconTheme: IconThemeData(color: Color(0xFF0E211E)),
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
        rangePickerHeaderHelpStyle: const TextStyle(
          fontFamily: 'Inter',
          fontSize: 12.5,
          fontWeight: FontWeight.w600,
          color: Color(0xFFE0FBF1),
        ),
        rangeSelectionBackgroundColor: const Color(0xFFC8F2E3),
        rangeSelectionOverlayColor: WidgetStateProperty.all(
          AppColors.primary.withValues(alpha: 0.14),
        ),
        dayForegroundColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) return Colors.white;
          if (states.contains(WidgetState.disabled)) {
            return const Color(0xFF9EB5AE);
          }
          return const Color(0xFF092D24);
        }),
        dayBackgroundColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) return AppColors.primary;
          return null;
        }),
        todayForegroundColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) return Colors.white;
          return AppColors.primaryDeep;
        }),
        todayBorder: const BorderSide(color: AppColors.primary, width: 1.4),
        weekdayStyle: const TextStyle(
          fontFamily: 'Inter',
          fontSize: 12,
          fontWeight: FontWeight.w700,
          color: Color(0xFF3A6257),
        ),
        dayStyle: const TextStyle(
          fontFamily: 'Inter',
          fontSize: 13.5,
          fontWeight: FontWeight.w600,
        ),
        yearForegroundColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) return Colors.white;
          return const Color(0xFF092D24);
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
          foregroundColor: const Color(0xFF4F6B66),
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
          side: const BorderSide(color: AppColors.lightBorder, width: 1),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: AppColors.lightSurface,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: AppColors.lightBorder),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: AppColors.lightBorder),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: AppColors.primary, width: 1.8),
        ),
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      ),
      chipTheme: ChipThemeData(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        side: const BorderSide(color: AppColors.lightBorder),
        backgroundColor: AppColors.lightSurface,
        selectedColor: AppColors.primary,
        checkmarkColor: Colors.white,
        labelStyle: const TextStyle(
          color: Color(0xFF0E211E),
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
            return const Color(0xFF3E5E58);
          }),
          side: WidgetStateProperty.all(
            const BorderSide(color: AppColors.lightBorder),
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
          side: const BorderSide(color: Color(0xFFA7E3CF)),
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
        ),
      ),
      floatingActionButtonTheme: const FloatingActionButtonThemeData(
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        elevation: 3,
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith((_) => Colors.white),
        trackColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) return AppColors.primary;
          return const Color(0xFFB4CEC5);
        }),
      ),
      dividerTheme: const DividerThemeData(
        color: AppColors.lightBorder,
        thickness: 1,
        space: 1,
      ),
    );
  }

  static ThemeData dark() {
    const colorScheme = ColorScheme.dark(
      primary: AppColors.primaryLight,
      onPrimary: Color(0xFF06211A),
      primaryContainer: Color(0xFF11463A),
      onPrimaryContainer: Color(0xFFD6F7EC),
      secondary: AppColors.brandMid,
      onSecondary: Color(0xFF051C16),
      secondaryContainer: Color(0xFF13483C),
      onSecondaryContainer: Color(0xFFD6F7EC),
      tertiary: AppColors.brandMid,
      onTertiary: Color(0xFF06211A),
      surface: AppColors.darkSurface,
      onSurface: Color(0xFFEFFAF7),
      onSurfaceVariant: Color(0xFF93B3AC),
      outline: AppColors.darkBorder,
      outlineVariant: AppColors.darkBorder,
      surfaceContainerHighest: AppColors.darkSurfaceElevated,
    );

    return ThemeData(
      useMaterial3: true,
      fontFamily: 'Inter',
      colorScheme: colorScheme,
      scaffoldBackgroundColor: AppColors.darkBackground,
      appBarTheme: const AppBarTheme(
        backgroundColor: AppColors.darkBackground,
        foregroundColor: Color(0xFFEFFAF7),
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: TextStyle(
          fontFamily: 'Inter',
          fontSize: 21,
          fontWeight: FontWeight.w800,
          color: Color(0xFFEFFAF7),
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
        rangePickerHeaderHelpStyle: const TextStyle(
          fontFamily: 'Inter',
          fontSize: 12.5,
          fontWeight: FontWeight.w600,
          color: Color(0xFFC8F2E3),
        ),
        rangeSelectionBackgroundColor: const Color(0xFF144B3E),
        rangeSelectionOverlayColor: WidgetStateProperty.all(
          AppColors.primaryLight.withValues(alpha: 0.16),
        ),
        dayForegroundColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return const Color(0xFF052019);
          }
          if (states.contains(WidgetState.disabled)) {
            return const Color(0xFF4F6E68);
          }
          return const Color(0xFFEFFAF7);
        }),
        dayBackgroundColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return AppColors.primaryLight;
          }
          return null;
        }),
        todayForegroundColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return const Color(0xFF052019);
          }
          return AppColors.primaryLight;
        }),
        todayBorder:
            const BorderSide(color: AppColors.primaryLight, width: 1.4),
        weekdayStyle: const TextStyle(
          fontFamily: 'Inter',
          fontSize: 12,
          fontWeight: FontWeight.w700,
          color: Color(0xFF93B3AC),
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
          foregroundColor: const Color(0xFF93B3AC),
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
          side: const BorderSide(color: AppColors.darkBorder, width: 1),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: AppColors.darkSurface,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: AppColors.darkBorder),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: AppColors.darkBorder),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide:
              const BorderSide(color: AppColors.primaryLight, width: 1.8),
        ),
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      ),
      chipTheme: ChipThemeData(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        side: const BorderSide(color: AppColors.darkBorder),
        backgroundColor: AppColors.darkSurface,
        selectedColor: AppColors.primary,
        checkmarkColor: Colors.white,
        labelStyle: const TextStyle(
          color: Color(0xFFEFFAF7),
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
            return const Color(0xFF93B3AC);
          }),
          side: WidgetStateProperty.all(
            const BorderSide(color: AppColors.darkBorder),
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
          side: const BorderSide(color: AppColors.darkBorder),
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
        ),
      ),
      floatingActionButtonTheme: const FloatingActionButtonThemeData(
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
          return const Color(0xFF21434A);
        }),
      ),
      dividerTheme: const DividerThemeData(
        color: AppColors.darkBorder,
        thickness: 1,
        space: 1,
      ),
    );
  }
}
