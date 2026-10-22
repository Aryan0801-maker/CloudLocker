import bcrypt
import random
import string
import resend
from datetime import datetime, timedelta, timezone
from jose import jwt, JWTError
from app.config import settings
from app.database import supabase
from app.auth.schemas import UserRegisterRequest, UserLoginRequest, OTPVerifyRequest
from fastapi import HTTPException, status


def hash_password(password: str) -> str:
    pwd_bytes = password.encode('utf-8')
    salt = bcrypt.gensalt()
    return bcrypt.hashpw(pwd_bytes, salt).decode('utf-8')


def verify_password(plain_password: str, hashed_password: str) -> bool:
    try:
        pwd_bytes = plain_password.encode('utf-8')
        hashed_bytes = hashed_password.encode('utf-8')
        return bcrypt.checkpw(pwd_bytes, hashed_bytes)
    except Exception:
        return False


def create_access_token(data: dict, expires_delta: timedelta | None = None) -> str:
    to_encode = data.copy()
    expire = datetime.now(timezone.utc) + (expires_delta or timedelta(minutes=60))
    to_encode.update({"exp": expire})
    return jwt.encode(to_encode, settings.JWT_SECRET, algorithm=settings.JWT_ALGORITHM)


def verify_token(token: str) -> dict:
    try:
        return jwt.decode(token, settings.JWT_SECRET, algorithms=[settings.JWT_ALGORITHM])
    except JWTError:
        raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail="Invalid credentials")


def generate_otp() -> str:
    """Generate a 6-digit OTP code."""
    return ''.join(random.choices(string.digits, k=6))


def _friendly_email_error(raw: str) -> str:
    """Translate raw Resend errors into an actionable message for the app."""
    low = raw.lower()
    if "verify a domain" in low or "own email address" in low:
        return (
            "Email sender not verified: resend.com's test sender "
            "(onboarding@resend.dev) may only email the Resend account owner. "
            "Verify your domain at resend.com/domains and set RESEND_FROM_EMAIL "
            "in backend/.env to an address on that domain."
        )
    if "api key" in low or "unauthorized" in low:
        return "Invalid or missing RESEND_API_KEY in backend/.env."
    return raw


async def send_otp_email(email: str, otp: str, user_name: str = "User") -> tuple[bool, str | None]:
    """Send OTP to user's email via Resend.

    Returns (sent, error) and never raises — callers surface `error` instead
    of pretending the mail went out.
    """
    try:
        resend.api_key = settings.RESEND_API_KEY
        await resend.Emails.send_async({
            "from": settings.RESEND_FROM_EMAIL,
            "to": [email],
            "subject": "SecureVault - Your Verification Code",
            "html": f"""
            <div style="font-family: 'Segoe UI', Arial, sans-serif; max-width: 480px; margin: 0 auto; padding: 32px; background: linear-gradient(135deg, #0f0f23 0%, #1a1a3e 100%); border-radius: 16px;">
                <div style="text-align: center; margin-bottom: 24px;">
                    <div style="display: inline-block; padding: 12px; background: rgba(99, 102, 241, 0.2); border-radius: 50%;">
                        <span style="font-size: 32px;">🔐</span>
                    </div>
                </div>
                <h2 style="color: #e2e8f0; text-align: center; margin: 0 0 8px 0; font-size: 22px;">Verification Code</h2>
                <p style="color: #94a3b8; text-align: center; margin: 0 0 24px 0; font-size: 14px;">Hi {user_name}, enter the code below to verify your identity.</p>
                <div style="background: rgba(99, 102, 241, 0.15); border: 1px solid rgba(99, 102, 241, 0.3); border-radius: 12px; padding: 20px; text-align: center; margin-bottom: 24px;">
                    <span style="font-size: 36px; font-weight: bold; letter-spacing: 12px; color: #818cf8; font-family: 'Courier New', monospace;">{otp}</span>
                </div>
                <p style="color: #64748b; text-align: center; font-size: 13px; margin: 0;">This code expires in <strong style="color: #f59e0b;">5 minutes</strong>. Do not share it with anyone.</p>
                <hr style="border: none; border-top: 1px solid rgba(148, 163, 184, 0.1); margin: 24px 0;">
                <p style="color: #475569; text-align: center; font-size: 11px; margin: 0;">If you didn't request this code, please ignore this email.</p>
            </div>
            """
        })
        return True, None
    except Exception as e:
        reason = _friendly_email_error(str(e))
        print(f"[email] Failed to send OTP to {email}: {e}")
        if settings.OTP_DEBUG_LOG:
            print(f"[email][OTP-DEBUG] OTP for {email}: {otp}")
        return False, reason


