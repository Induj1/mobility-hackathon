import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

import '../core/constants.dart';
import '../data/demo_trustchain_snapshot.dart';
import '../models/app_state.dart';
import '../models/blockchain_ledger_models.dart';
import '../models/crypto_pq_models.dart';
import '../models/car_door_command_result.dart';
import '../models/log_entry.dart';
import '../models/security_alert.dart';
import '../models/vehicle_status.dart';
import '../models/vehicle_telemetry.dart';
import '../services/ota_package_validator.dart';
import '../services/trustchain_api_service.dart';

enum LogFeedTab { vehicle, corporate }

class TrustchainController extends ChangeNotifier {
  TrustchainController({TrustchainApiService? api})
      : _api = api ?? TrustchainApiService();

  final TrustchainApiService _api;

  Timer? _pollTimer;
  VehicleSecurityStatus? _previousStatus;
  String? _lastLogFingerprint;
  final List<SecurityAlert> _derivedAlerts = [];
  bool _usingMockData = kTrustchainUseMockApi;
  bool _refreshMutex = false;
  bool _otaPipelineBusy = false;

  LogFeedTab _logFeedTab = LogFeedTab.vehicle;
  List<LogEntry> _corporateLogs = const [];
  CorporateLogsPayload? _corporatePayload;
  BlockchainStatusPayload? _blockchainStatus;
  PqcStatusPayload? _pqcStatus;
  bool _corporateApiAvailable = false;

  VehicleTelemetry? _oemTelemetry;
  ChargeSessionPayload? _oemCharge;
  VehicleClimateState? _oemClimate;
  VehicleLocationPin? _oemLocation;
  List<VehicleGarageItem> _oemGarage = const [];
  String? _lastOemCommandNote;

  /// Queued firmware from WebSocket `update_available` or `POST …/updates/check` JSON.
  Map<String, dynamic>? _pendingOtaPackage;

  AppState _state = AppState(
    vehicleStatus: VehicleSecurityStatus.unknown,
    trustScore: 0,
    logs: const [],
    alerts: const [],
    vehicleId: 'VH-001',
    currentVersion: '—',
    ota: const VehicleOtaState(status: VehicleOtaStage.unknown),
  );

  AppState get state => _state;

  bool get usingMockData => _usingMockData;

  bool get otaPipelineBusy => _otaPipelineBusy;

  bool get threatFlashActive =>
      _state.vehicleStatus == VehicleSecurityStatus.threat;

  LogFeedTab get logFeedTab => _logFeedTab;

  void setLogFeedTab(LogFeedTab tab) {
    if (_logFeedTab == tab) return;
    _logFeedTab = tab;
    notifyListeners();
  }

  /// Logs tab: vehicle feed (`/api/logs`) vs corporate (`/corporate/api/logs`).
  List<LogEntry> get logsForLogsPage =>
      _logFeedTab == LogFeedTab.corporate ? _corporateLogs : state.logs;

  BlockchainStatusPayload? get blockchainStatus => _blockchainStatus;

  PqcStatusPayload? get pqcStatus => _pqcStatus;

  CorporateLogsPayload? get corporateLogsMeta => _corporatePayload;

  bool get corporateLogsEndpointAvailable => _corporateApiAvailable;

  /// OEM telemetry from `vehicle-status`, snapshot, or WebSocket ([backend1.md]).
  VehicleTelemetry? get oemTelemetry => _oemTelemetry;

  ChargeSessionPayload? get oemChargeSession => _oemCharge;

  VehicleClimateState? get oemClimateDisplay =>
      _oemClimate ?? _oemTelemetry?.climate;

  VehicleLocationPin? get oemLocationDisplay =>
      _oemLocation ?? _oemTelemetry?.location;

  List<VehicleGarageItem> get oemGarage => _oemGarage;

  String? get lastOemCommandNote => _lastOemCommandNote;

  bool get hasPendingOtaUpdate => _pendingOtaPackage != null;

  Map<String, dynamic>? get pendingOtaPackage => _pendingOtaPackage;

  void setVehicleId(String vehicleId) {
    final id = vehicleId.trim();
    if (id.isEmpty) return;
    _state = _state.copyWith(vehicleId: id);
    notifyListeners();
    unawaited(refresh());
  }

