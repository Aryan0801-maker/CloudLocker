from pydantic import BaseModel
from typing import Optional
from datetime import datetime
import uuid

class FolderCreateRequest(BaseModel):
    folder_name: str
    parent_folder_id: Optional[uuid.UUID] = None

class FolderUpdateRequest(BaseModel):
    folder_name: str

class FolderResponse(BaseModel):
    folder_id: uuid.UUID
    user_id: uuid.UUID
    folder_name: str
    created_at: datetime
    parent_folder_id: Optional[uuid.UUID] = None
    document_count: int = 0
