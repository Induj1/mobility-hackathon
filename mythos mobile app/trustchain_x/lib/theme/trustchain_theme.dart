import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../core/theme_tokens.dart';

ThemeData buildTrustchainTheme() {
  final baseText = GoogleFonts.interTextTheme(
    ThemeData.dark().textTheme,
  );
  return ThemeData(
    useMaterial3: true,
    brightness: Brightness.dark,
    scaffoldBackgroundColor: TrustchainColors.background,
    colorScheme: ColorScheme.dark(
      primary: TrustchainColors.accent,
      onPrimary: Colors.white,
      primaryContainer: TrustchainColors.accentDark,
      onPrimaryContainer: Colors.white,
      secondary: TrustchainColors.surfaceElevated,
      onSecondary: TrustchainColors.textPrimary,
      surface: TrustchainColors.surface,
      onSurface: TrustchainColors.textPrimary,
      error: TrustchainColors.danger,
      onError: Colors.white,
      outline: TrustchainColors.borderSubtle,
    ),
    textTheme: baseText.apply(
      bodyColor: TrustchainColors.textPrimary,
      displayColor: TrustchainColors.textPrimary,
    ),
    dividerColor: TrustchainColors.borderSubtle,
    splashFactory: InkRipple.splashFactory,
    navigationBarTheme: NavigationBarThemeData(
      indicatorColor: TrustchainColors.accent.withValues(alpha: 0.18),
      backgroundColor: TrustchainColors.surface.withValues(alpha: 0.94),
      elevation: 0,
      labelTextStyle: WidgetStateProperty.resolveWith((states) {
        final selected = states.contains(WidgetState.selected);
        return TextStyle(
          fontSize: 12,
          fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
          color: selected
              ? TrustchainColors.textPrimary
              : TrustchainColors.textMuted,
        );
      }),
      iconTheme: WidgetStateProperty.resolveWith((states) {
        final selected = states.contains(WidgetState.selected);
        return IconThemeData(
          size: 24,
          color: selected ? TrustchainColors.accent : TrustchainColors.textMuted,
        );
      }),
    ),
  );
}
