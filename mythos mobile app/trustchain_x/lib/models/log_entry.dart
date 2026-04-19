import 'package:flutter/foundation.dart';

import 'ledger_block_ref.dart';

enum LogLevel { info, success, error }

@immutable
class LogEntry {
  const LogEntry({
    required this.message,
    required this.at,
    required this.level,
    this.blockRef,
  });

  final String message;
  final DateTime at;
  final LogLevel level;
  /// Parsed `[ledger:…]` / `[block:…]` suffix when present.
  final LedgerBlockRef? blockRef;

  /// Message text without trailing ledger/block bracket (for layout + chip).
  String get messageBodyForDisplay =>
      blockRef == null ? message : LedgerBlockRef.messageWithoutSuffix(message);

  static LogEntry parseDynamic(dynamic item, int fallbackIndex) {
    final now = DateTime.now();
    if (item is String) {
      return _fromString(item, now, fallbackIndex);
    }
    if (item is Map) {
      final map = Map<String, dynamic>.from(item);
      final msg = (map['message'] ?? map['text'] ?? map['line'] ?? '').toString();
      final ts = map['timestamp'] ?? map['time'] ?? map['at'];
      DateTime at = now;
      if (ts is String) {
        at = DateTime.tryParse(ts) ?? _parseBracketTime(ts, now) ?? now;
      } else if (ts is int) {
        at = DateTime.fromMillisecondsSinceEpoch(ts);
      }
      final levelRaw = (map['level'] ?? map['severity'] ?? '').toString();
      final text = msg.isEmpty ? 'Log event' : msg;
      return LogEntry(
        message: text,
        at: at,
        level: _parseLevel(levelRaw, text),
        blockRef: LedgerBlockRef.tryParseFromMessage(text),
      );
    }
    final raw = item.toString();
    return LogEntry(
      message: raw,
      at: now,
      level: LogLevel.info,
      blockRef: LedgerBlockRef.tryParseFromMessage(raw),
    );
  }

  static LogEntry _fromString(String line, DateTime now, int index) {
    final at = _parseBracketTime(line, now) ?? now.subtract(Duration(seconds: index));
    return LogEntry(
      message: line,
      at: at,
      level: _parseLevel('', line),
      blockRef: LedgerBlockRef.tryParseFromMessage(line),
    );
  }

  static LogLevel _parseLevel(String levelRaw, String message) {
    final combined = '${levelRaw.toLowerCase()} ${message.toLowerCase()}';
    if (combined.contains('fail') ||
        combined.contains('block') ||
        combined.contains('threat') ||
        combined.contains('attack') ||
        combined.contains('invalid') ||
        combined.contains('tamper')) {
      return LogLevel.error;
    }
    if (combined.contains('success') ||
        combined.contains('installed') ||
        combined.contains('verified') ||
        combined.contains('complete')) {
      return LogLevel.success;
    }
    return LogLevel.info;
  }

  static DateTime? _parseBracketTime(String line, DateTime anchor) {
    final match = RegExp(r'\[(\d{1,2}):(\d{2})\]').firstMatch(line);
    if (match == null) return null;
    final h = int.tryParse(match.group(1)!);
    final m = int.tryParse(match.group(2)!);
    if (h == null || m == null) return null;
    var candidate = DateTime(anchor.year, anchor.month, anchor.day, h, m);
    if (candidate.isAfter(anchor.add(const Duration(minutes: 5)))) {
      candidate = candidate.subtract(const Duration(days: 1));
    }
    return candidate;
  }
}
