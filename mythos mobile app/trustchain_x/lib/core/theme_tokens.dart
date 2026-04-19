import 'package:flutter/material.dart';

/// Consumer-friendly palette: soft black, white/off-white text, red accent.
/// Legacy names (`neonCyan`, etc.) map to semantic colors so existing widgets stay readable.
abstract final class TrustchainColors {
  // —— Surfaces ——
  static const Color background = Color(0xFF000000);
  static const Color surface = Color(0xFF141416);
  static const Color surfaceElevated = Color(0xFF1C1C1F);

  // —— Text ——
  static const Color textPrimary = Color(0xFFFAFAFA);
  static const Color textMuted = Color(0xFFA1A1AA);

  // —— Brand & status ——
  /// Primary actions, links, selection (warm red — not neon).
  static const Color accent = Color(0xFFE63946);
  static const Color accentDark = Color(0xFFC1121F);

  static const Color success = Color(0xFF22C55E);
  static const Color danger = Color(0xFFEF4444);
  static const Color warning = Color(0xFFF59E0B);

  /// Subtle chips (e.g. crypto / info) without adding a second loud hue.
  static const Color chipNeutral = Color(0xFFE4E4E7);

  static const Color borderSubtle = Color(0x24FFFFFF);

  // —— Legacy aliases (prefer accent / success / danger / warning) ——
  static const Color neonCyan = accent;
  static const Color neonGreen = success;
  static const Color neonRed = danger;
  static const Color neonAmber = warning;
  static const Color glassBorder = borderSubtle;
}
