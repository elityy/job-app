from fastapi import APIRouter, Query

router = APIRouter()

@router.get("")
def search_jobs(q: str = Query("", description="Query text"), location: str = ""):
    return [{"id": 1, "title": "Data Analyst", "company": "Acme", "location": location or "Remote"}]
