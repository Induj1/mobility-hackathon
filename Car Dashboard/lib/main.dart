import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:crypto/crypto.dart';
import 'package:cryptography/cryptography.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';
import 'package:webview_flutter/webview_flutter.dart';

import 'dashboard_security_avatar.dart';
import 'dashboard_weather_card.dart';
import 'webview_platform_registrar.dart' show registerWebViewPlatformForWeb;
import 'nfc_callbacks.dart';
import 'nfc_host_stub.dart' if (dart.library.io) 'nfc_host_io.dart' as nfc_host;
import 'ota_config.dart';
import 'ota_models.dart';
import 'ota_service.dart';
import 'ui_feedback.dart';

const String kPublicKeyHex =
    '055bcac8235339d5e0244bba2cbd52c9cedc406e43d0ab2f71911b40958f0577';

/// Honda-style infotainment dashboard palette.
const Color _kDashBg = Color(0xFF13151A);
const Color _kDashCard = Color(0xFF1C2028);
const Color _kDashBlue = Color(0xFF2B8CFF);
const Color _kDashSpotify = Color(0xFF1DB954);

/// `locks` / top-level from merged `vehicle_telemetry` (backend1-style).
bool? vehicleLockedFromTelemetry(Map<String, dynamic> t) {
  final raw = t['locks'];
  if (raw is Map) {
    final m = Map<String, dynamic>.from(raw);
    if (m['locked'] is bool) return m['locked'] as bool;
    if (m['all_locked'] is bool) return m['all_locked'] as bool;
    if (m['driver'] is Map) {
      final d = Map<String, dynamic>.from(m['driver'] as Map);
      if (d['locked'] is bool) return d['locked'] as bool;
    }
  }
  if (t['locked'] is bool) return t['locked'] as bool;
  return null;
}

/// `climate` map from merged telemetry.
bool? vehicleClimateOnFromTelemetry(Map<String, dynamic> t) {
  final raw = t['climate'];
  if (raw is! Map) return null;
  final m = Map<String, dynamic>.from(raw);
  if (m['on'] is bool) return m['on'] as bool;
  final st = m['state']?.toString().toLowerCase();
  if (st == 'on' || st == 'heating' || st == 'cooling') return true;
  if (st == 'off' || st == 'idle') return false;
  return null;
}

double? vehicleClimateTargetCFromTelemetry(Map<String, dynamic> t) {
  final raw = t['climate'];
  if (raw is! Map) return null;
  final m = Map<String, dynamic>.from(raw);
  final v = m['target_temp_c'] ?? m['target_c'] ?? m['target'];
  if (v is num) return v.toDouble();
  return null;
}

/// Live status line from merged telemetry + park location (no raw `command_id` text).
String vehiclePaneLiveLine(OtaAppController c) {
  final parts = <String>[];
  final t = c.vehicleTelemetry;
  final bat = t['battery'];
  if (bat is Map) {
    final m = Map<String, dynamic>.from(bat);
    final p = m['percent'] ?? m['soc'] ?? m['level'];
    if (p != null) parts.add('Battery $p%');
  } else if (bat is num) {
    parts.add('Battery ${bat.round()}%');
  }
  final online = t['online'];
  if (online is bool) {
    parts.add(online ? 'Online' : 'Offline');
  }
  final locked = vehicleLockedFromTelemetry(t);
  if (locked == true) parts.add('Locked');
  if (locked == false) parts.add('Unlocked');
  final acOn = vehicleClimateOnFromTelemetry(t);
  if (acOn == true) {
    final temp = vehicleClimateTargetCFromTelemetry(t);
    parts.add(temp != null ? 'AC ${temp.round()}°C' : 'AC on');
  } else if (acOn == false) {
    parts.add('AC off');
  }
  if (c.vehicleParkLat != null && c.vehicleParkLng != null) {
    parts.add(
      'Loc ${c.vehicleParkLat!.toStringAsFixed(2)},${c.vehicleParkLng!.toStringAsFixed(2)}',
    );
  }
  if (parts.isEmpty) return '';
  return parts.take(4).join(' · ');
}

/// Minimal KEY=value parsing (first `=` separates key from value).
Map<String, String> _parseEnvLines(String content) {
  final out = <String, String>{};
  for (final raw in content.split('\n')) {
    var line = raw.trimRight();
    final hash = line.indexOf('#');
    if (hash >= 0) line = line.substring(0, hash).trimRight();
    final t = line.trim();
    if (t.isEmpty) continue;
    final i = t.indexOf('=');
    if (i <= 0) continue;
    final k = t.substring(0, i).trim();
    var v = t.substring(i + 1).trim();
    if (v.length >= 2) {
      final q = v[0];
      if ((q == '"' || q == "'") && v.endsWith(q)) {
        v = v.substring(1, v.length - 1);
      }
    }
    if (k.isNotEmpty) out[k] = v;
  }
  return out;
}

Future<void> _loadDotenvFromBundle() async {
  final merged = <String, String>{};
  try {
    merged.addAll(_parseEnvLines(await rootBundle.loadString('assets/env')));
  } catch (_) {}
  if (!kIsWeb) {
    try {
      merged.addAll(_parseEnvLines(await rootBundle.loadString('.env')));
    } catch (_) {}
  }
  applyOtaEndpointsFromMergedEnv(merged);
  cacheOpenWeatherApiKeyFromBootstrap(merged['OPENWEATHER_API_KEY'] ?? '');
  dotenv.testLoad(
    fileInput: merged.entries.map((e) => '${e.key}=${e.value}').join('\n'),
  );
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  registerWebViewPlatformForWeb();
  await _loadDotenvFromBundle();
  runApp(const OtaDemoApp());
}

class OtaDemoApp extends StatelessWidget {
  const OtaDemoApp({super.key, this.controller});

  final OtaAppController? controller;

  @override
  Widget build(BuildContext context) {
    final colorScheme = ColorScheme.fromSeed(
      seedColor: const Color(0xFF1F6FEB),
      brightness: Brightness.dark,
    );
    return ChangeNotifierProvider(
      create: (_) => controller ?? OtaAppController(ApiService()),
      child: nfc_host.wrapUniversalNfcHost(
        child: MaterialApp(
          title: 'Secure OTA Simulator',
          debugShowCheckedModeBanner: false,
      theme: ThemeData(
            useMaterial3: true,
            colorScheme: colorScheme,
            scaffoldBackgroundColor: _kDashBg,
          ),
          home: const OtaWsBootstrap(),
        ),
      ),
    );
  }
}

enum AppStage {
  dashboard,
  awaitingNfcApproval,
  updateAvailable,
  downloading,
  validating,
  success,
  threatDetected,
}

enum CheckStatus {
  pending,
  running,
  passed,
  failed,
}

class ValidationResult {
  final bool hashValid;
  final bool signatureValid;
  final bool pqSignatureValid;
  final bool versionValid;
  final bool overallValid;
  final String? rejectionReason;

  const ValidationResult({
    required this.hashValid,
    required this.signatureValid,
    required this.pqSignatureValid,
    required this.versionValid,
    required this.overallValid,
    this.rejectionReason,
  });

  Map<String, dynamic> toJson() => {
        'hash_valid': hashValid,
        'signature_valid': signatureValid,
        'pq_signature_valid': pqSignatureValid,
        'version_valid': versionValid,
        'overall_valid': overallValid,
        'rejection_reason': rejectionReason,
      };
}

class ApiService {
  final http.Client _client;

  ApiService({http.Client? client}) : _client = client ?? http.Client();

  Future<Uint8List> downloadFirmware({
    required String backendUrl,
    required String downloadUrl,
    required void Function(double progress) onProgress,
  }) async {
    final base =
        backendUrl.endsWith('/') ? backendUrl.substring(0, backendUrl.length - 1) : backendUrl;
    final path = downloadUrl.startsWith('/') ? downloadUrl : '/$downloadUrl';
    final uri = Uri.parse('$base$path');
    final request = http.Request('GET', uri);
    request.headers.addAll(kNgrokJsonHeaders);
    final response = await _client.send(request);

    if (response.statusCode >= 300) {
      throw Exception('Download failed: HTTP ${response.statusCode}');
    }

    final totalBytes = response.contentLength;
    var received = 0;
    final bytes = <int>[];

    await for (final chunk in response.stream) {
      bytes.addAll(chunk);
      received += chunk.length;
      if (totalBytes != null && totalBytes > 0) {
        onProgress(received / totalBytes);
      }
    }
    onProgress(1);
    return Uint8List.fromList(bytes);
  }

  Future<void> reportValidation({
    required String backendUrl,
    required String deviceId,
    required String packageId,
    required String packageVersion,
    required String scenario,
    required ValidationResult validationResult,
    required bool installed,
  }) async {
    final uri = _buildUri(backendUrl, '/updates/report');
    final body = {
      'device_id': deviceId,
      'package_id': packageId,
      'package_version': packageVersion,
      'validation_result': validationResult.toJson(),
      'installed': installed,
      'timestamp': DateTime.now().toUtc().toIso8601String(),
      'scenario': scenario,
    };
    final response = await _client.post(
      uri,
      headers: kNgrokJsonHeaders,
      body: jsonEncode(body),
    );
    if (response.statusCode >= 300) {
      throw Exception(
        'Failed to report validation: HTTP ${response.statusCode} ${response.body}',
      );
    }
  }

  Uri _buildUri(String base, String path) {
    final normalizedBase = base.endsWith('/') ? base : '$base/';
    final normalizedPath = path.startsWith('/') ? path.substring(1) : path;
    return Uri.parse(normalizedBase).resolve(normalizedPath);
  }

  static const List<String> _updateCheckPaths = <String>[
    '/api/updates/check',
    '/updates/check',
    '/api/v1/updates/check',
  ];

  static const List<String> _nfcScanPaths = <String>[
    '/api/nfc/scan',
    '/nfc/scan',
    '/api/v1/nfc/scan',
  ];

  static const List<String> _nfcStatusPaths = <String>[
    '/nfc/status',
    '/api/nfc/status',
  ];

  /// Tablet / dashboard: initial vehicle lock flag from REST (see `GET /nfc/status`).
  Future<bool?> fetchNfcStatusCarLocked({required String backendUrl}) async {
    for (final path in _nfcStatusPaths) {
      try {
        final uri = _buildUri(backendUrl, path);
        final response = await _client.get(uri, headers: kNgrokJsonHeaders);
        if (response.statusCode >= 300) continue;
        final raw = response.body.trim();
        if (raw.isEmpty) return false;
        final decoded = jsonDecode(raw);
        if (decoded is! Map<String, dynamic>) return false;
        final v = decoded['car_locked'];
        if (v is bool) return v;
      } catch (_) {
        continue;
      }
    }
    return null;
  }

  /// Records an NFC tap on the phone. The backend now only needs `vehicle_id`.
  Future<bool> postNfcScanForOta({
    required String backendUrl,
    required String vehicleId,
  }) async {
    final body = jsonEncode(<String, dynamic>{
      'vehicle_id': vehicleId.trim(),
    });
    for (final path in _nfcScanPaths) {
      final uri = _buildUri(backendUrl, path);
      try {
        final response = await _client.post(
          uri,
          headers: kNgrokJsonHeaders,
          body: body,
        );
        if (response.statusCode >= 300) continue;
        final raw = response.body.trim();
        if (raw.isEmpty) return true;
        try {
          final decoded = jsonDecode(raw);
          if (decoded is Map<String, dynamic> && decoded['denied'] == true) {
            return false;
          }
        } catch (_) {}
        return true;
      } catch (_) {
        continue;
      }
    }
    return false;
  }

  /// POST update check; returns a package when `update_available` is true, otherwise `null`.
  /// Tries each path until one returns HTTP 2xx with valid JSON.
  Future<FirmwarePackage?> checkForUpdates({
    required String backendUrl,
    required String deviceId,
    required String vehicleId,
    required String currentVersion,
  }) async {
    final body = jsonEncode(<String, dynamic>{
      'device_id': deviceId,
      'vehicle_id': vehicleId.trim(),
      'current_version': currentVersion,
      'device_type': 'infotainment',
    });
    Object? lastFailure;
    for (final path in _updateCheckPaths) {
      final uri = _buildUri(backendUrl, path);
      try {
        final response = await _client.post(
          uri,
          headers: kNgrokJsonHeaders,
          body: body,
        );
        if (response.statusCode >= 300) {
          lastFailure =
              'HTTP ${response.statusCode} on $path: ${response.body}';
          continue;
        }
        final decoded = jsonDecode(response.body);
        if (decoded is! Map<String, dynamic>) {
          lastFailure = 'Unexpected response shape on $path';
          continue;
        }
        final available = decoded['update_available'] == true;
        if (!available) {
          return null;
        }
        final rawPkg = decoded['package'];
        if (rawPkg is! Map<String, dynamic>) {
          lastFailure = 'update_available but missing package on $path';
          continue;
        }
        return FirmwarePackage.fromJson(rawPkg);
      } catch (e) {
        lastFailure = '$path: $e';
        continue;
      }
    }
    throw Exception(
      'Update check failed after ${_updateCheckPaths.length} paths: $lastFailure',
    );
  }

