from fastapi import APIRouter, HTTPException
from app.auth.schemas import UserRegisterRequest, UserLoginRequest, OTPVerifyRequest, ResendOTPRequest, TokenResponse, UserResponse
from app.auth.service import register_user, login_step1, verify_otp_and_login, resend_otp

router = APIRouter(prefix="/auth", tags=["auth"])


@router.post("/register")
async def register(request: UserRegisterRequest):
    """Register user and send OTP to email."""
    result = await register_user(request)
    return result


@router.post("/login", response_model=TokenResponse)
async def login(request: UserLoginRequest):
    """Verify credentials and login directly (No OTP)."""
    result = await login_step1(request)
    return result


@router.post("/verify-otp", response_model=TokenResponse)
async def verify_otp(request: OTPVerifyRequest):
    """Step 2: Verify OTP and get access token."""
    result = await verify_otp_and_login(request)
    return result


@router.post("/resend-otp")
async def resend(request: ResendOTPRequest):
    """Resend OTP to user's email."""
    result = await resend_otp(request.email)
    return result

from app.auth.schemas import ForgotPasswordRequest, ResetPasswordRequest
from app.auth.service import forgot_password, reset_password

@router.post("/forgot-password")
async def forgot_password_route(request: ForgotPasswordRequest):
    """Send OTP for password reset."""
    result = await forgot_password(request.email)
    return result

@router.post("/reset-password")
async def reset_password_route(request: ResetPasswordRequest):
    """Reset password using OTP."""
    result = await reset_password(request)
    return result

from app.auth.schemas import EncryptionKeysRequest
from app.auth.service import store_encryption_keys
from app.middleware.auth_guard import get_current_user
from fastapi import Depends

@router.put("/encryption-keys")
async def put_encryption_keys(
    request: EncryptionKeysRequest,
    user_id: str = Depends(get_current_user),
):
    """
    Store the caller's client-generated encryption identity
    (X25519 public key + private key wrapped with their
    password-derived master key). The server can never decrypt it.
    """
    return await store_encryption_keys(
        user_id,
        request.encryption_salt,
        request.encryption_public_key,
        request.encrypted_private_key,
    )
