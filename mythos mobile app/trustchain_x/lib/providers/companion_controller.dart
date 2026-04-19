import 'dart:async';

import 'package:flutter/foundation.dart';

import '../services/trustchain_api_service.dart';

/// Phone companion: `/nfc/status`, `POST /nfc/scan`, and WebSocket events from [mobile (6).md].
class CompanionController extends ChangeNotifier {
  CompanionController({TrustchainApiService? api})
      : _api = api ?? TrustchainApiService();

  final TrustchainApiService _api;

  bool _bootstrapDone = false;
  String? _bootstrapError;

  String _vehicleId = 'VH-001';
  bool? _carLocked;
  bool _pendingApproval = false;
  Map<String, dynamic>? _pendingPackage;
  String? _pendingScenarioId;
  String? _toastMessage;

  bool get bootstrapDone => _bootstrapDone;
  String? get bootstrapError => _bootstrapError;
  String get vehicleId => _vehicleId;
  bool? get carLocked => _carLocked;
  bool get pendingApproval => _pendingApproval;
  Map<String, dynamic>? get pendingPackage => _pendingPackage;
  String? get toastMessage => _toastMessage;

  String pendingScenarioLine() {
    final sid = _pendingScenarioId ??
        _pendingPackage?['scenario_id']?.toString() ??
        _pendingPackage?['scenarioId']?.toString();
    return sid == null || sid.isEmpty ? '—' : sid;
  }

  String pendingChangelogLine() {
    final c = _pendingPackage?['changelog'] ?? _pendingPackage?['release_notes'];
    return c?.toString().trim().isNotEmpty == true ? c.toString() : '—';
  }

  String pendingVersionLine() {
    final p = _pendingPackage;
    if (p == null) return '—';
    return (p['version'] ?? p['package_version'] ?? p['packageVersion'] ?? '—')
        .toString();
  }

  /// State C takes priority when [pendingApproval] is true.
  bool get showPendingOta => _pendingApproval;

  /// State A: locked and no pending OTA.
  bool get showLockedHome =>
      !_pendingApproval && (_carLocked == true || _carLocked == null);

  /// State B: unlocked, no pending.
  bool get showUnlockedHome => !_pendingApproval && _carLocked == false;

  void clearToast() {
    if (_toastMessage == null) return;
    _toastMessage = null;
    notifyListeners();
  }

  Future<void> bootstrap() async {
    try {
      final json = await _api.fetchNfcStatus();
      _applyNfcStatusJson(json);
      _bootstrapError = null;
    } catch (e) {
      _bootstrapError = e.toString();
      _carLocked ??= true;
    } finally {
      _bootstrapDone = true;
      notifyListeners();
    }
  }

  void _applyNfcStatusJson(Map<String, dynamic> json) {
    _vehicleId =
        (json['vehicle_id'] ?? json['vehicleId'] ?? _vehicleId).toString();
    final locked = json['car_locked'] ?? json['carLocked'];
    if (locked is bool) {
      _carLocked = locked;
    } else if (locked != null) {
      _carLocked = locked.toString().toLowerCase() == 'true';
    }
    final pend = json['pending_update'] ?? json['pendingUpdate'];
    if (pend is bool) {
      _pendingApproval = pend;
    } else if (pend != null) {
      _pendingApproval = pend.toString().toLowerCase() == 'true';
    }
    final pkg = json['package'] ?? json['pending_package'];
    _pendingScenarioId =
        json['scenario_id']?.toString() ?? json['scenarioId']?.toString();
    if (_pendingApproval && pkg is Map) {
      _pendingPackage = Map<String, dynamic>.from(pkg);
      _pendingScenarioId ??=
          _pendingPackage!['scenario_id']?.toString() ??
          _pendingPackage!['scenarioId']?.toString();
    } else if (!_pendingApproval) {
      _pendingPackage = null;
      _pendingScenarioId = null;
    }
  }

  void onCompanionSocketJson(Map<String, dynamic> msg) {
    final type = msg['type']?.toString();

    if (type == 'vehicle_telemetry') {
      final patch = msg['patch'];
      if (patch is Map) {
        final patchMap = Map<String, dynamic>.from(patch);
        final locks = patchMap['locks'];
        if (locks is Map && locks['locked'] != null) {
          _carLocked = Map<String, dynamic>.from(locks)['locked'] == true;
          notifyListeners();
        }
      }
      return;
    }

    if (type == 'update_pending_approval') {
      _pendingApproval = true;
      _pendingScenarioId =
          msg['scenario_id']?.toString() ?? msg['scenarioId']?.toString();
      final pkg = msg['package'];
      if (pkg is Map) {
        _pendingPackage = Map<String, dynamic>.from(pkg);
        _pendingScenarioId ??=
            _pendingPackage!['scenario_id']?.toString() ??
            _pendingPackage!['scenarioId']?.toString();
      }
      notifyListeners();
      return;
    }

    if (type == 'nfc_scan') {
      _applyNfcScanAction(
        msg['action']?.toString(),
        carLockedOverride: msg['car_locked'] ?? msg['carLocked'],
      );
      return;
    }
  }

  void _applyNfcScanAction(
    String? action, {
    dynamic carLockedOverride,
  }) {
    switch (action) {
      case 'car_unlocked':
        _carLocked = false;
        _toastMessage = '✅ Car Unlocked';
        break;
      case 'update_approved':
        _pendingApproval = false;
        _pendingPackage = null;
        _pendingScenarioId = null;
        _toastMessage = '✅ Update Approved — Processing on tablet';
        if (carLockedOverride is bool) {
          _carLocked = carLockedOverride;
        } else if (carLockedOverride != null) {
          _carLocked = carLockedOverride.toString().toLowerCase() == 'true';
        }
        break;
      case 'none':
        _toastMessage = 'Nothing to do right now';
        break;
      default:
        _toastMessage = 'Unknown NFC response: ${action ?? '(null)'}';
        break;
    }
    notifyListeners();
  }

  /// After a successful NFC read or simulate button — `POST /nfc/scan` (no body).
  Future<void> postNfcScan() async {
    final json = await _api.postNfcScanNoBody();
    _applyNfcScanAction(json['action']?.toString());
  }
}
