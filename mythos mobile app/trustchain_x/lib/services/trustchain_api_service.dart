import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import '../core/car_doors.dart';
import '../core/constants.dart';
import '../models/blockchain_ledger_models.dart';
import '../models/crypto_pq_models.dart';
import '../models/car_door_command_result.dart';
import '../models/log_entry.dart';
import '../models/security_alert.dart';
import '../models/vehicle_status.dart';
import '../models/vehicle_telemetry.dart';

class TrustchainApiService {
  TrustchainApiService({
    http.Client? client,
    String? baseUrl,
  })  : _client = client ?? http.Client(),
        baseUrl = _normalizeBase(baseUrl ?? kTrustchainBaseUrl);

  final http.Client _client;
  final String baseUrl;

  static String _normalizeBase(String u) {
    var s = u.trim();
    while (s.endsWith('/')) {
      s = s.substring(0, s.length - 1);
    }
    return s;
  }

  Map<String, String> get _headers => {
        'Accept': 'application/json',
        'Content-Type': 'application/json',
        'ngrok-skip-browser-warning': 'true',
        'User-Agent': 'TrustchainX/1.0',
      };

  Uri _uri(String path, [Map<String, String>? query]) {
    final normalized = path.startsWith('/') ? path.substring(1) : path;
    var u = Uri.parse('$baseUrl/$normalized');
    if (query != null && query.isNotEmpty) {
      u = u.replace(queryParameters: query);
    }
    return u;
  }

  Iterable<String> _withPrefix(Iterable<String> paths) sync* {
    final p = kApiPathPrefix.trim();
    if (p.isEmpty) {
      yield* paths;
      return;
    }
    final prefix = p.endsWith('/') ? p : '$p/';
    for (final path in paths) {
      if (path.startsWith(prefix)) {
        yield path;
      } else {
        yield '$prefix$path';
      }
    }
  }

  Future<http.Response> _getFirstOk(
    Iterable<String> paths,
    String logicalName,
  ) async {
    http.Response? last;
    for (final path in _withPrefix(paths)) {
      last = await _client.get(_uri(path), headers: _headers);
      if (last.statusCode == 404) continue;
      if (last.statusCode >= 400) {
        throw TrustchainApiException(path, last.statusCode, last.body);
      }
      return last;
    }
    throw TrustchainApiException(
      logicalName,
      last?.statusCode ?? 404,
      last?.body ?? '',
      triedPaths: paths.toList(),
    );
  }

  /// Returns **null** if every candidate responds **404** (optional OEM routes).
  Future<http.Response?> _getFirstOrNull(Iterable<String> paths) async {
    http.Response? last;
    for (final path in _withPrefix(paths)) {
      last = await _client.get(_uri(path), headers: _headers);
      if (last.statusCode == 404) continue;
      if (last.statusCode >= 400) {
        throw TrustchainApiException(path, last.statusCode, last.body);
      }
      return last;
    }
    return null;
  }

  Future<http.Response> _postFirstOk(
    Iterable<String> paths,
    String logicalName, {
    Object? body,
  }) async {
    http.Response? last;
    for (final path in _withPrefix(paths)) {
      last = await _client.post(
        _uri(path),
        headers: _headers,
        body: body == null ? null : jsonEncode(body),
      );
      if (last.statusCode == 404) continue;
      if (last.statusCode >= 400) {
        throw TrustchainApiException(path, last.statusCode, last.body);
      }
      return last;
    }
    throw TrustchainApiException(
      logicalName,
      last?.statusCode ?? 404,
      last?.body ?? '',
      triedPaths: paths.toList(),
    );
  }

  Future<VehicleStatusPayload> fetchVehicleStatus() async {
    const candidates = [
      'api/vehicle-status',
      'vehicle-status',
      'api/v1/vehicle-status',
    ];
    final res = await _getFirstOk(candidates, 'vehicle-status');
    final decoded = jsonDecode(res.body);
    if (decoded is! Map<String, dynamic>) {
      throw TrustchainApiException(
        'vehicle-status',
        res.statusCode,
        'Expected JSON object, got: ${decoded.runtimeType}',
      );
    }
    return VehicleStatusPayload.fromJson(decoded);
  }