  /// Server-side post-quantum verification (`POST /updates/verify-pq`).
  Future<bool> verifyPqSignature({
    required String backendUrl,
    required String packageId,
    required String pqPublicKey,
    required String pqSignature,
  }) async {
    final uri = _buildUri(backendUrl, '/updates/verify-pq');
    final response = await _client.post(
      uri,
      headers: kNgrokJsonHeaders,
      body: jsonEncode(<String, dynamic>{
        'package_id': packageId,
        'pq_public_key': pqPublicKey,
        'pq_signature': pqSignature,
      }),
    );
    if (response.statusCode != 200) return false;
    try {
      final data = jsonDecode(response.body);
      if (data is Map<String, dynamic>) {
        return data['valid'] == true;
      }
    } catch (_) {}
    return false;
  }
}

class OtaAppController extends ChangeNotifier {
  OtaAppController(this._apiService) {
    UiFeedback.soundEnabled = soundEnabled;
    UiFeedback.hapticsEnabled = hapticsEnabled;
    if (!updateInstallRequiresNfcTap) {
      unawaited(refreshTabletNfcLockFromApi());
    }
  }

  final ApiService _apiService;

  String deviceId = 'tablet-demo-001';
  String currentVersion = '1.0.0';
  String backendUrl = otaResolvedBackendBaseUrl;
  String? activeScenarioId;
  String? availableVersion;
  WsConnectionState wsConnectionState = WsConnectionState.connecting;

  /// Last WebSocket handshake / transport error (shown when offline).
  String? wsSocketError;
  int mapPulseEpoch = 0;
  bool soundEnabled = true;
  bool hapticsEnabled = true;

  /// Synced from WebSocket `car_door` messages (presenter / attacker dashboard).
  String carDoor = 'normal';

  /// Active vehicle for filtering `vehicle_*` WS messages (CAR_DASHBOARD_FRONTEND).
  String activeVehicleId = 'VH-001';

  /// Merged keys from `vehicle_telemetry` `patch` objects.
  final Map<String, dynamic> vehicleTelemetry = <String, dynamic>{};

  /// Latest `command_result` summary for the HUD line.
  String? lastCommandSummary;

  /// Last `vehicle_location` push (map / label use).
  double? vehicleParkLat;
  double? vehicleParkLng;
  DateTime? vehicleLocationUpdatedAt;

  /// Incremented on each `security_alert` WebSocket message (avatar warning UI).
  int securityAlertTick = 0;
  String? lastSecurityAlertReason;
  String? lastSecurityAlertScenario;

  AppStage stage = AppStage.dashboard;
  FirmwarePackage? pendingPackage;
  ValidationResult? latestValidationResult;
  String statusMessage = '';
  final List<String> timelineLogs = <String>[];

  double downloadProgress = 0;
  CheckStatus hashCheck = CheckStatus.pending;
  CheckStatus signatureCheck = CheckStatus.pending;
  CheckStatus pqCheck = CheckStatus.pending;
  CheckStatus versionCheck = CheckStatus.pending;

  /// Short SHA-256 fingerprint (first 20 + … + last 8) shown on validating screen.
  String computedSha256Fingerprint = '';

  /// Persisted for validation UI (expected = package.file_hash_sha256).
  String expectedHash = '';
  String computedHash = '';
  /// `null` until the SHA-256 step finishes; then true/false.
  bool? hashValid;

  bool manualUpdateCheckInProgress = false;

  bool _otaInstallInFlight = false;

  /// Tablet / web: `null` until [refreshTabletNfcLockFromApi] finishes; then server `car_locked`.
  bool? tabletNfcLockCarLocked;

  /// Tablet overlay dismissed after `locks.locked == false` telemetry or `nfc_scan` `car_unlocked`.
  bool tabletCarLockOverlayDismissed = false;

  /// Shown on [AppStage.awaitingNfcApproval] (from WebSocket `update_pending_approval`).
  String? pendingApprovalScenarioName;

  /// On Android/iOS, firmware install runs only after an NFC tap (`nfcAuthorized`).
  /// Web and desktop allow the in-app Install button for demos without NFC hardware.
  bool get updateInstallRequiresNfcTap {
    if (kIsWeb) return false;
    return defaultTargetPlatform == TargetPlatform.android ||
        defaultTargetPlatform == TargetPlatform.iOS;
  }

  /// Dashboard / tablet: full-screen lock overlay from `GET /nfc/status` until unlock signal.
  bool get showTabletCarLockOverlay {
    if (updateInstallRequiresNfcTap) return false;
    if (tabletCarLockOverlayDismissed) return false;
    return tabletNfcLockCarLocked == true;
  }

  void setWsConnectionState(WsConnectionState state) {
    final prev = wsConnectionState;
    wsConnectionState = state;
    if (state == WsConnectionState.connected) {
      wsSocketError = null;
    }
    if (prev != WsConnectionState.connected &&
        state == WsConnectionState.connected) {
      unawaited(UiFeedback.wsConnected());
    }
    notifyListeners();
  }

  void setWsSocketError(String? message) {
    wsSocketError =
        (message == null || message.trim().isEmpty) ? null : message.trim();
    notifyListeners();
  }

  void setSoundEnabled(bool value) {
    soundEnabled = value;
    UiFeedback.soundEnabled = value;
    notifyListeners();
  }

  void setHapticsEnabled(bool value) {
    hapticsEnabled = value;
    UiFeedback.hapticsEnabled = value;
    notifyListeners();
  }

  static const _kCarDoorIds = <String>{
    'normal',
    'front-left',
    'front-right',
    'back-left',
    'back-right',
    'boot',
    'engine',
  };

  void setCarDoor(String door) {
    final d = door.trim();
    carDoor = _kCarDoorIds.contains(d) ? d : 'normal';
    notifyListeners();
  }

  /// NFC NDEF scan (see `nfc_host_io.dart`) selects the active vehicle for WS + UI.
  void setActiveVehicleFromNfc(String vehicleId) {
    final id = vehicleId.trim();
    if (id.isEmpty) return;
    activeVehicleId = id;
    _log('NFC vehicle: $activeVehicleId');
    notifyListeners();
  }

  void onSecurityAlert({String? reason, String? scenario}) {
    lastSecurityAlertReason = reason;
    lastSecurityAlertScenario = scenario;
    securityAlertTick++;
    _log('Security alert${reason != null ? ': $reason' : ''}');
    notifyListeners();
  }

  void onVehicleTelemetry(Map<String, dynamic> msg) {
    final vid = msg['vehicle_id']?.toString();
    if (vid != null && vid.isNotEmpty && vid != activeVehicleId) return;
    final patch = msg['patch'];
    if (patch is! Map<String, dynamic>) return;
    if (!updateInstallRequiresNfcTap) {
      _tabletMaybeUnlockFromLocksPatch(patch);
    }
    patch.forEach((k, v) => vehicleTelemetry[k] = v);
    _log('Telemetry: ${patch.keys.join(", ")}');
    notifyListeners();
  }

  void _tabletMaybeUnlockFromLocksPatch(Map<String, dynamic> patch) {
    final locks = patch['locks'];
    if (locks is Map) {
      final m = Map<String, dynamic>.from(locks);
      if (m['locked'] == false) {
        tabletCarLockOverlayDismissed = true;
      }
    }
  }

  /// WebSocket `update_pending_approval` — tablet only; wait for `update_available` to download.
  void onUpdatePendingApproval(Map<String, dynamic> msg) {
    if (updateInstallRequiresNfcTap) return;
    final vid = msg['vehicle_id']?.toString();
    if (vid != null && vid.isNotEmpty && vid != activeVehicleId) return;
    if (stage != AppStage.dashboard &&
        stage != AppStage.updateAvailable &&
        stage != AppStage.awaitingNfcApproval) {
      return;
    }
    final rawPkg = msg['package'];
    if (rawPkg is! Map<String, dynamic>) return;
    final pkgMap = Map<String, dynamic>.from(rawPkg);
    final jobId = msg['update_job_id'];
    if (jobId != null) {
      pkgMap['update_job_id'] = jobId;
    }
    final FirmwarePackage pkg;
    try {
      pkg = FirmwarePackage.fromJson(pkgMap);
    } catch (_) {
      return;
    }
    pendingApprovalScenarioName =
        (msg['scenario_name'] ?? msg['scenario'] ?? msg['scenario_id'])
            ?.toString();
    pendingPackage = pkg;
    stage = AppStage.awaitingNfcApproval;
    statusMessage = '';
    mapPulseEpoch++;
    _log('update_pending_approval — awaiting NFC approval on phone');
    notifyListeners();
  }

  /// WebSocket `nfc_scan` — tablet dismisses lock overlay on `car_unlocked`.
  void onNfcScanMessage(Map<String, dynamic> msg) {
    if (updateInstallRequiresNfcTap) return;
    final vid = msg['vehicle_id']?.toString();
    if (vid != null && vid.isNotEmpty && vid != activeVehicleId) return;
    final kind = (msg['event'] ?? msg['status'] ?? msg['result'])?.toString();
    if (kind == 'car_unlocked') {
      tabletCarLockOverlayDismissed = true;
      _log('nfc_scan: car_unlocked — dismiss lock overlay');
      notifyListeners();
    } else if (kind == 'update_approved') {
      _log('nfc_scan: update_approved (expect update_available next)');
    }
  }

  Future<void> refreshTabletNfcLockFromApi() async {
    if (updateInstallRequiresNfcTap) return;
    try {
      final locked = await _apiService.fetchNfcStatusCarLocked(
        backendUrl: backendUrl,
      );
      tabletNfcLockCarLocked = locked ?? false;
    } catch (_) {
      tabletNfcLockCarLocked = false;
    }
    notifyListeners();
  }

  void onCommandResult(Map<String, dynamic> msg) {
    final vid = msg['vehicle_id']?.toString();
    if (vid != null && vid.isNotEmpty && vid != activeVehicleId) return;
    final cmd = msg['command_id']?.toString() ?? '?';
    final st = msg['status']?.toString() ?? '?';
    lastCommandSummary = '$cmd → $st';
    _log('Command result: $lastCommandSummary');
    void mergePatch(Object? raw, String source) {
      if (raw is! Map) return;
      final patch = Map<String, dynamic>.from(raw);
      patch.forEach((k, v) => vehicleTelemetry[k] = v);
      _log('Command result $source: ${patch.keys.join(", ")}');
    }

    mergePatch(msg['patch'] ?? msg['telemetry_patch'], 'patch');
    mergePatch(msg['applied'], 'applied');
    mergePatch(msg['state'], 'state');
    notifyListeners();
  }

  void onVehicleLocation(Map<String, dynamic> msg) {
    final vid = msg['vehicle_id']?.toString();
    if (vid != null && vid.isNotEmpty && vid != activeVehicleId) return;
    vehicleParkLat = (msg['lat'] as num?)?.toDouble();
    vehicleParkLng = (msg['lng'] as num?)?.toDouble();
    vehicleLocationUpdatedAt =
        DateTime.tryParse(msg['updated_at']?.toString() ?? '');
    _log('Vehicle location updated');
    notifyListeners();
  }

  /// Push flow: server sends package over WebSocket — on mobile, NFC + POST
  /// `/nfc/scan` is required before [installPendingPackage]; on web, install
  /// starts from this push (or the Install button).
  void onPushUpdate(
    FirmwarePackage pkg,
    String? scenarioId, {
    String? resetVersionTo,
  }) {
    if (stage != AppStage.dashboard &&
        stage != AppStage.updateAvailable &&
        stage != AppStage.awaitingNfcApproval) {
      return;
    }
    unawaited(_handlePushUpdate(pkg, scenarioId, resetVersionTo: resetVersionTo));
  }

