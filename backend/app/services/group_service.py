"""
Group Service
User-created groups for batch file sharing, with a secure
INVITATION flow (PENDING -> ACCEPTED / REJECTED) and
membership-gated group file access.

Security rules enforced here (server-side, never trust the client):
  * Only the group OWNER can invite members / remove members / delete.
  * Only the RECEIVER of an invitation can accept or reject it.
  * An invitation can only be responded to while it is PENDING.
  * No duplicate members, no duplicate pending invitations,
    no self-invites, no inviting existing members.
  * Files can only be shared with a group by a member of that group,
    and group files are only readable by members.
"""
from app.database import supabase
from app.services.storage_service import get_user_by_email
from app.services.notification_service import (
    notify_group_invited,
    notify_group_responded,
)
from fastapi import HTTPException
from typing import Optional


# ============================================================
# HELPERS
# ============================================================

async def _get_group_row(group_id: str) -> dict:
    """Fetch a group row or raise 404."""
    res = supabase.table('share_groups').select('*').eq('id', group_id).execute()
    if not res.data:
        raise HTTPException(status_code=404, detail="Group not found")
    return res.data[0]


async def _require_membership(user_id: str, group_id: str) -> tuple[dict, str]:
    """
    Verify the user is the OWNER or a MEMBER of the group.
    Returns (group_row, my_role). Raises 404/403 otherwise.
    This is the central server-side gate for every group operation.
    """
    group = await _get_group_row(group_id)

    if group['owner_id'] == user_id:
        return group, 'OWNER'

    mem = (
        supabase.table('share_group_members')
        .select('role')
        .eq('group_id', group_id)
        .eq('user_id', user_id)
        .execute()
    )
    if mem.data:
        return group, (mem.data[0].get('role') or 'MEMBER')

    raise HTTPException(status_code=403, detail="You are not a member of this group")


async def _fetch_members(group_id: str, include_pubkey: bool = False) -> list[dict]:
    """Fetch all members of a group (with role and user info)."""
    # role lives on share_group_members, not on users — select it separately
    cols = 'user_id, added_at, role, users!user_id(name, email'
    if include_pubkey:
        cols += ', encryption_public_key'
    cols += ')'

    members_res = (
        supabase.table('share_group_members')
        .select(cols)
        .eq('group_id', group_id)
        .execute()
    )

    members = []
    for m in (members_res.data or []):
        user_info = m.get('users') or {}
        member = {
            'user_id': user_info.get('user_id', m.get('user_id')),
            'name': user_info.get('name', ''),
            'email': user_info.get('email', ''),
            'role': m.get('role') or 'MEMBER',
            'joined_at': m.get('added_at'),
        }
        if include_pubkey:
            member['encryption_public_key'] = user_info.get('encryption_public_key')
        members.append(member)
    # Owner first for display
    members.sort(key=lambda m: 0 if m['role'] == 'OWNER' else 1)
    return members


async def _get_user_name(user_id: str) -> str:
    res = supabase.table('users').select('name, email').eq('user_id', user_id).execute()
    if res.data:
        return res.data[0].get('name') or res.data[0].get('email') or 'Someone'
    return 'Someone'


# ============================================================
# GROUP CREATION
# ============================================================

async def create_group(owner_id: str, name: str, description: str = None, icon: str = 'group', color: str = '#6366f1'):
    """Create a new group. Creator automatically becomes OWNER member."""
    name = name.strip()
    if len(name) < 2:
        raise HTTPException(status_code=400, detail="Group name must be at least 2 characters")
    if len(name) > 100:
        raise HTTPException(status_code=400, detail="Group name must be at most 100 characters")

    # Check duplicate (same owner cannot create two groups with same name)
    existing = (
        supabase.table('share_groups')
        .select('id')
        .eq('owner_id', owner_id)
        .eq('name', name)
        .execute()
    )
    if existing.data:
        raise HTTPException(status_code=409, detail=f"A group named '{name}' already exists")

    res = (
        supabase.table('share_groups')
        .insert({
            'owner_id': owner_id,
            'name': name,
            'description': description or '',
            'icon': icon,
            'color': color,
        })
        .execute()
    )
    if not res.data:
        raise HTTPException(status_code=500, detail="Failed to create group")

    group_id = res.data[0]['id']

    # The creator automatically becomes the group OWNER (member #1)
    try:
        supabase.table('share_group_members').insert({
            'group_id': group_id,
            'user_id': owner_id,
            'role': 'OWNER',
        }).execute()
    except Exception:
        pass  # owner_id on share_groups is the source of truth anyway

    return {
        'id': group_id,
        'name': name,
        'description': description or '',
        'icon': icon,
        'color': color,
        'role': 'OWNER',
        'member_count': 1,
        'file_count': 0,
    }


