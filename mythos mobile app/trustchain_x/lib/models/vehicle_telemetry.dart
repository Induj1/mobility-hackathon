/// OEM-class telemetry from [backend1.md] — optional on `vehicle-status` or snapshot.
class VehicleTelemetry {
  const VehicleTelemetry({
    this.online,
    this.locks,
    this.climate,
    this.battery,
    this.location,
    this.odometerKm,
  });

  static const VehicleTelemetry empty = VehicleTelemetry();

  final bool? online;
  final VehicleLocksState? locks;
  final VehicleClimateState? climate;
  final VehicleBatteryState? battery;
  final VehicleLocationPin? location;
  final double? odometerKm;

  static VehicleTelemetry? tryParse(dynamic raw) {
    if (raw is! Map) return null;
    final m = Map<String, dynamic>.from(raw);
    return VehicleTelemetry(
      online: _bool(m['online']),
      locks: VehicleLocksState.tryParse(m['locks']),
      climate: VehicleClimateState.tryParse(m['climate']),
      battery: VehicleBatteryState.tryParse(m['battery']),
      location: VehicleLocationPin.tryParse(m['location']),
      odometerKm: _double(m['odometer_km'] ?? m['odometerKm']),
    );
  }

  VehicleTelemetry mergePatch(Map<String, dynamic> patch) {
    final b = patch['battery'];
    final c = patch['climate'];
    final l = patch['locks'];
    final loc = patch['location'];
    final nextBattery = b is Map
        ? VehicleBatteryState.tryParse(b)?.mergeWith(battery)
        : battery;
    return VehicleTelemetry(
      online: _bool(patch['online']) ?? online,
      locks: l is Map ? (VehicleLocksState.tryParse(l) ?? locks) : locks,
      climate: c is Map ? (VehicleClimateState.tryParse(c) ?? climate) : climate,
      battery: nextBattery,
      location: loc is Map ? (VehicleLocationPin.tryParse(loc) ?? location) : location,
      odometerKm: _double(patch['odometer_km']) ?? odometerKm,
    );
  }

  static bool? _bool(dynamic v) {
    if (v is bool) return v;
    return null;
  }

  static double? _double(dynamic v) {
    if (v is num) return v.toDouble();
    return null;
  }
}

class VehicleLocksState {
  const VehicleLocksState({this.locked, this.doors});

  final bool? locked;
  final Map<String, String>? doors;

  static VehicleLocksState? tryParse(dynamic raw) {
    if (raw is! Map) return null;
    final m = Map<String, dynamic>.from(raw);
    final d = m['doors'];
    Map<String, String>? doorMap;
    if (d is Map) {
      doorMap = {
        for (final e in d.entries)
          e.key.toString(): e.value?.toString() ?? 'unknown',
      };
    }
    return VehicleLocksState(
      locked: m['locked'] is bool ? m['locked'] as bool : null,
      doors: doorMap,
    );
  }
}

class VehicleClimateState {
  const VehicleClimateState({
    this.on,
    this.targetTempC,
    this.insideTempC,
    this.defrostFront,
    this.defrostRear,
    this.preconditioning,
  });

  final bool? on;
  final double? targetTempC;
  final double? insideTempC;
  final bool? defrostFront;
  final bool? defrostRear;
  final bool? preconditioning;

  static VehicleClimateState? tryParse(dynamic raw) {
    if (raw is! Map) return null;
    final m = Map<String, dynamic>.from(raw);
    return VehicleClimateState(
      on: m['on'] is bool ? m['on'] as bool : null,
      targetTempC: _num(m['target_temp_c'] ?? m['targetTempC']),
      insideTempC: _num(m['inside_temp_c'] ?? m['insideTempC']),
      defrostFront: m['defrost_front'] is bool ? m['defrost_front'] as bool : null,
      defrostRear: m['defrost_rear'] is bool ? m['defrost_rear'] as bool : null,
      preconditioning:
          m['preconditioning'] is bool ? m['preconditioning'] as bool : null,
    );
  }

  Map<String, dynamic> toPostBody() {
    return {
      if (on != null) 'on': on,
      if (targetTempC != null) 'target_temp_c': targetTempC,
      if (defrostFront != null) 'defrost_front': defrostFront,
      if (defrostRear != null) 'defrost_rear': defrostRear,
      if (preconditioning != null) 'preconditioning': preconditioning,
    };
  }

