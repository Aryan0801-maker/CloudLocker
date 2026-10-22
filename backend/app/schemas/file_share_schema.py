"""
Pydantic schemas for File Sharing API.
Request/Response models with validation.
"""
from pydantic import BaseModel, Field, EmailStr
from typing import Optional, List
from datetime import datetime
import uuid


# ============================================================
# REQUEST SCHEMAS
# ============================================================

class ShareFileRequest(BaseModel):
    """Request to share a file with a user."""
    user_email: EmailStr = Field(..., description="Email of the user to share with")
    role: str = Field(..., pattern=r'^(viewer|editor)$', description="Role: 'viewer' or 'editor'")
    allow_download: bool = Field(True, description="Allow download (relevant for viewer role)")
    expires_at: Optional[datetime] = Field(None, description="Optional expiry date")
    recipient_key: Optional[str] = Field(
        None,
        description=(
            "For end-to-end encrypted files: the file encryption key wrapped "
            "to the recipient's X25519 public key (JSON {v,o,k})."
        ),
    )

    class Config:
        json_schema_extra = {
            "example": {
                "user_email": "colleague@example.com",
                "role": "viewer",
                "allow_download": True,
            }
        }


class UpdateShareRequest(BaseModel):
    """Request to update sharing permissions."""
    role: Optional[str] = Field(None, pattern=r'^(viewer|editor)$')
    allow_download: Optional[bool] = None

    class Config:
        json_schema_extra = {
            "example": {
                "role": "editor",
                "allow_download": True,
            }
        }


# ============================================================
# RESPONSE SCHEMAS
# ============================================================

class SharedUserInfo(BaseModel):
    """Info about a shared user."""
    id: str
    name: str
    email: str


class ShareFileResponse(BaseModel):
    """Response after sharing a file."""
    success: bool
    message: str
    share: dict


class FileShareListItem(BaseModel):
    """A single user's share record."""
    share_id: str
    user_id: str
    name: str
    email: str
    role: str
    allow_download: bool
    shared_at: str


class FileSharesResponse(BaseModel):
    """All shares for a file."""
    owner: dict
    shared_users: List[FileShareListItem]


class SharedByMeItem(BaseModel):
    """A file shared by the current user."""
    file_id: str
    file_name: str
    file_type: Optional[str] = None
    file_size: Optional[int] = None
    total_shared: int
    viewer_count: int
    editor_count: int
    last_shared_at: Optional[str] = None
    shared_users: List[dict]


class SharedWithMeItem(BaseModel):
    """A file shared with the current user."""
    file_id: str
    file_name: str
    file_type: Optional[str] = None
    file_size: Optional[int] = None
    owner_id: str
    owner_name: str
    owner_email: str
    role: str
    allow_download: bool
    share_id: str
    shared_at: str


class FileViewResponse(BaseModel):
    """Signed URL for viewing a file."""
    signed_url: str
    file_name: str
    expires_in: int


class FileDownloadResponse(BaseModel):
    """Signed URL for downloading a file."""
    signed_url: str
    file_name: str
    expires_in: int


class FilePermissionsResponse(BaseModel):
    """Permissions for the current user on a file."""
    can_view: bool
    can_download: bool
    can_edit: bool
    can_share: bool
    can_delete: bool
    can_manage_permissions: bool


class UserSearchResult(BaseModel):
    """Search result for a user."""
    user_id: str
    name: str
    email: str


class ErrorResponse(BaseModel):
    """Standard error response."""
    detail: str


class SuccessResponse(BaseModel):
    """Standard success response."""
    success: bool
    message: str
