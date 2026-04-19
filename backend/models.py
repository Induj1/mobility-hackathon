from pydantic import BaseModel
from typing import Optional

class UpdateCheckRequest(BaseModel):
    device_id: str
    current_version: str
    device_type: str = "infotainment"
    vehicle_id: Optional[str] = None

class FirmwarePackageResponse(BaseModel):
    package_id: str
    version: str
    release_date: str
    download_url: str
    file_hash_sha256: str
    signature_ed25519: str
    pq_algorithm: Optional[str] = None
    pq_public_key: Optional[str] = None
    pq_signature: Optional[str] = None
    changelog: str
    file_size_bytes: int

class UpdateCheckResponse(BaseModel):
    update_available: bool
    package: Optional[FirmwarePackageResponse] = None
    message: str

class ValidationResult(BaseModel):
    hash_valid: bool
    signature_valid: bool
    pq_signature_valid: Optional[bool] = None
    version_valid: bool
    overall_valid: bool
    rejection_reason: Optional[str] = None

class InstallReportRequest(BaseModel):
    device_id: str
    vehicle_id: Optional[str] = None
    package_id: str
    package_version: str = "unknown"
    validation_result: ValidationResult
    installed: bool
    timestamp: str
    scenario: str = "legitimate"

class AttackScenario(BaseModel):
    id: str
    name: str
    description: str
    endpoint: str

class AttackScenariosResponse(BaseModel):
    scenarios: list[AttackScenario]