  /// Manual POST `/updates/check` (with path fallbacks). **Phones only** — tablet is passive (WS only).
  Future<void> manualCheckForUpdates(BuildContext context) async {
    if (!updateInstallRequiresNfcTap) return;
    if (stage != AppStage.dashboard || manualUpdateCheckInProgress) return;
    manualUpdateCheckInProgress = true;
    notifyListeners();
    try {
      final pkg = await _apiService.checkForUpdates(
        backendUrl: backendUrl,
        deviceId: deviceId,
        vehicleId: activeVehicleId,
        currentVersion: currentVersion,
      );
      if (!context.mounted) return;
      if (pkg == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Already up to date'),
            behavior: SnackBarBehavior.floating,
          ),
        );
        return;
      }
      await _handlePushUpdate(pkg, 'manual_check');
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Check for updates failed: $e'),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } finally {
      manualUpdateCheckInProgress = false;
      notifyListeners();
    }
  }

  Future<void> _handlePushUpdate(
    FirmwarePackage pkg,
    String? scenarioId, {
    String? resetVersionTo,
  }) async {
    if (resetVersionTo != null && resetVersionTo.isNotEmpty) {
      currentVersion = resetVersionTo;
    }
    _clearTransientState();
    timelineLogs.clear();
    activeScenarioId = scenarioId;
    pendingPackage = pkg;
    availableVersion = pkg.version;
    statusMessage = updateInstallRequiresNfcTap
        ? 'Update available — hold vehicle NFC tag to install'
        : 'Update available — installing (WebSocket)';
    mapPulseEpoch++;
    stage = AppStage.updateAvailable;
    _log(
      updateInstallRequiresNfcTap
          ? 'Update available — NFC tap required to install'
          : 'Update available — auto-install from WebSocket (dashboard / web)',
    );
    notifyListeners();
    if (!updateInstallRequiresNfcTap) {
      unawaited(installPendingPackage(wsTriggered: true));
    }
  }

  /// Mobile: [nfcAuthorized] from NFC tap → POST `/nfc/scan` then download.
  /// Web / dashboard: [wsTriggered] after `update_available`, or [webManualInstall] from the button.
  /// [directInstall]: Update Available screen — skips NFC tap + POST on phones (demo / recovery).
  Future<void> installPendingPackage({
    bool nfcAuthorized = false,
    bool wsTriggered = false,
    bool webManualInstall = false,
    bool directInstall = false,
  }) async {
    final package = pendingPackage;
    if (package == null) return;
    if (stage != AppStage.updateAvailable) return;
    if (_otaInstallInFlight) return;
    if (updateInstallRequiresNfcTap && !nfcAuthorized && !directInstall) {
      return;
    }
    if (!updateInstallRequiresNfcTap &&
        !webManualInstall &&
        !wsTriggered &&
        !directInstall) {
      return;
    }
    _otaInstallInFlight = true;
    try {
      if (directInstall) {
        _log('Direct install — starting download without NFC gate');
      }
      // Phone: POST /nfc/scan registers the scan event (not for direct install).
      if (updateInstallRequiresNfcTap && nfcAuthorized && !directInstall) {
        try {
          final postOk = await _apiService.postNfcScanForOta(
            backendUrl: backendUrl,
            vehicleId: activeVehicleId,
          );
          if (!postOk) {
            statusMessage =
                'NFC tap was not accepted by the server — update not started.';
            _log('POST /nfc/scan denied or no route matched');
            notifyListeners();
            return;
          }
          _log('POST /nfc/scan OK — starting download');
        } catch (e) {
          statusMessage = 'NFC POST failed: $e';
          _log('POST /nfc/scan error: $e');
          notifyListeners();
          return;
        }
      }

      latestValidationResult = null;
      statusMessage = '';

      stage = AppStage.downloading;
      downloadProgress = 0;
      notifyListeners();

      try {
        final fileBytes = await _apiService.downloadFirmware(
          backendUrl: backendUrl,
          downloadUrl: package.downloadUrl,
          onProgress: (value) {
            downloadProgress = value.clamp(0, 1);
            notifyListeners();
          },
        );
        _log('Downloaded firmware');
        await _runValidationFlow(fileBytes, package);
      } catch (e) {
        latestValidationResult = const ValidationResult(
          hashValid: false,
          signatureValid: false,
          pqSignatureValid: false,
          versionValid: false,
          overallValid: false,
          rejectionReason: 'Download failed',
        );
        statusMessage = 'Download/install failed: $e';
        _log('Download failed');
        stage = AppStage.threatDetected;
        notifyListeners();
        unawaited(UiFeedback.updateBlocked());
      }
    } finally {
      _otaInstallInFlight = false;
    }
  }

  Future<void> _runValidationFlow(
    Uint8List fileBytes,
    FirmwarePackage package,
  ) async {
    stage = AppStage.validating;
    hashCheck = CheckStatus.pending;
    signatureCheck = CheckStatus.pending;
    pqCheck = CheckStatus.pending;
    versionCheck = CheckStatus.pending;
    expectedHash = package.fileHashSha256.toLowerCase();
    computedHash = '';
    hashValid = null;
    notifyListeners();

    await Future<void>.delayed(const Duration(milliseconds: 500));
    hashCheck = CheckStatus.running;
    notifyListeners();
    await Future<void>.delayed(const Duration(milliseconds: 500));

    final digestHex = computeSha256Hex(fileBytes).toLowerCase();
    computedHash = digestHex;
    computedSha256Fingerprint = digestHex.length >= 64
        ? '${digestHex.substring(0, 20)}...${digestHex.substring(56)}'
        : digestHex;
    final matches = digestHex == package.fileHashSha256.toLowerCase();
    hashValid = matches;
    notifyListeners();

    if (!matches) {
      hashCheck = CheckStatus.failed;
      signatureCheck = CheckStatus.pending;
      pqCheck = CheckStatus.pending;
      versionCheck = CheckStatus.pending;
      latestValidationResult = const ValidationResult(
        hashValid: false,
        signatureValid: false,
        pqSignatureValid: false,
        versionValid: false,
        overallValid: false,
        rejectionReason: 'HASH MISMATCH - FIRMWARE TAMPERED',
      );
      _log('Hash mismatch detected');
      notifyListeners();
      unawaited(UiFeedback.validationStepResult(passed: false));
      await Future<void>.delayed(const Duration(milliseconds: 1800));
      await _finalizeValidation(package, latestValidationResult!);
      return;
    }

    hashCheck = CheckStatus.passed;
    _log('Hash verification passed');
    notifyListeners();
    unawaited(UiFeedback.validationStepResult(passed: true));
    signatureCheck = CheckStatus.running;
    notifyListeners();
    await Future<void>.delayed(const Duration(milliseconds: 500));

    final signatureValid = await verifySignature(
      fileBytes: fileBytes,
      signatureBase64: package.signatureEd25519,
      publicKeyHex: kPublicKeyHex,
    );

    if (!signatureValid) {
      signatureCheck = CheckStatus.failed;
      pqCheck = CheckStatus.pending;
      versionCheck = CheckStatus.pending;
      latestValidationResult = const ValidationResult(
        hashValid: true,
        signatureValid: false,
        pqSignatureValid: false,
        versionValid: false,
        overallValid: false,
        rejectionReason: 'Invalid signature - untrusted source',
      );
      _log('Signature invalid');
      notifyListeners();
      unawaited(UiFeedback.validationStepResult(passed: false));
      await _finalizeValidation(package, latestValidationResult!);
      return;
    }

    signatureCheck = CheckStatus.passed;
    _log('Signature verification passed');
    notifyListeners();
    unawaited(UiFeedback.validationStepResult(passed: true));
    pqCheck = CheckStatus.running;
    notifyListeners();
    await Future<void>.delayed(const Duration(milliseconds: 500));

    var pqOk = true;
    if (package.hasPqMetadata) {
      pqOk = await _apiService.verifyPqSignature(
        backendUrl: backendUrl,
        packageId: package.packageId,
        pqPublicKey: package.pqPublicKey!.trim(),
        pqSignature: package.pqSignature!.trim(),
      );
    } else {
      _log('PQ metadata absent — skipping PQ server verification');
    }

    if (!pqOk) {
      pqCheck = CheckStatus.failed;
      versionCheck = CheckStatus.pending;
      latestValidationResult = const ValidationResult(
        hashValid: true,
        signatureValid: true,
        pqSignatureValid: false,
        versionValid: false,
        overallValid: false,
        rejectionReason:
            'Invalid post-quantum signature - potential forgery detected',
      );
      _log('Post-quantum signature invalid');
      notifyListeners();
      unawaited(UiFeedback.validationStepResult(passed: false));
      await Future<void>.delayed(const Duration(milliseconds: 1200));
      await _finalizeValidation(package, latestValidationResult!);
      return;
    }

    pqCheck = CheckStatus.passed;
    _log('Post-quantum signature verification passed');
    notifyListeners();
    unawaited(UiFeedback.validationStepResult(passed: true));
    versionCheck = CheckStatus.running;
    notifyListeners();
    await Future<void>.delayed(const Duration(milliseconds: 500));

    final versionValid = isNewerVersion(package.version, currentVersion);
    if (!versionValid) {
      versionCheck = CheckStatus.failed;
      latestValidationResult = ValidationResult(
        hashValid: true,
        signatureValid: true,
        pqSignatureValid: true,
        versionValid: false,
        overallValid: false,
        rejectionReason:
            'Downgrade attempt - ${package.version} is not newer than $currentVersion',
      );
      _log('Version rollback blocked');
      notifyListeners();
      unawaited(UiFeedback.validationStepResult(passed: false));
      await _finalizeValidation(package, latestValidationResult!);
      return;
    }

    versionCheck = CheckStatus.passed;
    _log('Version validation passed');
    notifyListeners();
    unawaited(UiFeedback.validationStepResult(passed: true));
    latestValidationResult = const ValidationResult(
      hashValid: true,
      signatureValid: true,
      pqSignatureValid: true,
      versionValid: true,
      overallValid: true,
    );
    await _finalizeValidation(package, latestValidationResult!);
  }

  Future<void> _finalizeValidation(
    FirmwarePackage package,
    ValidationResult result,
  ) async {
    notifyListeners();
    await Future<void>.delayed(const Duration(milliseconds: 500));

    try {
      await _apiService.reportValidation(
        backendUrl: backendUrl,
        deviceId: deviceId,
        packageId: package.packageId,
        packageVersion: package.version,
        scenario: activeScenarioId ?? 'legitimate',
        validationResult: result,
        installed: result.overallValid,
      );
    } catch (e) {
      statusMessage = 'Result report failed: $e';
    }

    if (result.overallValid) {
      stage = AppStage.success;
      statusMessage = 'Update installed successfully.';
      _log('Update installed');
      unawaited(UiFeedback.updateSuccess());
    } else {
      stage = AppStage.threatDetected;
      statusMessage = 'Update rejected - vehicle protected.';
      _log('Update blocked');
      unawaited(UiFeedback.updateBlocked());
    }
    notifyListeners();
  }

  void completeSuccessAndReturnToDashboard() {
    final package = pendingPackage;
    if (package != null) {
      currentVersion = package.version;
    }
    _returnToDashboard();
  }

  void returnToDashboardWithoutInstall() {
    _returnToDashboard();
  }

  void setBackendUrl(String value) {
    backendUrl = value.trim();
    if (!updateInstallRequiresNfcTap) {
      unawaited(refreshTabletNfcLockFromApi());
    }
    notifyListeners();
  }

  void _returnToDashboard() {
    _clearTransientState();
    activeScenarioId = null;
    stage = AppStage.dashboard;
    notifyListeners();
  }

  void _clearTransientState() {
    pendingPackage = null;
    pendingApprovalScenarioName = null;
    latestValidationResult = null;
    downloadProgress = 0;
    hashCheck = CheckStatus.pending;
    signatureCheck = CheckStatus.pending;
    pqCheck = CheckStatus.pending;
    versionCheck = CheckStatus.pending;
    computedSha256Fingerprint = '';
    expectedHash = '';
    computedHash = '';
    hashValid = null;
  }

  int get trustScore {
    if (stage == AppStage.validating) {
      var score = 0;
      if (hashCheck == CheckStatus.passed) score += 25;
      if (signatureCheck == CheckStatus.passed) score += 25;
      if (pqCheck == CheckStatus.passed) score += 25;
      if (versionCheck == CheckStatus.passed) score += 25;
      return score;
    }

    final result = latestValidationResult;
    if (result == null) {
      if (stage == AppStage.threatDetected) return 0;
      return 100;
    }

    var score = 0;
    if (result.hashValid) score += 25;
    if (result.signatureValid) score += 25;
    if (result.pqSignatureValid) score += 25;
    if (result.versionValid) score += 25;
    return score;
  }

  String get securityStatus {
    if (stage == AppStage.downloading || stage == AppStage.validating) {
      return 'VERIFYING';
    }
    if (stage == AppStage.threatDetected) return 'CORRUPTED';
    return 'SECURE';
  }

  void _log(String message) {
    timelineLogs.add(message);
    if (timelineLogs.length > 20) {
      timelineLogs.removeAt(0);
    }
  }
}

class OtaWsBootstrap extends StatefulWidget {
  const OtaWsBootstrap({super.key});

  @override
  State<OtaWsBootstrap> createState() => _OtaWsBootstrapState();
}

class _OtaWsBootstrapState extends State<OtaWsBootstrap> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      registerNfcVehicleHandler((vehicleId) {
        if (!mounted) return;
        final controller = context.read<OtaAppController>();
        controller.setActiveVehicleFromNfc(vehicleId);
        if (controller.pendingPackage != null &&
            controller.stage == AppStage.updateAvailable) {
          unawaited(controller.installPendingPackage(nfcAuthorized: true));
          return;
        }
        unawaited(
          Navigator.of(context, rootNavigator: true).push<void>(
            MaterialPageRoute<void>(
              builder: (_) => const _NfcCarFullscreenPage(),
            ),
          ),
        );
      });
      final controller = context.read<OtaAppController>();
      otaService.onConnectionChanged = controller.setWsConnectionState;
      otaService.onUpdateReceived = controller.onPushUpdate;
      otaService.onCarDoorChanged = controller.setCarDoor;
      otaService.onSecurityAlert = controller.onSecurityAlert;
      otaService.onVehicleTelemetry = controller.onVehicleTelemetry;
      otaService.onCommandResult = controller.onCommandResult;
      otaService.onVehicleLocation = controller.onVehicleLocation;
      otaService.onUpdatePendingApproval = controller.onUpdatePendingApproval;
      otaService.onNfcScan = controller.onNfcScanMessage;
      otaService.onConnectFailure = controller.setWsSocketError;
      otaService.connect();
    });
  }

  @override
  void dispose() {
    registerNfcVehicleHandler(null);
    otaService.onCarDoorChanged = (_) {};
    otaService.onSecurityAlert = ({String? reason, String? scenario}) {};
    otaService.onVehicleTelemetry = (_) {};
    otaService.onCommandResult = (_) {};
    otaService.onVehicleLocation = (_) {};
    otaService.onUpdatePendingApproval = (_) {};
    otaService.onNfcScan = (_) {};
    otaService.onConnectFailure = (_) {};
    otaService.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return const DashboardScreen();
  }
}

