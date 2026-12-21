import 'package:material_ui/material_ui.dart';

/// Original MyMuse visual identity: warm espresso dark theme & warm cream light theme
/// with distinctive coral accents. No third-party brand palettes or online font fetches.
abstract final class MyMuseColors {
  // Warm dark palette
  static const Color darkCanvas = Color(0xFF141110);
  static const Color darkSurface = Color(0xFF1D1816);
  static const Color darkCard = Color(0xFF28211E);
  static const Color darkCardHover = Color(0xFF332A26);
  static const Color darkOutline = Color(0xFF3D332E);
  static const Color darkText = Color(0xFFF6EFEA);
  static const Color darkTextMuted = Color(0xFFB5A69E);
  static const Color darkCoral = Color(0xFFFF6B4A);
  static const Color darkCoralSoft = Color(0xFF3E221B);
  static const Color darkOnCoral = Color(0xFF1B0E0A);
  static const Color darkAmber = Color(0xFFF4B860);

  // Warm light palette
  static const Color lightCanvas = Color(0xFFFAF7F4);
  static const Color lightSurface = Color(0xFFF2ECE6);
  static const Color lightCard = Color(0xFFFFFFFF);
  static const Color lightCardHover = Color(0xFFECE4DC);
  static const Color lightOutline = Color(0xFFDCD2C8);
  static const Color lightText = Color(0xFF221A17);
  static const Color lightTextMuted = Color(0xFF6B5B53);
  static const Color lightCoral = Color(0xFFD94A2B);
  static const Color lightCoralSoft = Color(0xFFFCE7E1);
  static const Color lightOnCoral = Color(0xFFFFFFFF);
  static const Color lightAmber = Color(0xFF9C6615);

  // Curated warm fallback artwork gradients (deterministic per title hash).
  static const List<List<Color>> artworkGradients = [
    [Color(0xFF6C3428), Color(0xFFBA704F)],
    [Color(0xFF2D4059), Color(0xFFEA5455)],
    [Color(0xFF4A314D), Color(0xFFA86464)],
    [Color(0xFF3A4F41), Color(0xFFB97A56)],
    [Color(0xFF5D3A3A), Color(0xFFD98850)],
    [Color(0xFF2B3A4A), Color(0xFFC26D53)],
  ];
}

abstract final class MyMuseTheme {
  static ThemeData dark() {
    const scheme = ColorScheme(
      brightness: Brightness.dark,
      primary: MyMuseColors.darkCoral,
      onPrimary: MyMuseColors.darkOnCoral,
      primaryContainer: MyMuseColors.darkCoralSoft,
      onPrimaryContainer: Color(0xFFFFC2B3),
      secondary: MyMuseColors.darkAmber,
      onSecondary: Color(0xFF261A04),
      secondaryContainer: Color(0xFF3A2C16),
      onSecondaryContainer: Color(0xFFFBE0B0),
      tertiary: Color(0xFFE09F87),
      onTertiary: Color(0xFF2B1710),
      error: Color(0xFFFF7A7A),
      onError: Color(0xFF2B0A0A),
      surface: MyMuseColors.darkSurface,
      onSurface: MyMuseColors.darkText,
      surfaceContainerLowest: MyMuseColors.darkCanvas,
      surfaceContainerLow: MyMuseColors.darkSurface,
      surfaceContainer: Color(0xFF221C19),
      surfaceContainerHigh: MyMuseColors.darkCard,
      surfaceContainerHighest: MyMuseColors.darkCardHover,
      onSurfaceVariant: MyMuseColors.darkTextMuted,
      outline: MyMuseColors.darkOutline,
      outlineVariant: Color(0xFF2E2622),
    );
    return _build(scheme, MyMuseColors.darkCanvas, MyMuseColors.darkCard);
  }

