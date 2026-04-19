class FirmwarePackage {
  final String packageId;
  final String version;
  final String releaseDate;
  final String downloadUrl;
  final String fileHashSha256;
  final String signatureEd25519;
  final String changelog;
  final int fileSizeBytes;

  /// Post-quantum bundle (ML-DSA / Dilithium). When all are non-empty, the client verifies PQ.
  final String? pqAlgorithm;
  final String? pqPublicKey;
  final String? pqSignature;

  /// From WebSocket `update_job_id` (or embedded in package JSON) for dashboard de-dupe.
  final String? updateJobId;

  FirmwarePackage.fromJson(Map<String, dynamic> json)
      : packageId = json['package_id'] as String,
        version = json['version'] as String,
        releaseDate = json['release_date'] as String,
        downloadUrl = json['download_url'] as String,
        fileHashSha256 = json['file_hash_sha256'] as String,
        signatureEd25519 = json['signature_ed25519'] as String,
        changelog = json['changelog'] as String? ?? '',
        fileSizeBytes = json['file_size_bytes'] as int? ?? 0,
        pqAlgorithm = json['pq_algorithm'] as String?,
        pqPublicKey = json['pq_public_key'] as String?,
        pqSignature = json['pq_signature'] as String?,
        updateJobId = json['update_job_id']?.toString();

  bool get hasPqMetadata {
    bool nonEmpty(String? s) => s != null && s.trim().isNotEmpty;
    return nonEmpty(pqAlgorithm) &&
        nonEmpty(pqPublicKey) &&
        nonEmpty(pqSignature);
  }
}