  /// `GET …/vehicle-status/{vehicleId}` — primary polling surface per vehicle.
  Future<VehicleStatusPayload> fetchVehicleStatusFor(String vehicleId) async {
    final id = Uri.encodeComponent(vehicleId);
    final candidates = [
      'api/vehicle-status/$id',
      'vehicle-status/$id',
      'api/v1/vehicle-status/$id',
    ];
    final res = await _getFirstOk(candidates, 'vehicle-status');
    final decoded = jsonDecode(res.body);
    if (decoded is! Map<String, dynamic>) {
      throw TrustchainApiException(
        'vehicle-status',
        res.statusCode,
        'Expected JSON object, got: ${decoded.runtimeType}',
      );
    }
    return VehicleStatusPayload.fromJson(decoded);
  }

  Future<List<LogEntry>> fetchLogs() async {
    const candidates = [
      'api/logs',
      'logs',
      'api/v1/logs',
    ];
    final res = await _getFirstOk(candidates, 'logs');
    return parseLogsBody(jsonDecode(res.body));
  }

  Future<List<SecurityAlert>> fetchAlerts() async {
    const candidates = [
      'api/alerts',
      'alerts',
      'api/v1/alerts',
    ];
    http.Response? last;
    for (final path in _withPrefix(candidates)) {
      last = await _client.get(_uri(path), headers: _headers);
      if (last.statusCode == 404) continue;
      if (last.statusCode >= 400) {
        throw TrustchainApiException(path, last.statusCode, last.body);
      }
      final decoded = jsonDecode(last.body);
      if (decoded is List) {
        return decoded
            .whereType<Map>()
            .map((e) => SecurityAlert.fromJson(Map<String, dynamic>.from(e)))
            .toList();
      }
      if (decoded is Map<String, dynamic>) {
        final inner = decoded['alerts'] ?? decoded['items'];
        if (inner is List) {
          return inner
              .whereType<Map>()
              .map((e) => SecurityAlert.fromJson(Map<String, dynamic>.from(e)))
              .toList();
        }
      }
      return const [];
    }
    return const [];
  }

  Map<String, dynamic>? _decodeJsonObject(http.Response r) {
    if (r.statusCode < 200 || r.statusCode >= 300) return null;
    if (r.body.isEmpty) return null;
    try {
      final d = jsonDecode(r.body);
      if (d is Map<String, dynamic>) return d;
      if (d is Map) return Map<String, dynamic>.from(d);
    } catch (_) {}
    return null;
  }

  /// `POST /api/updates/check` → `POST /updates/check` → `POST /api/v1/updates/check`.
  Future<Map<String, dynamic>?> triggerUpdateCheck({
    String? vehicleId,
    String? deviceId,
    String? currentVersion,
  }) async {
    final vid = (vehicleId?.trim().isEmpty ?? true) ? 'VH-001' : vehicleId!.trim();
    final dev = (deviceId?.trim().isEmpty ?? true) ? vid : deviceId!.trim();
    final ver = (currentVersion?.trim().isEmpty ?? true)
        ? '1.0.0'
        : currentVersion!.trim();

    const candidates = [
      'api/updates/check',
      'updates/check',
      'api/v1/updates/check',
    ];
    http.Response? last;
    for (final path in _withPrefix(candidates)) {
      final uri = _uri(path);
      last = await _client.post(
        uri,
        headers: _headers,
        body: jsonEncode(<String, dynamic>{
          'device_id': dev,
          'vehicle_id': vid,
          'current_version': ver,
          'device_type': 'infotainment',
        }),
      );
      if (last.statusCode == 404) continue;
      if (last.statusCode >= 200 && last.statusCode < 300) {
        return _decodeJsonObject(last);
      }
      throw TrustchainApiException(path, last.statusCode, last.body);
    }
    throw TrustchainApiException(
      'updates/check',
      last?.statusCode ?? 404,
      last?.body ?? '',
      triedPaths: candidates.toList(),
    );
  }