  void clearPendingOta() {
    if (_pendingOtaPackage == null) return;
    _pendingOtaPackage = null;
    _state = _state.copyWith(
      ota: const VehicleOtaState(status: VehicleOtaStage.idle),
    );
    notifyListeners();
  }

  int? get oemSocPercent =>
      _oemCharge?.socPercent ?? _oemTelemetry?.battery?.socPercent;

  bool? get oemLocked => _oemTelemetry?.locks?.locked;

  /// WebSocket extras: `update_available`, `vehicle_telemetry`, `command_result`, `vehicle_location`.
  void onCarSocketJson(Map<String, dynamic> msg) {
    final type = msg['type']?.toString();
    final curVid = _state.vehicleId;
    if (type == 'update_available') {
      final vid = msg['vehicle_id']?.toString();
      if (vid != null && vid != curVid) return;
      final pkg = msg['package'];
      if (pkg is Map) {
        _pendingOtaPackage = Map<String, dynamic>.from(pkg);
        _state = _state.copyWith(
          ota: VehicleOtaState(
            status: VehicleOtaStage.queued,
            package: _pendingOtaPackage,
            packageId: (pkg['package_id'] ?? pkg['id'])?.toString(),
            packageVersion: (pkg['package_version'] ?? pkg['version'])?.toString(),
          ),
        );
        notifyListeners();
      }
      return;
    }
    if (type == 'vehicle_telemetry') {
      final vid = msg['vehicle_id']?.toString();
      if (vid != null && vid != curVid) return;
      final rawPatch = msg['patch'];
      if (rawPatch is Map) {
        final patch = Map<String, dynamic>.from(rawPatch);
        _oemTelemetry = (_oemTelemetry ?? VehicleTelemetry.empty).mergePatch(patch);
        notifyListeners();
      }
      return;
    }
    if (type == 'command_result') {
      final vid = msg['vehicle_id']?.toString();
      if (vid != null && vid != curVid) return;
      final id = msg['command_id']?.toString();
      final st = msg['status']?.toString();
      _lastOemCommandNote =
          id != null && st != null ? '$id → $st' : (st ?? id);
      notifyListeners();
      return;
    }
    if (type == 'vehicle_location') {
      final vid = msg['vehicle_id']?.toString();
      if (vid != null && vid != curVid) return;
      final locMap = <String, dynamic>{
        for (final k in <String>[
          'lat',
          'lng',
          'label',
          'updated_at',
          'updatedAt',
          'heading_deg',
          'headingDeg',
          'accuracy_m',
          'accuracyM',
        ])
          if (msg[k] != null) k: msg[k],
      };
      _oemLocation = VehicleLocationPin.tryParse(locMap);
      notifyListeners();
      return;
    }
    if (type == 'security_alert') {
      final vid = msg['vehicle_id']?.toString();
      if (vid != null && vid != curVid) return;
      final alert = SecurityAlert.fromJson(msg);
      _state = _state.copyWith(
        alerts: [alert, ..._state.alerts].take(60).toList(),
      );
      notifyListeners();
    }
  }

  void start() {
    _pollTimer?.cancel();
    _pollTimer = Timer.periodic(kPollInterval, (_) => refresh());
    unawaited(refresh());
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    super.dispose();
  }

