"""
Central Permission Service
All authorization logic lives here. No duplicate checks across endpoints.
Permission hierarchy: owner > editor > viewer
Uses explicit permission checks rather than just role-level comparison.
"""
from app.database import supabase
from fastapi import HTTPException
from typing import Optional, Dict
from datetime import datetime, timezone


# Permission matrix: role -> set of allowed actions
PERMISSION_MATRIX = {
    "owner": {
        "view", "download", "edit", "share", "delete",
        "manage_permissions", "replace_file", "rename", "update_metadata"
    },
    "editor": {
        "view", "download", "edit", "update_metadata"
    },
    "viewer": {
        "view", "preview",
        # download is listed here so has_permission can gate it on the
        # share's allow_download toggle (viewer + allow_download=True)
        "download",
    },
}


class FilePermission:
    """Represents a user's permission on a specific file."""

    def __init__(
        self,
        user_id: str,
        file_id: str,
        role: str,
        allow_download: bool = True,
        is_owner: bool = False,
        share_id: Optional[str] = None,
    ):
        self.user_id = user_id
        self.file_id = file_id
        self.role = role
        self.allow_download = allow_download
        self.is_owner = is_owner
        self.share_id = share_id

    def has_permission(self, action: str) -> bool:
        """Check if this permission grants a specific action."""
        if self.role == "owner":
            return True

        allowed = PERMISSION_MATRIX.get(self.role, set())
        if action in allowed:
            # Viewer downloads are gated by the share's allow_download toggle;
            # editors always may download (matches get_file_permissions_dict).
            if action == "download" and self.role == "viewer":
                return self.allow_download
            return True
        return False

    def to_dict(self) -> Dict:
        return {
            "can_view": self.has_permission("view"),
            "can_download": self.has_permission("download"),
            "can_edit": self.has_permission("edit"),
            "can_share": self.has_permission("share"),
            "can_delete": self.has_permission("delete"),
            "can_manage_permissions": self.has_permission("manage_permissions"),
        }


async def _group_share_for_user(user_id: str, file_id: str) -> Optional[Dict]:
    """
    Group-based access (server-side membership check):
    If the file is associated with one or more groups via group_files and
    the user is an accepted MEMBER of at least one of those groups,
    return that group_files row (role + allow_download). Otherwise None.

    A user with only a PENDING or REJECTED invitation is NOT in
    share_group_members, so this returns None -> no access.
    """
    gf_res = (
        supabase.table('group_files')
        .select('group_id, role, allow_download')
        .eq('file_id', file_id)
        .execute()
    )
    if not gf_res.data:
        return None

    mem_res = (
        supabase.table('share_group_members')
        .select('group_id')
        .eq('user_id', user_id)
        .execute()
    )
    if not mem_res.data:
        return None

    member_groups = {m['group_id'] for m in mem_res.data}
    rows = [r for r in gf_res.data if r['group_id'] in member_groups]
    if not rows:
        return None

    # Most permissive grant wins across the user's groups
    rows.sort(key=lambda r: (r.get('role') == 'editor', r.get('allow_download', True)), reverse=True)
    return rows[0]


async def get_file_role(user_id: str, file_id: str) -> Optional[str]:
    """
    Determine a user's role on a file.
    Returns: 'owner', 'editor', 'viewer', or None (unauthorized).
    """
    # Check if user is the owner
    doc_res = (
        supabase.table('documents')
        .select('user_id')
        .eq('document_id', file_id)
        .execute()
    )
    if doc_res.data and doc_res.data[0]['user_id'] == user_id:
        return 'owner'

    # Check file_shares table for editor/viewer role
    share_res = (
        supabase.table('file_shares')
        .select('role, allow_download, id, is_active, revoked_at, expires_at')
        .eq('file_id', file_id)
        .eq('shared_with_user_id', user_id)
        .eq('is_active', True)
        .execute()
    )
    if share_res.data:
        share = share_res.data[0]

        # Direct share revoked or expired -> fall through to the group check
        # below (group membership is an independent access path).
        revoked = bool(share.get('revoked_at'))
        expired = False
        if share.get('expires_at'):
            exp = datetime.fromisoformat(share['expires_at'].replace('Z', '+00:00'))
            expired = datetime.now(timezone.utc) > exp

        if not revoked and not expired:
            return share['role']

    # No direct share -> maybe the file was shared with a group the user belongs to
    group_grant = await _group_share_for_user(user_id, file_id)
    if group_grant:
        return group_grant.get('role') or 'viewer'

    return None


async def get_user_file_permission(user_id: str, file_id: str) -> Optional[FilePermission]:
    """
    Get comprehensive permission object for a user on a file.
    Returns None if user has no access.
    """
    role = await get_file_role(user_id, file_id)
    if role is None:
        return None

    is_owner = (role == 'owner')
    allow_download = True
    share_id = None

    if not is_owner:
        share_res = (
            supabase.table('file_shares')
            .select('allow_download, id')
            .eq('file_id', file_id)
            .eq('shared_with_user_id', user_id)
            .eq('is_active', True)
            .execute()
        )
        if share_res.data:
            allow_download = share_res.data[0].get('allow_download', True)
            share_id = share_res.data[0].get('id')
        else:
            # Access may come from group membership (group_files) instead
            group_grant = await _group_share_for_user(user_id, file_id)
            if group_grant:
                allow_download = group_grant.get('allow_download', True)

    return FilePermission(
        user_id=user_id,
        file_id=file_id,
        role=role,
        allow_download=allow_download,
        is_owner=is_owner,
        share_id=share_id,
    )


async def check_file_permission(user_id: str, file_id: str, action: str) -> FilePermission:
    """
    Check if user has a specific permission on a file.
    Raises HTTPException 403 if not authorized.
    Returns the FilePermission object if authorized.
    """
    perm = await get_user_file_permission(user_id, file_id)
    if perm is None:
        raise HTTPException(
            status_code=403,
            detail="You do not have access to this file"
        )
    if not perm.has_permission(action):
        raise HTTPException(
            status_code=403,
            detail=f"You do not have '{action}' permission on this file"
        )
    return perm


async def require_owner(user_id: str, file_id: str) -> FilePermission:
    """Ensure the user is the file owner. Raises 403 otherwise."""
    perm = await check_file_permission(user_id, file_id, "view")
    if not perm.is_owner:
        raise HTTPException(
            status_code=403,
            detail="Only the file owner can perform this action"
        )
    return perm


async def require_can_view(user_id: str, file_id: str) -> FilePermission:
    return await check_file_permission(user_id, file_id, "view")


async def require_can_download(user_id: str, file_id: str) -> FilePermission:
    return await check_file_permission(user_id, file_id, "download")


async def require_can_edit(user_id: str, file_id: str) -> FilePermission:
    return await check_file_permission(user_id, file_id, "edit")


async def require_can_share(user_id: str, file_id: str) -> FilePermission:
    return await check_file_permission(user_id, file_id, "share")


async def require_can_delete(user_id: str, file_id: str) -> FilePermission:
    return await check_file_permission(user_id, file_id, "delete")


async def require_can_manage_permissions(user_id: str, file_id: str) -> FilePermission:
    return await check_file_permission(user_id, file_id, "manage_permissions")


def get_file_permissions_dict(role: str, allow_download: bool = True) -> Dict:
    """Get a permissions dictionary for a given role."""
    is_owner = role == "owner"
    return {
        "can_view": True,
        "can_download": is_owner or (role == "editor") or (role == "viewer" and allow_download),
        "can_edit": is_owner or role == "editor",
        "can_share": is_owner,
        "can_delete": is_owner,
        "can_manage_permissions": is_owner,
    }
