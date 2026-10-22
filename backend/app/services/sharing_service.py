"""
File Sharing Service
Complete role-based file sharing: share, revoke, update, view/download.
All operations verify authorization through the permission service.
"""
from app.database import supabase
from app.config import settings
from app.services.permission_service import (
    get_user_file_permission, get_file_role,
    require_owner, require_can_view, require_can_download,
)
from app.services.storage_service import generate_signed_url, get_user_by_email, _is_file_password_protected
from app.services.audit_service import (
    log_file_shared, log_access_revoked, log_role_changed,
    log_file_viewed, log_file_downloaded,
)
from app.services.notification_service import (
    notify_file_shared, notify_permission_changed, notify_access_revoked,
)
from fastapi import HTTPException, Response
from datetime import datetime, timezone
from typing import Optional
from urllib.parse import quote


async def share_file(owner_id: str, file_id: str, user_email: str, role: str, allow_download: bool = True, expires_at: Optional[str] = None, recipient_key: Optional[str] = None, group_id: Optional[str] = None):
    """
    Share a file with another user.
    Only the file owner (or admin) can share.
    For end-to-end encrypted files, recipient_key must contain the file
    encryption key wrapped to the recipient's X25519 public key.
    When called from a group share, group_id tags the row so the shares
    can be revoked together if the member is removed from the group.
    """
    # Verify owner
    perm = await require_owner(owner_id, file_id)

    # Validate role
    if role not in ('viewer', 'editor'):
        raise HTTPException(status_code=400, detail="Role must be 'viewer' or 'editor'")

    # Find target user
    target = await get_user_by_email(user_email)
    if not target:
        raise HTTPException(status_code=404, detail=f"User with email '{user_email}' not found")

    target_id = target['user_id']

    # Prevent self-sharing
    if target_id == owner_id:
        raise HTTPException(status_code=400, detail="Cannot share a file with yourself")

    # Encryption gate: an encrypted file can only be shared when the client
    # supplied a per-recipient wrapped key, otherwise the recipient would
    # receive an openable-looking file they can never decrypt.
    from app.services.e2e_service import e2e_enabled
    is_encrypted = False
    if e2e_enabled():
        doc_enc_res = (
            supabase.table('documents')
            .select('file_name, is_encrypted')
            .eq('document_id', file_id)
            .execute()
        )
        is_encrypted = bool(doc_enc_res.data and doc_enc_res.data[0].get('is_encrypted'))
        if is_encrypted and not recipient_key:
            raise HTTPException(
                status_code=409,
                detail=(
                    "This file is end-to-end encrypted and the recipient has no "
                    "encryption key yet. Ask them to sign in once to set up "
                    "encryption keys, then share again."
                ),
            )

    # Check if already shared
    existing = (
        supabase.table('file_shares')
        .select('id, role, is_active')
        .eq('file_id', file_id)
        .eq('shared_with_user_id', target_id)
        .execute()
    )

    if existing.data and existing.data[0].get('is_active'):
        raise HTTPException(
            status_code=409,
            detail=f"File is already shared with {user_email}. Use update to change permissions."
        )

    # Get file info for notifications
    doc_res = supabase.table('documents').select('file_name').eq('document_id', file_id).execute()
    file_name = doc_res.data[0]['file_name'] if doc_res.data else 'Unknown'

    if existing.data:
        # Reactivate / update existing share
        res = (
            supabase.table('file_shares')
            .update({
                'role': role,
                'allow_download': allow_download,
                'is_active': True,
                'revoked_at': None,
                'shared_by': owner_id,
                'updated_at': datetime.now(timezone.utc).isoformat(),
                **({'expires_at': expires_at} if expires_at else {}),
                **({'recipient_key': recipient_key} if recipient_key else {}),
                **({'group_id': group_id} if group_id else {}),
            })
            .eq('id', existing.data[0]['id'])
            .execute()
        )
        share_id = existing.data[0]['id']
    else:
        # Create new share
        insert_data = {
            'file_id': file_id,
            'owner_id': owner_id,
            'shared_with_user_id': target_id,
            'shared_by': owner_id,
            'role': role,
            'allow_download': allow_download,
        }
        if expires_at:
            insert_data['expires_at'] = expires_at
        if recipient_key:
            insert_data['recipient_key'] = recipient_key
        if group_id:
            insert_data['group_id'] = group_id
        res = (
            supabase.table('file_shares')
            .insert(insert_data)
            .execute()
        )
        share_id = res.data[0]['id'] if res.data else None

    # Audit log
    await log_file_shared(owner_id, file_id, target_id, role)

    # Notification
    await notify_file_shared(target_id, file_name, target.get('name', 'Someone'))

    return {
        "success": True,
        "message": f"File shared with {user_email} as {role}",
        "share": {
            "share_id": str(share_id),
            "file_id": file_id,
            "shared_with": {
                "id": target_id,
                "name": target.get('name', ''),
                "email": target.get('email', ''),
            },
            "role": role,
            "allow_download": allow_download,
        }
    }


