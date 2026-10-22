from fastapi import APIRouter, Depends
from typing import Optional
from app.notifications.service import get_notifications, mark_as_read, mark_all_read, delete_notification, get_unread_count
from app.middleware.auth_guard import get_current_user

router = APIRouter(prefix="/notifications", tags=["notifications"])

@router.get("/")
async def list_notifications(unread_only: bool = False, user_id: str = Depends(get_current_user)):
    return await get_notifications(user_id, unread_only)

@router.get("/count")
async def get_count(user_id: str = Depends(get_current_user)):
    count = await get_unread_count(user_id)
    return {"unread_count": count}

@router.put("/{notification_id}/read")
async def read_one(notification_id: str, user_id: str = Depends(get_current_user)):
    return await mark_as_read(user_id, notification_id)

@router.put("/read-all")
async def read_all(user_id: str = Depends(get_current_user)):
    return await mark_all_read(user_id)

@router.delete("/{notification_id}")
async def delete_one(notification_id: str, user_id: str = Depends(get_current_user)):
    return await delete_notification(user_id, notification_id)