  /// `POST /updates/verify-pq` (with `api` prefix fallbacks).
  Future<Map<String, dynamic>?> postUpdatesVerifyPq(
    Map<String, dynamic> body,
  ) async {
    const paths = [
      'updates/verify-pq',
      'api/updates/verify-pq',
      'api/v1/updates/verify-pq',
    ];
    http.Response? last;
    for (final path in _withPrefix(paths)) {
      last = await _client.post(
        _uri(path),
        headers: _headers,
        body: jsonEncode(body),
      );
      if (last.statusCode == 404) continue;
      if (last.statusCode >= 400) {
        throw TrustchainApiException(path, last.statusCode, last.body);
      }
      return _decodeJsonObject(last);
    }
    return null;
  }

  /// Binary GET for OTA payload (`download_url` absolute or app-relative).
  Future<Uint8List> downloadOtaPackage(String urlOrPath) async {
    final trimmed = urlOrPath.trim();
    final uri = trimmed.startsWith('http://') || trimmed.startsWith('https://')
        ? Uri.parse(trimmed)
        : _uri(trimmed.startsWith('/') ? trimmed.substring(1) : trimmed);
    final res = await _client.get(
      uri,
      headers: <String, String>{
        'Accept': '*/*',
        'ngrok-skip-browser-warning': 'true',
        'User-Agent': 'TrustchainX/1.0',
      },
    );
    if (res.statusCode >= 400) {
      throw TrustchainApiException(trimmed, res.statusCode, res.body);
    }
    return Uint8List.fromList(res.bodyBytes);
  }

  /// Report validation / install outcome (optional route; **404** → no-op).
  Future<void> postUpdatesReport(Map<String, dynamic> body) async {
    const paths = ['api/updates/report', 'updates/report', 'api/v1/updates/report'];
    for (final path in _withPrefix(paths)) {
      final res = await _client.post(
        _uri(path),
        headers: _headers,
        body: jsonEncode(body),
      );
      if (res.statusCode == 404) continue;
      if (res.statusCode >= 400) {
        throw TrustchainApiException(path, res.statusCode, res.body);
      }
      return;
    }
  }

  Future<void> postSimulateAttack(String vehicleId) async {
    final id = Uri.encodeComponent(vehicleId);
    const templates = [
      'simulate-attack',
      'api/simulate-attack',
    ];
    final paths = templates.map((p) => '$p/$id');
    await _postFirstOk(paths, 'simulate-attack', body: const <String, dynamic>{});
  }

  Future<void> postSimulateSafeUpdate(String vehicleId) async {
    final id = Uri.encodeComponent(vehicleId);
    const templates = [
      'simulate-safe-update',
      'api/simulate-safe-update',
    ];
    final paths = templates.map((p) => '$p/$id');
    await _postFirstOk(
      paths,
      'simulate-safe-update',
      body: const <String, dynamic>{},
    );
  }

  /// `POST /demo/car-door/{door}` — same door events as the presenter; optional
  /// on the phone for single-device demos. [door] must be in [kValidCarDoors].
  Future<CarDoorCommandResult> postDemoCarDoor(String door) async {
    if (!kValidCarDoors.contains(door)) {
      throw ArgumentError.value(door, 'door', 'not a valid car door id');
    }
    final enc = Uri.encodeComponent(door);
    final candidates = [
      'demo/car-door/$enc',
      'api/demo/car-door/$enc',
    ];
    final res = await _postFirstOk(
      candidates,
      'demo/car-door',
      body: const <String, dynamic>{},
    );
    final decoded = jsonDecode(res.body);
    if (decoded is! Map<String, dynamic>) {
      throw TrustchainApiException(
        'demo/car-door',
        res.statusCode,
        'Expected JSON object, got: ${decoded.runtimeType}',
      );
    }
    try {
      return CarDoorCommandResult.fromJson(decoded);
    } on FormatException catch (e) {
      throw TrustchainApiException('demo/car-door', res.statusCode, e.message);
    }
  }