  Map<String, dynamic> toJson() => {
        if (on != null) 'on': on,
        if (targetTempC != null) 'target_temp_c': targetTempC,
        if (insideTempC != null) 'inside_temp_c': insideTempC,
        if (defrostFront != null) 'defrost_front': defrostFront,
        if (defrostRear != null) 'defrost_rear': defrostRear,
        if (preconditioning != null) 'preconditioning': preconditioning,
      };

  static double? _num(dynamic v) {
    if (v is num) return v.toDouble();
    return null;
  }
}

class VehicleBatteryState {
  const VehicleBatteryState({
    this.socPercent,
    this.rangeKm,
    this.charging,
    this.chargeLimitPercent,
    this.chargePortOpen,
    this.sessionPowerKw,
    this.timeToLimitMin,
  });

  final int? socPercent;
  final int? rangeKm;
  final bool? charging;
  final int? chargeLimitPercent;
  final bool? chargePortOpen;
  final double? sessionPowerKw;
  final int? timeToLimitMin;

  static VehicleBatteryState? tryParse(dynamic raw) {
    if (raw is! Map) return null;
    final m = Map<String, dynamic>.from(raw);
    return VehicleBatteryState(
      socPercent: _int(m['soc_percent'] ?? m['socPercent']),
      rangeKm: _int(m['range_km'] ?? m['rangeKm']),
      charging: m['charging'] is bool ? m['charging'] as bool : null,
      chargeLimitPercent:
          _int(m['charge_limit_percent'] ?? m['chargeLimitPercent']),
      chargePortOpen:
          m['charge_port_open'] is bool ? m['charge_port_open'] as bool : null,
      sessionPowerKw: _dbl(m['session_power_kw'] ?? m['sessionPowerKw']),
      timeToLimitMin: _int(m['time_to_limit_min'] ?? m['timeToLimitMin']),
    );
  }

  VehicleBatteryState mergeWith(VehicleBatteryState? other) {
    if (other == null) return this;
    return VehicleBatteryState(
      socPercent: socPercent ?? other.socPercent,
      rangeKm: rangeKm ?? other.rangeKm,
      charging: charging ?? other.charging,
      chargeLimitPercent: chargeLimitPercent ?? other.chargeLimitPercent,
      chargePortOpen: chargePortOpen ?? other.chargePortOpen,
      sessionPowerKw: sessionPowerKw ?? other.sessionPowerKw,
      timeToLimitMin: timeToLimitMin ?? other.timeToLimitMin,
    );
  }

  static int? _int(dynamic v) {
    if (v is int) return v;
    if (v is num) return v.round();
    return null;
  }

  static double? _dbl(dynamic v) {
    if (v is num) return v.toDouble();
    return null;
  }
}

class VehicleLocationPin {
  const VehicleLocationPin({
    this.lat,
    this.lng,
    this.label,
    this.updatedAt,
    this.headingDeg,
    this.accuracyM,
  });

  final double? lat;
  final double? lng;
  final String? label;
  final DateTime? updatedAt;
  final int? headingDeg;
  final int? accuracyM;

  static VehicleLocationPin? tryParse(dynamic raw) {
    if (raw is! Map) return null;
    final m = Map<String, dynamic>.from(raw);
    final u = m['updated_at'] ?? m['updatedAt'];
    return VehicleLocationPin(
      lat: _dbl(m['lat']),
      lng: _dbl(m['lng']),
      label: m['label']?.toString(),
      updatedAt: u is String ? DateTime.tryParse(u) : null,
      headingDeg: _int(m['heading_deg'] ?? m['headingDeg']),
      accuracyM: _int(m['accuracy_m'] ?? m['accuracyM']),
    );
  }

  static double? _dbl(dynamic v) {
    if (v is num) return v.toDouble();
    return null;
  }

  static int? _int(dynamic v) {
    if (v is int) return v;
    if (v is num) return v.round();
    return null;
  }

