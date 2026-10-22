from app.database import supabase
from app.config import settings
from fastapi import HTTPException, UploadFile, Response
import uuid
import mimetypes
from urllib.parse import quote

def extract_signed_url(res) -> str:
    if isinstance(res, dict):
        return res.get('signedUrl') or res.get('signedURL') or res.get('url') or ''
    return str(res) if res else ''

async def upload_document(user_id: str, file: UploadFile, folder_id: str | None, description: str | None,
                          is_encrypted: bool = False, wrapped_key: str | None = None):
    # Server-side guard: never accept ciphertext without its wrapped key,
    # and never accept an "encrypted" flag while migration 006 is missing.
    if is_encrypted:
        from app.services.e2e_service import e2e_enabled
        if not wrapped_key:
            raise HTTPException(status_code=400, detail="wrapped_key is required for encrypted uploads")
        if not e2e_enabled():
            raise HTTPException(status_code=503, detail="End-to-end encryption is not enabled on the server yet")

    doc_id = str(uuid.uuid4())
    storage_path = f"{user_id}/{doc_id}_{file.filename}"
    
    file_bytes = await file.read()
    content_type = mimetypes.guess_type(file.filename)[0] or 'application/octet-stream'
    
    # Upload to Supabase Storage
    try:
        supabase.storage.from_(settings.SUPABASE_STORAGE_BUCKET).upload(
            storage_path, 
            file_bytes,
            file_options={"content-type": content_type}
        )
    except Exception as e:
        raise HTTPException(status_code=500, detail=f"Storage upload failed: {str(e)}")

    # Metadata to DB
    doc_data = {
        'document_id': doc_id,
        'user_id': user_id,
        'file_name': file.filename,
        'file_type': content_type,
        'file_size': len(file_bytes),
        'file_url': storage_path,
        'folder_id': folder_id,
        'description': description
    }
    if is_encrypted:
        doc_data['is_encrypted'] = True
        doc_data['wrapped_key'] = wrapped_key
        doc_data['enc_version'] = 1
    
    res = supabase.table('documents').insert(doc_data).execute()
    if not res.data:
        raise HTTPException(status_code=500, detail="Database insert failed")
        
    # Create signed URL for response
    signed_url_res = supabase.storage.from_(settings.SUPABASE_STORAGE_BUCKET).create_signed_url(storage_path, 900)
    signed_url = extract_signed_url(signed_url_res)
    
    # Log action
    supabase.table('access_logs').insert({
        'user_id': user_id,
        'document_id': doc_id,
        'action': 'UPLOAD',
        'details': f'Uploaded {file.filename}'
    }).execute()
    
    # Create notification
    supabase.table('notifications').insert({
        'user_id': user_id,
        'message': f'Document {file.filename} uploaded successfully',
        'type': 'upload'
    }).execute()
    
    return {
        "document_id": doc_id,
        "file_name": file.filename,
        "signed_url": signed_url,
        "message": "Upload successful"
    }

async def get_user_documents(user_id: str, search: str = None, file_type: str = None, folder_id: str = None):
    query = supabase.table('documents').select('*', count='exact').eq('user_id', user_id).order('upload_date', desc=True)
    if search:
        query = query.ilike('file_name', f'%{search}%')
    if file_type:
        query = query.ilike('file_type', f'%{file_type}%')
    if folder_id:
        query = query.eq('folder_id', folder_id)
        
    res = query.execute()
    count = res.count if hasattr(res, 'count') else len(res.data)
    return {"documents": res.data, "total_count": count}

async def get_document_by_id(user_id: str, document_id: str):
    res = supabase.table('documents').select('*').eq('user_id', user_id).eq('document_id', document_id).execute()
    if not res.data:
        raise HTTPException(status_code=404, detail="Document not found")
    return res.data[0]

