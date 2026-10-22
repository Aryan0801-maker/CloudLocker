from app.database import supabase
from app.config import settings
from app.sharing.schemas import ShareRequest, UpdateShareRequest
from fastapi import HTTPException
from datetime import datetime, timezone

async def share_document(user_id: str, request: ShareRequest):
    # Verify doc exists and user owns it
    doc_res = supabase.table('documents').select('*').eq('user_id', user_id).eq('document_id', str(request.document_id)).execute()
    if not doc_res.data:
        raise HTTPException(status_code=404, detail="Document not found")
    
    doc = doc_res.data[0]
    
    if request.permission not in ['view', 'download', 'editor', 'admin']:
        raise HTTPException(status_code=400, detail="Invalid permission. Must be one of: view, download, editor, admin")
        
    share_data = {
        'document_id': str(request.document_id),
        'owner_id': user_id,
        'shared_with_email': request.shared_with_email.lower(),
        'permission': request.permission,
        'expiry_date': request.expiry_date.isoformat() if request.expiry_date else None
    }
    
    res = supabase.table('sharing').insert(share_data).execute()
    
    # Notify recipient if they exist
    recipient_res = supabase.table('users').select('user_id').eq('email', request.shared_with_email).execute()
    if recipient_res.data:
        recipient_id = recipient_res.data[0]['user_id']
        supabase.table('notifications').insert({
            'user_id': recipient_id,
            'message': f"A document '{doc['file_name']}' has been shared with you",
            'type': 'share'
        }).execute()
        
    supabase.table('access_logs').insert({
        'user_id': user_id,
        'document_id': str(request.document_id),
        'action': 'SHARE',
        'details': f"Shared with {request.shared_with_email}"
    }).execute()
    
    return res.data[0]

async def get_shared_by_me(user_id: str):
    res = supabase.table('sharing').select('*, documents(file_name, is_password_protected)').eq('owner_id', user_id).execute()
    data = []
    for row in res.data:
        r = row.copy()
        if 'documents' in r and r['documents']:
            r['file_name'] = r['documents'].get('file_name')
            r['is_password_protected'] = r['documents'].get('is_password_protected', False)
        data.append(r)
    return data

async def get_shared_with_me(user_id: str):
    # Get user email
    user_res = supabase.table('users').select('email').eq('user_id', user_id).execute()
    if not user_res.data:
        return []
    email = user_res.data[0]['email'].lower()
    
    res = supabase.table('sharing').select('*, documents(file_name, file_type, file_size, is_password_protected)').eq('shared_with_email', email).eq('is_active', True).execute()
    
    # Filter expired
    valid_shares = []
    now = datetime.now(timezone.utc)
    for row in res.data:
        if row.get('expiry_date'):
            exp = datetime.fromisoformat(row['expiry_date'].replace('Z', '+00:00'))
            if now > exp:
                continue
        r = row.copy()
        if 'documents' in r and r['documents']:
            r['file_name'] = r['documents'].get('file_name')
            r['is_password_protected'] = r['documents'].get('is_password_protected', False)
        valid_shares.append(r)
        
    return valid_shares

async def revoke_share(user_id: str, share_id: str):
    res = supabase.table('sharing').delete().eq('owner_id', user_id).eq('share_id', share_id).execute()
    if not res.data:
        raise HTTPException(status_code=404, detail="Share not found")
    return {"message": "Share revoked"}

async def update_share(user_id: str, share_id: str, updates: UpdateShareRequest):
    update_data = {k: v for k, v in updates.model_dump(exclude_unset=True).items()}
    if 'expiry_date' in update_data and update_data['expiry_date']:
        update_data['expiry_date'] = update_data['expiry_date'].isoformat()
        
    res = supabase.table('sharing').update(update_data).eq('owner_id', user_id).eq('share_id', share_id).execute()
    if not res.data:
        raise HTTPException(status_code=404, detail="Share not found")
    return res.data[0]

async def get_shared_document_url(user_id: str, share_id: str, password: str = None):
    user_res = supabase.table('users').select('email').eq('user_id', user_id).execute()
    email = user_res.data[0]['email'].lower()
    
    share_res = supabase.table('sharing').select('*, documents(file_url, file_name, is_password_protected, password_hash)').eq('share_id', share_id).eq('shared_with_email', email).execute()
    if not share_res.data:
        raise HTTPException(status_code=404, detail="Share not found or access denied")
        
    share = share_res.data[0]
    if not share.get('is_active'):
        raise HTTPException(status_code=403, detail="Share is inactive")
        
    if share.get('expiry_date'):
        exp = datetime.fromisoformat(share['expiry_date'].replace('Z', '+00:00'))
        if datetime.now(timezone.utc) > exp:
            raise HTTPException(status_code=403, detail="Share has expired")
            
    doc = share['documents']
    
    if doc.get('is_password_protected'):
        pwd_hash = doc.get('password_hash')
        if not password:
            raise HTTPException(status_code=401, detail="Document is password protected")
        from app.auth.service import verify_password
        if not pwd_hash or not verify_password(password, pwd_hash):
            raise HTTPException(status_code=403, detail="Incorrect password")
            
    signed_url_res = supabase.storage.from_(settings.SUPABASE_STORAGE_BUCKET).create_signed_url(doc['file_url'], 900)
    url = signed_url_res.get('signedURL', '') if isinstance(signed_url_res, dict) else signed_url_res
    
    supabase.table('access_logs').insert({
        'user_id': user_id, 'document_id': share['document_id'], 'action': 'ACCESS_SHARED', 'details': f"Accessed via share {share_id}"
    }).execute()
    
    return {"signed_url": url, "expires_in": 900}


async def get_public_shared_url(share_id: str):
    """Public endpoint - no auth required. Validates share and returns signed URL."""
    share_res = supabase.table('sharing').select('*, documents(file_url, file_name)').eq('share_id', share_id).execute()
    if not share_res.data:
        raise HTTPException(status_code=404, detail="Share link not found or has been revoked")
    
    share = share_res.data[0]
    
    if not share.get('is_active'):
        raise HTTPException(status_code=403, detail="This share link has been deactivated")
    
    if share.get('expiry_date'):
        exp = datetime.fromisoformat(share['expiry_date'].replace('Z', '+00:00'))
        if datetime.now(timezone.utc) > exp:
            raise HTTPException(status_code=403, detail="This share link has expired")
    
    doc = share.get('documents')
    if not doc or not doc.get('file_url'):
        raise HTTPException(status_code=404, detail="Document not found")
    
    signed_url_res = supabase.storage.from_(settings.SUPABASE_STORAGE_BUCKET).create_signed_url(doc['file_url'], 900)
    url = signed_url_res.get('signedURL', '') if isinstance(signed_url_res, dict) else str(signed_url_res)
    
    # Log access
    supabase.table('access_logs').insert({
        'user_id': share['owner_id'],
        'document_id': share['document_id'],
        'action': 'PUBLIC_ACCESS',
        'details': f"Public access via share link {share_id}"
    }).execute()
    
    return {
        "signed_url": url,
        "file_name": doc.get('file_name', 'download'),
        "permission": share.get('permission', 'view'),
        "expires_in": 900
    }
