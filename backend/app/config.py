from pydantic_settings import BaseSettings
from typing import List
import json

class Settings(BaseSettings):
    SUPABASE_URL: str
    SUPABASE_ANON_KEY: str
    SUPABASE_SERVICE_ROLE_KEY: str
    SUPABASE_STORAGE_BUCKET: str = "documents"
    
    JWT_SECRET: str
    JWT_ALGORITHM: str = "HS256"
    ACCESS_TOKEN_EXPIRE_MINUTES: int = 10080  # 7 days
    
    MAX_LOGIN_ATTEMPTS: int = 5
    BLOCK_DURATION_MINUTES: int = 15
    OTP_EXPIRE_MINUTES: int = 5
    
    CORS_ORIGINS: str = "[]"
    
    RESEND_API_KEY: str = ""
    RESEND_FROM_EMAIL: str = "SecureVault <onboarding@resend.dev>"
    # Development aid: when an OTP email fails to send, print the code to the
    # server console so local flows stay testable. Keep false in production.
    OTP_DEBUG_LOG: bool = False

    @property
    def cors_origins_list(self) -> List[str]:
        try:
            return json.loads(self.CORS_ORIGINS)
        except:
            return []

    class Config:
        env_file = ".env"

settings = Settings()