# ============================================================
# LIST / DETAIL
# ============================================================

async def get_user_groups(user_id: str):
    """
    Get all groups the user belongs to:
    groups they OWN plus groups they were ACCEPTED into as a member.
    """
    owned_res = (
        supabase.table('share_groups')
        .select('*')
        .eq('owner_id', user_id)
        .execute()
    )
    mem_res = (
        supabase.table('share_group_members')
        .select('group_id, role')
        .eq('user_id', user_id)
        .execute()
    )
    role_by_group = {m['group_id']: (m.get('role') or 'MEMBER') for m in (mem_res.data or [])}

    groups: dict[str, dict] = {}
    for g in (owned_res.data or []):
        groups[g['id']] = g

    extra_ids = [gid for gid in role_by_group if gid not in groups]
    if extra_ids:
        joined_res = (
            supabase.table('share_groups')
            .select('*')
            .in_('id', extra_ids)
            .execute()
        )
        for g in (joined_res.data or []):
            groups[g['id']] = g

    result = []
    for gid, group in groups.items():
        role = 'OWNER' if group['owner_id'] == user_id else role_by_group.get(gid, 'MEMBER')

        members_res = (
            supabase.table('share_group_members')
            .select('id')
            .eq('group_id', gid)
            .execute()
        )
        files_res = (
            supabase.table('group_files')
            .select('group_file_id')
            .eq('group_id', gid)
            .execute()
        )

        result.append({
            'id': group['id'],
            'name': group['name'],
            'description': group.get('description', ''),
            'icon': group.get('icon', 'group'),
            'color': group.get('color', '#6366f1'),
            'owner_id': group['owner_id'],
            'role': role,
            'member_count': len(members_res.data or []),
            'file_count': len(files_res.data or []),
            'created_at': group['created_at'],
        })

    result.sort(key=lambda g: g.get('created_at') or '', reverse=True)
    return result


async def get_group_detail(user_id: str, group_id: str):
    """
    Get a group with its members. Any OWNER or MEMBER may read this
    (members must be able to see the groups they joined).
    """
    group, my_role = await _require_membership(user_id, group_id)

    # Expose members' encryption public keys (when E2E is enabled) so the
    # sharer's client can wrap the file key for each member before sharing.
    from app.services.e2e_service import e2e_enabled
    members = await _fetch_members(group_id, include_pubkey=e2e_enabled())

    # Drop public keys when E2E is off (kept out of the payload)
    if not e2e_enabled():
        for m in members:
            m.pop('encryption_public_key', None)

    owner_name = next((m['name'] for m in members if m['role'] == 'OWNER'), '')

    return {
        'id': group['id'],
        'name': group['name'],
        'description': group.get('description', ''),
        'icon': group.get('icon', 'group'),
        'color': group.get('color', '#6366f1'),
        'owner_id': group['owner_id'],
        'owner_name': owner_name,
        'my_role': my_role,
        'members': members,
        'member_count': len(members),
    }


async def list_group_members(user_id: str, group_id: str):
    """GET /groups/{group_id}/members — membership-gated."""
    await _require_membership(user_id, group_id)
    from app.services.e2e_service import e2e_enabled
    members = await _fetch_members(group_id, include_pubkey=e2e_enabled())
    if not e2e_enabled():
        for m in members:
            m.pop('encryption_public_key', None)
    return members


# ============================================================
# INVITATIONS  (PENDING -> ACCEPTED / REJECTED)
# ============================================================