async def update_share(owner_id: str, file_id: str, share_id: str, role: Optional[str] = None, allow_download: Optional[bool] = None):
    """
    Update sharing permissions for a file.
    Only the owner can update.
    """
    await require_owner(owner_id, file_id)

    # Verify the share exists and belongs to this file
    share_res = (
        supabase.table('file_shares')
        .select('*')
        .eq('id', share_id)
        .eq('file_id', file_id)
        .execute()
    )
    if not share_res.data:
        raise HTTPException(status_code=404, detail="Share not found")

    share = share_res.data[0]

    if not share.get('is_active'):
        raise HTTPException(status_code=400, detail="Cannot update a revoked share")

    update_data = {}
    old_role = share.get('role')
    new_role = role if role else old_role

    if role:
        if role not in ('viewer', 'editor'):
            raise HTTPException(status_code=400, detail="Role must be 'viewer' or 'editor'")
        update_data['role'] = role

    if allow_download is not None:
        update_data['allow_download'] = allow_download

    if not update_data:
        raise HTTPException(status_code=400, detail="No updates provided")

    update_data['updated_at'] = datetime.now(timezone.utc).isoformat()

    res = (
        supabase.table('file_shares')
        .update(update_data)
        .eq('id', share_id)
        .execute()
    )

    # Audit log if role changed
    if role and role != old_role:
        await log_role_changed(owner_id, file_id, share['shared_with_user_id'], old_role, role)

        # Notify affected user
        doc_res = supabase.table('documents').select('file_name').eq('document_id', file_id).execute()
        file_name = doc_res.data[0]['file_name'] if doc_res.data else 'Unknown'
        await notify_permission_changed(share['shared_with_user_id'], file_name, role)

    return {
        "success": True,
        "message": "Share updated successfully",
        "share": res.data[0] if res.data else share,
    }


async def revoke_share(owner_id: str, file_id: str, share_id: str):
    """
    Revoke access for a shared user.
    Soft revoke: is_active=false, revoked_at=now.
    Only the owner can revoke.
    """
    await require_owner(owner_id, file_id)

    share_res = (
        supabase.table('file_shares')
        .select('*')
        .eq('id', share_id)
        .eq('file_id', file_id)
        .execute()
    )
    if not share_res.data:
        raise HTTPException(status_code=404, detail="Share not found")

    share = share_res.data[0]

    if not share.get('is_active'):
        return {"success": True, "message": "Share was already revoked"}

    now = datetime.now(timezone.utc).isoformat()
    (
        supabase.table('file_shares')
        .update({
            'is_active': False,
            'revoked_at': now,
            'updated_at': now,
        })
        .eq('id', share_id)
        .execute()
    )

    # Audit log
    await log_access_revoked(owner_id, file_id, share['shared_with_user_id'], share['role'])

    # Notify affected user
    doc_res = supabase.table('documents').select('file_name').eq('document_id', file_id).execute()
    file_name = doc_res.data[0]['file_name'] if doc_res.data else 'Unknown'
    await notify_access_revoked(share['shared_with_user_id'], file_name)

    return {"success": True, "message": "Access revoked"}


