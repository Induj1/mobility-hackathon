import 'package:flutter/foundation.dart';

import 'log_entry.dart';

/// `GET /blockchain/status` — used for ledger health chip.
@immutable
class BlockchainStatusPayload {
  const BlockchainStatusPayload({
    this.consensus,
    this.networkHeight,
    this.raw = const {},
  });

  final bool? consensus;
  final int? networkHeight;
  final Map<String, dynamic> raw;

  factory BlockchainStatusPayload.fromJson(Map<String, dynamic> json) {
    final heightRaw = json['network_height'] ?? json['height'];
    int? height;
    if (heightRaw is int) {
      height = heightRaw;
    } else if (heightRaw is num) {
      height = heightRaw.toInt();
    }
    return BlockchainStatusPayload(
      consensus: json['consensus'] as bool?,
      networkHeight: height,
      raw: Map<String, dynamic>.from(json),
    );
  }
}

/// `GET /corporate/api/logs` — corporate ledger view + metadata.
@immutable
class CorporateLogsPayload {
  const CorporateLogsPayload({
    required this.logs,
    this.networkHeight,
    this.consensus,
  });

  final List<LogEntry> logs;
  final int? networkHeight;
  final bool? consensus;

  factory CorporateLogsPayload.fromJson(Map<String, dynamic> json) {
    final inner = json['logs'];
    final logs = inner is List
        ? [
            for (var i = 0; i < inner.length; i++)
              LogEntry.parseDynamic(inner[i], i),
          ]
        : const <LogEntry>[];
    final nh = json['network_height'];
    return CorporateLogsPayload(
      logs: logs,
      networkHeight: nh is int ? nh : (nh as num?)?.toInt(),
      consensus: json['consensus'] as bool?,
    );
  }
}
