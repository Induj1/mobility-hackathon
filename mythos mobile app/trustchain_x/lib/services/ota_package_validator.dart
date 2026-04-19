import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:cryptography/cryptography.dart';

import '../models/ota_validation_result.dart';

/// Local steps: SHA-256, Ed25519, version (PQ is verified via backend).
abstract final class OtaPackageValidator {
  static Future<OtaValidationResult> validateLocal({
    required Uint8List firmwareBytes,
    required Map<String, dynamic> packageMeta,
    required String currentVersion,
  }) async {
    final expectedHash = _expectedSha256Hex(packageMeta);
    final digest = sha256.convert(firmwareBytes);
    final computedHex = digest.toString();
    final hashValid = expectedHash != null &&
        _normalizeHex(computedHex) == _normalizeHex(expectedHash);

    final pub = _decodeBytes(
      packageMeta['public_key'] ??
          packageMeta['ed25519_public_key'] ??
          packageMeta['signing_key'],
    );
    final sig = _decodeBytes(
      packageMeta['signature'] ??
          packageMeta['ed25519_signature'] ??
          packageMeta['signature_b64'],
    );

    var signatureValid = false;
    if (pub != null &&
        sig != null &&
        pub.length == 32 &&
        sig.length == 64) {
      signatureValid = await _verifyEd25519(
        message: firmwareBytes,
        publicKeyBytes: pub,
        signatureBytes: sig,
      );
      if (!signatureValid) {
        signatureValid = await _verifyEd25519(
          message: Uint8List.fromList(digest.bytes),
          publicKeyBytes: pub,
          signatureBytes: sig,
        );
      }
    }

    final incomingVer = packageMeta['package_version'] ?? packageMeta['version'];
    final versionValid = _isIncomingVersionNewer(
      currentVersion,
      incomingVer?.toString(),
    );

    return OtaValidationResult(
      hashValid: hashValid,
      signatureValid: signatureValid,
      pqSignatureValid: false,
      versionValid: versionValid,
      rejectionReason: null,
    );
  }

  static String? _expectedSha256Hex(Map<String, dynamic> pkg) {
    final raw = pkg['sha256'] ??
        pkg['sha_256'] ??
        pkg['expected_sha256'] ??
        pkg['hash'] ??
        pkg['checksum'];
    if (raw == null) return null;
    final s = raw.toString().trim();
    if (s.isEmpty) return null;
    try {
      final asB64 = base64Decode(s);
      if (asB64.length == 32) {
        return asB64.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
      }
    } catch (_) {}
    return s;
  }

  static String _normalizeHex(String h) {
    var s = h.trim().toLowerCase();
    if (s.startsWith('0x')) s = s.substring(2);
    return s;
  }

  static Uint8List? _decodeBytes(dynamic value) {
    if (value == null) return null;
    if (value is Uint8List) return value;
    if (value is List<int>) return Uint8List.fromList(value);
    final s = value.toString().trim();
    if (s.isEmpty) return null;
    final hexLike = RegExp(r'^[0-9a-fA-F]+$').hasMatch(s);
    if (hexLike && s.length % 2 == 0) {
      final out = Uint8List(s.length ~/ 2);
      for (var i = 0; i < s.length; i += 2) {
        out[i ~/ 2] = int.parse(s.substring(i, i + 2), radix: 16);
      }
      return out;
    }
    try {
      return Uint8List.fromList(base64Decode(s));
    } catch (_) {
      try {
        return Uint8List.fromList(base64Url.decode(s));
      } catch (_) {
        return null;
      }
    }
  }

  static Future<bool> _verifyEd25519({
    required Uint8List message,
    required Uint8List publicKeyBytes,
    required Uint8List signatureBytes,
  }) async {
    final algorithm = Ed25519();
    final publicKey = SimplePublicKey(
      publicKeyBytes,
      type: KeyPairType.ed25519,
    );
    final signature = Signature(
      signatureBytes,
      publicKey: publicKey,
    );
    return algorithm.verify(message, signature: signature);
  }

  static bool _isIncomingVersionNewer(
    String currentVersion,
    String? incomingVersion,
  ) {
    if (incomingVersion == null || incomingVersion.trim().isEmpty) {
      return false;
    }
    final current = _parseVersionTuple(currentVersion);
    final incoming = _parseVersionTuple(incomingVersion);
    for (var i = 0; i < 3; i++) {
      if (incoming[i] > current[i]) return true;
      if (incoming[i] < current[i]) return false;
    }
    return false;
  }

  static List<int> _parseVersionTuple(String raw) {
    final match = RegExp(r'\d+')
        .allMatches(raw)
        .take(3)
        .map((m) => int.parse(m.group(0)!))
        .toList();
    while (match.length < 3) {
      match.add(0);
    }
    return match;
  }
}