  Future<void> refresh() async {
    if (_refreshMutex) return;
    _refreshMutex = true;
    try {
      _state = _state.copyWith(isRefreshing: true, lastError: null);
      notifyListeners();

      if (_usingMockData) {
        _applyDemoSnapshot(isRefreshing: false);
        notifyListeners();
        return;
      }

      try {
        VehicleStatusPayload vehicle;
        try {
          vehicle = await _api.fetchVehicleStatusFor(_state.vehicleId);
        } on TrustchainApiException catch (e) {
          if (e.statusCode == 404) {
            vehicle = await _api.fetchVehicleStatus();
          } else {
            rethrow;
          }
        }
        final logs = await _api.fetchLogs();
        List<SecurityAlert> remoteAlerts = const [];
        try {
          remoteAlerts = await _api.fetchAlerts();
        } catch (_) {
          // Optional endpoint.
        }

        logs.sort((a, b) => a.at.compareTo(b.at));

        _reactToStatusChange(vehicle.status, vehicle.vehicleId);
        _ingestLogsForAlerts(logs, vehicle);

        final mergedAlerts = _mergeAlerts(remoteAlerts);
        final lastUpdate = vehicle.lastUpdate ?? DateTime.now();

        _state = AppState(
          vehicleStatus: vehicle.status,
          trustScore: vehicle.trustScore,
          logs: logs,
          alerts: mergedAlerts,
          vehicleId: vehicle.vehicleId,
          currentVersion: vehicle.currentVersion,
          lastUpdate: lastUpdate,
          ota: vehicle.ota,
          safeMode: _state.safeMode,
          isRefreshing: false,
          lastError: null,
          dataSourceNotice: null,
        );
        _previousStatus = vehicle.status;
        _ingestOtaState(vehicle.ota);
        await _refreshOemFeeds(vehicle);
        await _refreshLedgerFeeds();
      } catch (e) {
        if (!_usingMockData && _isVehicleRouteMissing(e)) {
          _usingMockData = true;
          _applyDemoSnapshot(isRefreshing: false);
        } else if (!_usingMockData && _isNetworkUnavailable(e)) {
          _usingMockData = true;
          _applyDemoSnapshot(
            isRefreshing: false,
            noticeOverride:
                'Offline or the browser could not reach the tunnel (network error). Showing demo data; do a full restart after you are online to try the live API again.',
          );
        } else {
          _state = _state.copyWith(
            isRefreshing: false,
            lastError: e.toString(),
          );
        }
      }

      notifyListeners();
    } finally {
      _refreshMutex = false;
    }
  }

  Future<void> _refreshLedgerFeeds() async {
    if (_usingMockData) return;

    BlockchainStatusPayload? status;
    try {
      status = await _api.fetchBlockchainStatus();
    } catch (_) {
      status = null;
    }
    _blockchainStatus = status;

    PqcStatusPayload? pqc;
    try {
      pqc = await _api.fetchCryptoPqStatus();
    } catch (_) {
      pqc = null;
    }
    _pqcStatus = pqc;

    CorporateLogsPayload? corp;
    var corpTouched = false;
    try {
      corp = await _api.fetchCorporateLogs();
      corpTouched = true;
    } catch (_) {
      // Keep previous corporate snapshot on transient errors.
    }
    if (corpTouched) {
      if (corp != null) {
        corp.logs.sort((a, b) => a.at.compareTo(b.at));
        _corporatePayload = corp;
        _corporateLogs = corp.logs;
        _corporateApiAvailable = true;
      } else {
        _corporateApiAvailable = false;
        _corporatePayload = null;
        _corporateLogs = const [];
        if (_logFeedTab == LogFeedTab.corporate) {
          _logFeedTab = LogFeedTab.vehicle;
        }
      }
    }
  }

  bool _isVehicleRouteMissing(Object e) {
    return e is TrustchainApiException && e.statusCode == 404;
  }

  /// True when the request never reached a JSON HTTP status (offline, DNS, CORS, etc.).
  bool _isNetworkUnavailable(Object e) {
    final s = e.toString().toLowerCase();
    return s.contains('err_internet_disconnected') ||
        s.contains('internet disconnected') ||
        s.contains('failed to fetch') ||
        s.contains('clientexception') ||
        s.contains('socketexception') ||
        s.contains('connection refused') ||
        s.contains('connection reset') ||
        s.contains('host lookup failed') ||
        s.contains('network is unreachable') ||
        s.contains('timed out') ||
        s.contains('timeout');
  }

