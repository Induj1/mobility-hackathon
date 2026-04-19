import 'vehicle_telemetry.dart';

enum VehicleSecurityStatus { secure, threat, verifying, unknown }

enum VehicleOtaStage { idle, queued, installed, blocked, unknown }

VehicleOtaStage parseVehicleOtaStage(String raw) {
  switch (raw.toLowerCase()) {
    case 'idle':
      return VehicleOtaStage.idle;
    case 'queued':
      return VehicleOtaStage.queued;
    case 'installed':
      return VehicleOtaStage.installed;
    case 'blocked':
      return VehicleOtaStage.blocked;
    default:
      return VehicleOtaStage.unknown;
  }
}

VehicleSecurityStatus parseVehicleStatus(String raw) {
  switch (raw.toUpperCase()) {
    case 'SECURE':
      return VehicleSecurityStatus.secure;
    case 'THREAT':
    case 'THREAT_DETECTED':
    case 'ATTACK':
      return VehicleSecurityStatus.threat;
    case 'VERIFYING':
    case 'PENDING':
      return VehicleSecurityStatus.verifying;
    default:
      return VehicleSecurityStatus.unknown;
  }
}

class VehicleStatusPayload {
  const VehicleStatusPayload({
    required this.vehicleId,
    required this.status,
    required this.currentVersion,
    required this.trustScore,
    this.lastUpdate,
    this.telemetry,
    this.ota,
  });

  final String vehicleId;
  final VehicleSecurityStatus status;
  final String currentVersion;
  final int trustScore;
  final DateTime? lastUpdate;
  /// Optional OEM telemetry ([backend1.md] §1).
  final VehicleTelemetry? telemetry;
  /// Optional OTA summary from status / snapshot polling.
  final VehicleOtaState? ota;

  VehicleStatusPayload copyWith({
    String? vehicleId,
    VehicleSecurityStatus? status,
    String? currentVersion,
    int? trustScore,
    DateTime? lastUpdate,
    VehicleTelemetry? telemetry,
    VehicleOtaState? ota,
  }) {
    return VehicleStatusPayload(
      vehicleId: vehicleId ?? this.vehicleId,
      status: status ?? this.status,
      currentVersion: currentVersion ?? this.currentVersion,
      trustScore: trustScore ?? this.trustScore,
      lastUpdate: lastUpdate ?? this.lastUpdate,
      telemetry: telemetry ?? this.telemetry,
      ota: ota ?? this.ota,
    );
  }

  factory VehicleStatusPayload.fromJson(Map<String, dynamic> json) {
    final trust = json['trust_score'];
    int score = 0;
    if (trust is int) {
      score = trust;
    } else if (trust is num) {
      score = trust.round();
    }
    final last = json['last_update'] ?? json['last_updated'] ?? json['updated_at'];
    DateTime? parsedLast;
    if (last is String) {
      parsedLast = DateTime.tryParse(last);
    }
    return VehicleStatusPayload(
      vehicleId: (json['vehicle_id'] ?? json['vehicleId'] ?? 'VH-001').toString(),
      status: parseVehicleStatus((json['status'] ?? 'UNKNOWN').toString()),
      currentVersion: (json['current_version'] ?? json['version'] ?? '—').toString(),
      trustScore: score.clamp(0, 100),
      lastUpdate: parsedLast,
      telemetry: VehicleTelemetry.tryParse(json['telemetry']),
      ota: VehicleOtaState.tryParse(json['ota']),
    );
  }
}

class VehicleOtaState {
  const VehicleOtaState({
    required this.status,
    this.package,
    this.packageId,
    this.packageVersion,
  });

  final VehicleOtaStage status;
  final Map<String, dynamic>? package;
  final String? packageId;
  final String? packageVersion;

  bool get hasPendingPackage =>
      package != null || status == VehicleOtaStage.queued;

  factory VehicleOtaState.tryParse(dynamic raw) {
    if (raw is! Map) {
      return const VehicleOtaState(status: VehicleOtaStage.unknown);
    }
    final json = Map<String, dynamic>.from(raw);
    final pkgRaw = json['package'];
    final pkg = pkgRaw is Map ? Map<String, dynamic>.from(pkgRaw) : null;
    return VehicleOtaState(
      status: parseVehicleOtaStage((json['status'] ?? 'unknown').toString()),
      package: pkg,
      packageId:
          (json['package_id'] ?? json['packageId'] ?? pkg?['package_id'] ?? pkg?['id'])
              ?.toString(),
      packageVersion:
          (json['package_version'] ??
                  json['packageVersion'] ??
                  pkg?['package_version'] ??
                  pkg?['version'])
              ?.toString(),
    );
  }
}
