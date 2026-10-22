from pydantic import BaseModel, EmailStr
from typing import Optional, List
import uuid


class RoleAssignRequest(BaseModel):
    """Request to assign a role to a user on a document."""
    document_id: uuid.UUID
    user_email: EmailStr
    role_name: str  # 'viewer', 'editor', 'admin'


class RoleResponse(BaseModel):
    """Response for a single role definition."""
    role_id: uuid.UUID
    role_name: str
    description: Optional[str] = None


class UserRoleResponse(BaseModel):
    """Response after assigning or removing a role."""
    message: str
    user_id: Optional[str] = None
    role_name: Optional[str] = None


class DocumentRoleEntry(BaseModel):
    """A single user's role on a document."""
    id: Optional[str] = None
    user_id: Optional[str] = None
    user_name: Optional[str] = None
    user_email: Optional[str] = None
    role_name: Optional[str] = None
    role_description: Optional[str] = None
    granted_by: Optional[str] = None
    granted_at: Optional[str] = None


class DocumentRolesResponse(BaseModel):
    """All role assignments for a document."""
    document_id: str
    roles: List[dict]