/// Full-screen live vehicle (opened automatically after an NFC scan; no in-app button).
class _NfcCarFullscreenPage extends StatelessWidget {
  const _NfcCarFullscreenPage();

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: true,
      child: Scaffold(
        backgroundColor: _kDashBg,
        body: SafeArea(
          child: Consumer<OtaAppController>(
            builder: (context, controller, _) {
              return Padding(
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
                child: _DashboardVehiclePane(controller: controller),
              );
            },
          ),
        ),
      ),
    );
  }
}

/// Full-screen takeover when OEM telemetry reports the vehicle locked (phone builds).
class _CarLockedFullscreen extends StatelessWidget {
  const _CarLockedFullscreen();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _kDashBg,
      body: const Center(
        child: Text(
          'Car is locked',
          style: TextStyle(
            color: Colors.white70,
            fontSize: 26,
            fontWeight: FontWeight.w500,
            letterSpacing: 0.4,
          ),
        ),
      ),
    );
  }
}

/// Tablet: lock overlay from `GET /nfc/status` until `nfc_scan` / telemetry unlock.
class _TabletVehicleLockedOverlay extends StatelessWidget {
  const _TabletVehicleLockedOverlay();

  @override
  Widget build(BuildContext context) {
    return Positioned.fill(
      child: Material(
        color: Colors.black.withValues(alpha: 0.94),
        child: const Center(
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: 28),
            child: Text(
              '🔒 VEHICLE LOCKED — SCAN KEYCARD ON MOBILE APP TO UNLOCK',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: Colors.white,
                fontSize: 22,
                fontWeight: FontWeight.w700,
                height: 1.35,
                letterSpacing: 0.2,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class DashboardScreen extends StatelessWidget {
  const DashboardScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Consumer<OtaAppController>(
      builder: (context, controller, _) {
        final Widget body = switch (controller.stage) {
          AppStage.dashboard =>
            controller.updateInstallRequiresNfcTap &&
                    vehicleLockedFromTelemetry(controller.vehicleTelemetry) ==
                        true
                ? const _CarLockedFullscreen()
                : _DashboardView(controller: controller),
          AppStage.awaitingNfcApproval =>
            _AwaitingNfcApprovalView(controller: controller),
          AppStage.updateAvailable =>
            _UpdateAvailableView(controller: controller),
          AppStage.downloading => _DownloadingView(controller: controller),
          AppStage.validating => _ValidatingView(controller: controller),
          AppStage.success => _SuccessView(controller: controller),
          AppStage.threatDetected => _ThreatView(controller: controller),
        };

        if (!controller.updateInstallRequiresNfcTap &&
            controller.showTabletCarLockOverlay) {
          return Stack(
            fit: StackFit.expand,
            children: [
              body,
              const _TabletVehicleLockedOverlay(),
            ],
          );
        }
        return body;
      },
    );
  }
}

class _DashboardView extends StatelessWidget {
  const _DashboardView({required this.controller});

  final OtaAppController controller;

  @override
  Widget build(BuildContext context) {
    final bottomPad = MediaQuery.paddingOf(context).bottom;
    final topPad = MediaQuery.paddingOf(context).top;
    const topBarReserve = 58.0;

    final dashboardColumn = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _InfotainmentTopBar(controller: controller),
        const SizedBox(height: 12),
        Expanded(
          child: LayoutBuilder(
            builder: (context, c) {
              if (c.maxWidth < 580) {
                return SingleChildScrollView(
                  child: ConstrainedBox(
                    constraints: BoxConstraints(minHeight: c.maxHeight),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        SizedBox(
                          height: 300,
                          child: _DashboardVehiclePane(
                            controller: controller,
                          ),
                        ),
                        const SizedBox(height: 12),
                        SizedBox(
                          height: 240,
                          child: _DashboardMapPane(
                            controller: controller,
                          ),
                        ),
                        const SizedBox(height: 8),
                        _DashOtaStrip(controller: controller),
                        if (controller.updateInstallRequiresNfcTap) ...[
                          _DashCheckForUpdatesRow(
                            controller: controller,
                          ),
                        ],
                        const SizedBox(height: 10),
                        const SizedBox(
                          height: 120,
                          child: _SpotifyNowPlayingCard(),
                        ),
                        const SizedBox(height: 10),
                        const DashboardWeatherCard(),
                      ],
                    ),
                  ),
                );
              }
              return Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(
                    flex: 42,
                    child: _DashboardVehiclePane(
                      controller: controller,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    flex: 58,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(
                          flex: 105,
                          child: _DashboardMapPane(
                            controller: controller,
                          ),
                        ),
                        const SizedBox(height: 8),
                        _DashOtaStrip(controller: controller),
                        if (controller.updateInstallRequiresNfcTap) ...[
                          _DashCheckForUpdatesRow(
                            controller: controller,
                          ),
                        ],
                        const SizedBox(height: 10),
                        Expanded(
                          flex: 55,
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              const Expanded(
                                child: _SpotifyNowPlayingCard(),
                              ),
                              const SizedBox(width: 10),
                              const SizedBox(
                                width: 216,
                                child: DashboardWeatherCard(),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              );
            },
          ),
        ),
        if (controller.statusMessage.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(
              controller.statusMessage,
              style: const TextStyle(
                fontSize: 12,
                color: Colors.white60,
              ),
            ),
          ),
        const SizedBox(height: 6),
        _DashBottomNavBar(
          onApps: () => _openAppsTray(context),
          onSettings: () => _showBackendSettings(context, controller),
        ),
        SizedBox(height: 6 + bottomPad),
      ],
    );

    return Scaffold(
      backgroundColor: _kDashBg,
      body: Stack(
        fit: StackFit.expand,
        children: [
          Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    _kDashBg,
                    const Color(0xFF0E1015),
                    const Color(0xFF10141C),
                  ],
                ),
              ),
            ),
          ),
          SafeArea(
            bottom: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 2, 12, 0),
              child: dashboardColumn,
            ),
          ),
          Positioned(
            top: topPad + topBarReserve + 4,
            right: 14,
            width: 180,
            height: 220,
            child: DashboardSecurityAvatar(
              key: ValueKey<String>(controller.backendUrl),
              backendUrl: controller.backendUrl,
              securityAlertTick: controller.securityAlertTick,
              securityAlertReason: controller.lastSecurityAlertReason,
            ),
          ),
        ],
      ),
    );
  }
}

