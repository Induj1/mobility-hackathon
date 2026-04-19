from fastapi import APIRouter

from models import InstallReportRequest, UpdateCheckRequest, UpdateCheckResponse
from routes.updates import check_for_update, report_install, update_status

router = APIRouter()


@router.post("/api/updates/check", response_model=UpdateCheckResponse)
@router.post("/api/v1/updates/check", response_model=UpdateCheckResponse)
def check_for_update_alias(req: UpdateCheckRequest):
    return check_for_update(req)


@router.post("/api/updates/report")
@router.post("/api/v1/updates/report")
def report_install_alias(req: InstallReportRequest):
    return report_install(req)


@router.get("/api/updates/status")
@router.get("/api/v1/updates/status")
def update_status_alias(vehicle_id: str = "VH-001"):
    return update_status(vehicle_id)
