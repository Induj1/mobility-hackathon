import 'package:flutter/foundation.dart';

import 'log_entry.dart';
import 'security_alert.dart';
import 'vehicle_status.dart';

/// Aggregated dashboard state (Provider-friendly snapshot).
@immutable
class AppState {
  const AppState({
    required this.vehicleStatus,
    required this.trustScore,
    required this.logs,
    required this.alerts,
    required this.vehicleId,
    required this.currentVersion,
    this.lastUpdate,
    this.ota,
    this.safeMode = false,
    this.isRefreshing = false,
    this.lastError,
    this.dataSourceNotice,
  });

  final VehicleSecurityStatus vehicleStatus;
  final int trustScore;
  final List<LogEntry> logs;
  final List<SecurityAlert> alerts;
  final String vehicleId;
  final String currentVersion;
  final DateTime? lastUpdate;
  final VehicleOtaState? ota;
  final bool safeMode;
  final bool isRefreshing;
  final String? lastError;
  /// Shown when using embedded demo data (API 404 / forced mock).
  final String? dataSourceNotice;

  AppState copyWith({
    VehicleSecurityStatus? vehicleStatus,
    int? trustScore,
    List<LogEntry>? logs,
    List<SecurityAlert>? alerts,
    String? vehicleId,
    String? currentVersion,
    DateTime? lastUpdate,
    VehicleOtaState? ota,
    bool? safeMode,
    bool? isRefreshing,
    String? lastError,
    String? dataSourceNotice,
  }) {
    return AppState(
      vehicleStatus: vehicleStatus ?? this.vehicleStatus,
      trustScore: trustScore ?? this.trustScore,
      logs: logs ?? this.logs,
      alerts: alerts ?? this.alerts,
      vehicleId: vehicleId ?? this.vehicleId,
      currentVersion: currentVersion ?? this.currentVersion,
      lastUpdate: lastUpdate ?? this.lastUpdate,
      ota: ota ?? this.ota,
      safeMode: safeMode ?? this.safeMode,
      isRefreshing: isRefreshing ?? this.isRefreshing,
      lastError: lastError,
      dataSourceNotice: dataSourceNotice ?? this.dataSourceNotice,
    );
  }
}