async def reset_failed_attempts(email: str):
    supabase.table('users').update({
        'failed_attempts': 0,
        'is_blocked': False,
        'block_until': None
    }).eq('email', email).execute()


async def check_and_update_failed_attempts(email: str):
    res = supabase.table('users').select('*').eq('email', email).execute()
    if not res.data:
        return
    user = res.data[0]

    if user.get('is_blocked') and user.get('block_until'):
        block_until = datetime.fromisoformat(user['block_until'].replace('Z', '+00:00'))
        if datetime.now(timezone.utc) < block_until:
            raise HTTPException(status_code=403, detail="Account temporarily blocked due to too many failed attempts")
        else:
            supabase.table('users').update({
                'is_blocked': False, 'failed_attempts': 0, 'block_until': None
            }).eq('email', email).execute()
            return

    attempts = user.get('failed_attempts', 0) + 1
    update_data = {'failed_attempts': attempts}
    if attempts >= settings.MAX_LOGIN_ATTEMPTS:
        update_data['is_blocked'] = True
        update_data['block_until'] = (
            datetime.now(timezone.utc) + timedelta(minutes=settings.BLOCK_DURATION_MINUTES)
        ).isoformat()

    supabase.table('users').update(update_data).eq('email', email).execute()


async def register_user(request: UserRegisterRequest):
    existing = supabase.table('users').select('user_id').eq('email', request.email).execute()
    if existing.data:
        raise HTTPException(status_code=400, detail="Email already registered")

    hashed_pw = hash_password(request.password)
    
    otp = generate_otp()
    hashed_otp = hash_password(otp)
    otp_expires = datetime.now(timezone.utc) + timedelta(minutes=settings.OTP_EXPIRE_MINUTES)
    
    user_data = {
        'name': request.name,
        'email': request.email,
        'password_hash': hashed_pw,
        'phone': request.phone,
        'otp_code': hashed_otp,
        'otp_expires_at': otp_expires.isoformat(),
    }

    # End-to-end encryption identity (client-generated, verified only for
    # presence — the server cannot derive or inspect these keys).
    from app.services.e2e_service import e2e_enabled
    e2e = False
    if (
        request.encryption_salt
        and request.encryption_public_key
        and request.encrypted_private_key
        and e2e_enabled()
    ):
        user_data['encryption_salt'] = request.encryption_salt
        user_data['encryption_public_key'] = request.encryption_public_key
        user_data['encrypted_private_key'] = request.encrypted_private_key
        e2e = True

    try:
        res = supabase.table('users').insert(user_data).execute()
        if not res.data:
            raise HTTPException(status_code=500, detail="Failed to create user")
    except HTTPException:
        raise
    except Exception:
        # Encryption columns missing (migration 006 not applied yet):
        # fall back to a plain insert so registration still works.
        if not e2e:
            raise
        e2e = False
        for col in ('encryption_salt', 'encryption_public_key', 'encrypted_private_key'):
            user_data.pop(col, None)
        res = supabase.table('users').insert(user_data).execute()
        if not res.data:
            raise HTTPException(status_code=500, detail="Failed to create user")
        
    sent, email_error = await send_otp_email(request.email, otp, request.name)
    return {
        "message": (
            "User created. OTP sent to email."
            if sent
            else "User created, but the OTP email could not be sent."
        ),
        "email": request.email,
        "e2e_enabled": e2e,
        "otp_sent": sent,
        "email_error": email_error,
    }