void _openAppsTray(BuildContext context) {
  void openApp(String title, Uri url) {
    Navigator.of(context).pop();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!context.mounted) return;
      unawaited(
        Navigator.of(context).push<void>(
          MaterialPageRoute<void>(
            builder: (_) => _EmbeddedWebViewPage(
              title: title,
              initialUrl: url,
            ),
          ),
        ),
      );
    });
  }

  showModalBottomSheet<void>(
    context: context,
    backgroundColor: Colors.transparent,
    builder: (ctx) {
      final bottom = MediaQuery.paddingOf(ctx).bottom;
      return Container(
        margin: const EdgeInsets.symmetric(horizontal: 8),
        padding: EdgeInsets.fromLTRB(16, 14, 16, 16 + bottom),
        decoration: BoxDecoration(
          color: _kDashCard,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(22)),
          border: Border.all(color: Colors.white.withValues(alpha: 0.1)),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.45),
              blurRadius: 24,
              offset: const Offset(0, -4),
            ),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: Colors.white24,
                  borderRadius: BorderRadius.circular(999),
                ),
              ),
            ),
            const SizedBox(height: 14),
            const Text(
              'Apps',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 12),
            SizedBox(
              height: 100,
              child: ListView(
                scrollDirection: Axis.horizontal,
                physics: const BouncingScrollPhysics(),
                children: [
                  _MediaShortcutTile(
                    logo: const _SpotifyMark(size: 40),
                    title: 'Spotify',
                    subtitle: 'Chill Drive Mix',
                    accent: const Color(0xFF1DB954),
                    onTap: () => openApp(
                      'Spotify',
                      Uri.parse('https://www.spotify.com'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  _MediaShortcutTile(
                    logo: const _YouTubeMark(size: 40),
                    title: 'YouTube',
                    subtitle: 'Recents',
                    accent: const Color(0xFFFF0000),
                    onTap: () => openApp(
                      'YouTube',
                      Uri.parse('https://www.youtube.com'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  _MediaShortcutTile(
                    logo: Icon(
                      Icons.phone_in_talk_rounded,
                      size: 36,
                      color: Colors.greenAccent,
                    ),
                    title: 'Phone',
                    subtitle: 'Recent · Home',
                    accent: Colors.greenAccent,
                    onTap: () => openApp(
                      'Phone',
                      Uri.parse('https://voice.google.com'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  _MediaShortcutTile(
                    logo: Icon(
                      Icons.map_rounded,
                      size: 36,
                      color: Colors.lightBlueAccent,
                    ),
                    title: 'Maps',
                    subtitle: 'Navigate',
                    accent: Colors.lightBlueAccent,
                    onTap: () => openApp(
                      'Maps',
                      Uri.parse('https://www.google.com/maps'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  _MediaShortcutTile(
                    logo: Icon(
                      Icons.radio_rounded,
                      size: 36,
                      color: Colors.orangeAccent,
                    ),
                    title: 'FM / AM',
                    subtitle: 'Station 94.3',
                    accent: Colors.orangeAccent,
                    onTap: () => openApp(
                      'FM / AM',
                      Uri.parse('https://tunein.com'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  _MediaShortcutTile(
                    logo: Icon(
                      Icons.podcasts_rounded,
                      size: 36,
                      color: Colors.purpleAccent,
                    ),
                    title: 'Podcasts',
                    subtitle: 'Security Brief',
                    accent: Colors.purpleAccent,
                    onTap: () => openApp(
                      'Podcasts',
                      Uri.parse('https://podcasts.google.com'),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    },
  );
}

class _EmbeddedWebViewPage extends StatefulWidget {
  const _EmbeddedWebViewPage({
    required this.title,
    required this.initialUrl,
  });

  final String title;
  final Uri initialUrl;

  @override
  State<_EmbeddedWebViewPage> createState() => _EmbeddedWebViewPageState();
}

class _EmbeddedWebViewPageState extends State<_EmbeddedWebViewPage> {
  late final WebViewController _controller;
  var _loading = true;

  @override
  void initState() {
    super.initState();
    _controller = WebViewController();
    if (kIsWeb) {
      // webview_flutter_web only implements loadRequest (no JS mode / nav delegate).
      unawaited(_loadWebEmbedded());
    } else {
      _controller
        ..setJavaScriptMode(JavaScriptMode.unrestricted)
        ..setNavigationDelegate(
          NavigationDelegate(
            onPageStarted: (_) {
              if (mounted) setState(() => _loading = true);
            },
            onPageFinished: (_) {
              if (mounted) setState(() => _loading = false);
            },
          ),
        );
      unawaited(_controller.loadRequest(widget.initialUrl));
    }
  }

  Future<void> _loadWebEmbedded() async {
    try {
      await _controller.loadRequest(widget.initialUrl);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _kDashBg,
      appBar: AppBar(
        title: Text(widget.title),
        backgroundColor: _kDashCard,
        foregroundColor: Colors.white,
      ),
      body: Stack(
        children: [
          Positioned.fill(
            child: WebViewWidget(controller: _controller),
          ),
          if (_loading)
            const Center(
              child: CircularProgressIndicator(),
            ),
        ],
      ),
    );
  }
}

class _InfotainmentTopBar extends StatefulWidget {
  const _InfotainmentTopBar({required this.controller});

  final OtaAppController controller;

  @override
  State<_InfotainmentTopBar> createState() => _InfotainmentTopBarState();
}

class _InfotainmentTopBarState extends State<_InfotainmentTopBar> {
  static const _weekdaysLong = <String>[
    'Monday',
    'Tuesday',
    'Wednesday',
    'Thursday',
    'Friday',
    'Saturday',
    'Sunday',
  ];
  static const _months = <String>[
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];

  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final hm =
        '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}';
    final dateLine =
        '${_weekdaysLong[now.weekday - 1]} | ${_months[now.month - 1]} ${now.day}, ${now.year}';
    final deviceLabel = widget.controller.deviceId.length > 18
        ? '${widget.controller.deviceId.substring(0, 16)}…'
        : widget.controller.deviceId;

    return LayoutBuilder(
      builder: (context, constraints) {
        return FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.topLeft,
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: constraints.maxWidth),
            child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Flexible(
          flex: 2,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  hm,
                  style: const TextStyle(
                    fontSize: 36,
                    fontWeight: FontWeight.w200,
                    letterSpacing: -0.5,
                    height: 1.05,
                  ),
                ),
              ),
              Text(
                dateLine,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12,
                  color: Colors.white.withValues(alpha: 0.45),
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
        Expanded(
          flex: 3,
          child: Align(
            alignment: Alignment.centerRight,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerRight,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
              Icon(
                Icons.bluetooth_rounded,
                size: 20,
                color: Colors.white.withValues(alpha: 0.55),
              ),
              const SizedBox(width: 10),
              Icon(
                Icons.location_on_rounded,
                size: 20,
                color: _kDashBlue.withValues(alpha: 0.9),
              ),
              const SizedBox(width: 10),
              SizedBox(
                width: 34,
                height: 22,
                child: CustomPaint(
                  painter: _CellSignalPainter(activeBars: 4),
                ),
              ),
              const SizedBox(width: 10),
              const Icon(
                Icons.battery_full_rounded,
                size: 22,
                color: Color(0xFF4ADE80),
              ),
              const SizedBox(width: 4),
              const Text(
                '82%',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(width: 12),
              CircleAvatar(
                radius: 18,
                backgroundColor: _kDashBlue.withValues(alpha: 0.35),
                child: Text(
                  deviceLabel.isNotEmpty
                      ? deviceLabel[0].toUpperCase()
                      : '?',
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    color: Colors.white,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 120),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text(
                      'Connected',
                      style: TextStyle(
                        fontSize: 11,
                        color: Colors.white54,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    Text(
                      deviceLabel,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
                ],
              ),
            ),
          ),
        ),
      ],
            ),
          ),
        );
      },
    );
  }
}

class _DashOtaStrip extends StatelessWidget {
  const _DashOtaStrip({required this.controller});

  final OtaAppController controller;

  String get _wsLabel {
    switch (controller.wsConnectionState) {
      case WsConnectionState.connecting:
        return 'Connecting…';
      case WsConnectionState.connected:
        return 'OTA channel live';
      case WsConnectionState.disconnected:
        return 'Offline';
    }
  }

  Color get _wsColor {
    switch (controller.wsConnectionState) {
      case WsConnectionState.connecting:
        return Colors.orangeAccent;
      case WsConnectionState.connected:
        return const Color(0xFF4ADE80);
      case WsConnectionState.disconnected:
        return Colors.white54;
    }
  }

  @override
  Widget build(BuildContext context) {
    final host = controller.backendUrl
        .replaceFirst(RegExp(r'^https?://'), '')
        .split('/')
        .first;
    final shortHost =
        host.length > 28 ? '${host.substring(0, 26)}…' : host;
    final pending = controller.availableVersion;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: _kDashCard.withValues(alpha: 0.85),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
      ),
      child: Row(
        children: [
          Icon(Icons.shield_outlined, size: 18, color: _kDashBlue),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  _wsLabel,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: _wsColor,
                  ),
                ),
                Text(
                  shortHost,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11,
                    color: Colors.white.withValues(alpha: 0.45),
                  ),
                ),
                if (controller.wsConnectionState ==
                        WsConnectionState.disconnected &&
                    controller.wsSocketError != null &&
                    controller.wsSocketError!.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    controller.wsSocketError!.length > 140
                        ? '${controller.wsSocketError!.substring(0, 137)}…'
                        : controller.wsSocketError!,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 10,
                      height: 1.25,
                      color: Color(0xFFF87171),
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (pending != null)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: _kDashBlue.withValues(alpha: 0.2),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: _kDashBlue.withValues(alpha: 0.45)),
              ),
              child: Text(
                'v$pending',
                style: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                  color: Colors.white,
                ),
              ),
            )
          else
            Text(
              'v${controller.currentVersion}',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: Colors.white.withValues(alpha: 0.5),
              ),
            ),
        ],
      ),
    );
  }
}

class _DashCheckForUpdatesRow extends StatelessWidget {
  const _DashCheckForUpdatesRow({required this.controller});

  final OtaAppController controller;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Align(
        alignment: Alignment.centerLeft,
        child: FilledButton.tonalIcon(
          style: FilledButton.styleFrom(
            foregroundColor: Colors.white,
            backgroundColor: _kDashBlue.withValues(alpha: 0.22),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          ),
          onPressed: controller.manualUpdateCheckInProgress
              ? null
              : () {
                  unawaited(controller.manualCheckForUpdates(context));
                },
          icon: controller.manualUpdateCheckInProgress
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.system_update_alt, size: 20),
          label: Text(
            controller.manualUpdateCheckInProgress
                ? 'Checking…'
                : 'Check for updates',
            style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
          ),
        ),
      ),
    );
  }
}

class _SpotifyNowPlayingCard extends StatelessWidget {
  const _SpotifyNowPlayingCard();

  @override
  Widget build(BuildContext context) {
    return _GlassCard(
      borderRadius: 20,
      padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: Container(
              width: 64,
              height: 64,
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [Color(0xFF2A3038), Color(0xFF1A1D24)],
                ),
              ),
              child: const Icon(
                Icons.music_note_rounded,
                color: Colors.white24,
                size: 32,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        "Don't Need You",
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: _kDashSpotify,
                        ),
                      ),
                    ),
                    const _SpotifyMark(size: 22),
                  ],
                ),
                Text(
                  'Virtual Riot',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    color: Colors.white.withValues(alpha: 0.65),
                  ),
                ),
                const SizedBox(height: 6),
                ClipRRect(
                  borderRadius: BorderRadius.circular(3),
                  child: const LinearProgressIndicator(
                    value: 0.42,
                    minHeight: 4,
                    backgroundColor: Color(0xFF2A3038),
                    color: _kDashSpotify,
                  ),
                ),
                const SizedBox(height: 6),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Icon(
                      Icons.shuffle_rounded,
                      size: 18,
                      color: Colors.white.withValues(alpha: 0.4),
                    ),
                    Icon(
                      Icons.skip_previous_rounded,
                      size: 22,
                      color: Colors.white70,
                    ),
                    Container(
                      width: 40,
                      height: 40,
                      decoration: const BoxDecoration(
                        color: _kDashSpotify,
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.pause_rounded,
                        color: Colors.black87,
                        size: 24,
                      ),
                    ),
                    Icon(
                      Icons.skip_next_rounded,
                      size: 22,
                      color: Colors.white70,
                    ),
                    Icon(
                      Icons.repeat_rounded,
                      size: 18,
                      color: Colors.white.withValues(alpha: 0.4),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _DashBottomNavBar extends StatelessWidget {
  const _DashBottomNavBar({
    required this.onApps,
    required this.onSettings,
  });

  final VoidCallback onApps;
  final VoidCallback onSettings;

  void _toast(BuildContext context, String label) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('$label — demo'),
        behavior: SnackBarBehavior.floating,
        margin: const EdgeInsets.all(16),
        duration: const Duration(seconds: 1),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          _DashNavOrb(
            icon: Icons.home_rounded,
            selected: true,
            onTap: () => _toast(context, 'Home'),
          ),
          const SizedBox(width: 20),
          _DashNavOrb(
            icon: Icons.location_on_rounded,
            selected: false,
            onTap: () => _toast(context, 'Maps'),
          ),
          const SizedBox(width: 20),
          _DashNavOrb(
            icon: Icons.directions_car_filled_rounded,
            selected: false,
            onTap: onSettings,
          ),
          const SizedBox(width: 20),
          _DashNavOrb(
            icon: Icons.apps_rounded,
            selected: false,
            onTap: onApps,
          ),
        ],
      ),
    );
  }
}

class _DashNavOrb extends StatelessWidget {
  const _DashNavOrb({
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        customBorder: const CircleBorder(),
        child: Ink(
          width: 52,
          height: 52,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: selected ? _kDashBlue : const Color(0xFF2A3038),
            border: Border.all(
              color: selected
                  ? _kDashBlue
                  : Colors.white.withValues(alpha: 0.1),
            ),
            boxShadow: selected
                ? [
                    BoxShadow(
                      color: _kDashBlue.withValues(alpha: 0.35),
                      blurRadius: 12,
                      offset: const Offset(0, 4),
                    ),
                  ]
                : null,
          ),
          child: Icon(
            icon,
            color: selected ? Colors.white : Colors.white70,
            size: 24,
          ),
        ),
      ),
    );
  }
}

/// Compact HUD chip on the vehicle hero (lock / climate from merged telemetry).
class _VehicleStateBadge extends StatelessWidget {
  const _VehicleStateBadge({
    required this.icon,
    required this.label,
    required this.tint,
  });

  final IconData icon;
  final String label;
  final Color tint;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.78),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: tint.withValues(alpha: 0.85), width: 1.2),
        boxShadow: [
          BoxShadow(
            color: tint.withValues(alpha: 0.28),
            blurRadius: 10,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 17, color: tint),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                color: Colors.white.withValues(alpha: 0.95),
                fontSize: 12,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.15,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DashboardVehiclePane extends StatelessWidget {
  const _DashboardVehiclePane({required this.controller});

  final OtaAppController controller;

  @override
  Widget build(BuildContext context) {
    final doorOpen = controller.carDoor != 'normal';
    final carImageUrl =
        carDoorStaticImageUrl(controller.backendUrl, controller.carDoor);
    final t = controller.vehicleTelemetry;
    final locked = vehicleLockedFromTelemetry(t);
    final acOn = vehicleClimateOnFromTelemetry(t);
    final acTemp = vehicleClimateTargetCFromTelemetry(t);
    final acClimateLabel = acOn == null
        ? ''
        : (acOn
            ? (acTemp != null ? 'Climate ${acTemp.round()}°C' : 'Climate on')
            : 'Climate off');

    return _GlassCard(
      borderRadius: 26,
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final compact = constraints.maxHeight < 320;
          final liveLine = vehiclePaneLiveLine(controller);
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Text(
                    'Mobility ECU',
                    style: TextStyle(
                      fontSize: compact ? 16 : 18,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.2,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Icon(
                    Icons.info_outline_rounded,
                    size: 18,
                    color: Colors.white.withValues(alpha: 0.45),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Expanded(
                child: Container(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(18),
                    border: doorOpen
                        ? Border.all(color: Colors.deepOrange, width: 3)
                        : null,
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(18),
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        Image.network(
                          carImageUrl,
                          headers: kNgrokJsonHeaders,
                          fit: BoxFit.cover,
                          errorBuilder: (context, error, stackTrace) => Container(
                            color: const Color(0xFF252A34),
                            child: Icon(
                              Icons.directions_car_filled_rounded,
                              size: compact ? 64 : 88,
                              color: Colors.white38,
                            ),
                          ),
                        ),
                        DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: [
                                Colors.transparent,
                                Colors.black.withValues(alpha: 0.55),
                              ],
                            ),
                          ),
                        ),
                        if (acOn == true)
                          Positioned.fill(
                            child: IgnorePointer(
                              child: DecoratedBox(
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(18),
                                  gradient: LinearGradient(
                                    begin: Alignment.topCenter,
                                    end: Alignment.bottomCenter,
                                    colors: [
                                      Colors.cyanAccent.withValues(alpha: 0.0),
                                      const Color(0xFF38BDF8)
                                          .withValues(alpha: 0.24),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                        if (locked != null || acOn != null)
                          Positioned(
                            top: 8,
                            right: 8,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                if (locked != null) ...[
                                  _VehicleStateBadge(
                                    icon: locked
                                        ? Icons.lock_rounded
                                        : Icons.lock_open_rounded,
                                    label: locked ? 'Locked' : 'Unlocked',
                                    tint: locked
                                        ? const Color(0xFF4ADE80)
                                        : const Color(0xFFF87171),
                                  ),
                                  if (acOn != null) const SizedBox(height: 6),
                                ],
                                if (acOn != null)
                                  _VehicleStateBadge(
                                    icon: acOn
                                        ? Icons.ac_unit_rounded
                                        : Icons.thermostat_rounded,
                                    label: acClimateLabel,
                                    tint: acOn
                                        ? const Color(0xFF38BDF8)
                                        : Colors.white54,
                                  ),
                              ],
                            ),
                          ),
                        if (doorOpen)
                          Positioned(
                            top: 8,
                            left: 8,
                            right: 8,
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                color: Colors.black.withValues(alpha: 0.72),
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(
                                  color: Colors.deepOrange,
                                  width: 1.5,
                                ),
                              ),
                              child: const Padding(
                                padding: EdgeInsets.symmetric(
                                  vertical: 6,
                                  horizontal: 10,
                                ),
                                child: Text(
                                  'DOOR OPEN',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    color: Colors.deepOrange,
                                    fontWeight: FontWeight.w800,
                                    fontSize: 13,
                                    letterSpacing: 1.2,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        if (liveLine.isNotEmpty)
                          Positioned(
                            left: 8,
                            right: 8,
                            bottom: 26,
                            child: Text(
                              liveLine,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: compact ? 9 : 10,
                                color: Colors.white.withValues(alpha: 0.85),
                                height: 1.2,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ),
                        Positioned(
                          left: 10,
                          bottom: 8,
                          child: Text(
                            'Secure OTA · v${controller.currentVersion}',
                            style: TextStyle(
                              fontSize: compact ? 10 : 11,
                              color: Colors.white70,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 10),
              ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: const LinearProgressIndicator(
                  value: 0.82,
                  minHeight: 6,
                  backgroundColor: Color(0xFF2A3038),
                  color: _kDashSpotify,
                ),
              ),
              const SizedBox(height: 8),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Flexible(
                    child: Text(
                      '412 km range',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: compact ? 11 : 12,
                        color: Colors.white70,
                      ),
                    ),
                  ),
                  Flexible(
                    child: Text(
                      'HVB 82%',
                      textAlign: TextAlign.center,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: compact ? 11 : 12,
                        color: _kDashSpotify,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  Flexible(
                    child: Text(
                      'Motor 38°C',
                      textAlign: TextAlign.end,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: compact ? 11 : 12,
                        color: Colors.white70,
                      ),
                    ),
                  ),
                ],
              ),
              SizedBox(height: compact ? 10 : 14),
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        '0',
                        style: TextStyle(
                          fontSize: 44,
                          fontWeight: FontWeight.w200,
                          height: 0.95,
                          letterSpacing: -2,
                        ),
                      ),
                      Text(
                        'km/h',
                        style: TextStyle(
                          fontSize: 11,
                          letterSpacing: 2,
                          color: Colors.white.withValues(alpha: 0.45),
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                  const Spacer(),
                  Wrap(
                    spacing: 6,
                    children: [
                      _HondaStatusIcon(icon: Icons.local_parking_rounded),
                      _HondaStatusIcon(icon: Icons.car_crash_outlined),
                      _HondaStatusIcon(
                        icon: Icons.highlight_rounded,
                        active: true,
                      ),
                      _HondaStatusIcon(icon: Icons.airline_seat_recline_normal),
                      _HondaStatusIcon(icon: Icons.battery_charging_full_rounded),
                      _HondaStatusIcon(icon: Icons.thermostat_outlined),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  _GearKey(label: 'P', selected: false),
                  const SizedBox(width: 8),
                  _GearKey(label: 'R', selected: false),
                  const SizedBox(width: 8),
                  _GearKey(label: 'N', selected: false),
                  const SizedBox(width: 8),
                  _GearKey(label: 'D', selected: true),
                ],
              ),
            ],
          );
        },
      ),
    );
  }
}

class _HondaStatusIcon extends StatelessWidget {
  const _HondaStatusIcon({required this.icon, this.active = false});

  final IconData icon;
  final bool active;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: active
            ? _kDashBlue.withValues(alpha: 0.35)
            : Colors.white.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: active ? _kDashBlue : Colors.white.withValues(alpha: 0.1),
        ),
      ),
      child: Icon(
        icon,
        size: 18,
        color: active ? Colors.white : Colors.white54,
      ),
    );
  }
}

class _GearKey extends StatelessWidget {
  const _GearKey({required this.label, required this.selected});

  final String label;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        height: 40,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: selected ? _kDashBlue : const Color(0xFF2A3038),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: selected
                ? _kDashBlue
                : Colors.white.withValues(alpha: 0.08),
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontWeight: FontWeight.w800,
            fontSize: 15,
            color: selected ? Colors.white : Colors.white54,
          ),
        ),
      ),
    );
  }
}