async def get_signed_url(user_id: str, document_id: str):
    doc = await get_document_by_id(user_id, document_id)
    storage_path = doc['file_url']
    signed_url_res = supabase.storage.from_(settings.SUPABASE_STORAGE_BUCKET).create_signed_url(storage_path, 900)
    url = extract_signed_url(signed_url_res)
    
    supabase.table('access_logs').insert({
        'user_id': user_id, 'document_id': document_id, 'action': 'ACCESS', 'details': 'Generated signed URL'
    }).execute()
    
    return {"signed_url": url, "expires_in": 900}

async def get_raw_file(user_id: str, document_id: str):
    """
    Return the raw file bytes for the owner (content-disposition free).
    For encrypted documents these are ciphertext bytes that only the
    owner's client can decrypt.
    """
    doc = await get_document_by_id(user_id, document_id)
    try:
        file_bytes = supabase.storage.from_(
            settings.SUPABASE_STORAGE_BUCKET
        ).download(doc['file_url'])
    except Exception as e:
        raise HTTPException(status_code=500, detail=f"Failed to download file: {str(e)}")

    supabase.table('access_logs').insert({
        'user_id': user_id, 'document_id': document_id, 'action': 'ACCESS', 'details': 'Fetched raw file bytes'
    }).execute()

    return Response(
        content=file_bytes,
        media_type=doc.get('file_type') or 'application/octet-stream',
        headers={
            'Content-Disposition': f"attachment; filename*=UTF-8''{quote(doc.get('file_name') or 'file')}",
            'X-File-Name': quote(doc.get('file_name') or 'file'),
            'X-Is-Encrypted': 'true' if doc.get('is_encrypted') else 'false',
        },
    )

async def delete_document(user_id: str, document_id: str):
    doc = await get_document_by_id(user_id, document_id)
    
    try:
        supabase.storage.from_(settings.SUPABASE_STORAGE_BUCKET).remove([doc['file_url']])
    except:
        pass
        
    supabase.table('documents').delete().eq('document_id', document_id).execute()
    
    supabase.table('access_logs').insert({
        'user_id': user_id, 'action': 'DELETE', 'details': f"Deleted document {doc['file_name']}"
    }).execute()
    
    return {"message": "Document deleted"}

async def update_document(user_id: str, document_id: str, updates: dict):
    await get_document_by_id(user_id, document_id)
    
    clean_updates = {k: v for k, v in updates.items() if v is not None}
    if not clean_updates:
        return {"message": "No updates provided"}
        
    res = supabase.table('documents').update(clean_updates).eq('document_id', document_id).execute()
    return res.data[0]

from app.auth.service import hash_password, verify_password

async def set_document_password(user_id: str, document_id: str, new_password: str, old_password: str = None):
    doc = await get_document_by_id(user_id, document_id)
    if doc.get('is_password_protected'):
        pwd_hash = doc.get('password_hash')
        if not old_password:
            raise HTTPException(status_code=400, detail="Old password is required to change password")
        if not pwd_hash or not verify_password(old_password, pwd_hash):
            raise HTTPException(status_code=403, detail="Incorrect old password")
            
    hashed = hash_password(new_password)
    res = supabase.table('documents').update({
        'is_password_protected': True,
        'password_hash': hashed
    }).eq('document_id', document_id).execute()
    return {"message": "Password updated successfully"}

async def remove_document_password(user_id: str, document_id: str):
    await get_document_by_id(user_id, document_id)
    res = supabase.table('documents').update({
        'is_password_protected': False,
        'password_hash': None
    }).eq('document_id', document_id).execute()
    return {"message": "Password removed"}

async def unlock_document(user_id: str, document_id: str, password: str):
    doc = await get_document_by_id(user_id, document_id)
    if not doc.get('is_password_protected'):
        return await get_signed_url(user_id, document_id)
        
    pwd_hash = doc.get('password_hash')
    if not pwd_hash or not verify_password(password, pwd_hash):
        raise HTTPException(status_code=403, detail="Incorrect password")
        
    return await get_signed_url(user_id, document_id)
