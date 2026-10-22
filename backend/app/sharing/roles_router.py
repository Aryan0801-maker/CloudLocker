from fastapi import APIRouter, Depends
from app.sharing.roles_schemas import (
    RoleAssignRequest,
    RoleResponse,
    UserRoleResponse,
    DocumentRolesResponse,
)
from app.sharing.roles_service import (
    get_all_roles,
    get_document_roles,
    assign_role_to_user,
    remove_role_from_user,
)
from app.middleware.auth_guard import get_current_user
from typing import List

router = APIRouter(prefix="/roles", tags=["roles"])


@router.get("/", response_model=List[RoleResponse])
async def list_roles(user_id: str = Depends(get_current_user)):
    """Get all available roles in the system (authenticated users only)."""
    return await get_all_roles()


@router.get("/document/{document_id}", response_model=DocumentRolesResponse)
async def list_document_roles(document_id: str, user_id: str = Depends(get_current_user)):
    """Get all user role assignments for a specific document (owner only)."""
    roles = await get_document_roles(document_id, user_id)
    return DocumentRolesResponse(
        document_id=document_id,
        roles=roles,
    )


@router.post("/assign", response_model=UserRoleResponse)
async def assign_role(request: RoleAssignRequest, user_id: str = Depends(get_current_user)):
    """
    Assign a role to a user on a document.
    
    Role hierarchy:
    - **viewer**: Can view the document
    - **editor**: Can view and edit the document
    - **admin**: Full access including sharing with others
    """
    result = await assign_role_to_user(
        granter_id=user_id,
        document_id=str(request.document_id),
        user_email=request.user_email,
        role_name=request.role_name,
    )
    return UserRoleResponse(**result)


@router.delete("/document/{document_id}/user/{target_user_id}")
async def remove_role(
    document_id: str,
    target_user_id: str,
    user_id: str = Depends(get_current_user),
):
    """Remove a user's role from a document."""
    return await remove_role_from_user(user_id, document_id, target_user_id)
