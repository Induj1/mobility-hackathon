import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

import '../core/car_doors.dart';
import '../core/constants.dart';
import '../services/car_socket.dart';

typedef CarSocketJsonCallback = void Function(Map<String, dynamic> message);

/// Listens for `car_door` WebSocket messages and exposes the active door id.
/// Optional [onSocketJson] receives other JSON frames (e.g. `vehicle_telemetry`).
class CarDoorController extends ChangeNotifier {
  CarDoorController({
    this.autoConnect = true,
    this.onSocketJson,
  });

  /// When false, [start] does nothing (avoids real sockets/timers in widget tests).
  final bool autoConnect;

  /// OEM / realtime extras from [backend1.md] §8 — not handled as door state.
  final CarSocketJsonCallback? onSocketJson;

  WebSocketChannel? _channel;
  StreamSubscription<dynamic>? _subscription;
  Timer? _reconnectTimer;

  String _door = 'normal';
  String get door => _door;

  void start() {
    if (!autoConnect) return;
    _reconnectTimer?.cancel();
    _connect();
  }

  void _connect() {
    _subscription?.cancel();
    _subscription = null;
    try {
      _channel?.sink.close();
    } catch (_) {}
    _channel = null;

    try {
      final channel = openCarWebSocket(Uri.parse(kWebSocketUrl));
      _channel = channel;
      _subscription = channel.stream.listen(
        _onMessage,
        onDone: _scheduleReconnect,
        onError: (_) => _scheduleReconnect(),
        cancelOnError: true,
      );
    } catch (_) {
      _scheduleReconnect();
    }
  }

  void _scheduleReconnect() {
    _reconnectTimer?.cancel();
    _reconnectTimer = Timer(const Duration(seconds: 3), _connect);
  }

  void _onMessage(dynamic raw) {
    if (raw is! String) return;
    Map<String, dynamic> msg;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return;
      msg = Map<String, dynamic>.from(decoded);
    } catch (_) {
      return;
    }
    final type = msg['type']?.toString();
    if (type == 'car_door') {
      final next = msg['door']?.toString();
      if (next == null || !kValidCarDoors.contains(next)) return;
      if (next == _door) return;
      _door = next;
      notifyListeners();
      return;
    }
    onSocketJson?.call(msg);
  }

  @override
  void dispose() {
    _reconnectTimer?.cancel();
    _subscription?.cancel();
    try {
      _channel?.sink.close();
    } catch (_) {}
    super.dispose();
  }
}