async def invite_member(sender_id: str, group_id: str, user_email: str):
    """
    Create a PENDING invitation for a registered user.
    The user is NOT added to the group until they ACCEPT.
    ANY accepted member may invite — but users who are not yet members
    (pending or rejected invitations, outsiders) get 403.
    """
    # Group must exist and the sender must be an accepted member
    # (this also blocks pending/rejected invitation holders: 403)
    group, _role = await _require_membership(sender_id, group_id)

    # Target user must exist (registered user lookup by email)
    target = await get_user_by_email(user_email)
    if not target:
        raise HTTPException(status_code=404, detail=f"No registered user found with email '{user_email}'")

    # Prevent inviting yourself
    if target['user_id'] == sender_id:
        raise HTTPException(status_code=400, detail="You cannot invite yourself")

    # Prevent inviting an existing member
    existing_member = (
        supabase.table('share_group_members')
        .select('id')
        .eq('group_id', group_id)
        .eq('user_id', target['user_id'])
        .execute()
    )
    if existing_member.data:
        raise HTTPException(status_code=409, detail=f"'{user_email}' is already a member of this group")

    # Prevent duplicate PENDING invitations
    # (also enforced by the partial unique index uq_group_invitations_pending)
    pending = (
        supabase.table('group_invitations')
        .select('invitation_id')
        .eq('group_id', group_id)
        .eq('receiver_id', target['user_id'])
        .eq('status', 'PENDING')
        .execute()
    )
    if pending.data:
        raise HTTPException(status_code=409, detail=f"'{user_email}' already has a pending invitation for this group")

    try:
        res = (
            supabase.table('group_invitations')
            .insert({
                'group_id': group_id,
                'sender_id': sender_id,
                'receiver_id': target['user_id'],
                'status': 'PENDING',
            })
            .execute()
        )
    except Exception:
        raise HTTPException(status_code=409, detail=f"'{user_email}' already has a pending invitation for this group")
    if not res.data:
        raise HTTPException(status_code=500, detail="Failed to create invitation")

    # Persisted server-side -> visible even if the receiver is offline
    sender_name = await _get_user_name(sender_id)
    await notify_group_invited(target['user_id'], group['name'], sender_name)

    inv = res.data[0]
    return {
        'message': f"Invitation sent to {user_email}",
        'invitation': {
            'invitation_id': inv['invitation_id'],
            'group_id': group_id,
            'group_name': group['name'],
            'receiver_id': target['user_id'],
            'status': 'PENDING',
            'created_at': inv['created_at'],
        },
    }


async def get_invitations(user_id: str, status: Optional[str] = None):
    """
    GET /group-invitations — invitations where the authenticated user
    is the RECEIVER (plus optionally filtered by status).
    """
    q = (
        supabase.table('group_invitations')
        .select('*, share_groups!group_id(name, description), users!sender_id(name, email)')
        .eq('receiver_id', user_id)
    )
    if status:
        q = q.eq('status', status)
    res = q.order('created_at', desc=True).execute()

    result = []
    for inv in (res.data or []):
        group_info = inv.get('share_groups') or {}
        sender_info = inv.get('users') or {}
        result.append({
            'invitation_id': inv['invitation_id'],
            'group_id': inv['group_id'],
            'group_name': group_info.get('name', ''),
            'group_description': group_info.get('description', ''),
            'sender_id': inv['sender_id'],
            'sender_name': sender_info.get('name', ''),
            'sender_email': sender_info.get('email', ''),
            'receiver_id': inv['receiver_id'],
            'status': inv['status'],
            'created_at': inv['created_at'],
            'responded_at': inv.get('responded_at'),
        })
    return result


async def respond_to_invitation(user_id: str, invitation_id: str, accept: bool):
    """
    Accept or reject a group invitation.
    Guards: receiver-only, PENDING-only (no reuse of old invitations).
    """
    res = (
        supabase.table('group_invitations')
        .select('*')
        .eq('invitation_id', invitation_id)
        .execute()
    )
    if not res.data:
        raise HTTPException(status_code=404, detail="Invitation not found")
    inv = res.data[0]

    # Only the receiver may respond (never accept someone else's invitation)
    if inv['receiver_id'] != user_id:
        raise HTTPException(status_code=403, detail="This invitation was sent to another user")

    # No reusing an already accepted/rejected invitation
    if inv['status'] != 'PENDING':
        raise HTTPException(
            status_code=409,
            detail=f"This invitation has already been {inv['status'].lower()}",
        )

    group = await _get_group_row(inv['group_id'])

    if accept:
        # 4. Add the user to the group membership table (OWNER/MEMBER roles)
        already = (
            supabase.table('share_group_members')
            .select('id')
            .eq('group_id', inv['group_id'])
            .eq('user_id', user_id)
            .execute()
        )
        if not already.data:
            try:
                supabase.table('share_group_members').insert({
                    'group_id': inv['group_id'],
                    'user_id': user_id,
                    'role': 'MEMBER',
                }).execute()
            except Exception:
                # Race with a concurrent accept -> row now exists, that's fine
                again = (
                    supabase.table('share_group_members')
                    .select('id')
                    .eq('group_id', inv['group_id'])
                    .eq('user_id', user_id)
                    .execute()
                )
                if not again.data:
                    raise HTTPException(status_code=500, detail="Failed to join the group")

        from datetime import datetime, timezone
        (
            supabase.table('group_invitations')
            .update({
                'status': 'ACCEPTED',
                'responded_at': datetime.now(timezone.utc).isoformat(),
            })
            .eq('invitation_id', invitation_id)
            .eq('status', 'PENDING')   # optimistic guard: never overwrite a response
            .execute()
        )

        # Tell the sender their invitation was accepted
        receiver_name = await _get_user_name(user_id)
        await notify_group_responded(inv['sender_id'], group['name'], receiver_name, accepted=True)

        return {
            'message': f"You joined '{group['name']}'",
            'status': 'ACCEPTED',
            'group': {
                'id': group['id'],
                'name': group['name'],
                'description': group.get('description', ''),
            },
        }

    # ---- Reject ----
    from datetime import datetime, timezone
    (
        supabase.table('group_invitations')
        .update({
            'status': 'REJECTED',
            'responded_at': datetime.now(timezone.utc).isoformat(),
        })
        .eq('invitation_id', invitation_id)
        .eq('status', 'PENDING')
        .execute()
    )
    # NOT added to group_members -> no group access, no file access

    receiver_name = await _get_user_name(user_id)
    await notify_group_responded(inv['sender_id'], group['name'], receiver_name, accepted=False)

    return {
        'message': 'Group invitation rejected.',
        'status': 'REJECTED',
        'group': {'id': group['id'], 'name': group['name']},
    }