async def leave_share(user_id: str, file_id: str):
    """
    A shared user can remove themselves from a file share.
    """
    share_res = (
        supabase.table('file_shares')
        .select('*')
        .eq('file_id', file_id)
        .eq('shared_with_user_id', user_id)
        .eq('is_active', True)
        .execute()
    )
    if not share_res.data:
        raise HTTPException(status_code=404, detail="No active share found for this file")

    share = share_res.data[0]
    now = datetime.now(timezone.utc).isoformat()

    (
        supabase.table('file_shares')
        .update({
            'is_active': False,
            'revoked_at': now,
            'updated_at': now,
        })
        .eq('id', share['id'])
        .execute()
    )

    # Audit log
    await log_access_revoked(user_id, file_id, user_id, share['role'])

    return {"success": True, "message": "You have left this shared file"}


async def get_file_shares(owner_id: str, file_id: str):
    """
    Get all shares for a file. Only the owner can see this.
    Returns owner info and shared users.
    """
    await require_owner(owner_id, file_id)

    # Get owner info
    owner_res = supabase.table('users').select('user_id, name, email').eq('user_id', owner_id).execute()
    owner_info = owner_res.data[0] if owner_res.data else {}

    # Get active shares
    shares_res = (
        supabase.table('file_shares')
        .select('*, users!shared_with_user_id(name, email)')
        .eq('file_id', file_id)
        .eq('is_active', True)
        .order('created_at', desc=True)
        .execute()
    )

    shared_users = []
    for row in (shares_res.data or []):
        user_info = row.get('users') or {}
        shared_users.append({
            "share_id": row['id'],
            "user_id": row['shared_with_user_id'],
            "name": user_info.get('name', ''),
            "email": user_info.get('email', ''),
            "role": row['role'],
            "allow_download": row.get('allow_download', True),
            "shared_at": row['created_at'],
        })

    return {
        "owner": owner_info,
        "shared_users": shared_users,
    }


async def get_shared_by_me(user_id: str):
    """
    Get files shared by the current user.
    Returns aggregated counts per file.
    """
    # Get all files owned by user that have active shares
    files_res = (
        supabase.table('documents')
        .select('document_id, file_name, file_type, file_size')
        .eq('user_id', user_id)
        .execute()
    )

    if not files_res.data:
        return []

    result = []
    for doc in files_res.data:
        shares_res = (
            supabase.table('file_shares')
            .select('id, role, shared_with_user_id, created_at, users!shared_with_user_id(name, email)')
            .eq('file_id', doc['document_id'])
            .eq('is_active', True)
            .execute()
        )
        if not shares_res.data:
            continue

        shares = shares_res.data
        viewer_count = sum(1 for s in shares if s['role'] == 'viewer')
        editor_count = sum(1 for s in shares if s['role'] == 'editor')
        last_shared = max((s['created_at'] for s in shares), default=None)

        result.append({
            "file_id": doc['document_id'],
            "file_name": doc['file_name'],
            "file_type": doc.get('file_type'),
            "file_size": doc.get('file_size'),
            "total_shared": len(shares),
            "viewer_count": viewer_count,
            "editor_count": editor_count,
            "last_shared_at": last_shared,
            "shared_users": [
                {
                    "share_id": s['id'],
                    "user_id": s['shared_with_user_id'],
                    "name": (s.get('users') or {}).get('name', ''),
                    "email": (s.get('users') or {}).get('email', ''),
                    "role": s['role'],
                    "shared_at": s['created_at'],
                }
                for s in shares
            ],
        })

    return result