  Map<String, dynamic> toJson() => {
        if (lat != null) 'lat': lat,
        if (lng != null) 'lng': lng,
        if (label != null) 'label': label,
        if (updatedAt != null) 'updated_at': updatedAt!.toIso8601String(),
        if (headingDeg != null) 'heading_deg': headingDeg,
        if (accuracyM != null) 'accuracy_m': accuracyM,
      };
}

class VehicleGarageItem {
  const VehicleGarageItem({
    required this.vehicleId,
    this.displayName,
    this.role,
  });

  final String vehicleId;
  final String? displayName;
  final String? role;

  factory VehicleGarageItem.fromJson(Map<String, dynamic> json) {
    return VehicleGarageItem(
      vehicleId: (json['vehicle_id'] ?? json['vehicleId'] ?? '').toString(),
      displayName: json['display_name']?.toString() ?? json['displayName']?.toString(),
      role: json['role']?.toString(),
    );
  }
}

/// Response from `POST /vehicles/{id}/commands` or `GET …/commands/{id}`.
class VehicleCommandResponse {
  const VehicleCommandResponse({
    required this.commandId,
    required this.status,
    required this.type,
    required this.vehicleId,
    this.createdAt,
    this.completedAt,
    this.error,
  });

  final String commandId;
  final String status;
  final String type;
  final String vehicleId;
  final DateTime? createdAt;
  final DateTime? completedAt;
  final Object? error;

  factory VehicleCommandResponse.fromJson(Map<String, dynamic> json) {
    final c = json['created_at'] ?? json['createdAt'];
    final done = json['completed_at'] ?? json['completedAt'];
    return VehicleCommandResponse(
      commandId: (json['command_id'] ?? json['commandId'] ?? '').toString(),
      status: (json['status'] ?? 'unknown').toString(),
      type: (json['type'] ?? '').toString(),
      vehicleId: (json['vehicle_id'] ?? json['vehicleId'] ?? '').toString(),
      createdAt: c is String ? DateTime.tryParse(c) : null,
      completedAt: done is String ? DateTime.tryParse(done) : null,
      error: json['error'],
    );
  }
}

/// `GET /vehicles/{id}/charge/session`
class ChargeSessionPayload {
  const ChargeSessionPayload({
    this.plugged,
    this.charging,
    this.socPercent,
    this.limitPercent,
    this.powerKw,
    this.energyKwhThisSession,
    this.timeToLimitMin,
    this.updatedAt,
  });

  final bool? plugged;
  final bool? charging;
  final int? socPercent;
  final int? limitPercent;
  final double? powerKw;
  final double? energyKwhThisSession;
  final int? timeToLimitMin;
  final DateTime? updatedAt;

  factory ChargeSessionPayload.fromJson(Map<String, dynamic> json) {
    final u = json['updated_at'] ?? json['updatedAt'];
    return ChargeSessionPayload(
      plugged: json['plugged'] is bool ? json['plugged'] as bool : null,
      charging: json['charging'] is bool ? json['charging'] as bool : null,
      socPercent: _i(json['soc_percent'] ?? json['socPercent']),
      limitPercent: _i(json['limit_percent'] ?? json['limitPercent']),
      powerKw: _d(json['power_kw'] ?? json['powerKw']),
      energyKwhThisSession:
          _d(json['energy_kwh_this_session'] ?? json['energyKwhThisSession']),
      timeToLimitMin: _i(json['time_to_limit_min'] ?? json['timeToLimitMin']),
      updatedAt: u is String ? DateTime.tryParse(u) : null,
    );
  }

  static int? _i(dynamic v) {
    if (v is int) return v;
    if (v is num) return v.round();
    return null;
  }

  static double? _d(dynamic v) {
    if (v is num) return v.toDouble();
    return null;
  }

  Map<String, dynamic> toJson() => {
        if (plugged != null) 'plugged': plugged,
        if (charging != null) 'charging': charging,
        if (socPercent != null) 'soc_percent': socPercent,
        if (limitPercent != null) 'limit_percent': limitPercent,
        if (powerKw != null) 'power_kw': powerKw,
        if (energyKwhThisSession != null)
          'energy_kwh_this_session': energyKwhThisSession,
        if (timeToLimitMin != null) 'time_to_limit_min': timeToLimitMin,
        if (updatedAt != null) 'updated_at': updatedAt!.toIso8601String(),
      };
}