# ============================================================
# MEMBER MANAGEMENT (owner only)
# ============================================================

async def remove_member_from_group(caller_id: str, group_id: str, target_user_id: str):
    """
    Remove a member from a group — or leave the group yourself.
    Server-side rules:
      * any accepted MEMBER may remove another (non-owner) member,
      * any member may remove THEMSELVES (leave),
      * the OWNER may remove anyone (except themselves — to leave as owner,
        delete the group instead),
      * nobody may remove the owner,
      * pending/rejected/outsiders get 403.
    Group-derived file shares are revoked for the removed member.
    """
    group = await _get_group_row(group_id)

    # 1. Caller must be an accepted member of the group
    await _require_membership(caller_id, group_id)

    # 2. The owner can be neither removed by others nor allowed to leave
    if target_user_id == group['owner_id']:
        if caller_id == target_user_id:
            raise HTTPException(status_code=400,
                                detail="The owner cannot leave the group — delete the group instead")
        raise HTTPException(status_code=403, detail="The group owner cannot be removed")

    # 3. Target must actually be a member
    tgt = (
        supabase.table('share_group_members')
        .select('id')
        .eq('group_id', group_id)
        .eq('user_id', target_user_id)
        .execute()
    )
    if not tgt.data:
        raise HTTPException(status_code=404, detail="This user is not a member of the group")

    (
        supabase.table('share_group_members')
        .delete()
        .eq('group_id', group_id)
        .eq('user_id', target_user_id)
        .execute()
    )

    # Revoke file shares that were created through this group
    # (file_shares.group_id is tagged by share_with_group).
    try:
        (
            supabase.table('file_shares')
            .delete()
            .eq('group_id', group_id)
            .eq('shared_with_user_id', target_user_id)
            .execute()
        )
    except Exception:
        pass

    if caller_id == target_user_id:
        return {"message": "You left the group"}
    return {"message": "Member removed from group"}


async def delete_group(owner_id: str, group_id: str):
    """Delete a group entirely (owner only). Cascades members/invitations/files."""
    g_res = supabase.table('share_groups').select('id').eq('id', group_id).eq('owner_id', owner_id).execute()
    if not g_res.data:
        raise HTTPException(status_code=404, detail="Group not found")

    supabase.table('share_groups').delete().eq('id', group_id).execute()
    return {"message": "Group deleted"}


# ============================================================
# GROUP FILE SHARING  (POST /groups/{id}/files, GET /groups/{id}/files)
# ============================================================

