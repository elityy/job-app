from fastapi import APIRouter
from worker.tasks import generate_cover_letter_task

router = APIRouter()

@router.post("/cover-letter")
def generate_cover_letter(saved_job_id: int):
    task = generate_cover_letter_task.delay(saved_job_id)
    return {"task_id": task.id}