  void _applyDemoSnapshot({
    required bool isRefreshing,
    String? noticeOverride,
  }) {
    final now = DateTime.now();
    final vehicle = DemoTrustchainSnapshot.vehicle(now);
    final logs = DemoTrustchainSnapshot.logs(now);
    final seedAlerts = DemoTrustchainSnapshot.alerts(now);

    _derivedAlerts.clear();
    _lastLogFingerprint = null;
    _previousStatus = vehicle.status;

    final mergedAlerts = _mergeAlerts(seedAlerts);

    final notice = noticeOverride ??
        (kTrustchainUseMockApi
            ? 'Mock API: built with --dart-define=TRUSTCHAIN_MOCK_API=true (no network).'
            : 'Demo data: live API returned 404 for vehicle routes. Expose GET /api/vehicle-status or GET /vehicle-status, then full restart.');

    _state = AppState(
      vehicleStatus: vehicle.status,
      trustScore: vehicle.trustScore,
      logs: logs,
      alerts: mergedAlerts,
      vehicleId: vehicle.vehicleId,
      currentVersion: vehicle.currentVersion,
      lastUpdate: vehicle.lastUpdate ?? now,
      ota: vehicle.ota,
      safeMode: _state.safeMode,
      isRefreshing: isRefreshing,
      lastError: null,
      dataSourceNotice: notice,
    );
    _blockchainStatus = const BlockchainStatusPayload(
      consensus: true,
      networkHeight: 8,
    );
    _pqcStatus = const PqcStatusPayload(enabled: true);
    _corporatePayload = null;
    _corporateLogs = const [];
    _corporateApiAvailable = false;
    _logFeedTab = LogFeedTab.vehicle;
    _oemTelemetry = null;
    _oemCharge = null;
    _oemClimate = null;
    _oemLocation = null;
    _oemGarage = const [];
    _lastOemCommandNote = null;
    _pendingOtaPackage = null;
  }

  Future<void> _refreshOemFeeds(VehicleStatusPayload vehicle) async {
    if (_usingMockData) return;
    try {
      final snapshot = await _api.fetchVehicleSnapshot(vehicle.vehicleId);
      var tel = vehicle.telemetry ?? snapshot?.telemetry;
      ChargeSessionPayload? ch;
      VehicleClimateState? cl;
      VehicleLocationPin? loc;
      try {
        ch = await _api.fetchChargeSession(vehicle.vehicleId);
      } catch (_) {}
      try {
        cl = await _api.fetchClimate(vehicle.vehicleId);
      } catch (_) {}
      try {
        loc = await _api.fetchVehicleLocation(vehicle.vehicleId);
      } catch (_) {}
      _oemTelemetry = tel;
      _oemCharge = ch;
      _oemClimate = cl;
      _oemLocation = loc;
      if (snapshot?.ota != null) {
        _state = _state.copyWith(ota: snapshot!.ota);
        _ingestOtaState(snapshot.ota);
      }
    } catch (_) {
      // Keep previous OEM cache on partial failures.
    }
  }

  Future<void> simulateAttack() async {
    if (_usingMockData) return;
    final id = _state.vehicleId;
    await _api.postSimulateAttack(id);
    await refresh();
  }

  Future<void> simulateSafeUpdate() async {
    if (_usingMockData) return;
    final id = _state.vehicleId;
    await _api.postSimulateSafeUpdate(id);
    await refresh();
  }

  /// `POST /demo/car-door/{door}` — optional controller path; see BACKEND.md.
  Future<CarDoorCommandResult> postDemoCarDoor(String door) {
    return _api.postDemoCarDoor(door);
  }

  /// `GET /dashboard/api/events` — optional; returns `null` on **404**.
  Future<dynamic> fetchDashboardEvents() => _api.fetchDashboardEvents();

  /// `GET /dashboard/api/stats` — optional; returns `null` on **404**.
  Future<dynamic> fetchDashboardStats() => _api.fetchDashboardStats();

  /// `GET /vehicles` — updates [oemGarage] when successful.
  Future<void> refreshOemGarage() async {
    if (_usingMockData) return;
    final list = await _api.fetchVehiclesGarage();
    if (list != null) {
      _oemGarage = list;
      notifyListeners();
    }
  }

  Future<void> oemPostSessionVehicle(String vehicleId) async {
    if (_usingMockData) return;
    await _api.postSessionVehicle(vehicleId.trim());
    await refresh();
  }

  Future<VehicleCommandResponse> oemPostCommand(
    String type,
    Map<String, dynamic> payload, {
    bool sensitiveConfirmed = false,
  }) async {
    return oemPostCommandForVehicle(
      _state.vehicleId,
      type,
      payload,
      sensitiveConfirmed: sensitiveConfirmed,
    );
  }

  /// Same as [oemPostCommand] but always targets [vehicleId].
  Future<VehicleCommandResponse> oemPostCommandForVehicle(
    String vehicleId,
    String type,
    Map<String, dynamic> payload, {
    bool sensitiveConfirmed = false,
  }) async {
    if (_usingMockData) {
      throw StateError('OEM commands are disabled in mock/demo data mode.');
    }
    final id = vehicleId.trim();
    if (id.isEmpty) {
      throw ArgumentError.value(vehicleId, 'vehicleId', 'must not be empty');
    }
    final r = await _api.postVehicleCommand(
      id,
      type: type,
      payload: payload,
      sensitiveConfirmed: sensitiveConfirmed,
    );
    await refresh();
    return r;
  }