  /// `GET /dashboard/api/events` — optional hacker-dashboard feed (not prefixed
  /// with [kApiPathPrefix]). Returns `null` if the route responds **404**.
  Future<dynamic> fetchDashboardEvents() async {
    return _getDashboardJson('dashboard/api/events');
  }

  /// `GET /dashboard/api/stats` — optional dashboard aggregate feed.
  Future<dynamic> fetchDashboardStats() async {
    return _getDashboardJson('dashboard/api/stats');
  }

  Future<dynamic> _getDashboardJson(String path) async {
    final res = await _client.get(_uri(path), headers: _headers);
    if (res.statusCode == 404) return null;
    if (res.statusCode >= 400) {
      throw TrustchainApiException(path, res.statusCode, res.body);
    }
    return jsonDecode(res.body);
  }

  /// `GET /blockchain/status` — optional; **`null`** on **404**.
  Future<BlockchainStatusPayload?> fetchBlockchainStatus() async {
    final map = await _getOptionalJsonObject('blockchain/status');
    if (map == null) return null;
    return BlockchainStatusPayload.fromJson(map);
  }

  /// `GET /blockchain/verify` — optional; **`null`** on **404**.
  Future<Map<String, dynamic>?> fetchBlockchainVerify() async {
    return _getOptionalJsonObject('blockchain/verify');
  }

  /// `GET /blockchain/verify/{node_id}` — optional; **`null`** on **404**.
  Future<Map<String, dynamic>?> fetchBlockchainVerifyNode(String nodeId) async {
    final id = Uri.encodeComponent(nodeId);
    return _getOptionalJsonObject('blockchain/verify/$id');
  }

  /// `GET /blockchain/chain/{node_id}?limit=…` — optional; **`null`** on **404**.
  Future<dynamic> fetchBlockchainChain(
    String nodeId, {
    int limit = 200,
  }) async {
    final id = Uri.encodeComponent(nodeId);
    return _getOptionalJsonAny(
      'blockchain/chain/$id',
      query: {'limit': '$limit'},
    );
  }

  /// `GET /blockchain/recent?limit=…` — optional; **`null`** on **404**.
  Future<dynamic> fetchBlockchainRecent({int limit = 25}) async {
    return _getOptionalJsonAny(
      'blockchain/recent',
      query: {'limit': '$limit'},
    );
  }

  /// `GET /crypto/pq/status` — optional PQC flag; **`null`** on **404** for both candidates.
  Future<PqcStatusPayload?> fetchCryptoPqStatus() async {
    for (final path in ['crypto/pq/status', 'api/crypto/pq/status']) {
      final map = await _getOptionalJsonObject(path);
      if (map != null) return PqcStatusPayload.fromJson(map);
    }
    return null;
  }

  /// `GET /corporate/api/logs` — optional corporate ledger feed; **`null`** on **404**.
  Future<CorporateLogsPayload?> fetchCorporateLogs() async {
    final map = await _getOptionalJsonObject('corporate/api/logs');
    if (map == null) return null;
    return CorporateLogsPayload.fromJson(map);
  }

  Future<Map<String, dynamic>?> _getOptionalJsonObject(String path) async {
    final res = await _client.get(_uri(path), headers: _headers);
    if (res.statusCode == 404) return null;
    if (res.statusCode >= 400) {
      throw TrustchainApiException(path, res.statusCode, res.body);
    }
    final decoded = jsonDecode(res.body);
    if (decoded is Map<String, dynamic>) return decoded;
    if (decoded is Map) return Map<String, dynamic>.from(decoded);
    return null;
  }

