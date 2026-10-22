"""
File Sharing Router
Endpoints for role-based file sharing.
All endpoints verify JWT and enforce authorization via the permission service.
"""
from fastapi import APIRouter, Depends, HTTPException, Query, Response
from fastapi.responses import StreamingResponse
from typing import Optional
from pydantic import BaseModel, Field
from app.middleware.auth_guard import get_current_user
from app.database import supabase
import io
from app.schemas.file_share_schema import (
    ShareFileRequest, UpdateShareRequest, ShareFileResponse,
    FileSharesResponse, SharedByMeItem, SharedWithMeItem,
    FileViewResponse, FileDownloadResponse, FilePermissionsResponse,
    UserSearchResult, SuccessResponse,
)
from app.services.sharing_service import (
    share_file, update_share, revoke_share, leave_share,
    get_file_shares, get_shared_by_me, get_shared_with_me,
    get_file_view_url, get_file_download_url, search_users,
    get_file_raw_bytes, get_encryption_public_key,
)
from app.services.permission_service import get_user_file_permission

router = APIRouter(prefix="/files", tags=["file-sharing"])


@router.post("/{file_id}/share")
async def share_file_endpoint(
    file_id: str,
    request: ShareFileRequest,
    user_id: str = Depends(get_current_user),
):
    """
    Share a file with another user.
    Only the file owner can share.
    """
    result = await share_file(
        owner_id=user_id,
        file_id=file_id,
        user_email=request.user_email,
        role=request.role,
        allow_download=request.allow_download,
        expires_at=request.expires_at.isoformat() if request.expires_at else None,
        recipient_key=request.recipient_key,
    )
    return result


@router.patch("/{file_id}/shares/{share_id}")
async def update_share_endpoint(
    file_id: str,
    share_id: str,
    request: UpdateShareRequest,
    user_id: str = Depends(get_current_user),
):
    """
    Update sharing permissions.
    Only the owner can update.
    """
    result = await update_share(
        owner_id=user_id,
        file_id=file_id,
        share_id=share_id,
        role=request.role,
        allow_download=request.allow_download,
    )
    return result


@router.delete("/{file_id}/shares/{share_id}")
async def revoke_share_endpoint(
    file_id: str,
    share_id: str,
    user_id: str = Depends(get_current_user),
):
    """
    Revoke access for a shared user.
    Only the owner can revoke.
    """
    result = await revoke_share(owner_id=user_id, file_id=file_id, share_id=share_id)
    return result


@router.post("/{file_id}/leave")
async def leave_share_endpoint(
    file_id: str,
    user_id: str = Depends(get_current_user),
):
    """
    Remove yourself from a shared file.
    Any user can leave a file they were shared with.
    """
    result = await leave_share(user_id=user_id, file_id=file_id)
    return result


@router.get("/{file_id}/shares")
async def get_file_shares_endpoint(
    file_id: str,
    user_id: str = Depends(get_current_user),
):
    """
    Get all shares for a file.
    Only the owner can see this.
    """
    return await get_file_shares(owner_id=user_id, file_id=file_id)


@router.get("/shared-with-me")
async def shared_with_me_endpoint(
    user_id: str = Depends(get_current_user),
):
    """
    Get files shared with the current user.
    Only returns active, non-revoked shares.
    """
    return await get_shared_with_me(user_id)


@router.get("/shared-by-me")
async def shared_by_me_endpoint(
    user_id: str = Depends(get_current_user),
):
    """
    Get files shared by the current user.
    Includes aggregated viewer/editor counts.
    """
    return await get_shared_by_me(user_id)


@router.get("/{file_id}/view")
async def view_file_endpoint(
    file_id: str,
    access_token: Optional[str] = Query(None, description="Access token from password verification"),
    user_id: str = Depends(get_current_user),
):
    """
    Get a short-lived signed URL for viewing a file.
    Requires view permission.
    For password-protected files, requires valid access_token.
    """
    return await get_file_view_url(user_id, file_id, access_token=access_token)


@router.get("/{file_id}/download")
async def download_file_endpoint(
    file_id: str,
    access_token: Optional[str] = Query(None, description="Access token from password verification"),
    user_id: str = Depends(get_current_user),
):
    """
    Get a short-lived signed URL for downloading a file.
    Requires download permission (respects allow_download for viewers).
    For password-protected files, requires valid access_token.
    """
    return await get_file_download_url(user_id, file_id, access_token=access_token)


@router.get("/{file_id}/raw")
async def raw_file_endpoint(
    file_id: str,
    access_token: Optional[str] = Query(None, description="Access token from password verification"),
    user_id: str = Depends(get_current_user),
):
    """
    Get the raw file bytes (view permission).
    Used by clients to decrypt end-to-end encrypted files locally;
    only ciphertext crosses the wire for encrypted files.
    """
    return await get_file_raw_bytes(user_id, file_id, access_token=access_token, purpose='view')


