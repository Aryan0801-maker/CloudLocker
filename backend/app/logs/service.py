from app.database import supabase
from typing import Optional

async def create_log(user_id: str, action: str, document_id: Optional[str] = None, details: Optional[str] = None):
    data = {
        'user_id': user_id,
        'action': action,
        'document_id': document_id,
        'details': details
    }
    supabase.table('access_logs').insert(data).execute()

async def get_user_logs(user_id: str, limit: int = 50, offset: int = 0):
    res = supabase.table('access_logs').select('*').eq('user_id', user_id).order('timestamp', desc=True).range(offset, offset + limit - 1).execute()
    return res.data

async def get_document_logs(user_id: str, document_id: str):
    res = supabase.table('access_logs').select('*').eq('user_id', user_id).eq('document_id', document_id).order('timestamp', desc=True).execute()
    return res.data
