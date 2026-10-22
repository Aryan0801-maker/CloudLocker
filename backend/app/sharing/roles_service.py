from app.database import supabase
from fastapi import HTTPException
from typing import Optional


async def get_all_roles():
    """Fetch all available roles."""
    res = supabase.table('roles').select('*').order('role_name').execute()
    return res.data


async def get_user_role_on_document(user_id: str, document_id: str) -> Optional[str]:
    """Get a user's role name on a specific document. Returns None if no role assigned."""
    res = (
        supabase.table('user_roles')
        .select('roles(role_name)')
        .eq('user_id', user_id)
        .eq('document_id', document_id)
        .execute()
    )
    if res.data and res.data[0].get('roles'):
        return res.data[0]['roles'].get('role_name')
    return None


async def get_document_roles(document_id: str, owner_id: str):
    """Get all user roles assigned to a document. Only the owner can view this."""
    res = (
        supabase.table('user_roles')
        .select('*, users!user_roles_user_id_fkey(name, email), roles(role_name, description)')
        .eq('document_id', document_id)
        .execute()
    )

    result = []
    for row in res.data:
        user_info = row.get('users') or {}
        role_info = row.get('roles') or {}
        result.append({
            'id': row.get('id'),
            'user_id': row.get('user_id'),
            'user_name': user_info.get('name', ''),
            'user_email': user_info.get('email', ''),
            'role_name': role_info.get('role_name', ''),
            'role_description': role_info.get('description', ''),
            'granted_by': row.get('granted_by'),
            'granted_at': row.get('granted_at'),
        })
    return result


async def assign_role_to_user(granter_id: str, document_id: str, user_email: str, role_name: str):
    """
    Assign a role to a user on a document.
    Granter must be the document owner or have admin role.
    """
    # Verify the document exists and granter is the owner
    doc_res = (
        supabase.table('documents')
        .select('*')
        .eq('document_id', document_id)
        .eq('user_id', granter_id)
        .execute()
    )
    if not doc_res.data:
        raise HTTPException(status_code=404, detail="Document not found or you are not the owner")

    # Look up the target user by email
    user_res = supabase.table('users').select('user_id').eq('email', user_email.lower()).execute()
    if not user_res.data:
        raise HTTPException(status_code=404, detail=f"User with email '{user_email}' not found")

    target_user_id = user_res.data[0]['user_id']

    # Can't assign role to yourself
    if target_user_id == granter_id:
        raise HTTPException(status_code=400, detail="Cannot assign a role to yourself")

    # Look up the role
    role_res = supabase.table('roles').select('role_id').eq('role_name', role_name.lower()).execute()
    if not role_res.data:
        raise HTTPException(status_code=400, detail=f"Invalid role '{role_name}'. Must be one of: viewer, editor, admin")

    role_id = role_res.data[0]['role_id']

    # Upsert the user_role
    existing = (
        supabase.table('user_roles')
        .select('id')
        .eq('user_id', target_user_id)
        .eq('document_id', document_id)
        .execute()
    )

    if existing.data:
        # Update existing role
        res = (
            supabase.table('user_roles')
            .update({
                'role_id': role_id,
                'granted_by': granter_id,
            })
            .eq('user_id', target_user_id)
            .eq('document_id', document_id)
            .execute()
        )
        action = "updated"
    else:
        # Insert new role assignment
        res = (
            supabase.table('user_roles')
            .insert({
                'user_id': target_user_id,
                'document_id': document_id,
                'role_id': role_id,
                'granted_by': granter_id,
            })
            .execute()
        )
        action = "assigned"

    # Also create a sharing entry for backwards compatibility
    share_data = {
        'document_id': document_id,
        'owner_id': granter_id,
        'shared_with_email': user_email.lower(),
        'permission': 'view' if role_name == 'viewer' else 'download' if role_name == 'editor' else 'admin',
    }
    existing_share = (
        supabase.table('sharing')
        .select('share_id')
        .eq('document_id', document_id)
        .eq('shared_with_email', user_email.lower())
        .execute()
    )
    if not existing_share.data:
        supabase.table('sharing').insert(share_data).execute()

    # Notify the target user
    doc_name = doc_res.data[0].get('file_name', 'a document')
    supabase.table('notifications').insert({
        'user_id': target_user_id,
        'message': f"You have been granted '{role_name}' access to '{doc_name}'",
        'type': 'role_granted',
    }).execute()

    # Log the action
    supabase.table('access_logs').insert({
        'user_id': granter_id,
        'document_id': document_id,
        'action': 'ROLE_ASSIGNED',
        'details': f"{action.title()} '{role_name}' role for {user_email}",
    }).execute()

    return {
        "message": f"Role '{role_name}' {action} for {user_email}",
        "user_id": target_user_id,
        "role_name": role_name,
    }


async def remove_role_from_user(granter_id: str, document_id: str, user_id: str):
    """Remove a user's role on a document. Only the document owner can do this."""
    # Verify ownership
    doc_res = (
        supabase.table('documents')
        .select('*')
        .eq('document_id', document_id)
        .eq('user_id', granter_id)
        .execute()
    )
    if not doc_res.data:
        raise HTTPException(status_code=404, detail="Document not found or you are not the owner")

    res = (
        supabase.table('user_roles')
        .delete()
        .eq('document_id', document_id)
        .eq('user_id', user_id)
        .execute()
    )

    # Also deactivate the sharing entry
    supabase.table('sharing').update({'is_active': False}).eq(
        'document_id', document_id
    ).execute()

    supabase.table('access_logs').insert({
        'user_id': granter_id,
        'document_id': document_id,
        'action': 'ROLE_REMOVED',
        'details': f"Removed role for user {user_id}",
    }).execute()

    return {"message": "Role removed"}


async def check_document_permission(user_id: str, document_id: str, required_permission: str) -> bool:
    """
    Check if a user has at least the required permission on a document.
    Permission hierarchy: viewer < editor < admin < owner
    
    Returns True if the user has sufficient permission.
    """
    # First check if user is the document owner
    doc_res = (
        supabase.table('documents')
        .select('user_id')
        .eq('document_id', document_id)
        .execute()
    )
    if doc_res.data and doc_res.data[0]['user_id'] == user_id:
        return True  # Owner has all permissions

    # Check assigned role
    role_name = await get_user_role_on_document(user_id, document_id)
    if not role_name:
        return False

    hierarchy = {'viewer': 1, 'editor': 2, 'admin': 3, 'owner': 4}
    user_level = hierarchy.get(role_name, 0)
    required_level = hierarchy.get(required_permission, 0)

    return user_level >= required_level
