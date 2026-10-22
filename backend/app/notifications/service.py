from app.database import supabase

async def get_notifications(user_id: str, unread_only: bool = False):
    query = supabase.table('notifications').select('*').eq('user_id', user_id).order('created_at', desc=True)
    if unread_only:
        query = query.eq('is_read', False)
    res = query.execute()
    return res.data

async def mark_as_read(user_id: str, notification_id: str):
    res = supabase.table('notifications').update({'is_read': True}).eq('user_id', user_id).eq('notification_id', notification_id).execute()
    if res.data:
        return res.data[0]
    return None

async def mark_all_read(user_id: str):
    supabase.table('notifications').update({'is_read': True}).eq('user_id', user_id).eq('is_read', False).execute()
    return {"message": "All marked as read"}

async def create_notification(user_id: str, message: str, type: str):
    supabase.table('notifications').insert({'user_id': user_id, 'message': message, 'type': type}).execute()

async def delete_notification(user_id: str, notification_id: str):
    supabase.table('notifications').delete().eq('user_id', user_id).eq('notification_id', notification_id).execute()
    return {"message": "Notification deleted"}

async def get_unread_count(user_id: str):
    res = supabase.table('notifications').select('notification_id', count='exact').eq('user_id', user_id).eq('is_read', False).execute()
    return getattr(res, 'count', len(res.data) if hasattr(res, 'data') else 0)
