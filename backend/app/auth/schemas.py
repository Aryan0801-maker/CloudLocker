from pydantic import BaseModel, EmailStr, Field, field_validator
from typing import Optional
from datetime import datetime
import uuid
import re


def validate_password_strength(password: str) -> str:
    """Validate password meets security requirements."""
    if len(password) < 8:
        raise ValueError('Password must be at least 8 characters long')
    if not re.search(r'[A-Z]', password):
        raise ValueError('Password must contain at least one uppercase letter')
    if not re.search(r'[a-z]', password):
        raise ValueError('Password must contain at least one lowercase letter')
    if not re.search(r'[0-9]', password):
        raise ValueError('Password must contain at least one digit')
    if not re.search(r'[!@#$%^&*(),.?":{}|<>]', password):
        raise ValueError('Password must contain at least one special character (!@#\$%^&* etc.)')
    return password


def validate_email_format(email: str) -> str:
    """Additional email validation beyond EmailStr."""
    email = email.strip().lower()
    if len(email) > 254:
        raise ValueError('Email address is too long')
    if '..' in email:
        raise ValueError('Email address contains consecutive dots')
    return email


class UserRegisterRequest(BaseModel):
    name: str = Field(..., min_length=2, max_length=100)
    email: EmailStr
    password: str = Field(..., min_length=8)
    phone: Optional[str] = None
    # End-to-end encryption identity (generated client-side, optional so
    # older clients and pre-migration databases keep working unchanged)
    encryption_salt: Optional[str] = Field(None, max_length=512)
    encryption_public_key: Optional[str] = Field(None, max_length=512)
    encrypted_private_key: Optional[str] = Field(None, max_length=2048)

    @field_validator('password')
    @classmethod
    def validate_password(cls, v):
        return validate_password_strength(v)

    @field_validator('email')
    @classmethod
    def validate_email(cls, v):
        return validate_email_format(v)

    @field_validator('name')
    @classmethod
    def validate_name(cls, v):
        v = v.strip()
        if not re.search(r'[a-zA-Z]', v):
            raise ValueError('Name must contain at least one letter')
        if re.search(r'[<>{};"\\]', v):
            raise ValueError('Name contains invalid characters')
        return v

class UserLoginRequest(BaseModel):
    email: EmailStr
    password: str

    @field_validator('email')
    @classmethod
    def validate_email(cls, v):
        return validate_email_format(v)

class OTPVerifyRequest(BaseModel):
    email: EmailStr
    otp_code: str = Field(..., min_length=6, max_length=6, pattern=r'^[0-9]{6}$')

    @field_validator('email')
    @classmethod
    def validate_email(cls, v):
        return validate_email_format(v)

class TokenResponse(BaseModel):
    access_token: str
    token_type: str = "bearer"
    user_id: uuid.UUID
    name: str
    email: str
    # End-to-end encryption state (client derives its keys from these)
    e2e_enabled: bool = False
    encryption_salt: Optional[str] = None
    encryption_public_key: Optional[str] = None
    encrypted_private_key: Optional[str] = None

class UserResponse(BaseModel):
    user_id: uuid.UUID
    name: str
    email: str
    phone: Optional[str]
    created_at: datetime

class EncryptionKeysRequest(BaseModel):
    """Store the caller's client-generated encryption identity."""
    encryption_salt: str = Field(..., min_length=8, max_length=512)
    encryption_public_key: str = Field(..., min_length=8, max_length=512)
    encrypted_private_key: str = Field(..., min_length=8, max_length=2048)


class ResendOTPRequest(BaseModel):
    email: EmailStr

    @field_validator('email')
    @classmethod
    def validate_email(cls, v):
        return validate_email_format(v)

class ForgotPasswordRequest(BaseModel):
    email: EmailStr

    @field_validator('email')
    @classmethod
    def validate_email(cls, v):
        return validate_email_format(v)

class ResetPasswordRequest(BaseModel):
    email: EmailStr
    otp_code: str = Field(..., min_length=6, max_length=6, pattern=r'^[0-9]{6}$')
    new_password: str = Field(..., min_length=8)

    @field_validator('email')
    @classmethod
    def validate_email(cls, v):
        return validate_email_format(v)

    @field_validator('new_password')
    @classmethod
    def validate_password(cls, v):
        return validate_password_strength(v)