  static ThemeData light() {
    const scheme = ColorScheme(
      brightness: Brightness.light,
      primary: MyMuseColors.lightCoral,
      onPrimary: MyMuseColors.lightOnCoral,
      primaryContainer: MyMuseColors.lightCoralSoft,
      onPrimaryContainer: Color(0xFF6B1E0D),
      secondary: MyMuseColors.lightAmber,
      onSecondary: Color(0xFFFFFFFF),
      secondaryContainer: Color(0xFFF6E7CC),
      onSecondaryContainer: Color(0xFF472C04),
      tertiary: Color(0xFF8C5340),
      onTertiary: Color(0xFFFFFFFF),
      error: Color(0xFFB3261E),
      onError: Color(0xFFFFFFFF),
      surface: MyMuseColors.lightSurface,
      onSurface: MyMuseColors.lightText,
      surfaceContainerLowest: MyMuseColors.lightCard,
      surfaceContainerLow: MyMuseColors.lightCanvas,
      surfaceContainer: MyMuseColors.lightSurface,
      surfaceContainerHigh: MyMuseColors.lightCardHover,
      surfaceContainerHighest: Color(0xFFE4DAD0),
      onSurfaceVariant: MyMuseColors.lightTextMuted,
      outline: MyMuseColors.lightOutline,
      outlineVariant: Color(0xFFE8DFD6),
    );
    return _build(scheme, MyMuseColors.lightCanvas, MyMuseColors.lightCard);
  }

  static ThemeData _build(ColorScheme scheme, Color scaffoldBg, Color cardBg) {
    final baseText = scheme.brightness == Brightness.dark
        ? ThemeData.dark(useMaterial3: true).textTheme
        : ThemeData.light(useMaterial3: true).textTheme;

    final textTheme = baseText.apply(
      bodyColor: scheme.onSurface,
      displayColor: scheme.onSurface,
    ).copyWith(
      headlineMedium: baseText.headlineMedium?.copyWith(
        fontWeight: FontWeight.w700,
        letterSpacing: -0.5,
      ),
      titleLarge: baseText.titleLarge?.copyWith(
        fontWeight: FontWeight.w700,
        letterSpacing: -0.3,
      ),
      titleMedium: baseText.titleMedium?.copyWith(
        fontWeight: FontWeight.w600,
      ),
      bodyMedium: baseText.bodyMedium?.copyWith(height: 1.4),
      labelMedium: baseText.labelMedium?.copyWith(
        letterSpacing: 0.2,
        fontWeight: FontWeight.w600,
      ),
    );

    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      scaffoldBackgroundColor: scaffoldBg,
      canvasColor: scaffoldBg,
      textTheme: textTheme,
      appBarTheme: AppBarTheme(
        backgroundColor: scaffoldBg,
        foregroundColor: scheme.onSurface,
        elevation: 0,
        scrolledUnderElevation: 0,
        surfaceTintColor: Colors.transparent,
      ),
      cardTheme: CardThemeData(
        color: cardBg,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: scheme.outlineVariant),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: cardBg,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: scheme.brightness == Brightness.dark
            ? const Color(0xFF332A26)
            : const Color(0xFF2B211D),
        contentTextStyle: const TextStyle(color: Color(0xFFF6EFEA)),
        actionTextColor: MyMuseColors.darkCoral,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: scheme.surfaceContainerHigh,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: scheme.outlineVariant),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: scheme.outlineVariant),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: scheme.primary, width: 1.5),
        ),
      ),
      sliderTheme: SliderThemeData(
        activeTrackColor: scheme.primary,
        inactiveTrackColor: scheme.outline.withValues(alpha: 0.45),
        thumbColor: scheme.primary,
        overlayColor: scheme.primary.withValues(alpha: 0.16),
        trackHeight: 4,
        thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
          textStyle: const TextStyle(fontWeight: FontWeight.w600),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          side: BorderSide(color: scheme.outline),
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
        ),
      ),
      dividerTheme: DividerThemeData(
        color: scheme.outlineVariant,
        space: 1,
        thickness: 1,
      ),
    );
  }
}