@router.get("/{file_id}/raw-download")
async def raw_download_endpoint(
    file_id: str,
    access_token: Optional[str] = Query(None, description="Access token from password verification"),
    user_id: str = Depends(get_current_user),
):
    """
    Get the raw file bytes (download permission).
    Respects allow_download and the file password gate.
    """
    return await get_file_raw_bytes(user_id, file_id, access_token=access_token, purpose='download')


@router.get("/{file_id}/download-watermarked")
async def download_watermarked_endpoint(
    file_id: str,
    access_token: Optional[str] = Query(None, description="Access token from password verification"),
    user_id: str = Depends(get_current_user),
):
    """
    Download a file with an invisible watermark embedded.
    The watermark contains the recipient's email and timestamp.
    Works for PDFs and images. Other file types return original.
    """
    from app.services.permission_service import require_can_download
    from app.services.storage_service import get_file_info, _is_file_password_protected, verify_file_access_token
    from app.services.watermark_service import add_watermark, get_watermark_info
    from app.services.audit_service import log_file_downloaded
    from app.database import supabase
    from app.config import settings
    import httpx

    perm = await require_can_download(user_id, file_id)

    doc = await get_file_info(file_id)

    # Server watermarking needs plaintext — impossible for E2E-encrypted
    # files (by design). Clients detect is_encrypted and decrypt locally
    # instead; this guard prevents ever returning garbled bytes.
    if doc.get('is_encrypted'):
        raise HTTPException(
            status_code=409,
            detail="This file is end-to-end encrypted; server watermarking is not available.",
        )

    # Password check for non-owners
    if doc.get('is_password_protected') and not perm.is_owner:
        if not access_token or not verify_file_access_token(access_token, user_id, file_id):
            raise HTTPException(status_code=403, detail="Password verification required")

    # Get user email for watermark
    from app.services.storage_service import get_user_by_id
    user = await get_user_by_id(user_id)
    user_email = user.get('email', 'unknown') if user else 'unknown'

    # Download file from Supabase Storage
    try:
        storage_path = doc.get('file_url', '')
        if not storage_path:
            raise HTTPException(status_code=404, detail="File storage path not found")

        # Download the raw file bytes
        file_data = supabase.storage.from_(
            settings.SUPABASE_STORAGE_BUCKET
        ).download(storage_path)
    except HTTPException:
        raise
    except Exception as e:
        raise HTTPException(status_code=500, detail=f"Failed to download file: {str(e)}")

    # Apply watermark
    watermarked_data = add_watermark(
        file_bytes=file_data,
        user_email=user_email,
        file_type=doc.get('file_type', ''),
        content_type=doc.get('file_type', ''),
    )

    # Audit log
    await log_file_downloaded(user_id, file_id)

    # Determine content type for response
    file_type = doc.get('file_type', 'application/octet-stream')
    content_type_map = {
        'pdf': 'application/pdf',
        'jpg': 'image/jpeg', 'jpeg': 'image/jpeg',
        'png': 'image/png', 'gif': 'image/gif',
        'webp': 'image/webp',
    }
    response_content_type = content_type_map.get(
        file_type.lower().replace('.', ''),
        'application/octet-stream'
    )

    file_name = doc.get('file_name', 'download')

    return Response(
        content=watermarked_data,
        media_type=response_content_type,
        headers={
            'Content-Disposition': f'attachment; filename="{file_name}"',
            'X-Watermarked': 'true',
            'X-Watermark-User': user_email,
        }
    )


class VerifyFilePasswordRequest(BaseModel):
    password: str = Field(..., min_length=1, description="File password")


@router.post("/{file_id}/verify-password")
async def verify_file_password_endpoint(
    file_id: str,
    request: VerifyFilePasswordRequest,
    user_id: str = Depends(get_current_user),
):
    """
    Verify password for a password-protected file.
    Must have view permission. Returns a short-lived access token
    that the frontend can use to actually view/download the file.
    """
    from app.services.storage_service import verify_file_password
    result = await verify_file_password(user_id, file_id, request.password)
    return result


@router.get("/{file_id}/permissions")
async def get_permissions_endpoint(
    file_id: str,
    user_id: str = Depends(get_current_user),
):
    """
    Get the current user's permissions on a file.
    Returns a dict of boolean permission flags.
    """
    perm = await get_user_file_permission(user_id, file_id)
    if perm is None:
        return {
            "can_view": False, "can_download": False, "can_edit": False,
            "can_share": False, "can_delete": False, "can_manage_permissions": False,
        }
    return perm.to_dict()


