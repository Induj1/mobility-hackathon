import 'package:flutter/foundation.dart';

/// Suffix from ledger-backed log lines, e.g. `[ledger:ab12cd34ef]` or `[block:7a34f8c20e11]`.
@immutable
class LedgerBlockRef {
  const LedgerBlockRef({required this.label, required this.snippet});

  /// `ledger` or `block` (lowercase).
  final String label;
  final String snippet;

  static final RegExp _suffix = RegExp(
    r'\s*\[(ledger|block):([^\]]+)\]\s*$',
    caseSensitive: false,
  );

  static LedgerBlockRef? tryParseFromMessage(String message) {
    final m = _suffix.firstMatch(message);
    if (m == null) return null;
    return LedgerBlockRef(
      label: m.group(1)!.toLowerCase(),
      snippet: m.group(2)!,
    );
  }

  static String messageWithoutSuffix(String message) {
    final m = _suffix.firstMatch(message);
    if (m == null) return message;
    return message.substring(0, m.start).trimRight();
  }
}
