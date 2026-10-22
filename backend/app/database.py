from supabase import create_client, Client
from app.config import settings

def get_supabase() -> Client:
    # Use service role key for backend operations to bypass RLS when acting as server
    supabase: Client = create_client(
        settings.SUPABASE_URL,
        settings.SUPABASE_SERVICE_ROLE_KEY
    )
    return supabase

supabase = get_supabase()
