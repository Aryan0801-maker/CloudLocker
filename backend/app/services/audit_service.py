"""
Audit Service
Records security-sensitive operations for compliance and debugging.
Never stores passwords, JWT tokens, or sensitive auth credentials.
"""
from app.database import supabase
from typing import Optional


# Action constants
FILE_SHARED = "FILE_SHARED"
ACCESS_REVOKED = "ACCESS_REVOKED"
ROLE_CHANGED = "ROLE_CHANGED"
FILE_VIEWED = "FILE_VIEWED"
FILE_DOWNLOADED = "FILE_DOWNLOADED"
FILE_EDITED = "FILE_EDITED"
FILE_DELETED = "FILE_DELETED"
FILE_UPLOADED = "FILE_UPLOADED"
PUBLIC_LINK_ACCESSED = "PUBLIC_LINK_ACCESSED"


async def log_activity(
    performed_by: str,
    action: str,
    file_id: Optional[str] = None,
    affected_user_id: Optional[str] = None,
    old_role: Optional[str] = None,
    new_role: Optional[str] = None,
    ip_address: Optional[str] = None,
    device_info: Optional[str] = None,
):
    """Record an activity in the audit log."""
    try:
        data = {
            'performed_by': performed_by,
            'action': action,
        }
        if file_id:
            data['file_id'] = file_id
        if affected_user_id:
            data['affected_user_id'] = affected_user_id
        if old_role:
            data['old_role'] = old_role
        if new_role:
            data['new_role'] = new_role
        if ip_address:
            data['ip_address'] = ip_address
        if device_info:
            data['device_info'] = device_info

        supabase.table('file_share_activity').insert(data).execute()
    except Exception:
        pass  # Don't let audit failures break the main flow


async def log_file_shared(performed_by: str, file_id: str, affected_user_id: str, role: str):
    await log_activity(
        performed_by=performed_by,
        action=FILE_SHARED,
        file_id=file_id,
        affected_user_id=affected_user_id,
        new_role=role,
    )


async def log_access_revoked(performed_by: str, file_id: str, affected_user_id: str, old_role: str):
    await log_activity(
        performed_by=performed_by,
        action=ACCESS_REVOKED,
        file_id=file_id,
        affected_user_id=affected_user_id,
        old_role=old_role,
    )


async def log_role_changed(performed_by: str, file_id: str, affected_user_id: str, old_role: str, new_role: str):
    await log_activity(
        performed_by=performed_by,
        action=ROLE_CHANGED,
        file_id=file_id,
        affected_user_id=affected_user_id,
        old_role=old_role,
        new_role=new_role,
    )


async def log_file_viewed(performed_by: str, file_id: str):
    await log_activity(
        performed_by=performed_by,
        action=FILE_VIEWED,
        file_id=file_id,
    )


async def log_file_downloaded(performed_by: str, file_id: str):
    await log_activity(
        performed_by=performed_by,
        action=FILE_DOWNLOADED,
        file_id=file_id,
    )


async def log_file_edited(performed_by: str, file_id: str):
    await log_activity(
        performed_by=performed_by,
        action=FILE_EDITED,
        file_id=file_id,
    )


async def log_file_deleted(performed_by: str, file_id: str):
    await log_activity(
        performed_by=performed_by,
        action=FILE_DELETED,
        file_id=file_id,
    )


async def get_file_audit_logs(file_id: str, limit: int = 50):
    """Get audit logs for a specific file."""
    res = (
        supabase.table('file_share_activity')
        .select('*, users!performed_by(name, email), users!affected_user_id(name, email)')
        .eq('file_id', file_id)
        .order('created_at', desc=True)
        .limit(limit)
        .execute()
    )
    return res.data
