from pydantic import BaseModel
from typing import Optional, List
from datetime import datetime
import uuid

class DocumentResponse(BaseModel):
    document_id: uuid.UUID
    user_id: uuid.UUID
    file_name: str
    file_type: Optional[str] = None
    file_size: Optional[int] = None
    file_url: str
    folder_id: Optional[uuid.UUID] = None
    upload_date: datetime
    description: Optional[str] = None
    is_password_protected: bool = False

class DocumentSetPasswordRequest(BaseModel):
    old_password: Optional[str] = None
    new_password: str

class DocumentUnlockRequest(BaseModel):
    password: str

class DocumentUploadResponse(BaseModel):
    document_id: uuid.UUID
    file_name: str
    signed_url: str
    message: str

class SignedUrlResponse(BaseModel):
    signed_url: str
    expires_in: int

class DocumentListResponse(BaseModel):
    documents: List[DocumentResponse]
    total_count: int

class DocumentUpdateRequest(BaseModel):
    description: Optional[str] = None
    folder_id: Optional[uuid.UUID] = None
    file_name: Optional[str] = None