  Future<void> oemSetChargeLimit(int percent) async {
    if (_usingMockData) return;
    await _api.postChargeLimit(_state.vehicleId, percent);
    await refresh();
  }

  Future<void> oemPostClimate(VehicleClimateState body) async {
    if (_usingMockData) return;
    await _api.postClimate(_state.vehicleId, body);
    await refresh();
  }

  Future<String?> oemRegisterPush({
    required String platform,
    required String token,
    List<String>? vehicleIds,
    String? appVersion,
  }) async {
    if (_usingMockData) return null;
    return _api.postPushRegister(
      platform: platform,
      token: token,
      vehicleIds: vehicleIds ?? [_state.vehicleId],
      appVersion: appVersion,
    );
  }

  // --- API explorer (`ApiExplorerPage`) — direct calls for every optional route ---

  Future<BlockchainStatusPayload?> apiExplorerBlockchainStatus() =>
      _api.fetchBlockchainStatus();

  Future<Map<String, dynamic>?> apiExplorerBlockchainVerify() =>
      _api.fetchBlockchainVerify();

  Future<Map<String, dynamic>?> apiExplorerBlockchainVerifyNode(String nodeId) =>
      _api.fetchBlockchainVerifyNode(nodeId);

  Future<dynamic> apiExplorerBlockchainChain(
    String nodeId, {
    int limit = 200,
  }) =>
      _api.fetchBlockchainChain(nodeId, limit: limit);

  Future<dynamic> apiExplorerBlockchainRecent({int limit = 25}) =>
      _api.fetchBlockchainRecent(limit: limit);

  Future<VehicleStatusPayload> apiExplorerVehicleStatus() =>
      _api.fetchVehicleStatusFor(_state.vehicleId);

  Future<List<LogEntry>> apiExplorerLogs() => _api.fetchLogs();

  Future<List<SecurityAlert>> apiExplorerAlerts() => _api.fetchAlerts();

  Future<CorporateLogsPayload?> apiExplorerCorporateLogs() =>
      _api.fetchCorporateLogs();

  Future<void> apiExplorerPostUpdateCheck() async {
    final map = await _api.triggerUpdateCheck(
      vehicleId: _state.vehicleId,
      deviceId: kTrustchainDeviceId,
      currentVersion:
          _state.currentVersion == '—' ? '1.0.0' : _state.currentVersion,
    );
    _ingestOtaFromUpdateCheckResponse(map);
    await refresh();
  }

  Future<VehicleStatusPayload?> apiExplorerVehicleSnapshot(String vehicleId) =>
      _api.fetchVehicleSnapshot(vehicleId.trim());

  Future<List<VehicleGarageItem>?> apiExplorerVehiclesGarage() =>
      _api.fetchVehiclesGarage();

  Future<ChargeSessionPayload?> apiExplorerChargeSession(String vehicleId) =>
      _api.fetchChargeSession(vehicleId.trim());

  Future<VehicleClimateState?> apiExplorerClimateGet(String vehicleId) =>
      _api.fetchClimate(vehicleId.trim());

  Future<VehicleLocationPin?> apiExplorerVehicleLocation(String vehicleId) =>
      _api.fetchVehicleLocation(vehicleId.trim());

  Future<VehicleCommandResponse> apiExplorerPostVehicleCommand(
    String vehicleId,
    String type,
    Map<String, dynamic> payload,
  ) =>
      _api.postVehicleCommand(
        vehicleId.trim(),
        type: type,
        payload: payload,
        sensitiveConfirmed: true,
      );

  /// Triggers `POST …/updates/check` on the backend (no NFC gate).
  Future<void> checkForUpdates() async {
    if (_usingMockData) {
      await Future<void>.delayed(const Duration(milliseconds: 350));
      _applyDemoSnapshot(isRefreshing: false);
      notifyListeners();
      return;
    }
    try {
      final map = await _api.triggerUpdateCheck(
        vehicleId: _state.vehicleId,
        deviceId: kTrustchainDeviceId,
        currentVersion:
            _state.currentVersion == '—' ? '1.0.0' : _state.currentVersion,
      );
      _ingestOtaFromUpdateCheckResponse(map);
    } catch (e) {
      _state = _state.copyWith(lastError: e.toString());
      notifyListeners();
      rethrow;
    }
    await refresh();
  }