class _DashboardMapPane extends StatefulWidget {
  const _DashboardMapPane({required this.controller});

  final OtaAppController controller;

  @override
  State<_DashboardMapPane> createState() => _DashboardMapPaneState();
}

class _DashboardMapPaneState extends State<_DashboardMapPane>
    with SingleTickerProviderStateMixin {
  static const LatLng _kCenter = LatLng(kWeatherLat, kWeatherLon);
  static final List<LatLng> _kIdleRoute = <LatLng>[
    const LatLng(kWeatherLat, kWeatherLon),
    const LatLng(12.978, 77.602),
    const LatLng(12.986, 77.596),
    const LatLng(12.989, 77.584),
    const LatLng(12.982, 77.576),
    const LatLng(12.972, 77.572),
    const LatLng(12.964, 77.580),
    const LatLng(12.968, 77.592),
  ];
  static const LatLng _kSnapDestination = LatLng(12.988, 77.598);

  final MapController _mapController = MapController();
  late final AnimationController _parallax;
  Timer? _idleTimer;
  int _routeIndex = 0;
  int _lastMapPulse = 0;

  @override
  void initState() {
    super.initState();
    _parallax = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 10),
    )..repeat(reverse: true);
    widget.controller.addListener(_onControllerTick);
    _lastMapPulse = widget.controller.mapPulseEpoch;
    _startIdlePan();
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onControllerTick);
    _idleTimer?.cancel();
    _parallax.dispose();
    super.dispose();
  }

  void _onControllerTick() {
    final pulse = widget.controller.mapPulseEpoch;
    if (pulse != _lastMapPulse) {
      _lastMapPulse = pulse;
      _snapToDestination();
    }
    if (widget.controller.stage != AppStage.dashboard) {
      _idleTimer?.cancel();
      _idleTimer = null;
    } else if (_idleTimer == null || !_idleTimer!.isActive) {
      _startIdlePan();
    }
  }

  void _startIdlePan() {
    _idleTimer?.cancel();
    _idleTimer = Timer.periodic(const Duration(milliseconds: 2800), (_) {
      if (!mounted || widget.controller.stage != AppStage.dashboard) return;
      final p = _kIdleRoute[_routeIndex % _kIdleRoute.length];
      _routeIndex++;
      _mapController.move(p, 12.4);
    });
  }

  void _snapToDestination() {
    if (!mounted) return;
    _mapController.move(_kSnapDestination, 13.2);
  }

  void _nudgeZoom(double delta) {
    final cam = _mapController.camera;
    final z = (cam.zoom + delta).clamp(4.0, 18.0);
    _mapController.move(cam.center, z);
  }

  @override
  Widget build(BuildContext context) {
    return _GlassCard(
      padding: EdgeInsets.zero,
      borderRadius: 22,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(22),
        child: AnimatedBuilder(
          animation: _parallax,
          builder: (context, child) {
            final t = _parallax.value * math.pi * 2;
            final ox = math.sin(t) * 3.2;
            final oy = math.cos(t) * 2.4;
            return Transform.translate(
              offset: Offset(ox, oy),
              child: child,
            );
          },
          child: Stack(
            fit: StackFit.expand,
            children: [
              ColorFiltered(
                colorFilter: const ColorFilter.matrix(<double>[
                  0.35, 0.45, 0.45, 0, 12,
                  0.35, 0.45, 0.45, 0, 12,
                  0.35, 0.45, 0.45, 0, 12,
                  0, 0, 0, 1, 0,
                ]),
                child: FlutterMap(
                  mapController: _mapController,
                  options: const MapOptions(
                    initialCenter: _kCenter,
                    initialZoom: 12.5,
                  ),
                  children: [
                    TileLayer(
                      urlTemplate:
                          'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                      userAgentPackageName: 'com.example.mobility',
                      tileProvider: NetworkTileProvider(
                        headers: {
                          'User-Agent': kMapTileUserAgent,
                        },
                      ),
                    ),
                    const MarkerLayer(
                      markers: [
                        Marker(
                          point: _kCenter,
                          width: 40,
                          height: 40,
                          child: Icon(
                            Icons.location_on_rounded,
                            color: _kDashBlue,
                            size: 32,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              Positioned(
                left: 10,
                top: 10,
                child: _MapOverlayIconButton(
                  icon: Icons.mic_rounded,
                  onPressed: () {},
                ),
              ),
              Positioned(
                right: 10,
                top: 10,
                child: _MapOverlayIconButton(
                  icon: Icons.navigation_rounded,
                  onPressed: () {},
                ),
              ),
              Positioned(
                right: 8,
                top: 0,
                bottom: 0,
                child: Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _MapOverlayIconButton(
                        icon: Icons.add_rounded,
                        onPressed: () => _nudgeZoom(0.6),
                      ),
                      const SizedBox(height: 6),
                      _MapOverlayIconButton(
                        icon: Icons.remove_rounded,
                        onPressed: () => _nudgeZoom(-0.6),
                      ),
                    ],
                  ),
                ),
              ),
              Positioned(
                left: 10,
                right: 10,
                bottom: 10,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Expanded(
                      flex: 5,
                      child: Container(
                        padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
                        decoration: BoxDecoration(
                          color: _kDashBlue.withValues(alpha: 0.92),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: const Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Row(
                              children: [
                                Icon(
                                  Icons.turn_right_rounded,
                                  color: Colors.white,
                                  size: 20,
                                ),
                                SizedBox(width: 6),
                                Text(
                                  '500 m',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.w800,
                                    fontSize: 13,
                                  ),
                                ),
                              ],
                            ),
                            SizedBox(height: 4),
                            Text(
                              'Keep right for the main route',
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 11,
                                height: 1.25,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      flex: 4,
                      child: Container(
                        padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.55),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: Colors.white.withValues(alpha: 0.12),
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              'Destination',
                              style: TextStyle(
                                fontSize: 10,
                                color: Colors.white.withValues(alpha: 0.5),
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            const SizedBox(height: 2),
                            const Text(
                              'Secure OTA lab',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontWeight: FontWeight.w700,
                                fontSize: 13,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              '5.1 km · 9 min',
                              style: TextStyle(
                                fontSize: 11,
                                color: Colors.white.withValues(alpha: 0.65),
                              ),
                            ),
                            const SizedBox(height: 6),
                            ClipRRect(
                              borderRadius: BorderRadius.circular(3),
                              child: const LinearProgressIndicator(
                                value: 0.72,
                                minHeight: 3,
                                backgroundColor: Color(0xFF2A3038),
                                color: _kDashBlue,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MapOverlayIconButton extends StatelessWidget {
  const _MapOverlayIconButton({
    required this.icon,
    required this.onPressed,
  });

  final IconData icon;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.black.withValues(alpha: 0.45),
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        onTap: onPressed,
        borderRadius: BorderRadius.circular(12),
        child: SizedBox(
          width: 40,
          height: 40,
          child: Icon(icon, color: Colors.white, size: 22),
        ),
      ),
    );
  }
}

class _CellSignalPainter extends CustomPainter {
  _CellSignalPainter({required this.activeBars});

  final int activeBars;

  @override
  void paint(Canvas canvas, Size size) {
    const bars = 4;
    final w = size.width / (bars * 2 - 1);
    final paintBase = Paint()
      ..color = Colors.white24
      ..strokeCap = StrokeCap.round
      ..strokeWidth = w * 0.85;
    final paintOn = Paint()
      ..color = Colors.lightGreenAccent
      ..strokeCap = StrokeCap.round
      ..strokeWidth = w * 0.85;
    for (var i = 0; i < bars; i++) {
      final h = size.height * (0.28 + i * 0.24);
      final x = w + i * 2 * w;
      final p = i < activeBars ? paintOn : paintBase;
      canvas.drawLine(Offset(x, size.height), Offset(x, size.height - h), p);
    }
  }

  @override
  bool shouldRepaint(covariant _CellSignalPainter oldDelegate) =>
      oldDelegate.activeBars != activeBars;
}

/// Spotify / YouTube–style marks (simplified shapes for demo UI).
class _SpotifyMark extends StatelessWidget {
  const _SpotifyMark({this.size = 40});

  final double size;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: Size.square(size),
      painter: const _SpotifyMarkPainter(),
    );
  }
}

class _SpotifyMarkPainter extends CustomPainter {
  const _SpotifyMarkPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final bg = RRect.fromRectAndRadius(
      Rect.fromLTWH(0, 0, size.width, size.height),
      Radius.circular(size.width * 0.22),
    );
    canvas.drawRRect(bg, Paint()..color = const Color(0xFF1DB954));
    final cx = size.width * 0.5;
    final cy = size.height * 0.52;
    final stroke = size.width * 0.085;
    final arcPaint = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round;
    for (var i = 0; i < 3; i++) {
      final radius = size.width * (0.36 - i * 0.095);
      canvas.drawArc(
        Rect.fromCircle(center: Offset(cx, cy + i * 1.5), radius: radius),
        math.pi * 0.18,
        math.pi * 0.64,
        false,
        arcPaint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _YouTubeMark extends StatelessWidget {
  const _YouTubeMark({this.size = 40});

  final double size;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: Size.square(size),
      painter: const _YouTubeMarkPainter(),
    );
  }
}

class _YouTubeMarkPainter extends CustomPainter {
  const _YouTubeMarkPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final outer = RRect.fromRectAndRadius(
      Rect.fromLTWH(0, size.height * 0.06, size.width, size.height * 0.88),
      Radius.circular(size.height * 0.2),
    );
    canvas.drawRRect(outer, Paint()..color = Colors.white);
    final inner = RRect.fromRectAndRadius(
      Rect.fromLTWH(
        size.width * 0.045,
        size.height * 0.12,
        size.width * 0.91,
        size.height * 0.76,
      ),
      Radius.circular(size.height * 0.14),
    );
    canvas.drawRRect(inner, Paint()..color = const Color(0xFFFF0000));
    final play = ui.Path()
      ..moveTo(size.width * 0.4, size.height * 0.3)
      ..lineTo(size.width * 0.72, size.height * 0.5)
      ..lineTo(size.width * 0.4, size.height * 0.7)
      ..close();
    canvas.drawPath(play, Paint()..color = Colors.white);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _MediaShortcutTile extends StatelessWidget {
  const _MediaShortcutTile({
    required this.logo,
    required this.title,
    required this.subtitle,
    required this.accent,
    required this.onTap,
  });

  final Widget logo;
  final String title;
  final String subtitle;
  final Color accent;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          width: 100,
          padding: const EdgeInsets.fromLTRB(8, 8, 8, 8),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: Colors.white.withValues(alpha: 0.16)),
            color: const Color(0xFF0E1C31).withValues(alpha: 0.78),
            boxShadow: [
              BoxShadow(
                color: accent.withValues(alpha: 0.12),
                blurRadius: 16,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(height: 36, child: Center(child: logo)),
              const SizedBox(height: 6),
              Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: 13,
                ),
              ),
              Text(
                subtitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 11,
                  color: Colors.white54,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AwaitingNfcApprovalView extends StatefulWidget {
  const _AwaitingNfcApprovalView({required this.controller});

  final OtaAppController controller;

  @override
  State<_AwaitingNfcApprovalView> createState() => _AwaitingNfcApprovalViewState();
}

class _AwaitingNfcApprovalViewState extends State<_AwaitingNfcApprovalView>
    with SingleTickerProviderStateMixin {
  late AnimationController _pulse;

  @override
  void initState() {
    super.initState();
    _pulse = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1600),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final controller = widget.controller;
    final package = controller.pendingPackage;
    if (package == null) {
      return _FallbackScaffold(
        title: 'Update Package Missing',
        subtitle: 'No package metadata found.',
        actionLabel: 'Back to Dashboard',
        onPressed: controller.returnToDashboardWithoutInstall,
      );
    }

    final scenario = controller.pendingApprovalScenarioName?.trim();
    return Scaffold(
      backgroundColor: _kDashBg,
      appBar: AppBar(title: const Text('Awaiting NFC approval')),
      body: Center(
        child: AnimatedBuilder(
          animation: _pulse,
          builder: (context, child) {
            final t = _pulse.value;
            final borderW = 2.0 + t * 3.0;
            final glow = Color.lerp(
              _kDashBlue.withValues(alpha: 0.35),
              _kDashBlue.withValues(alpha: 0.85),
              t,
            )!;
            return Container(
              margin: const EdgeInsets.all(24),
              padding: const EdgeInsets.all(28),
              decoration: BoxDecoration(
                color: _kDashCard,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: glow, width: borderW),
                boxShadow: [
                  BoxShadow(
                    color: glow.withValues(alpha: 0.25),
                    blurRadius: 18 + t * 12,
                    spreadRadius: t * 2,
                  ),
                ],
              ),
              child: child,
            );
          },
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: SingleChildScrollView(
        child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
                  Icon(
                    Icons.key_rounded,
                    size: 56,
                    color: _kDashBlue.withValues(alpha: 0.95),
                  ),
                  const SizedBox(height: 20),
            Text(
                    'Version ${package.version}',
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 26,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  if (scenario != null && scenario.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Text(
                      scenario,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 14,
                        color: Colors.white.withValues(alpha: 0.65),
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                  const SizedBox(height: 20),
                  Text(
                    package.changelog,
                    style: const TextStyle(
                      color: Colors.white70,
                      height: 1.4,
                    ),
                  ),
                  const SizedBox(height: 28),
                  const Text(
                    '🔑 SCAN KEYCARD ON MOBILE APP TO APPROVE',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w700,
                      height: 1.35,
                      letterSpacing: 0.15,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'When the server sends update_available, download starts automatically.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 12,
                      color: Colors.white.withValues(alpha: 0.45),
                    ),
                  ),
                  const SizedBox(height: 28),
                  OutlinedButton(
                    onPressed: controller.returnToDashboardWithoutInstall,
                    child: const Text('Cancel'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _UpdateAvailableView extends StatelessWidget {
  const _UpdateAvailableView({required this.controller});

  final OtaAppController controller;

  @override
  Widget build(BuildContext context) {
    final package = controller.pendingPackage;
    if (package == null) {
      return _FallbackScaffold(
        title: 'Update Package Missing',
        subtitle: 'No package metadata found.',
        actionLabel: 'Back to Dashboard',
        onPressed: controller.returnToDashboardWithoutInstall,
      );
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Update Available')),
      body: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Version ${package.version}',
              style: const TextStyle(fontSize: 28, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 12),
            Text('Release: ${package.releaseDate}', style: const TextStyle(color: Colors.white70)),
            const SizedBox(height: 12),
            Text('Size: ${_formatBytes(package.fileSizeBytes)}'),
            const SizedBox(height: 16),
            const Text(
              'Changelog',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
            ),
            const SizedBox(height: 8),
            Text(package.changelog),
            const Spacer(),
            if (controller.updateInstallRequiresNfcTap) ...[
              const Icon(Icons.nfc, size: 40, color: _kDashBlue),
              const SizedBox(height: 12),
              const Text(
                'Hold your vehicle NFC tag. The phone posts /nfc/scan with your vehicle_id, '
                'then starts the download.',
                style: TextStyle(color: Colors.white70, height: 1.35),
              ),
              const SizedBox(height: 10),
              Text(
                'Or use Direct install below to skip NFC (e.g. demos).',
                style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.45),
                  fontSize: 12,
                  height: 1.35,
                ),
              ),
            ] else ...[
              const Text(
                'Tablet / web builds start the update from WebSocket update_available. '
                'Use Direct install to retry or start immediately.',
                style: TextStyle(color: Colors.white54, height: 1.35),
              ),
              const SizedBox(height: 16),
            ],
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                style: FilledButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  backgroundColor: _kDashBlue,
                  foregroundColor: Colors.white,
                ),
                onPressed: () => controller.installPendingPackage(
                  directInstall: true,
                ),
                icon: const Icon(Icons.download_rounded, size: 22),
                label: const Text(
                  'Direct install',
                  style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
                ),
              ),
            ),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton(
                onPressed: controller.returnToDashboardWithoutInstall,
                child: const Text('Cancel'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DownloadingView extends StatelessWidget {
  const _DownloadingView({required this.controller});

  final OtaAppController controller;

  @override
  Widget build(BuildContext context) {
    final progress = controller.downloadProgress;
    final percent = (progress * 100).clamp(0, 100).toStringAsFixed(0);
    return Scaffold(
      appBar: AppBar(title: const Text('Downloading')),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('Downloading firmware...', style: TextStyle(fontSize: 18)),
              const SizedBox(height: 16),
              LinearProgressIndicator(value: progress),
              const SizedBox(height: 12),
              Text('$percent%'),
            ],
          ),
        ),
      ),
    );
  }
}

class _ValidatingView extends StatefulWidget {
  const _ValidatingView({required this.controller});

  final OtaAppController controller;

  @override
  State<_ValidatingView> createState() => _ValidatingViewState();
}

class _ValidatingViewState extends State<_ValidatingView>
    with SingleTickerProviderStateMixin {
  late AnimationController _stagger;
  bool _hashLinesExpanded = false;

  @override
  void initState() {
    super.initState();
    _stagger = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1600),
    )..forward();
  }

  @override
  void dispose() {
    _stagger.dispose();
    super.dispose();
  }

  String _formatHashLine(String label, String value) {
    if (value.isEmpty) return '';
    final v = value.toLowerCase();
    if (_hashLinesExpanded || v.length <= 48) {
      return '$label: $v';
    }
    return '$label: ${v.substring(0, 20)}…${v.substring(v.length - 12)}';
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.controller;
    final pkg = c.pendingPackage;
    final pqStepLabel = (pkg != null &&
            pkg.hasPqMetadata &&
            (pkg.pqAlgorithm?.trim().isNotEmpty ?? false))
        ? 'Post-quantum signature (${pkg.pqAlgorithm})'
        : 'Post-quantum signature (ML-DSA)';
    final hashMismatch =
        c.hashCheck == CheckStatus.failed && c.hashValid == false;
    return Scaffold(
      appBar: AppBar(title: const Text('Validating Firmware')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Running security validation...',
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 24),
            SlideTransition(
              position: Tween<Offset>(
                begin: const Offset(0, 0.06),
                end: Offset.zero,
              ).animate(CurvedAnimation(
                parent: _stagger,
                curve: const Interval(0.0, 0.34, curve: Curves.easeOutCubic),
              )),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _ValidationStep(
                    label: 'Checking file integrity (SHA-256)',
                    status: c.hashCheck,
                    pendingText: 'waiting...',
                    runningText: 'computing hash...',
                    passedText: 'hash verified',
                    failedText: 'HASH MISMATCH - FIRMWARE TAMPERED',
                  ),
                  if (hashMismatch) ...[
                    const SizedBox(height: 10),
                    DecoratedBox(
                      decoration: BoxDecoration(
                        color: Colors.red.withValues(alpha: 0.18),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: Colors.redAccent.withValues(alpha: 0.85),
                          width: 1.5,
                        ),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Row(
                              children: [
                                Icon(Icons.warning_amber_rounded,
                                    color: Colors.redAccent, size: 22),
                                SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    'HASH MISMATCH - FIRMWARE TAMPERED',
                                    style: TextStyle(
                                      color: Colors.redAccent,
                                      fontWeight: FontWeight.w800,
                                      fontSize: 14,
                                      letterSpacing: 0.2,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 10),
                            SelectableText(
                              _formatHashLine('Expected hash', c.expectedHash),
                              style: const TextStyle(
                                fontFamily: 'monospace',
                                fontSize: 11,
                                color: Colors.white,
                                height: 1.35,
                              ),
                            ),
                            const SizedBox(height: 6),
                            SelectableText(
                              _formatHashLine(
                                  'Computed hash', c.computedHash),
                              style: const TextStyle(
                                fontFamily: 'monospace',
                                fontSize: 11,
                                color: Colors.redAccent,
                                height: 1.35,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Wrap(
                              spacing: 8,
                              runSpacing: 6,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                TextButton.icon(
                                  onPressed: () {
                                    setState(() {
                                      _hashLinesExpanded =
                                          !_hashLinesExpanded;
                                    });
                                  },
                                  icon: Icon(
                                    _hashLinesExpanded
                                        ? Icons.unfold_less
                                        : Icons.unfold_more,
                                    size: 18,
                                  ),
                                  label: Text(
                                    _hashLinesExpanded
                                        ? 'Show shorter'
                                        : 'Tap to expand',
                                  ),
                                ),
                                TextButton.icon(
                                  onPressed: c.expectedHash.isEmpty &&
                                          c.computedHash.isEmpty
                                      ? null
                                      : () async {
                                          final text =
                                              'Expected: ${c.expectedHash}\nComputed: ${c.computedHash}';
                                          await Clipboard.setData(
                                            ClipboardData(text: text),
                                          );
                                          if (!context.mounted) return;
                                          ScaffoldMessenger.of(context)
                                              .showSnackBar(
                                            const SnackBar(
                                              content:
                                                  Text('Hashes copied'),
                                              behavior:
                                                  SnackBarBehavior.floating,
                                            ),
                                          );
                                        },
                                  icon: const Icon(Icons.copy, size: 18),
                                  label: const Text('Copy'),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  ] else if (c.hashCheck == CheckStatus.passed &&
                      c.expectedHash.isNotEmpty &&
                      c.computedHash.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    SelectableText(
                      _formatHashLine('Expected hash', c.expectedHash),
                      style: const TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 11,
                        color: Colors.white70,
                        height: 1.35,
                      ),
                    ),
                    const SizedBox(height: 4),
                    SelectableText(
                      _formatHashLine('Computed hash', c.computedHash),
                      style: const TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 11,
                        color: Colors.greenAccent,
                        height: 1.35,
                      ),
                    ),
                    TextButton.icon(
                      onPressed: () {
                        setState(() {
                          _hashLinesExpanded = !_hashLinesExpanded;
                        });
                      },
                      icon: Icon(
                        _hashLinesExpanded
                            ? Icons.unfold_less
                            : Icons.unfold_more,
                        size: 18,
                      ),
                      label: Text(
                        _hashLinesExpanded ? 'Show shorter' : 'Tap to expand',
                      ),
                    ),
                  ] else if (c.computedSha256Fingerprint.isNotEmpty &&
                      c.hashCheck == CheckStatus.running) ...[
                    const SizedBox(height: 6),
                    Text(
                      c.computedSha256Fingerprint,
                      style: const TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 11,
                        letterSpacing: 0.5,
                        color: Colors.white70,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            SlideTransition(
              position: Tween<Offset>(
                begin: const Offset(0, 0.06),
                end: Offset.zero,
              ).animate(CurvedAnimation(
                parent: _stagger,
                curve: const Interval(0.12, 0.46, curve: Curves.easeOutCubic),
              )),
              child: _ValidationStep(
                label: 'Verifying digital signature (Ed25519)',
                status: c.signatureCheck,
                pendingText: 'waiting...',
                runningText: 'verifying...',
                passedText: 'signature valid',
                failedText: 'signature invalid',
              ),
            ),
            SlideTransition(
              position: Tween<Offset>(
                begin: const Offset(0, 0.06),
                end: Offset.zero,
              ).animate(CurvedAnimation(
                parent: _stagger,
                curve: const Interval(0.24, 0.62, curve: Curves.easeOutCubic),
              )),
              child: _ValidationStep(
                label: pqStepLabel,
                status: c.pqCheck,
                pendingText: 'waiting...',
                runningText: pkg?.hasPqMetadata ?? false
                    ? 'verifying post-quantum signature (server)…'
                    : 'no PQ metadata on package',
                passedText: pkg?.hasPqMetadata ?? false
                    ? 'PQ signature valid'
                    : 'skipped — no PQ fields',
                failedText:
                    'Invalid post-quantum signature - potential forgery detected',
              ),
            ),
            SlideTransition(
              position: Tween<Offset>(
                begin: const Offset(0, 0.06),
                end: Offset.zero,
              ).animate(CurvedAnimation(
                parent: _stagger,
                curve: const Interval(0.38, 1.0, curve: Curves.easeOutCubic),
              )),
              child: _ValidationStep(
                label: 'Checking version (anti-rollback)',
                status: c.versionCheck,
                pendingText: 'waiting...',
                runningText:
                    'checking ${c.pendingPackage?.version ?? "-"} > ${c.currentVersion}',
                passedText:
                    '${c.pendingPackage?.version ?? "-"} > ${c.currentVersion}',
                failedText:
                    '${c.pendingPackage?.version ?? "-"} is not newer than ${c.currentVersion}',
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SuccessView extends StatefulWidget {
  const _SuccessView({required this.controller});

  final OtaAppController controller;

  @override
  State<_SuccessView> createState() => _SuccessViewState();
}

class _SuccessViewState extends State<_SuccessView> {
  @override
  void initState() {
    super.initState();
    Future<void>.delayed(const Duration(seconds: 4), () {
      if (!mounted) return;
      widget.controller.completeSuccessAndReturnToDashboard();
    });
  }

  @override
  Widget build(BuildContext context) {
    final package = widget.controller.pendingPackage;
    return Scaffold(
      backgroundColor: const Color(0xFF0F2B1B),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.verified, size: 72, color: Colors.greenAccent),
              const SizedBox(height: 16),
              const Text(
                'Update Installed Successfully',
                style: TextStyle(fontSize: 26, fontWeight: FontWeight.bold),
                textAlign: TextAlign.center,
              ),
              if (package != null) ...[
                const SizedBox(height: 8),
                Text('Now running firmware v${package.version}'),
              ],
              const SizedBox(height: 16),
              _TimelineCard(logs: widget.controller.timelineLogs),
              const SizedBox(height: 12),
              const Text(
                'Returning to dashboard in 4 seconds...',
                style: TextStyle(color: Colors.white54, fontSize: 12),
              ),
              const SizedBox(height: 20),
              ElevatedButton(
                onPressed: widget.controller.completeSuccessAndReturnToDashboard,
                child: const Text('Back to Dashboard'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ThreatView extends StatefulWidget {
  const _ThreatView({required this.controller});

  final OtaAppController controller;

  @override
  State<_ThreatView> createState() => _ThreatViewState();
}

class _ThreatViewState extends State<_ThreatView> {
  @override
  void initState() {
    super.initState();
    Future<void>.delayed(const Duration(seconds: 4), () {
      if (!mounted) return;
      widget.controller.returnToDashboardWithoutInstall();
    });
  }

  @override
  Widget build(BuildContext context) {
    final reason = widget.controller.latestValidationResult?.rejectionReason ??
        'Unknown reason';
    final vr = widget.controller.latestValidationResult;
    final failedCheck = vr == null
        ? 'Unknown check'
        : !vr.hashValid
            ? 'File integrity (SHA-256)'
            : !vr.signatureValid
                ? 'Digital signature (Ed25519)'
                : !vr.pqSignatureValid
                    ? 'Post-quantum signature (ML-DSA)'
                    : !vr.versionValid
                        ? 'Anti-rollback version check'
                        : 'Unknown check';
    return Scaffold(
      backgroundColor: const Color(0xFF2A0F13),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.warning_amber_rounded,
                  size: 72, color: Colors.redAccent),
              const SizedBox(height: 16),
              const Text(
                'SECURITY THREAT DETECTED',
                style: TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.bold,
                  color: Colors.redAccent,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 12),
              Text(
                'Failed check: $failedCheck',
                style: const TextStyle(
                  fontSize: 15,
                  color: Colors.white70,
                  fontWeight: FontWeight.w600,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 10),
              Text(
                reason,
                style: const TextStyle(fontSize: 16),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 12),
              const Text(
                'Update Blocked - Vehicle Protected',
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 16),
              _TimelineCard(logs: widget.controller.timelineLogs),
              const SizedBox(height: 12),
              const Text(
                'Returning to dashboard in 4 seconds...',
                style: TextStyle(color: Colors.white54, fontSize: 12),
              ),
              const SizedBox(height: 20),
              ElevatedButton(
                onPressed: widget.controller.returnToDashboardWithoutInstall,
                child: const Text('Back to Dashboard'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _FallbackScaffold extends StatelessWidget {
  const _FallbackScaffold({
    required this.title,
    required this.subtitle,
    required this.actionLabel,
    required this.onPressed,
  });

  final String title;
  final String subtitle;
  final String actionLabel;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(title, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
              const SizedBox(height: 8),
              Text(subtitle),
              const SizedBox(height: 20),
              ElevatedButton(onPressed: onPressed, child: Text(actionLabel)),
            ],
          ),
        ),
      ),
    );
  }
}

class _TimelineCard extends StatelessWidget {
  const _TimelineCard({required this.logs});

  final List<String> logs;

  @override
  Widget build(BuildContext context) {
    if (logs.isEmpty) {
      return const SizedBox.shrink();
    }
    return _GlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Timeline Replay',
            style: TextStyle(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 10),
          ...logs.map(
            (log) => Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Padding(
                    padding: EdgeInsets.only(top: 5),
                    child: Icon(Icons.fiber_manual_record,
                        size: 10, color: Colors.white54),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      log,
                      style: const TextStyle(fontSize: 13, color: Colors.white70),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ValidationStep extends StatelessWidget {
  const _ValidationStep({
    required this.label,
    required this.status,
    required this.pendingText,
    required this.runningText,
    required this.passedText,
    required this.failedText,
  });

  final String label;
  final CheckStatus status;
  final String pendingText;
  final String runningText;
  final String passedText;
  final String failedText;

  @override
  Widget build(BuildContext context) {
    final (icon, color) = switch (status) {
      CheckStatus.pending => (Icons.hourglass_empty, Colors.white54),
      CheckStatus.running => (Icons.autorenew, Colors.lightBlueAccent),
      CheckStatus.passed => (Icons.check_circle, Colors.greenAccent),
      CheckStatus.failed => (Icons.cancel, Colors.redAccent),
    };

    final statusText = switch (status) {
      CheckStatus.pending => pendingText,
      CheckStatus.running => runningText,
      CheckStatus.passed => passedText,
      CheckStatus.failed => failedText,
    };

    final iconChild = status == CheckStatus.running
        ? _SpinningIcon(icon: icon, color: color)
        : TweenAnimationBuilder<double>(
            key: ValueKey('$label-$status'),
            tween: Tween<double>(
              begin: (status == CheckStatus.passed ||
                      status == CheckStatus.failed)
                  ? 0.82
                  : 1.0,
              end: 1.0,
            ),
            duration: const Duration(milliseconds: 280),
            curve: Curves.easeOutCubic,
            builder: (context, scale, child) =>
                Transform.scale(scale: scale, child: child),
            child: Icon(icon, color: color, size: 26),
          );

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(width: 30, height: 30, child: Center(child: iconChild)),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label),
                const SizedBox(height: 2),
                Text(
                  statusText,
                  style: TextStyle(
                    color: color,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SpinningIcon extends StatefulWidget {
  const _SpinningIcon({required this.icon, required this.color});

  final IconData icon;
  final Color color;

  @override
  State<_SpinningIcon> createState() => _SpinningIconState();
}

class _SpinningIconState extends State<_SpinningIcon>
    with SingleTickerProviderStateMixin {
  late AnimationController _c;

  @override
  void initState() {
    super.initState();
    _c = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    )..repeat();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RotationTransition(
      turns: _c,
      child: Icon(widget.icon, color: widget.color, size: 26),
    );
  }
}

class _GlassCard extends StatelessWidget {
  const _GlassCard({
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.borderRadius = 20,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final double borderRadius;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(borderRadius),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.35),
            blurRadius: 24,
            spreadRadius: 0,
            offset: const Offset(0, 12),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(borderRadius),
        child: Stack(
          children: [
            Container(
              width: double.infinity,
              padding: padding,
              decoration: BoxDecoration(
                color: _kDashCard.withValues(alpha: 0.94),
                border: Border.all(
                  color: Colors.white.withValues(alpha: 0.08),
                ),
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    Colors.white.withValues(alpha: 0.06),
                    _kDashCard.withValues(alpha: 0.98),
                  ],
                ),
              ),
              child: child,
            ),
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              height: 1,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [
                      Colors.transparent,
                      Colors.white.withValues(alpha: 0.35),
                      Colors.transparent,
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

Future<void> _showBackendSettings(
  BuildContext context,
  OtaAppController controller,
) async {
  final textController = TextEditingController(text: controller.backendUrl);
  await showDialog<void>(
    context: context,
    builder: (dialogContext) {
      return StatefulBuilder(
        builder: (context, setLocal) {
          return AlertDialog(
            title: const Text('Backend Settings'),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  TextField(
                    controller: textController,
                    decoration: const InputDecoration(
                      labelText: 'Backend URL',
                      hintText: 'https://your-host.ngrok-free.dev',
                    ),
                  ),
                  const SizedBox(height: 16),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('UI sounds'),
                    subtitle: const Text('Connect, validation, success / blocked'),
                    value: controller.soundEnabled,
                    onChanged: (v) {
                      controller.setSoundEnabled(v);
                      setLocal(() {});
                    },
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Haptics'),
                    subtitle: const Text('Light taps on validation & alerts'),
                    value: controller.hapticsEnabled,
                    onChanged: (v) {
                      controller.setHapticsEnabled(v);
                      setLocal(() {});
                    },
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(dialogContext).pop(),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: () {
                  controller.setBackendUrl(textController.text);
                  Navigator.of(dialogContext).pop();
                },
                child: const Text('Save'),
              ),
            ],
          );
        },
      );
    },
  );
}

String computeSha256Hex(Uint8List bytes) {
  final digest = sha256.convert(bytes);
  return digest.toString();
}

Future<bool> verifySignature({
  required Uint8List fileBytes,
  required String signatureBase64,
  required String publicKeyHex,
}) async {
  try {
    final algorithm = Ed25519();
    final pubKeyBytes = hexToBytes(publicKeyHex);
    final publicKey = SimplePublicKey(pubKeyBytes, type: KeyPairType.ed25519);
    final sigBytes = base64Decode(signatureBase64);
    final signature = Signature(sigBytes, publicKey: publicKey);

    final hashAlgorithm = Sha256();
    final hashSink = hashAlgorithm.newHashSink();
    hashSink.add(fileBytes);
    hashSink.close();
    final hash = await hashSink.hash();

    return algorithm.verify(hash.bytes, signature: signature);
  } catch (_) {
    return false;
  }
}

Uint8List hexToBytes(String hex) {
  final normalized = hex.trim();
  final result = Uint8List(normalized.length ~/ 2);
  for (var i = 0; i < normalized.length; i += 2) {
    result[i ~/ 2] = int.parse(normalized.substring(i, i + 2), radix: 16);
  }
  return result;
}

bool isNewerVersion(String newVer, String currentVer) {
  final nextParts = newVer.split('.').map(int.parse).toList(growable: false);
  final currentParts =
      currentVer.split('.').map(int.parse).toList(growable: false);
  for (var i = 0; i < 3; i++) {
    if (nextParts[i] > currentParts[i]) return true;
    if (nextParts[i] < currentParts[i]) return false;
  }
  return false;
}

String _formatBytes(int bytes) {
  if (bytes <= 0) return '0 B';
  const units = ['B', 'KB', 'MB', 'GB'];
  var value = bytes.toDouble();
  var unitIndex = 0;
  while (value >= 1024 && unitIndex < units.length - 1) {
    value /= 1024;
    unitIndex++;
  }
  return '${value.toStringAsFixed(unitIndex == 0 ? 0 : 1)} ${units[unitIndex]}';
}
