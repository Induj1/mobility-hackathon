import 'dart:async';
import 'dart:convert';

import 'package:web_socket_channel/web_socket_channel.dart';

import 'ota_config.dart';
import 'ota_models.dart';
import 'ota_ws_connect.dart';

enum WsConnectionState {
  connecting,
  connected,
  disconnected,
}

final OtaService otaService = OtaService();

class OtaService {
  WebSocketChannel? _channel;
  StreamSubscription<dynamic>? _sub;
  Timer? _reconnectTimer;
  int _connectSession = 0;

  /// [resetVersionTo] — when set by the server, reset device firmware version before applying the push (demo refresh).
  void Function(
    FirmwarePackage pkg,
    String? scenarioId, {
    String? resetVersionTo,
  }) onUpdateReceived = (FirmwarePackage pkg, String? sid, {String? resetVersionTo}) {};

  void Function(WsConnectionState state) onConnectionChanged = (_) {};

  /// Presenter-driven car visuals: `normal` | `front-left` | `front-right` |
  /// `back-left` | `back-right` | `boot` | `engine` → `{base}/static/{id}.jpeg`.
  void Function(String door) onCarDoorChanged = (_) {};

  /// Server-driven security alert (e.g. PQ forgery demo) — play avatar warning.
  void Function({String? reason, String? scenario}) onSecurityAlert =
      ({String? reason, String? scenario}) {};

  /// OEM telemetry patch (`vehicle_telemetry` WebSocket).
  void Function(Map<String, dynamic> message) onVehicleTelemetry = (_) {};

  /// OEM command outcome (`command_result` WebSocket).
  void Function(Map<String, dynamic> message) onCommandResult = (_) {};

  /// Parked location push (`vehicle_location` WebSocket).
  void Function(Map<String, dynamic> message) onVehicleLocation = (_) {};

  /// Handshake failure, socket error, or closed stream (pass empty/null to clear).
  void Function(String? detail) onConnectFailure = (_) {};

  /// Tablet: `update_pending_approval` — show awaiting NFC UI before download.
  void Function(Map<String, dynamic> message) onUpdatePendingApproval = (_) {};

  /// Tablet: `nfc_scan` — e.g. `car_unlocked`, `update_approved`.
  void Function(Map<String, dynamic> message) onNfcScan = (_) {};

  void connect() {
    _reconnectTimer?.cancel();
    _reconnectTimer = null;
    _tearDownChannel();

    final session = ++_connectSession;
    onConnectionChanged(WsConnectionState.connecting);
    unawaited(_connectOnce(session));
  }

  Future<void> _connectOnce(int session) async {
    if (session != _connectSession) return;
    try {
      final channel =
          await openOtaWebSocket(Uri.parse(otaResolvedWebSocketUrl));
      if (session != _connectSession) {
        try {
          await channel.sink.close();
        } catch (_) {}
        return;
      }

      _channel = channel;
      onConnectFailure('');
      onConnectionChanged(WsConnectionState.connected);

      _sub = channel.stream.listen(
        _onMessage,
        onDone: () {
          if (_channel != channel || session != _connectSession) {
            return;
          }
          onConnectFailure('Connection closed');
          onConnectionChanged(WsConnectionState.disconnected);
          _tearDownChannel();
          _scheduleReconnect();
        },
        onError: (Object e, StackTrace stackTrace) {
          if (_channel != channel || session != _connectSession) {
            return;
          }
          onConnectFailure(e.toString());
          onConnectionChanged(WsConnectionState.disconnected);
          _tearDownChannel();
          _scheduleReconnect();
        },
        cancelOnError: false,
      );
    } catch (e) {
      if (session != _connectSession) return;
      onConnectFailure(e.toString());
      onConnectionChanged(WsConnectionState.disconnected);
      _scheduleReconnect();
    }
  }

  void _tearDownChannel() {
    _sub?.cancel();
    _sub = null;
    try {
      _channel?.sink.close();
    } catch (_) {}
    _channel = null;
  }

  void _scheduleReconnect() {
    _reconnectTimer?.cancel();
    _reconnectTimer = Timer(const Duration(seconds: 3), connect);
  }

  void _onMessage(dynamic raw) {
    try {
      final msg = jsonDecode(raw as String) as Map<String, dynamic>;
      if (msg['type'] == 'update_available') {
        final rawPkg = msg['package'];
        if (rawPkg is Map<String, dynamic>) {
          final pkgMap = Map<String, dynamic>.from(rawPkg);
          final jobId = msg['update_job_id'];
          if (jobId != null) {
            pkgMap['update_job_id'] = jobId;
          }
          final pkg = FirmwarePackage.fromJson(pkgMap);
          final scenarioId = msg['scenario_id'] as String?;
          final resetVersionTo = msg['reset_version_to'] as String?;
          onUpdateReceived(
            pkg,
            scenarioId,
            resetVersionTo: resetVersionTo,
          );
        }
      }
      if (msg['type'] == 'car_door') {
        final door = msg['door'] as String? ?? 'normal';
        onCarDoorChanged(door);
      }
      if (msg['type'] == 'security_alert') {
        onSecurityAlert(
          reason: msg['reason'] as String?,
          scenario: msg['scenario'] as String?,
        );
      }
      if (msg['type'] == 'vehicle_telemetry') {
        onVehicleTelemetry(msg);
      }
      if (msg['type'] == 'command_result') {
        onCommandResult(msg);
      }
      if (msg['type'] == 'vehicle_location') {
        onVehicleLocation(msg);
      }
      if (msg['type'] == 'update_pending_approval') {
        onUpdatePendingApproval(msg);
      }
      if (msg['type'] == 'nfc_scan') {
        onNfcScan(msg);
      }
    } catch (_) {}
  }

  void dispose() {
    _connectSession++;
    _reconnectTimer?.cancel();
    _reconnectTimer = null;
    onUpdatePendingApproval = (_) {};
    onNfcScan = (_) {};
    _tearDownChannel();
  }
}
