from fastapi import APIRouter, Depends
from fastapi.responses import RedirectResponse
from app.sharing.schemas import ShareRequest, UpdateShareRequest, ShareResponse, ShareUnlockRequest
from app.sharing.service import share_document, get_shared_by_me, get_shared_with_me, revoke_share, update_share, get_shared_document_url, get_public_shared_url
from app.middleware.auth_guard import get_current_user
from typing import List

router = APIRouter(prefix="/sharing", tags=["sharing"])

@router.get("/{share_id}/public-url")
async def get_public_url(share_id: str):
    """Public endpoint - no authentication required."""
    result = await get_public_shared_url(share_id)
    return RedirectResponse(url=result["signed_url"])

@router.post("/", response_model=ShareResponse)
async def create_share(request: ShareRequest, user_id: str = Depends(get_current_user)):
    return await share_document(user_id, request)

@router.get("/by-me", response_model=List[ShareResponse])
async def list_shared_by_me(user_id: str = Depends(get_current_user)):
    return await get_shared_by_me(user_id)

@router.get("/with-me")
async def list_shared_with_me(user_id: str = Depends(get_current_user)):
    return await get_shared_with_me(user_id)

@router.post("/{share_id}/url")
async def get_url(share_id: str, request: ShareUnlockRequest = None, user_id: str = Depends(get_current_user)):
    pwd = request.password if request else None
    return await get_shared_document_url(user_id, share_id, pwd)

@router.put("/{share_id}", response_model=ShareResponse)
async def update(share_id: str, request: UpdateShareRequest, user_id: str = Depends(get_current_user)):
    return await update_share(user_id, share_id, request)

@router.delete("/{share_id}")
async def delete(share_id: str, user_id: str = Depends(get_current_user)):
    return await revoke_share(user_id, share_id)
