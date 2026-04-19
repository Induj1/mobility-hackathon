import 'package:flutter/foundation.dart';

enum AlertSeverity { success, info, warning, threat }

@immutable
class SecurityAlert {
  const SecurityAlert({
    required this.id,
    required this.title,
    required this.vehicleId,
    required this.at,
    required this.severity,
    this.detail,
    this.source = AlertSource.local,
  });

  final String id;
  final String title;
  final String vehicleId;
  final DateTime at;
  final AlertSeverity severity;
  final String? detail;
  final AlertSource source;

  factory SecurityAlert.fromJson(Map<String, dynamic> json) {
    final atRaw = json['at'] ?? json['timestamp'] ?? json['created_at'];
    DateTime at = DateTime.now();
    if (atRaw is String) {
      at = DateTime.tryParse(atRaw) ?? DateTime.now();
    } else if (atRaw is int) {
      at = DateTime.fromMillisecondsSinceEpoch(atRaw);
    }
    return SecurityAlert(
      id: (json['id'] ?? '${at.millisecondsSinceEpoch}').toString(),
      title: (json['title'] ?? json['message'] ?? 'Alert').toString(),
      vehicleId: (json['vehicle_id'] ?? json['vehicleId'] ?? 'VH-001').toString(),
      at: at,
      severity: _parseSeverity(json['severity'] ?? json['level']),
      detail: json['detail']?.toString(),
      source: AlertSource.remote,
    );
  }

  static AlertSeverity _parseSeverity(dynamic value) {
    final s = value?.toString().toLowerCase() ?? '';
    if (s.contains('threat') || s.contains('error') || s.contains('critical')) {
      return AlertSeverity.threat;
    }
    if (s.contains('warn')) return AlertSeverity.warning;
    if (s.contains('success') || s.contains('ok')) return AlertSeverity.success;
    return AlertSeverity.info;
  }
}

enum AlertSource { remote, derived, local }
