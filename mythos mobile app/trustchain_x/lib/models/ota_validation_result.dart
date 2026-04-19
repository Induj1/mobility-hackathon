class OtaValidationResult {
  const OtaValidationResult({
    required this.hashValid,
    required this.signatureValid,
    required this.pqSignatureValid,
    required this.versionValid,
    this.rejectionReason,
  });

  final bool hashValid;
  final bool signatureValid;
  final bool pqSignatureValid;
  final bool versionValid;
  final String? rejectionReason;

  bool get overallValid =>
      hashValid && signatureValid && pqSignatureValid && versionValid;

  /// First failing step in pipeline order: hash → signature → PQ → version.
  String? pipelineRejection() {
    if (!hashValid) return 'SHA-256 hash validation failed.';
    if (!signatureValid) return 'Ed25519 signature validation failed.';
    if (!pqSignatureValid) return 'PQ signature validation failed.';
    if (!versionValid) return 'Package version failed anti-rollback validation.';
    return null;
  }

  OtaValidationResult copyWith({
    bool? hashValid,
    bool? signatureValid,
    bool? pqSignatureValid,
    bool? versionValid,
    String? rejectionReason,
  }) {
    return OtaValidationResult(
      hashValid: hashValid ?? this.hashValid,
      signatureValid: signatureValid ?? this.signatureValid,
      pqSignatureValid: pqSignatureValid ?? this.pqSignatureValid,
      versionValid: versionValid ?? this.versionValid,
      rejectionReason: rejectionReason ?? this.rejectionReason,
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'hash_valid': hashValid,
      'signature_valid': signatureValid,
      'pq_signature_valid': pqSignatureValid,
      'version_valid': versionValid,
      'overall_valid': overallValid,
      'rejection_reason': rejectionReason ?? pipelineRejection(),
    };
  }
}