async def get_shared_with_me(user_id: str):
    """
    Get files shared with the current user.
    Only returns active, non-revoked, non-expired shares.
    Includes is_encrypted + recipient_key so the client can decrypt locally.
    """
    from app.services.e2e_service import e2e_enabled
    now = datetime.now(timezone.utc)

    doc_cols = 'file_name, file_type, file_size'
    if e2e_enabled():
        doc_cols += ', is_encrypted'

    shares_res = (
        supabase.table('file_shares')
        .select(f'*, documents({doc_cols}), users!owner_id(name, email)')
        .eq('shared_with_user_id', user_id)
        .eq('is_active', True)
        .execute()
    )

    result = []
    for row in (shares_res.data or []):
        # Check revoked
        if row.get('revoked_at'):
            continue

        # Check expiry
        if row.get('expires_at'):
            exp_raw = row['expires_at']
            if isinstance(exp_raw, str):
                exp = datetime.fromisoformat(exp_raw.replace('Z', '+00:00'))
            else:
                exp = exp_raw
            if exp.tzinfo is None:
                exp = exp.replace(tzinfo=timezone.utc)
            if now > exp:
                continue

        doc_info = row.get('documents') or {}
        owner_info = row.get('users') or {}

        # Get who shared this file (shared_by or owner)
        shared_by_id = row.get('shared_by') or row['owner_id']
        shared_by_info = {}
        if shared_by_id and shared_by_id != row['owner_id']:
            sharer = supabase.table('users').select('name, email').eq('user_id', shared_by_id).execute()
            if sharer.data:
                shared_by_info = sharer.data[0]

        result.append({
            "file_id": row['file_id'],
            "file_name": doc_info.get('file_name', 'Unknown'),
            "file_type": doc_info.get('file_type'),
            "file_size": doc_info.get('file_size'),
            "is_encrypted": bool(doc_info.get('is_encrypted', False)),
            "recipient_key": row.get('recipient_key'),
            "is_password_protected": _is_file_password_protected(row['file_id']),
            "owner_id": row['owner_id'],
            "owner_name": owner_info.get('name', ''),
            "owner_email": owner_info.get('email', ''),
            "shared_by_name": shared_by_info.get('name', owner_info.get('name', '')),
            "shared_by_email": shared_by_info.get('email', owner_info.get('email', '')),
            "role": row['role'],
            "allow_download": row.get('allow_download', True),
            "share_id": row['id'],
            "shared_at": row['created_at'],
            "expires_at": row.get('expires_at'),
        })

    return result


async def get_file_view_url(user_id: str, file_id: str, access_token: str = None):
    """
    Generate a short-lived signed URL for viewing a file.
    Permission check: can_view required.
    If file is password-protected and user is NOT the owner, require access_token.
    """
    perm = await require_can_view(user_id, file_id)

    doc_res = (
        supabase.table('documents')
        .select('file_url, file_name, is_password_protected')
        .eq('document_id', file_id)
        .execute()
    )
    if not doc_res.data:
        raise HTTPException(status_code=404, detail="File not found")

    doc = doc_res.data[0]

    # If file is password-protected and user is NOT the owner, require access token
    if doc.get('is_password_protected') and not perm.is_owner:
        if not access_token:
            raise HTTPException(
                status_code=403,
                detail="This file is password-protected. Please verify the file password first."
            )
        from app.services.storage_service import verify_file_access_token
        if not verify_file_access_token(access_token, user_id, file_id):
            raise HTTPException(
                status_code=403,
                detail="Invalid or expired access token. Please verify the file password again."
            )

    signed_url = await generate_signed_url(doc['file_url'], expires_in=90)

    # Audit
    await log_file_viewed(user_id, file_id)

    return {
        "signed_url": signed_url,
        "file_name": doc.get('file_name', 'download'),
        "expires_in": 90,
    }


async def get_file_download_url(user_id: str, file_id: str, access_token: str = None):
    """
    Generate a short-lived signed URL for downloading a file.
    Permission check: can_download required (respects allow_download for viewers).
    If file is password-protected and user is NOT the owner, require access_token.
    """
    perm = await require_can_download(user_id, file_id)

    doc_res = (
        supabase.table('documents')
        .select('file_url, file_name, is_password_protected')
        .eq('document_id', file_id)
        .execute()
    )
    if not doc_res.data:
        raise HTTPException(status_code=404, detail="File not found")

    doc = doc_res.data[0]

    # If file is password-protected and user is NOT the owner, require access token
    if doc.get('is_password_protected') and not perm.is_owner:
        if not access_token:
            raise HTTPException(
                status_code=403,
                detail="This file is password-protected. Please verify the file password first."
            )
        from app.services.storage_service import verify_file_access_token
        if not verify_file_access_token(access_token, user_id, file_id):
            raise HTTPException(
                status_code=403,
                detail="Invalid or expired access token. Please verify the file password again."
            )

    signed_url = await generate_signed_url(doc['file_url'], expires_in=180)

    # Audit
    await log_file_downloaded(user_id, file_id)

    return {
        "signed_url": signed_url,
        "file_name": doc.get('file_name', 'download'),
        "expires_in": 180,
    }