@router.get("/{file_id}/sharing-info")
async def get_sharing_info_endpoint(
    file_id: str,
    user_id: str = Depends(get_current_user),
):
    """
    Get sharing info for a file: who shared it and who it's shared with.
    Any user with view access can see this.
    """
    from app.services.permission_service import require_can_view
    await require_can_view(user_id, file_id)

    # Get file info to find owner
    doc_res = supabase.table('documents').select('user_id, file_name').eq('document_id', file_id).execute()
    if not doc_res.data:
        raise HTTPException(status_code=404, detail="File not found")

    owner_id = doc_res.data[0]['user_id']

    # Get owner info
    owner_res = supabase.table('users').select('user_id, name, email').eq('user_id', owner_id).execute()
    owner_info = owner_res.data[0] if owner_res.data else {}

    # Get all active shares (without ambiguous embed)
    shares_res = (
        supabase.table('file_shares')
        .select('id, role, shared_with_user_id, shared_by, created_at')
        .eq('file_id', file_id)
        .eq('is_active', True)
        .execute()
    )

    # Fetch user info separately to avoid ambiguous foreign key
    shared_with = []
    for row in (shares_res.data or []):
        uid = row['shared_with_user_id']
        user_res = supabase.table('users').select('name, email').eq('user_id', uid).execute()
        user_info = user_res.data[0] if user_res.data else {}
        shared_with.append({
            'user_id': uid,
            'name': user_info.get('name', ''),
            'email': user_info.get('email', ''),
            'role': row['role'],
            'shared_at': row['created_at'],
        })

    # Determine who shared this file with the current user
    shared_by_user = None
    for row in (shares_res.data or []):
        if row['shared_with_user_id'] == user_id:
            shared_by_id = row.get('shared_by') or owner_id
            if shared_by_id != user_id:
                sharer_res = supabase.table('users').select('name, email').eq('user_id', shared_by_id).execute()
                if sharer_res.data:
                    shared_by_user = sharer_res.data[0]
            break

    return {
        'file_id': file_id,
        'file_name': doc_res.data[0].get('file_name', ''),
        'owner': {
            'user_id': owner_info.get('user_id', owner_id),
            'name': owner_info.get('name', ''),
            'email': owner_info.get('email', ''),
        },
        'shared_by': shared_by_user,
        'shared_with': shared_with,
        'total_shared': len(shared_with),
    }


@router.get("/users/search")
async def search_users_endpoint(
    email: str = Query(..., min_length=2, description="Email prefix to search"),
    user_id: str = Depends(get_current_user),
):
    """
    Search registered users by email prefix.
    Rate-limited. Does not expose sensitive fields.
    """
    return await search_users(email, user_id)


@router.get("/users/encryption-key")
async def encryption_key_endpoint(
    email: str = Query(..., min_length=3, description="Exact email of the user"),
    user_id: str = Depends(get_current_user),
):
    """
    Look up a registered user's end-to-end encryption public key.
    Needed by the owner before sharing an encrypted file, so the file
    key can be wrapped to that recipient (X25519).
    """
    return await get_encryption_public_key(email, user_id)


@router.get("/{file_id}/access-trail")
async def access_trail_endpoint(
    file_id: str,
    user_id: str = Depends(get_current_user),
):
    """
    Full access trail for a file — owner-only.
    Who it was shared with, who viewed it, who downloaded a (watermarked)
    copy, and whose access was revoked/changed. Powers the sharing-status
    panel in the share dialog so the owner can spot access from users they
    don't recognize. Every recipient download embeds that recipient's email
    + timestamp as an invisible watermark, so a leaked copy can be matched
    back to these events.
    """
    from app.services.permission_service import require_owner
    await require_owner(user_id, file_id)

    res = (
        supabase.table('file_share_activity')
        .select('id, action, performed_by, affected_user_id, old_role, new_role, created_at')
        .eq('file_id', file_id)
        .order('created_at', desc=True)
        .limit(30)
        .execute()
    )
    rows = res.data or []

    # Resolve user info in one query using explicit ids — avoids the
    # ambiguous-relationship error (PGRST201) between this table and users.
    ids = set()
    for row in rows:
        if row.get('performed_by'):
            ids.add(row['performed_by'])
        if row.get('affected_user_id'):
            ids.add(row['affected_user_id'])

    users_by_id = {}
    if ids:
        ures = (
            supabase.table('users')
            .select('user_id, name, email')
            .in_('user_id', list(ids))
            .execute()
        )
        for u in (ures.data or []):
            users_by_id[u['user_id']] = u

    def _person(uid):
        if not uid:
            return None
        u = users_by_id.get(uid) or {}
        return {'name': u.get('name', ''), 'email': u.get('email', '')}

    events = [
        {
            'id': row.get('id'),
            'action': row.get('action', ''),
            'actor': _person(row.get('performed_by')),
            'affected': _person(row.get('affected_user_id')),
            'old_role': row.get('old_role'),
            'new_role': row.get('new_role'),
            'created_at': row.get('created_at'),
        }
        for row in rows
    ]
    return {'file_id': file_id, 'events': events}
