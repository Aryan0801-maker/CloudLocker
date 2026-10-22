"""
Storage Service
Handles Supabase Storage operations: signed URLs, file access.
All file access goes through short-lived signed URLs (60-300s).
Never expose permanent public URLs for private files.
"""
from app.database import supabase
from app.config import settings
from app.auth.service import verify_password
from app.services.permission_service import require_can_view
from app.services.audit_service import log_file_viewed, log_file_downloaded
from fastapi import HTTPException
import secrets
import time


def extract_signed_url(res) -> str:
    """Extract signed URL from Supabase response."""
    if isinstance(res, dict):
        return res.get('signedUrl') or res.get('signedURL') or res.get('signed_url') or res.get('url') or ''
    return str(res) if res else ''


async def generate_signed_url(storage_path: str, expires_in: int = 90) -> str:
    """
    Generate a short-lived signed URL for a storage object.
    Default expiry: 90 seconds.
    """
    try:
        signed_url_res = supabase.storage.from_(
            settings.SUPABASE_STORAGE_BUCKET
        ).create_signed_url(storage_path, expires_in)
        url = extract_signed_url(signed_url_res)
        if not url:
            raise HTTPException(status_code=500, detail="Failed to generate access URL")
        return url
    except HTTPException:
        raise
    except Exception as e:
        raise HTTPException(status_code=500, detail=f"Storage error: {str(e)}")


async def upload_file(storage_path: str, file_bytes: bytes, content_type: str) -> str:
    """Upload a file to Supabase Storage."""
    try:
        supabase.storage.from_(settings.SUPABASE_STORAGE_BUCKET).upload(
            storage_path,
            file_bytes,
            file_options={"content-type": content_type}
        )
        return storage_path
    except Exception as e:
        raise HTTPException(status_code=500, detail=f"Storage upload failed: {str(e)}")


async def delete_file(storage_path: str):
    """Delete a file from Supabase Storage."""
    try:
        supabase.storage.from_(settings.SUPABASE_STORAGE_BUCKET).remove([storage_path])
    except Exception:
        pass  # Silent fail for cleanup


async def get_file_info(file_id: str):
    """Get document metadata from database."""
    res = (
        supabase.table('documents')
        .select('*')
        .eq('document_id', file_id)
        .execute()
    )
    if not res.data:
        raise HTTPException(status_code=404, detail="File not found")
    return res.data[0]


async def get_user_by_email(email: str):
    """Look up a user by email. Returns user dict or None."""
    res = (
        supabase.table('users')
        .select('user_id, name, email')
        .eq('email', email.lower())
        .execute()
    )
    if res.data:
        return res.data[0]
    return None


async def get_user_by_id(user_id: str):
    """Look up a user by ID. Returns user dict or None."""
    res = (
        supabase.table('users')
        .select('user_id, name, email')
        .eq('user_id', user_id)
        .execute()
    )
    if res.data:
        return res.data[0]
    return None


# In-memory store for file password verification tokens (expires in 5 min)
_file_access_tokens = {}  # {token: {user_id, file_id, expires_at}}

def _is_file_password_protected(file_id: str) -> bool:
    """Check if a file has password protection enabled."""
    res = (
        supabase.table('documents')
        .select('is_password_protected, password_hash')
        .eq('document_id', file_id)
        .execute()
    )
    if not res.data:
        return False
    doc = res.data[0]
    return doc.get('is_password_protected', False) and bool(doc.get('password_hash'))


async def verify_file_password(user_id: str, file_id: str, password: str):
    """
    Verify the user knows the file's password.
    Returns a short-lived access token if correct.
    The token is needed to actually view/download the file.
    """
    # First check user has view permission
    await require_can_view(user_id, file_id)

    # Get file's password hash
    res = (
        supabase.table('documents')
        .select('is_password_protected, password_hash, file_name')
        .eq('document_id', file_id)
        .execute()
    )
    if not res.data:
        raise HTTPException(status_code=404, detail="File not found")

    doc = res.data[0]

    # If file is not password protected, just return a token
    if not doc.get('is_password_protected') or not doc.get('password_hash'):
        token = secrets.token_urlsafe(32)
        _file_access_tokens[token] = {
            'user_id': user_id,
            'file_id': file_id,
            'expires_at': time.time() + 300,  # 5 minutes
        }
        return {
            'success': True,
            'message': 'File is not password protected',
            'access_token': token,
            'expires_in': 300,
        }

    # Verify the provided password against the file's password hash
    if not verify_password(password, doc['password_hash']):
        raise HTTPException(status_code=403, detail="Incorrect file password")

    # Generate short-lived access token
    token = secrets.token_urlsafe(32)
    _file_access_tokens[token] = {
        'user_id': user_id,
        'file_id': file_id,
        'expires_at': time.time() + 300,  # 5 minutes
    }

    # Audit log
    await log_file_viewed(user_id, file_id)

    return {
        'success': True,
        'message': 'Password verified',
        'access_token': token,
        'expires_in': 300,
        'file_name': doc.get('file_name', 'Unknown'),
    }


def verify_file_access_token(token: str, user_id: str, file_id: str) -> bool:
    """Verify a file access token is valid and not expired."""
    data = _file_access_tokens.get(token)
    if not data:
        return False
    if data['user_id'] != user_id or data['file_id'] != file_id:
        return False
    if time.time() > data['expires_at']:
        del _file_access_tokens[token]
        return False
    return True


def revoke_file_access_token(token: str):
    """Revoke a file access token after use."""
    _file_access_tokens.pop(token, None)
