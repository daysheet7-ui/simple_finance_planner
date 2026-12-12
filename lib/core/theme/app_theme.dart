import 'package:flutter/material.dart';

class AppColors {
  AppColors._();

  // Signature Velora-inspired Airy Fintech palette (Sky Blue -> Periwinkle Indigo -> Soft Violet)
  static const Color primary = Color(0xFF5B5EF4); // Electric Periwinkle Indigo
  static const Color primaryLight = Color(0xFF8B93FF); // Luminous Indigo (Dark)
  static const Color primaryDeep = Color(0xFF3E42D9); // Deep Royal Indigo
  static const Color skyAccent = Color(0xFF2EA8FF); // Bright Sky Blue
  static const Color violetAccent = Color(0xFFA67BFF); // Soft Orchid Violet
  static const Color gold = Color(0xFFF59E0B); // Warm Amber Highlight
  static const Color goldSoft = Color(0xFFFFF5DC);

  // Vivid clean semantic colors (matching Top Categories & Transactions)
  static const Color income = Color(0xFF10B981); // Fresh Emerald Mint
  static const Color expense = Color(0xFFF43F5E); // Vivid Coral Pink
  static const Color needs = Color(0xFF3B82F6); // Crisp Cobalt Blue
  static const Color wants = Color(0xFFF59E0B); // Warm Amber
  static const Color saving = Color(0xFF7C3AED); // Luminous Violet
  static const Color warning = Color(0xFFF59E0B);
  static const Color cyan = Color(0xFF0EA5E9);

  // Airy Cool Snow-White canvas & pure elevated surfaces (Light mode)
  static const Color lightBackground = Color(0xFFF5F7FE);
  static const Color lightSurface = Color(0xFFFFFFFF);
  static const Color lightBorder = Color(0xFFE7ECF8);
  static const Color skyTint = Color(0xFFEEF1FF); // Soft periwinkle icon pill fill
  static const Color skySoftCard = Color(0xFFF7F9FF);

  // Soft Pastel Bento tints (Light mode)
  static const Color bentoCream = Color(0xFFFFF6E5); // Soft Sunny Amber
  static const Color bentoBlush = Color(0xFFFFEDF2); // Soft Coral Pink
  static const Color bentoIce = Color(0xFFEDF5FF); // Soft Sky Blue
  static const Color bentoSage = Color(0xFFE8FAF2); // Soft Emerald Mint
  static const Color bentoLavender = Color(0xFFF2EEFF); // Soft Orchid Lavender

  // Dark mode Velvet Midnight palette (clean, deep, vibrant)
  static const Color darkBackground = Color(0xFF0B0E1A);
  static const Color darkSurface = Color(0xFF14192C);
  static const Color darkSurfaceElevated = Color(0xFF1C233D);
  static const Color darkBorder = Color(0xFF252E4D);

  static Color bentoBg(BuildContext context, Color lightTint) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    if (!isDark) return lightTint;
    if (lightTint == bentoSage) return const Color(0xFF0E2626);
    if (lightTint == bentoBlush) return const Color(0xFF2A1525);
    if (lightTint == bentoIce) return const Color(0xFF112244);
    if (lightTint == bentoCream) return const Color(0xFF292118);
    if (lightTint == bentoLavender) return const Color(0xFF1F1A42);
    return darkSurface;
  }

  /// Signature Sky Blue -> Periwinkle Indigo -> Orchid Violet hero gradient (Velora style)
  static LinearGradient brandGradient(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    if (isDark) {
      return const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [
          Color(0xFF1E78E0),
          Color(0xFF4B52DE),
          Color(0xFF8355E6),
        ],
      );
    }
    return const LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: [
        Color(0xFF2EA8FF),
        Color(0xFF5E6AF6),
        Color(0xFFA77BFF),
      ],
    );
  }

  /// Alias untuk header gradient (konsisten di Profile/Settings & Banner)
  static LinearGradient headerGradient(BuildContext context) =>
      brandGradient(context);

  /// Alias untuk kartu accent gradient (Saving Hero, Rekening Koran, Table Header)
  static LinearGradient appBarGradient(BuildContext context) =>
      brandGradient(context);

  static List<BoxShadow> floatingCardShadow(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return [
      BoxShadow(
        color: isDark
            ? Colors.black.withValues(alpha: 0.34)
            : const Color(0xFF4F46E5).withValues(alpha: 0.07),
        blurRadius: 22,
        offset: const Offset(0, 8),
      ),
    ];
  }

  static List<BoxShadow> brandGlowShadow(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return [
      BoxShadow(
        color: const Color(0xFF5B5EF4).withValues(alpha: isDark ? 0.32 : 0.28),
        blurRadius: 24,
        spreadRadius: -4,
        offset: const Offset(0, 12),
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
      secondary: AppColors.violetAccent,
      onSecondary: Colors.white,
      tertiary: AppColors.skyAccent,
      onTertiary: Colors.white,
      surface: AppColors.lightSurface,
      onSurface: Color(0xFF111827),
      onSurfaceVariant: Color(0xFF6B7280),
      outline: AppColors.lightBorder,
      outlineVariant: AppColors.lightBorder,
      surfaceContainerHighest: Color(0xFFEEF1FF),
    );

    return ThemeData(
      useMaterial3: true,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: AppColors.lightBackground,
      appBarTheme: const AppBarTheme(
        backgroundColor: AppColors.lightBackground,
        foregroundColor: Color(0xFF111827),
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: TextStyle(
          fontSize: 21,
          fontWeight: FontWeight.w800,
          color: Color(0xFF111827),
          letterSpacing: -0.5,
        ),
        iconTheme: IconThemeData(color: Color(0xFF111827)),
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
          color: Color(0xFF111827),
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
            return const Color(0xFF4B5563);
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
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
          textStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14.5),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: AppColors.primary,
          side: const BorderSide(color: Color(0xFFD5DCFA)),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
        ),
      ),
      floatingActionButtonTheme: const FloatingActionButtonThemeData(
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        elevation: 4,
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith((_) => Colors.white),
        trackColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) return AppColors.primary;
          return const Color(0xFFD1D5DB);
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
      onPrimary: Color(0xFF0A0D1E),
      secondary: AppColors.violetAccent,
      onSecondary: Color(0xFF0A0D1E),
      tertiary: AppColors.skyAccent,
      onTertiary: Color(0xFF071326),
      surface: AppColors.darkSurface,
      onSurface: Color(0xFFF3F5FC),
      onSurfaceVariant: Color(0xFF9CA3AF),
      outline: AppColors.darkBorder,
      outlineVariant: AppColors.darkBorder,
      surfaceContainerHighest: AppColors.darkSurfaceElevated,
    );

    return ThemeData(
      useMaterial3: true,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: AppColors.darkBackground,
      appBarTheme: const AppBarTheme(
        backgroundColor: AppColors.darkBackground,
        foregroundColor: Color(0xFFF3F5FC),
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: TextStyle(
          fontSize: 21,
          fontWeight: FontWeight.w800,
          color: Color(0xFFF3F5FC),
          letterSpacing: -0.5,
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
          borderSide: const BorderSide(color: AppColors.primaryLight, width: 1.8),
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
          color: Color(0xFFF3F5FC),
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
            return const Color(0xFF9CA3AF);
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
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
          textStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14.5),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: AppColors.primaryLight,
          side: const BorderSide(color: AppColors.darkBorder),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
        ),
      ),
      floatingActionButtonTheme: const FloatingActionButtonThemeData(
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        elevation: 4,
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith((_) => Colors.white),
        trackColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return AppColors.primaryLight;
          }
          return const Color(0xFF283152);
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
