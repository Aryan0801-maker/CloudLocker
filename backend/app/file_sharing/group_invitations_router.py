"""
Group Invitations Router
GET  /group-invitations               — list my invitations (I am the receiver)
POST /group-invitations/{id}/accept   — accept a PENDING invitation
POST /group-invitations/{id}/reject   — reject a PENDING invitation

Every endpoint authenticates via the existing JWT guard
(app.middleware.auth_guard.get_current_user). The backend always
verifies that the authenticated user is the RECEIVER of the
invitation and that its status is still PENDING — client-sent
user_id/group_id values are never trusted.
"""
from typing import Optional
from fastapi import APIRouter, Depends, Query
from app.middleware.auth_guard import get_current_user
from app.services.group_service import get_invitations, respond_to_invitation

router = APIRouter(prefix="/group-invitations", tags=["group-invitations"])


@router.get("")
async def list_my_invitations_endpoint(
    status: Optional[str] = Query(None, pattern=r'^(PENDING|ACCEPTED|REJECTED)$'),
    user_id: str = Depends(get_current_user),
):
    """List invitations sent TO the authenticated user (optionally by status)."""
    return await get_invitations(user_id, status)


@router.post("/{invitation_id}/accept")
async def accept_invitation_endpoint(
    invitation_id: str,
    user_id: str = Depends(get_current_user),
):
    """Accept a PENDING invitation -> user becomes a MEMBER of the group."""
    return await respond_to_invitation(user_id, invitation_id, accept=True)


@router.post("/{invitation_id}/reject")
async def reject_invitation_endpoint(
    invitation_id: str,
    user_id: str = Depends(get_current_user),
):
    """Reject a PENDING invitation -> user stays OUTSIDE the group."""
    return await respond_to_invitation(user_id, invitation_id, accept=False)