  Future<dynamic> _getOptionalJsonAny(
    String path, {
    Map<String, String>? query,
  }) async {
    final res = await _client.get(_uri(path, query), headers: _headers);
    if (res.statusCode == 404) return null;
    if (res.statusCode >= 400) {
      throw TrustchainApiException(path, res.statusCode, res.body);
    }
    return jsonDecode(res.body);
  }

  // --- OEM-class vehicle APIs ([backend1.md]) — optional; **404** → null / empty ---

  /// `GET …/vehicles/{id}/snapshot` — full status + telemetry; **null** if unsupported.
  Future<VehicleStatusPayload?> fetchVehicleSnapshot(String vehicleId) async {
    final id = Uri.encodeComponent(vehicleId);
    final res = await _getFirstOrNull([
      'api/vehicles/$id/snapshot',
      'vehicles/$id/snapshot',
      'api/v1/vehicles/$id/snapshot',
    ]);
    if (res == null) return null;
    final decoded = jsonDecode(res.body);
    if (decoded is! Map<String, dynamic>) return null;
    return VehicleStatusPayload.fromJson(decoded);
  }

  /// `GET /vehicles` — garage list; **null** if route missing.
  Future<List<VehicleGarageItem>?> fetchVehiclesGarage() async {
    final res = await _getFirstOrNull(const [
      'api/vehicles',
      'vehicles',
      'api/v1/vehicles',
    ]);
    if (res == null) return null;
    final decoded = jsonDecode(res.body);
    if (decoded is Map<String, dynamic>) {
      final inner = decoded['items'] ?? decoded['vehicles'];
      if (inner is List) {
        return inner
            .whereType<Map>()
            .map((e) => VehicleGarageItem.fromJson(Map<String, dynamic>.from(e)))
            .where((e) => e.vehicleId.isNotEmpty)
            .toList();
      }
    }
    if (decoded is List) {
      return decoded
          .whereType<Map>()
          .map((e) => VehicleGarageItem.fromJson(Map<String, dynamic>.from(e)))
          .where((e) => e.vehicleId.isNotEmpty)
          .toList();
    }
    return const [];
  }

  /// `POST /session/vehicle` — set active vehicle on server (optional).
  Future<void> postSessionVehicle(String vehicleId) async {
    await _postFirstOk(
      const ['api/session/vehicle', 'session/vehicle'],
      'session/vehicle',
      body: {'vehicle_id': vehicleId},
    );
  }

  Future<VehicleCommandResponse> postVehicleCommand(
    String vehicleId, {
    required String type,
    Map<String, dynamic> payload = const {},
    String? idempotencyKey,
    String? commandToken,
    bool sensitiveConfirmed = false,
  }) async {
    final id = Uri.encodeComponent(vehicleId);
    final headers = Map<String, String>.from(_headers);
    if (idempotencyKey != null && idempotencyKey.isNotEmpty) {
      headers['Idempotency-Key'] = idempotencyKey;
    }
    if (commandToken != null && commandToken.isNotEmpty) {
      headers['X-Command-Token'] = commandToken;
    }
    if (sensitiveConfirmed) {
      headers['X-Sensitive-Confirmed'] = 'true';
    }
    final paths = [
      'api/vehicles/$id/commands',
      'vehicles/$id/commands',
    ];
    http.Response? last;
    for (final path in _withPrefix(paths)) {
      last = await _client.post(
        _uri(path),
        headers: headers,
        body: jsonEncode(<String, dynamic>{
          'type': type,
          'payload': payload,
        }),
      );
      if (last.statusCode == 404) continue;
      if (last.statusCode >= 400) {
        throw TrustchainApiException(path, last.statusCode, last.body);
      }
      final decoded = jsonDecode(last.body);
      if (decoded is! Map) {
        throw TrustchainApiException(path, last.statusCode, last.body);
      }
      return VehicleCommandResponse.fromJson(Map<String, dynamic>.from(decoded));
    }
    throw TrustchainApiException(
      'vehicles/.../commands',
      last?.statusCode ?? 404,
      last?.body ?? '',
    );
  }