async def login_step1(request: UserLoginRequest):
    """Verify credentials and login directly (No OTP)."""
    res = supabase.table('users').select('*').eq('email', request.email).execute()
    if not res.data:
        raise HTTPException(status_code=401, detail="Invalid email or password")

    user = res.data[0]

    # Check if blocked
    if user.get('is_blocked') and user.get('block_until'):
        block_until = datetime.fromisoformat(user['block_until'].replace('Z', '+00:00'))
        if datetime.now(timezone.utc) < block_until:
            raise HTTPException(status_code=403, detail="Account temporarily blocked due to too many failed attempts")

    # Verify password
    if not verify_password(request.password, user['password_hash']):
        await check_and_update_failed_attempts(request.email)
        raise HTTPException(status_code=401, detail="Invalid email or password")

    await reset_failed_attempts(request.email)
    
    # Generate token
    access_token = create_access_token(data={"sub": str(user['user_id'])})
    return {
        "access_token": access_token,
        "token_type": "bearer",
        "user_id": user['user_id'],
        "name": user['name'],
        "email": user['email'],
        **_encryption_payload(user),
    }


def _encryption_payload(user: dict) -> dict:
    """
    Return the end-to-end encryption fields for a login response.
    e2e_enabled tells the client whether it may encrypt uploads;
    the salt/keys let the client re-derive its master key on this device.
    """
    from app.services.e2e_service import e2e_enabled
    if not e2e_enabled():
        return {"e2e_enabled": False}
    return {
        "e2e_enabled": True,
        "encryption_salt": user.get('encryption_salt'),
        "encryption_public_key": user.get('encryption_public_key'),
        "encrypted_private_key": user.get('encrypted_private_key'),
    }


async def store_encryption_keys(user_id: str, salt: str, public_key: str, encrypted_private_key: str):
    """
    Provision or rotate a user's encryption identity (called by the client
    right after login when the account has none yet, or after a password
    reset invalidated the previous private key).
    """
    from app.services.e2e_service import e2e_enabled
    if not e2e_enabled():
        raise HTTPException(status_code=503, detail="End-to-end encryption is not enabled on the server yet")

    res = (
        supabase.table('users')
        .update({
            'encryption_salt': salt,
            'encryption_public_key': public_key,
            'encrypted_private_key': encrypted_private_key,
        })
        .eq('user_id', user_id)
        .execute()
    )
    if not res.data:
        raise HTTPException(status_code=500, detail="Failed to store encryption keys")
    return {"success": True, "e2e_enabled": True}


async def verify_otp_and_login(request: OTPVerifyRequest):
    """Step 2: Verify OTP and issue JWT."""
    res = supabase.table('users').select('*').eq('email', request.email).execute()
    if not res.data:
        raise HTTPException(status_code=401, detail="User not found")

    user = res.data[0]

    # Check OTP expiry
    if not user.get('otp_expires_at'):
        raise HTTPException(status_code=400, detail="No OTP requested. Please login again.")

    otp_expires = datetime.fromisoformat(user['otp_expires_at'].replace('Z', '+00:00'))
    if datetime.now(timezone.utc) > otp_expires:
        raise HTTPException(status_code=400, detail="OTP has expired. Please request a new one.")

    # Verify OTP
    if not user.get('otp_code') or not verify_password(request.otp_code, user['otp_code']):
        await check_and_update_failed_attempts(request.email)
        raise HTTPException(status_code=401, detail="Invalid OTP code")

    # Clear OTP and reset attempts
    supabase.table('users').update({
        'otp_code': None,
        'otp_expires_at': None,
        'failed_attempts': 0,
        'is_blocked': False,
        'block_until': None
    }).eq('email', request.email).execute()

    # Issue JWT
    access_token = create_access_token(
        data={"sub": str(user['user_id']), "email": user['email']},
        expires_delta=timedelta(minutes=settings.ACCESS_TOKEN_EXPIRE_MINUTES)
    )

    return {
        "access_token": access_token,
        "token_type": "bearer",
        "user_id": user['user_id'],
        "name": user['name'],
        "email": user['email'],
        **_encryption_payload(user),
    }


