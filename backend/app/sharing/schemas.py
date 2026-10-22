from pydantic import BaseModel, EmailStr
from typing import Optional
from datetime import datetime
import uuid

class ShareRequest(BaseModel):
    document_id: uuid.UUID
    shared_with_email: EmailStr
    permission: str  # 'view', 'download', 'editor', 'admin'
    expiry_date: Optional[datetime] = None

class ShareResponse(BaseModel):
    share_id: uuid.UUID
    document_id: uuid.UUID
    shared_with_email: str
    permission: str
    expiry_date: Optional[datetime]
    created_at: datetime
    is_active: bool
    file_name: Optional[str] = None

class UpdateShareRequest(BaseModel):
    permission: Optional[str] = None  # 'view', 'download', 'editor', 'admin'
    expiry_date: Optional[datetime] = None
    is_active: Optional[bool] = None

class ShareUnlockRequest(BaseModel):
    password: Optional[str] = None