async def get_file_raw_bytes(user_id: str, file_id: str, access_token: str = None, purpose: str = 'view'):
    """
    Return the raw file bytes for a user who has view/download permission.
    Mirrors get_file_view_url / get_file_download_url permission checks but
    streams bytes instead of a signed URL — used by the client to decrypt
    end-to-end encrypted files locally (only ciphertext crosses the wire
    for encrypted files).
    purpose='view'      -> requires can_view
    purpose='download'  -> requires can_download (respects allow_download)
    """
    if purpose == 'download':
        perm = await require_can_download(user_id, file_id)
        audit = log_file_downloaded
    else:
        perm = await require_can_view(user_id, file_id)
        audit = log_file_viewed

    # is_encrypted only exists after migration 006 — probe first so file
    # view/download keeps working when E2E has not been set up yet.
    from app.services.e2e_service import e2e_enabled
    doc_cols = 'file_url, file_name, file_type, is_password_protected'
    if e2e_enabled():
        doc_cols += ', is_encrypted'

    doc_res = (
        supabase.table('documents')
        .select(doc_cols)
        .eq('document_id', file_id)
        .execute()
    )
    if not doc_res.data:
        raise HTTPException(status_code=404, detail="File not found")

    doc = doc_res.data[0]

    # Password check for non-owners (same rule as signed-URL endpoints)
    if doc.get('is_password_protected') and not perm.is_owner:
        if not access_token:
            raise HTTPException(
                status_code=403,
                detail="This file is password-protected. Please verify the file password first.",
            )
        from app.services.storage_service import verify_file_access_token
        if not verify_file_access_token(access_token, user_id, file_id):
            raise HTTPException(
                status_code=403,
                detail="Invalid or expired access token. Please verify the file password again.",
            )

    try:
        file_bytes = supabase.storage.from_(
            settings.SUPABASE_STORAGE_BUCKET
        ).download(doc['file_url'])
    except HTTPException:
        raise
    except Exception as e:
        raise HTTPException(status_code=500, detail=f"Failed to download file: {str(e)}")

    await audit(user_id, file_id)

    file_name = doc.get('file_name') or 'file'
    return Response(
        content=file_bytes,
        media_type=doc.get('file_type') or 'application/octet-stream',
        headers={
            'Content-Disposition': f"attachment; filename*=UTF-8''{quote(file_name)}",
            'X-File-Name': quote(file_name),
            'X-Is-Encrypted': 'true' if doc.get('is_encrypted') else 'false',
        },
    )


async def get_encryption_public_key(email: str, current_user_id: str):
    """
    Look up a registered user's end-to-end encryption public key by exact
    email. Public keys are safe to expose — they only allow wrapping the
    file key FOR that user; nothing can be decrypted with them.
    """
    from app.services.e2e_service import e2e_enabled
    # encryption_public_key only exists after migration 006
    user_cols = 'user_id, name, email'
    if e2e_enabled():
        user_cols += ', encryption_public_key'
    res = (
        supabase.table('users')
        .select(user_cols)
        .eq('email', email.lower())
        .execute()
    )
    if not res.data:
        raise HTTPException(status_code=404, detail=f"No registered user found with email '{email}'")

    user = res.data[0]
    pubkey = user.get('encryption_public_key') if e2e_enabled() else None
    return {
        'user_id': user['user_id'],
        'name': user.get('name', ''),
        'email': user.get('email', ''),
        'encryption_public_key': pubkey,
        'encryption_ready': bool(pubkey),
    }


async def search_users(query: str, current_user_id: str):
    """
    Search registered users by email prefix.
    Does not expose sensitive fields.
    Rate-limited via middleware.
    """
    if len(query) < 2:
        raise HTTPException(status_code=400, detail="Search query must be at least 2 characters")

    res = (
        supabase.table('users')
        .select('user_id, name, email')
        .ilike('email', f'{query}%')
        .neq('user_id', current_user_id)
        .limit(10)
        .execute()
    )

    return res.data or []
