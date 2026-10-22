"""
Groups Router
CRUD for user-created share groups (Family, Friends, etc.) +
invitation-based membership and group file sharing.
"""
from fastapi import APIRouter, Depends, Query
from typing import Optional, Dict
from pydantic import BaseModel, Field, EmailStr
from app.middleware.auth_guard import get_current_user
from app.services.group_service import (
    create_group, get_user_groups, get_group_detail,
    invite_member, list_group_members,
    remove_member_from_group, delete_group,
    share_with_group, share_file_with_group, get_group_files,
)

router = APIRouter(prefix="/groups", tags=["share-groups"])


# ---- Schemas ----

class CreateGroupRequest(BaseModel):
    name: str = Field(..., min_length=2, max_length=100)
    description: Optional[str] = None
    icon: str = Field('group', max_length=50)
    color: str = Field('#6366f1', max_length=20)


class AddMemberRequest(BaseModel):
    email: EmailStr


class ShareWithGroupRequest(BaseModel):
    file_id: str
    group_id: str
    role: str = Field('viewer', pattern=r'^(viewer|editor)$')
    allow_download: bool = True
    expires_at: Optional[str] = None
    # End-to-end encryption: recipient email -> wrapped file key JSON
    recipient_keys: Optional[Dict[str, str]] = None


class ShareFileToGroupRequest(BaseModel):
    """POST /groups/{group_id}/files — share a file with this group."""
    file_id: str
    role: str = Field('viewer', pattern=r'^(viewer|editor)$')
    allow_download: bool = True
    expires_at: Optional[str] = None
    # End-to-end encryption: recipient email -> wrapped file key JSON
    recipient_keys: Optional[Dict[str, str]] = None


# ---- Endpoints ----

@router.post("")
async def create_group_endpoint(
    request: CreateGroupRequest,
    user_id: str = Depends(get_current_user),
):
    """Create a new share group."""
    return await create_group(
        owner_id=user_id,
        name=request.name,
        description=request.description,
        icon=request.icon,
        color=request.color,
    )


@router.get("")
async def list_groups_endpoint(
    user_id: str = Depends(get_current_user),
):
    """List all groups the user owns OR joined (accepted invitations)."""
    return await get_user_groups(user_id)


@router.get("/{group_id}")
async def get_group_endpoint(
    group_id: str,
    user_id: str = Depends(get_current_user),
):
    """Get group details with members (members only)."""
    return await get_group_detail(user_id, group_id)


@router.get("/{group_id}/members")
async def list_members_endpoint(
    group_id: str,
    user_id: str = Depends(get_current_user),
):
    """GET /groups/{group_id}/members — members only."""
    return await list_group_members(user_id, group_id)


@router.post("/{group_id}/invite")
async def invite_member_endpoint(
    group_id: str,
    request: AddMemberRequest,
    user_id: str = Depends(get_current_user),
):
    """
    POST /groups/{group_id}/invite
    Send a PENDING group invitation to a registered user by email.
    The user is only added to the group after they ACCEPT.
    ANY accepted member may invite; users who are not members yet
    (pending/rejected invitations) get 403.
    """
    return await invite_member(user_id, group_id, request.email)


@router.post("/{group_id}/members")
async def add_member_endpoint(
    group_id: str,
    request: AddMemberRequest,
    user_id: str = Depends(get_current_user),
):
    """
    Add a member to a group by email — now creates an INVITATION
    (the user must Accept before becoming a member). Kept at this
    path for backward compatibility; prefer POST /groups/{id}/invite.
    """
    return await invite_member(user_id, group_id, request.email)


@router.get("/{group_id}/files")
async def get_group_files_endpoint(
    group_id: str,
    user_id: str = Depends(get_current_user),
):
    """GET /groups/{group_id}/files — list files shared with this group (members only)."""
    return await get_group_files(user_id, group_id)


@router.post("/{group_id}/files")
async def share_file_to_group_endpoint(
    group_id: str,
    request: ShareFileToGroupRequest,
    user_id: str = Depends(get_current_user),
):
    """
    POST /groups/{group_id}/files
    Share a file (owned by the caller) with this group.
    Server verifies: caller is a member of the group AND owner of the file.
    """
    return await share_file_with_group(
        user_id=user_id,
        group_id=group_id,
        file_id=request.file_id,
        role=request.role,
        allow_download=request.allow_download,
        expires_at=request.expires_at,
        recipient_keys=request.recipient_keys,
    )


@router.delete("/{group_id}/members/{member_user_id}")
async def remove_member_endpoint(
    group_id: str,
    member_user_id: str,
    user_id: str = Depends(get_current_user),
):
    """
    Remove a member from a group — or leave it yourself by passing your
    own user id. Any accepted member may remove another member; the owner
    cannot be removed (and cannot leave — delete the group instead).
    """
    return await remove_member_from_group(user_id, group_id, member_user_id)


@router.delete("/{group_id}")
async def delete_group_endpoint(
    group_id: str,
    user_id: str = Depends(get_current_user),
):
    """Delete a group."""
    return await delete_group(user_id, group_id)


@router.post("/share")
async def share_with_group_endpoint(
    request: ShareWithGroupRequest,
    user_id: str = Depends(get_current_user),
):
    """Share a file with all members of a group."""
    return await share_with_group(
        owner_id=user_id,
        file_id=request.file_id,
        group_id=request.group_id,
        role=request.role,
        allow_download=request.allow_download,
        expires_at=request.expires_at,
        recipient_keys=request.recipient_keys,
    )