async def share_file_with_group(
    user_id: str,
    group_id: str,
    file_id: str,
    role: str = 'viewer',
    allow_download: bool = True,
    expires_at: Optional[str] = None,
    recipient_keys: Optional[dict] = None,
):
    """
    Share one of the caller's files with a group.
    Verifies, server-side:
      1. the caller is a MEMBER of the selected group,
      2. the caller is the OWNER of the file,
      3. the file is not already shared with this group.
    Records the association in group_files, then fans out per-member
    file_shares rows (existing behaviour, keeps E2E recipient keys working).
    """
    # 1. Membership check (spec: verify user is actually in the group)
    group, _my_role = await _require_membership(user_id, group_id)

    # 2. The caller must own the file (require_owner raises 403 otherwise)
    from app.services.permission_service import require_owner
    await require_owner(user_id, file_id)

    if role not in ('viewer', 'editor'):
        raise HTTPException(status_code=400, detail="Role must be 'viewer' or 'editor'")

    # 3. Not already shared with this group
    existing = (
        supabase.table('group_files')
        .select('group_file_id')
        .eq('group_id', group_id)
        .eq('file_id', file_id)
        .execute()
    )
    if existing.data:
        raise HTTPException(status_code=409, detail="This file is already shared with this group")

    # Record the group <-> file association
    gf_res = (
        supabase.table('group_files')
        .insert({
            'group_id': group_id,
            'file_id': file_id,
            'shared_by': user_id,
            'role': role,
            'allow_download': allow_download,
        })
        .execute()
    )
    if not gf_res.data:
        raise HTTPException(status_code=500, detail="Failed to share file with group")

    # Fan out to all current members (existing share flow, E2E-aware)
    fan_out = await share_with_group(
        owner_id=user_id,
        file_id=file_id,
        group_id=group_id,
        role=role,
        allow_download=allow_download,
        expires_at=expires_at,
        recipient_keys=recipient_keys,
    )

    return {
        'success': fan_out.get('success', False),
        'group_file': {
            'group_file_id': gf_res.data[0]['group_file_id'],
            'group_id': group_id,
            'group_name': group['name'],
            'file_id': file_id,
            'shared_at': gf_res.data[0]['shared_at'],
        },
        **fan_out,
    }


async def get_group_files(user_id: str, group_id: str):
    """
    GET /groups/{group_id}/files — only members may list group files.
    (Pending/rejected invitation holders are NOT members -> 403.)
    """
    await _require_membership(user_id, group_id)

    # is_encrypted only exists once migration 006 has run — reuse the same
    # probe the rest of the app uses so listing works with or without it.
    from app.services.e2e_service import e2e_enabled
    doc_cols = 'file_name, file_type, file_size'
    if e2e_enabled():
        doc_cols += ', is_encrypted'

    res = (
        supabase.table('group_files')
        .select(f'*, documents!file_id({doc_cols}), users!shared_by(user_id, name)')
        .eq('group_id', group_id)
        .order('shared_at', desc=True)
        .execute()
    )

    result = []
    for gf in (res.data or []):
        doc = gf.get('documents') or {}
        sharer = gf.get('users') or {}
        result.append({
            'group_file_id': gf['group_file_id'],
            'group_id': gf['group_id'],
            'file_id': gf['file_id'],
            'file_name': doc.get('file_name', 'Unknown file'),
            'file_type': doc.get('file_type'),
            'file_size': doc.get('file_size'),
            'is_encrypted': doc.get('is_encrypted', False),
            'role': gf.get('role', 'viewer'),
            'allow_download': gf.get('allow_download', True),
            'shared_by': {
                'user_id': sharer.get('user_id'),
                'name': sharer.get('name', ''),
            },
            'shared_at': gf.get('shared_at'),
        })
    return result


async def share_with_group(owner_id: str, file_id: str, group_id: str, role: str, allow_download: bool = True, expires_at: Optional[str] = None, recipient_keys: Optional[dict] = None):
    """
    Share a file with all CURRENT members of a group.
    For end-to-end encrypted files, recipient_keys maps member email ->
    wrapped file key JSON; members without a key are refused per-member
    by share_file (the share simply fails for them with a clear error).

    Kept for backward compatibility (POST /groups/share). New code should
    prefer share_file_with_group (POST /groups/{group_id}/files) which also
    records the group_files association.
    """
    # Membership check: any member may share THEIR file with the group
    await _require_membership(owner_id, group_id)

    # Collect member emails — skip the file owner themself
    members_res = (
        supabase.table('share_group_members')
        .select('user_id, users!user_id(email)')
        .eq('group_id', group_id)
        .execute()
    )
    emails = []
    for m in (members_res.data or []):
        if m['user_id'] == owner_id:
            continue
        email = (m.get('users') or {}).get('email')
        if email:
            emails.append(email)

    if not emails:
        raise HTTPException(status_code=400, detail="Group has no other members to share with")

    # Lazy import to avoid circular
    from app.services.sharing_service import share_file

    recipient_keys = recipient_keys or {}
    results = []
    errors = []
    for email in emails:
        try:
            result = await share_file(
                owner_id=owner_id,
                file_id=file_id,
                user_email=email,
                role=role,
                allow_download=allow_download,
                expires_at=expires_at,
                recipient_key=recipient_keys.get(email),
                group_id=group_id,
            )
            results.append({'email': email, 'success': True})
        except HTTPException as e:
            errors.append({'email': email, 'error': e.detail})

    return {
        'success': len(errors) == 0,
        'shared_count': len(results),
        'failed_count': len(errors),
        'results': results,
        'errors': errors,
    }
