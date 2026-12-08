import 'package:flutter/material.dart';

/// Matte dark cinema-rig theme for the Weebill-S Joy-Con controller app.
abstract final class StudioColors {
  static const Color background = Color(0xFF0D1117);
  static const Color surface = Color(0xFF161B22);
  static const Color surfaceElevated = Color(0xFF1C232D);
  static const Color border = Color(0xFF212833);
  static const Color borderStrong = Color(0xFF303A4A);

  static const Color amber = Color(0xFFFF8A1F);
  static const Color cyan = Color(0xFF38BDF8);
  static const Color green = Color(0xFF22C55E);
  static const Color red = Color(0xFFEF4444);

  static const Color textPrimary = Color(0xFFF0F6FC);
  static const Color textSecondary = Color(0xFF8B949E);
}

ThemeData buildStudioTheme() {
  const colorScheme = ColorScheme.dark(
    primary: StudioColors.amber,
    onPrimary: Color(0xFF1A0F00),
    secondary: StudioColors.cyan,
    onSecondary: Color(0xFF001B26),
    surface: StudioColors.surface,
    onSurface: StudioColors.textPrimary,
    error: StudioColors.red,
    onError: Colors.white,
    outline: StudioColors.borderStrong,
  );

  return ThemeData(
    useMaterial3: true,
    brightness: Brightness.dark,
    colorScheme: colorScheme,
    scaffoldBackgroundColor: StudioColors.background,
    cardTheme: CardThemeData(
      color: StudioColors.surface,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: const BorderSide(color: StudioColors.border),
      ),
    ),
    appBarTheme: const AppBarTheme(
      backgroundColor: StudioColors.background,
      foregroundColor: StudioColors.textPrimary,
      elevation: 0,
      centerTitle: false,
    ),
    dividerTheme: const DividerThemeData(
      color: StudioColors.border,
      thickness: 1,
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: StudioColors.surface,
      indicatorColor: StudioColors.amber.withValues(alpha: 0.2),
      labelTextStyle: WidgetStateProperty.resolveWith((states) {
        final selected = states.contains(WidgetState.selected);
        return TextStyle(
          fontSize: 12,
          fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
          color: selected ? StudioColors.amber : StudioColors.textSecondary,
        );
      }),
    ),
    navigationRailTheme: NavigationRailThemeData(
      backgroundColor: StudioColors.surface,
      indicatorColor: StudioColors.amber.withValues(alpha: 0.2),
      selectedIconTheme: const IconThemeData(color: StudioColors.amber),
      unselectedIconTheme: const IconThemeData(color: StudioColors.textSecondary),
      selectedLabelTextStyle: const TextStyle(
        color: StudioColors.amber,
        fontWeight: FontWeight.w600,
      ),
      unselectedLabelTextStyle: const TextStyle(
        color: StudioColors.textSecondary,
        fontWeight: FontWeight.w500,
      ),
    ),
    sliderTheme: SliderThemeData(
      activeTrackColor: StudioColors.amber,
      inactiveTrackColor: StudioColors.borderStrong,
      thumbColor: StudioColors.amber,
      overlayColor: StudioColors.amber.withValues(alpha: 0.16),
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: ButtonStyle(
        backgroundColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return StudioColors.amber.withValues(alpha: 0.2);
          }
          return StudioColors.surfaceElevated;
        }),
        foregroundColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return StudioColors.amber;
          }
          return StudioColors.textSecondary;
        }),
        side: WidgetStateProperty.all(
          const BorderSide(color: StudioColors.borderStrong),
        ),
      ),
    ),
  );
}
