from fastapi import APIRouter, Depends
from app.logs.service import get_user_logs, get_document_logs
from app.middleware.auth_guard import get_current_user

router = APIRouter(prefix="/logs", tags=["logs"])

@router.get("/")
async def list_logs(limit: int = 50, offset: int = 0, user_id: str = Depends(get_current_user)):
    return await get_user_logs(user_id, limit, offset)

@router.get("/document/{document_id}")
async def list_doc_logs(document_id: str, user_id: str = Depends(get_current_user)):
    return await get_document_logs(user_id, document_id)
