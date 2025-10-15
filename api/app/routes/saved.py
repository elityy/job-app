from fastapi import APIRouter

router = APIRouter()

@router.post("/{job_id}/save")
def save_job(job_id: int):
    return {"ok": True, "job_id": job_id}