  /// `GET …/commands/{command_id}` — **null** if missing.
  Future<VehicleCommandResponse?> fetchVehicleCommandStatus(
    String vehicleId,
    String commandId,
  ) async {
    final vid = Uri.encodeComponent(vehicleId);
    final cid = Uri.encodeComponent(commandId);
    final res = await _getFirstOrNull([
      'api/vehicles/$vid/commands/$cid',
      'vehicles/$vid/commands/$cid',
    ]);
    if (res == null) return null;
    final decoded = jsonDecode(res.body);
    if (decoded is! Map) return null;
    return VehicleCommandResponse.fromJson(Map<String, dynamic>.from(decoded));
  }

  /// `GET /vehicles/{id}/charge/session`
  Future<ChargeSessionPayload?> fetchChargeSession(String vehicleId) async {
    final id = Uri.encodeComponent(vehicleId);
    final res = await _getFirstOrNull([
      'api/vehicles/$id/charge/session',
      'vehicles/$id/charge/session',
    ]);
    if (res == null) return null;
    final decoded = jsonDecode(res.body);
    if (decoded is! Map<String, dynamic>) return null;
    return ChargeSessionPayload.fromJson(decoded);
  }

  Future<void> postChargeLimit(String vehicleId, int limitPercent) async {
    final id = Uri.encodeComponent(vehicleId);
    await _postFirstOk(
      [
        'api/vehicles/$id/charge/limit',
        'vehicles/$id/charge/limit',
      ],
      'charge/limit',
      body: {'limit_percent': limitPercent.clamp(50, 100)},
    );
  }

  Future<void> postChargePort(String vehicleId, {required bool open}) async {
    final id = Uri.encodeComponent(vehicleId);
    await _postFirstOk(
      [
        'api/vehicles/$id/charge/port',
        'vehicles/$id/charge/port',
      ],
      'charge/port',
      body: {'open': open},
    );
  }

  Future<void> postChargeStart(String vehicleId, {int? ampsMax}) async {
    final id = Uri.encodeComponent(vehicleId);
    await _postFirstOk(
      [
        'api/vehicles/$id/charge/start',
        'vehicles/$id/charge/start',
      ],
      'charge/start',
      body: ampsMax != null ? {'amps_max': ampsMax} : <String, dynamic>{},
    );
  }

  Future<void> postChargeStop(String vehicleId) async {
    final id = Uri.encodeComponent(vehicleId);
    await _postFirstOk(
      [
        'api/vehicles/$id/charge/stop',
        'vehicles/$id/charge/stop',
      ],
      'charge/stop',
      body: const <String, dynamic>{},
    );
  }

  /// `GET /vehicles/{id}/climate`
  Future<VehicleClimateState?> fetchClimate(String vehicleId) async {
    final id = Uri.encodeComponent(vehicleId);
    final res = await _getFirstOrNull([
      'api/vehicles/$id/climate',
      'vehicles/$id/climate',
    ]);
    if (res == null) return null;
    final decoded = jsonDecode(res.body);
    return VehicleClimateState.tryParse(decoded);
  }

  /// `POST /vehicles/{id}/climate`
  Future<void> postClimate(String vehicleId, VehicleClimateState body) async {
    final id = Uri.encodeComponent(vehicleId);
    await _postFirstOk(
      [
        'api/vehicles/$id/climate',
        'vehicles/$id/climate',
      ],
      'climate',
      body: body.toPostBody(),
    );
  }

  /// `GET /vehicles/{id}/location`
  Future<VehicleLocationPin?> fetchVehicleLocation(String vehicleId) async {
    final id = Uri.encodeComponent(vehicleId);
    final res = await _getFirstOrNull([
      'api/vehicles/$id/location',
      'vehicles/$id/location',
    ]);
    if (res == null) return null;
    final decoded = jsonDecode(res.body);
    return VehicleLocationPin.tryParse(decoded);
  }

