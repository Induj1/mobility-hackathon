import 'package:flutter/foundation.dart';

/// `GET /crypto/pq/status` — optional post-quantum crypto flag.
@immutable
class PqcStatusPayload {
  const PqcStatusPayload({this.enabled, this.raw = const <String, dynamic>{}});

  final bool? enabled;
  final Map<String, dynamic> raw;

  factory PqcStatusPayload.fromJson(Map<String, dynamic> json) {
    final e = json['enabled'] ?? json['pq_enabled'] ?? json['pqc_enabled'];
    bool? enabled;
    if (e is bool) {
      enabled = e;
    } else if (e is String) {
      enabled = e.toLowerCase() == 'true' || e == '1';
    } else if (e is num) {
      enabled = e != 0;
    }
    return PqcStatusPayload(
      enabled: enabled,
      raw: Map<String, dynamic>.from(json),
    );
  }
}