  void _ingestOtaFromUpdateCheckResponse(Map<String, dynamic>? map) {
    if (map == null) return;
    final avail =
        map['update_available'] == true || map['updateAvailable'] == true;
    final pkg = map['package'];
    if (avail && pkg is Map) {
      _pendingOtaPackage = Map<String, dynamic>.from(pkg);
      _state = _state.copyWith(
        ota: VehicleOtaState(
          status: VehicleOtaStage.queued,
          package: _pendingOtaPackage,
          packageId: (pkg['package_id'] ?? pkg['id'])?.toString(),
          packageVersion: (pkg['package_version'] ?? pkg['version'])?.toString(),
        ),
      );
      notifyListeners();
    }
  }

  /// Download → validate (hash, Ed25519, PQ via backend, version) → report.
  Future<void> installPendingOta() async {
    final pkg = _pendingOtaPackage;
    if (pkg == null) {
      throw StateError('No pending firmware package.');
    }
    if (_usingMockData) {
      _pendingOtaPackage = null;
      notifyListeners();
      return;
    }
    final vid = _state.vehicleId;
    final packageId =
        pkg['package_id']?.toString() ?? pkg['id']?.toString() ?? 'unknown';
    final packageVersion =
        pkg['package_version']?.toString() ??
        pkg['version']?.toString() ??
        'unknown';
    final url = _otaDownloadUrl(pkg);
    if (url == null || url.isEmpty) {
      throw StateError('Package has no download_url.');
    }

    _otaPipelineBusy = true;
    notifyListeners();
    try {
      final bytes = await _api.downloadOtaPackage(url);
      var local = await OtaPackageValidator.validateLocal(
        firmwareBytes: bytes,
        packageMeta: pkg,
        currentVersion: _state.currentVersion,
      );

      final hasPq = pkg['pq_public_key'] != null &&
          (pkg['pq_signature'] != null || pkg['pq_signature_b64'] != null);

      var pqOk = true;
      if (hasPq) {
        if (local.hashValid && local.signatureValid && local.versionValid) {
          final pqBody = <String, dynamic>{
            'package_id': packageId,
            'pq_public_key': pkg['pq_public_key'],
            'pq_signature':
                pkg['pq_signature'] ?? pkg['pq_signature_b64'],
          };
          final pqRes = await _api.postUpdatesVerifyPq(pqBody);
          pqOk = pqRes != null && pqRes['valid'] == true;
        } else {
          pqOk = false;
        }
      }

      var merged = local.copyWith(pqSignatureValid: pqOk);
      merged = merged.copyWith(rejectionReason: merged.pipelineRejection());

      await _api.postUpdatesReport(<String, dynamic>{
        'device_id': kTrustchainDeviceId,
        'vehicle_id': vid,
        'package_id': packageId,
        'package_version': packageVersion,
        'validation_result': merged.toJson(),
        'installed': merged.overallValid,
        'timestamp': DateTime.now().toUtc().toIso8601String(),
        'scenario': 'manual_check',
      });

      if (!merged.overallValid) {
        _state = _state.copyWith(
          ota: VehicleOtaState(
            status: VehicleOtaStage.blocked,
            packageId: packageId,
            packageVersion: packageVersion,
          ),
          lastError: merged.rejectionReason,
        );
        return;
      }

      _pendingOtaPackage = null;
      _state = _state.copyWith(
        currentVersion: packageVersion,
        ota: VehicleOtaState(
          status: VehicleOtaStage.installed,
          packageId: packageId,
          packageVersion: packageVersion,
        ),
        lastError: null,
      );
    } finally {
      _otaPipelineBusy = false;
      notifyListeners();
    }
    await refresh();
  }

  String? _otaDownloadUrl(Map<String, dynamic> pkg) {
    for (final k in <String>[
      'download_url',
      'downloadUrl',
      'url',
      'package_url',
      'href',
    ]) {
      final v = pkg[k]?.toString().trim();
      if (v != null && v.isNotEmpty) return v;
    }
    return null;
  }