  /// `POST /devices/push/register` — returns device id or **null** if unsupported.
  Future<String?> postPushRegister({
    required String platform,
    required String token,
    required List<String> vehicleIds,
    String? appVersion,
  }) async {
    const templates = [
      'api/devices/push/register',
      'devices/push/register',
    ];
    http.Response? last;
    final pushBody = <String, dynamic>{
      'platform': platform,
      'token': token,
      'vehicle_ids': vehicleIds,
    };
    final ver = appVersion;
    if (ver != null) {
      pushBody['app_version'] = ver;
    }
    for (final path in _withPrefix(templates)) {
      last = await _client.post(
        _uri(path),
        headers: _headers,
        body: jsonEncode(pushBody),
      );
      if (last.statusCode == 404) continue;
      if (last.statusCode >= 400) {
        throw TrustchainApiException(path, last.statusCode, last.body);
      }
      final decoded = jsonDecode(last.body);
      if (decoded is Map) {
        final m = Map<String, dynamic>.from(decoded);
        final id = m['device_id'] ?? m['deviceId'] ?? m['id'];
        if (id != null) return id.toString();
      }
      return '';
    }
    return null;
  }

  static List<LogEntry> parseLogsBody(dynamic decoded) {
    if (decoded is List) {
      return [
        for (var i = 0; i < decoded.length; i++)
          LogEntry.parseDynamic(decoded[i], i),
      ];
    }
    if (decoded is Map<String, dynamic>) {
      final inner = decoded['logs'] ?? decoded['events'] ?? decoded['timeline'];
      if (inner is List) {
        return [
          for (var i = 0; i < inner.length; i++)
            LogEntry.parseDynamic(inner[i], i),
        ];
      }
    }
    return const [];
  }

  /// Companion: `GET /nfc/status` (with `api/` fallbacks).
  Future<Map<String, dynamic>> fetchNfcStatus() async {
    const candidates = [
      'nfc/status',
      'api/nfc/status',
    ];
    final res = await _getFirstOk(candidates, 'nfc/status');
    final decoded = jsonDecode(res.body);
    if (decoded is! Map) {
      throw TrustchainApiException('nfc/status', res.statusCode, res.body);
    }
    return Map<String, dynamic>.from(decoded);
  }

  /// Companion: `POST /nfc/scan` — **no request body** per phone companion contract.
  Future<Map<String, dynamic>> postNfcScanNoBody() async {
    const candidates = [
      'nfc/scan',
      'api/nfc/scan',
    ];
    final headers = <String, String>{
      'ngrok-skip-browser-warning': 'true',
      'Content-Type': 'application/json',
      'Accept': 'application/json',
      'User-Agent': 'TrustchainX/1.0',
    };
    http.Response? last;
    for (final path in _withPrefix(candidates)) {
      last = await _client.post(
        _uri(path),
        headers: headers,
      );
      if (last.statusCode == 404) continue;
      if (last.statusCode >= 400) {
        throw TrustchainApiException(path, last.statusCode, last.body);
      }
      final decoded = jsonDecode(last.body);
      if (decoded is! Map) {
        throw TrustchainApiException(path, last.statusCode, last.body);
      }
      return Map<String, dynamic>.from(decoded);
    }
    throw TrustchainApiException(
      'nfc/scan',
      last?.statusCode ?? 404,
      last?.body ?? '',
      triedPaths: candidates.toList(),
    );
  }
}

class TrustchainApiException implements Exception {
  TrustchainApiException(
    this.endpoint,
    this.statusCode,
    this.body, {
    this.triedPaths,
  });

  final String endpoint;
  final int statusCode;
  final String body;
  final List<String>? triedPaths;

  @override
  String toString() {
    final hint = statusCode == 404
        ? ' (no matching route on server — confirm tunnel is up and path matches your API, or set kApiPathPrefix in lib/core/constants.dart)'
        : '';
    final paths = triedPaths;
    final pathHint = paths != null && paths.isNotEmpty
        ? '; tried: ${paths.join(', ')}'
        : '';
    return 'TrustchainApiException($endpoint, $statusCode)$hint$pathHint';
  }
}
