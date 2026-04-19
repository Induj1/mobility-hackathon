import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:ndef_record/ndef_record.dart';
import 'package:nfc_manager/nfc_manager.dart';
import 'package:nfc_manager/nfc_manager_android.dart';
import 'package:nfc_manager/nfc_manager_ios.dart';

import 'nfc_callbacks.dart';

Widget wrapUniversalNfcHost({required Widget child}) =>
    _UniversalNfcHost(child: child);

class _UniversalNfcHost extends StatefulWidget {
  const _UniversalNfcHost({required this.child});

  final Widget child;

  @override
  State<_UniversalNfcHost> createState() => _UniversalNfcHostState();
}

class _UniversalNfcHostState extends State<_UniversalNfcHost>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      unawaited(_ensureNfcSession());
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    unawaited(_stopSafe());
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(_ensureNfcSession());
    } else if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive) {
      unawaited(_stopSafe());
    }
  }

  Future<void> _stopSafe() async {
    try {
      await NfcManager.instance.stopSession();
    } catch (_) {}
  }

  Future<void> _ensureNfcSession() async {
    if (!mounted || kIsWeb) return;
    final platform = defaultTargetPlatform;
    if (platform != TargetPlatform.android &&
        platform != TargetPlatform.iOS) {
      return;
    }
    try {
      final availability = await NfcManager.instance.checkAvailability();
      if (!mounted || availability != NfcAvailability.enabled) return;
      await _stopSafe();
      if (!mounted) return;
      await NfcManager.instance.startSession(
        pollingOptions: const {
          NfcPollingOption.iso14443,
          NfcPollingOption.iso18092,
        },
        onDiscovered: (tag) => unawaited(_onTagDiscovered(tag)),
        alertMessageIos: 'Hold near vehicle tag',
      );
    } catch (_) {}
  }

  Future<void> _onTagDiscovered(NfcTag tag) async {
    String? vehicleId;
    try {
      vehicleId = await extractVehicleIdFromTag(tag);
    } catch (_) {}
    await _stopSafe();
    if (!mounted) return;
    if (vehicleId != null && vehicleId.isNotEmpty) {
      dispatchNfcVehicleScanned(vehicleId);
    }
    await _ensureNfcSession();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

Future<String?> extractVehicleIdFromTag(NfcTag tag) async {
  NdefMessage? message;

  final defAndroid = NdefAndroid.from(tag);
  if (defAndroid != null) {
    message = defAndroid.cachedNdefMessage ?? await defAndroid.getNdefMessage();
  } else {
    final defIos = NdefIos.from(tag);
    if (defIos != null) {
      message = defIos.cachedNdefMessage ?? await defIos.readNdef();
    }
  }

  if (message != null) {
    final parsed = _parseVehicleIdFromNdef(message);
    if (parsed != null && parsed.isNotEmpty) return parsed;
  }
  return null;
}

String? _parseVehicleIdFromNdef(NdefMessage message) {
  for (final r in message.records) {
    final t = _decodeRecordToString(r);
    if (t == null || t.isEmpty) continue;
    final fromJson = _tryVehicleFromJson(t);
    if (fromJson != null) return fromJson;
    final fromUri = _tryVehicleFromUri(t);
    if (fromUri != null) return fromUri;
    if (_looksLikeVehicleId(t)) return t.trim().toUpperCase();
  }
  return null;
}

String? _tryVehicleFromJson(String t) {
  try {
    final m = jsonDecode(t);
    if (m is Map) {
      final id = m['vehicle_id'] ?? m['vehicleId'] ?? m['id'];
      if (id != null && id.toString().trim().isNotEmpty) {
        final s = id.toString().trim();
        if (_looksLikeVehicleId(s)) return s.toUpperCase();
      }
    }
  } catch (_) {}
  return null;
}

String? _tryVehicleFromUri(String t) {
  final u = Uri.tryParse(t);
  if (u == null || u.scheme.isEmpty) return null;
  for (final qp in <String>['vehicle_id', 'vehicleId', 'vehicle']) {
    final q = u.queryParameters[qp];
    if (q != null && q.trim().isNotEmpty) return q.trim().toUpperCase();
  }
  final seg = u.pathSegments.where((s) => s.isNotEmpty).toList();
  if (seg.isNotEmpty && _looksLikeVehicleId(seg.last)) {
    return seg.last.toUpperCase();
  }
  return null;
}

bool _looksLikeVehicleId(String raw) {
  final s = raw.trim();
  return RegExp(r'^[A-Za-z]{1,6}-[0-9A-Za-z_-]{1,32}$').hasMatch(s) ||
      RegExp(r'^[A-Z0-9]{4,24}$', caseSensitive: false).hasMatch(s);
}

String _nfcUriPrefix(int code) {
  const prefixes = <String>[
    '',
    'http://www.',
    'https://www.',
    'http://',
    'https://',
    'tel:',
    'mailto:',
    'ftp://anonymous:anonymous@',
    'ftp://ftp.',
    'ftps://',
    'sftp://',
    'smb://',
    'nfs://',
    'ftp://',
    'dav://',
    'news:',
    'telnet://',
    'imap:',
    'rtsp://',
    'urn:',
    'pop:',
    'sip:',
    'sips:',
    'tftp:',
    'btspp://',
    'btl2cap://',
    'btgoep://',
    'tcpobex://',
    'irdaobex://',
    'file://',
    'urn:nfc:',
    'nfc:',
    'http://',
    'https://',
  ];
  if (code >= 0 && code < prefixes.length) return prefixes[code];
  return '';
}

String? _decodeRecordToString(NdefRecord r) {
  if (r.typeNameFormat == TypeNameFormat.wellKnown &&
      r.type.isNotEmpty &&
      r.type[0] == 0x54) {
    if (r.payload.isEmpty) return null;
    final status = r.payload[0];
    final langLen = status & 0x3f;
    final start = 1 + langLen;
    if (start > r.payload.length) return null;
    return utf8.decode(r.payload.sublist(start)).trim();
  }
  if (r.typeNameFormat == TypeNameFormat.wellKnown &&
      r.type.isNotEmpty &&
      r.type[0] == 0x55) {
    if (r.payload.isEmpty) return null;
    final prefixCode = r.payload[0];
    final uriBody = utf8.decode(r.payload.sublist(1));
    return (_nfcUriPrefix(prefixCode) + uriBody).trim();
  }
  try {
    return utf8.decode(r.payload).trim();
  } catch (_) {
    return null;
  }
}