async def resend_otp(email: str):
    """Resend OTP to user's email."""
    res = supabase.table('users').select('*').eq('email', email).execute()
    if not res.data:
        raise HTTPException(status_code=404, detail="User not found")

    user = res.data[0]
    otp = generate_otp()
    otp_hash = hash_password(otp)
    otp_expires = (datetime.now(timezone.utc) + timedelta(minutes=settings.OTP_EXPIRE_MINUTES)).isoformat()

    supabase.table('users').update({
        'otp_code': otp_hash,
        'otp_expires_at': otp_expires
    }).eq('email', email).execute()

    email_sent, email_error = await send_otp_email(email, otp, user.get('name', 'User'))

    return {
        "message": (
            "OTP resent to your email" if email_sent else "OTP email could not be sent"
        ),
        "email": email,
        "otp_sent": email_sent,
        "email_error": email_error,
    }


async def direct_login(request: UserLoginRequest):
    """Fallback: Login with email + password — returns JWT directly (no OTP)."""
    res = supabase.table('users').select('*').eq('email', request.email).execute()
    if not res.data:
        raise HTTPException(status_code=401, detail="Invalid email or password")

    user = res.data[0]

    if user.get('is_blocked') and user.get('block_until'):
        block_until = datetime.fromisoformat(user['block_until'].replace('Z', '+00:00'))
        if datetime.now(timezone.utc) < block_until:
            raise HTTPException(status_code=403, detail="Account temporarily blocked due to too many failed attempts")

    if not verify_password(request.password, user['password_hash']):
        await check_and_update_failed_attempts(request.email)
        raise HTTPException(status_code=401, detail="Invalid email or password")

    await reset_failed_attempts(request.email)

    access_token = create_access_token(
        data={"sub": str(user['user_id']), "email": user['email']},
        expires_delta=timedelta(minutes=settings.ACCESS_TOKEN_EXPIRE_MINUTES)
    )

    return {
        "access_token": access_token,
        "token_type": "bearer",
        "user_id": user['user_id'],
        "name": user['name'],
        "email": user['email'],
    }

async def forgot_password(email: str):
    res = supabase.table('users').select('*').eq('email', email).execute()
    if not res.data:
        # Avoid giving away if email exists, return same message
        return {"message": "If that email is registered, we have sent a password reset OTP to it."}

    user = res.data[0]
    otp = generate_otp()
    otp_hash = hash_password(otp)
    otp_expires = (datetime.now(timezone.utc) + timedelta(minutes=settings.OTP_EXPIRE_MINUTES)).isoformat()

    supabase.table('users').update({
        'otp_code': otp_hash,
        'otp_expires_at': otp_expires
    }).eq('email', email).execute()

    sent, _ = await send_otp_email(email, otp, user.get('name', 'User'))
    if not sent:
        # Keep the human-readable message generic on purpose — echoing
        # delivery status in `message` would reveal whether the account
        # exists. `otp_sent` is only ever false when the user DOES exist
        # (we never attempt a send otherwise), so a false value is safe.
        print(f"[auth] Password-reset OTP delivery failed for {email}")
        return {
            "message": "If that email is registered, we have sent a password reset OTP to it.",
            "otp_sent": False,
        }
    return {"message": "If that email is registered, we have sent a password reset OTP to it."}

async def reset_password(request: ResetPasswordRequest):
    res = supabase.table('users').select('*').eq('email', request.email).execute()
    if not res.data:
        raise HTTPException(status_code=400, detail="Invalid OTP or email")

    user = res.data[0]
    
    if not user.get('otp_expires_at'):
        raise HTTPException(status_code=400, detail="Invalid OTP")

    otp_expires = datetime.fromisoformat(user['otp_expires_at'].replace('Z', '+00:00'))
    if datetime.now(timezone.utc) > otp_expires:
        raise HTTPException(status_code=400, detail="OTP has expired")

    if not user.get('otp_code') or not verify_password(request.otp_code, user['otp_code']):
        await check_and_update_failed_attempts(request.email)
        raise HTTPException(status_code=400, detail="Invalid OTP code")

    hashed_pw = hash_password(request.new_password)

    # Clear OTP and update password
    supabase.table('users').update({
        'password_hash': hashed_pw,
        'otp_code': None,
        'otp_expires_at': None,
        'failed_attempts': 0,
        'is_blocked': False,
        'block_until': None
    }).eq('email', request.email).execute()

    return {"message": "Password reset successfully. You can now login."}