  void _ingestOtaState(VehicleOtaState? ota) {
    if (ota == null) return;
    if (ota.package != null) {
      _pendingOtaPackage = Map<String, dynamic>.from(ota.package!);
      return;
    }
    if (ota.status == VehicleOtaStage.installed ||
        ota.status == VehicleOtaStage.idle ||
        ota.status == VehicleOtaStage.blocked) {
      _pendingOtaPackage = null;
    }
  }

  void toggleSafeMode() {
    _state = _state.copyWith(safeMode: !_state.safeMode);
    HapticFeedback.selectionClick();
    notifyListeners();
  }

  void acknowledgeThreatUi() {
    notifyListeners();
  }

  List<SecurityAlert> _mergeAlerts(List<SecurityAlert> remote) {
    final map = <String, SecurityAlert>{};
    for (final a in remote) {
      map[a.id] = a;
    }
    for (final a in _derivedAlerts) {
      map.putIfAbsent(a.id, () => a);
    }
    final list = map.values.toList()
      ..sort((a, b) => b.at.compareTo(a.at));
    return list;
  }

  void _reactToStatusChange(VehicleSecurityStatus next, String vehicleId) {
    if (_previousStatus == null) {
      if (next == VehicleSecurityStatus.threat) {
        _signalThreat();
        _pushDerivedAlert(
          title: 'Threat condition detected',
          detail: 'Vehicle reports a non-secure posture on connect.',
          severity: AlertSeverity.threat,
          vehicleId: vehicleId,
        );
      }
      return;
    }
    if (_previousStatus == VehicleSecurityStatus.secure &&
        next == VehicleSecurityStatus.threat) {
      _signalThreat();
      _pushDerivedAlert(
        title: 'Threat condition detected',
        detail: 'Vehicle integrity checks reported a critical issue.',
        severity: AlertSeverity.threat,
        vehicleId: vehicleId,
      );
    }
    if (_previousStatus == VehicleSecurityStatus.threat &&
        next == VehicleSecurityStatus.secure) {
      _pushDerivedAlert(
        title: 'System restored to secure state',
        detail: 'Telemetry returned to nominal parameters.',
        severity: AlertSeverity.success,
        vehicleId: vehicleId,
      );
    }
  }

  void _ingestLogsForAlerts(List<LogEntry> logs, VehicleStatusPayload vehicle) {
    if (logs.isEmpty) return;
    final latest =
        logs.length == 1 ? logs.single : logs.reduce((a, b) => a.at.isAfter(b.at) ? a : b);
    final fingerprint = '${latest.message}|${latest.at.millisecondsSinceEpoch}';
    if (_lastLogFingerprint == fingerprint) return;
    _lastLogFingerprint = fingerprint;

    final text = latest.message.toLowerCase();
    if (text.contains('block') ||
        text.contains('tamper') ||
        text.contains('attack') ||
        text.contains('fail')) {
      _pushDerivedAlert(
        title: latest.message,
        detail: 'Captured from vehicle verification stream.',
        severity: AlertSeverity.threat,
        vehicleId: vehicle.vehicleId,
      );
      _signalThreat();
    } else if (text.contains('success') ||
        text.contains('installed') ||
        text.contains('verified')) {
      _pushDerivedAlert(
        title: latest.message,
        severity: AlertSeverity.success,
        vehicleId: vehicle.vehicleId,
      );
    }
  }

  void _pushDerivedAlert({
    required String title,
    required AlertSeverity severity,
    required String vehicleId,
    String? detail,
  }) {
    final id =
        'derived-${title.hashCode}-${DateTime.now().millisecondsSinceEpoch}';
    _derivedAlerts.insert(
      0,
      SecurityAlert(
        id: id,
        title: title,
        vehicleId: vehicleId,
        at: DateTime.now(),
        severity: severity,
        detail: detail,
        source: AlertSource.derived,
      ),
    );
    if (_derivedAlerts.length > 40) {
      _derivedAlerts.removeRange(40, _derivedAlerts.length);
    }
  }

  void _signalThreat() {
    if (_usingMockData) return;
    SchedulerBinding.instance.addPostFrameCallback((_) {
      HapticFeedback.heavyImpact();
      SystemSound.play(SystemSoundType.alert);
    });
  }
}
