import '../models/ledger_block_ref.dart';
import '../models/log_entry.dart';
import '../models/security_alert.dart';
import '../models/vehicle_status.dart';

/// Local snapshot used when the remote API is missing (404) or mock is forced.
abstract final class DemoTrustchainSnapshot {
  static VehicleStatusPayload vehicle(DateTime now) {
    return VehicleStatusPayload.fromJson({
      'vehicle_id': 'VH-001',
      'status': 'SECURE',
      'current_version': '1.0.0',
      'trust_score': 92,
      'last_update': now.toIso8601String(),
    });
  }

  static List<LogEntry> logs(DateTime now) {
    final t0 = now.subtract(const Duration(minutes: 4));
    return [
      LogEntry(
        message: 'Update requested',
        at: t0,
        level: LogLevel.info,
      ),
      LogEntry(
        message: 'Firmware downloaded',
        at: t0.add(const Duration(minutes: 1)),
        level: LogLevel.info,
      ),
      LogEntry(
        message:
            'Ledger anchor written — verification event sealed [ledger:demo12ab34ef]',
        at: t0.add(const Duration(minutes: 1, seconds: 15)),
        level: LogLevel.info,
        blockRef: const LedgerBlockRef(
          label: 'ledger',
          snippet: 'demo12ab34ef',
        ),
      ),
      LogEntry(
        message: 'Ed25519 signature verified',
        at: t0.add(const Duration(minutes: 2)),
        level: LogLevel.success,
      ),
      LogEntry(
        message: 'SHA-256 integrity check passed',
        at: t0.add(const Duration(minutes: 2, seconds: 30)),
        level: LogLevel.success,
      ),
      LogEntry(
        message: 'Version gate OK — install committed',
        at: t0.add(const Duration(minutes: 3)),
        level: LogLevel.success,
      ),
    ];
  }

  static List<SecurityAlert> alerts(DateTime now) {
    return [
      SecurityAlert(
        id: 'demo-1',
        title: 'Update installed successfully',
        vehicleId: 'VH-001',
        at: now.subtract(const Duration(minutes: 10)),
        severity: AlertSeverity.success,
        detail: 'Zero-trust verification completed without anomalies.',
      ),
      SecurityAlert(
        id: 'demo-2',
        title: 'Telemetry link restored',
        vehicleId: 'VH-001',
        at: now.subtract(const Duration(minutes: 24)),
        severity: AlertSeverity.info,
        detail: 'Encrypted channel to vehicle simulator is stable.',
      ),
    ];
  }
}
