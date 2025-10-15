from .celery_app import celery

@celery.task(name="generate_cover_letter")
def generate_cover_letter_task(saved_job_id: int) -> dict:
    return {"saved_job_id": saved_job_id, "content": "Dear Hiring Manager, ..."}
