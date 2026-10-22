from fastapi import APIRouter, Depends, UploadFile, File, Form, HTTPException
from typing import Optional
from app.documents.schemas import DocumentResponse, DocumentUploadResponse, SignedUrlResponse, DocumentListResponse, DocumentUpdateRequest
from app.documents.service import upload_document, get_user_documents, get_signed_url, delete_document, update_document, get_document_by_id, get_raw_file
from app.middleware.auth_guard import get_current_user

router = APIRouter(prefix="/documents", tags=["documents"])

@router.post("/upload", response_model=DocumentUploadResponse)
async def upload(
    file: UploadFile = File(...),
    folder_id: Optional[str] = Form(None),
    description: Optional[str] = Form(None),
    is_encrypted: bool = Form(False),
    wrapped_key: Optional[str] = Form(None),
    user_id: str = Depends(get_current_user)
):
    return await upload_document(user_id, file, folder_id, description, is_encrypted, wrapped_key)

@router.get("/", response_model=DocumentListResponse)
async def list_documents(
    search: Optional[str] = None,
    file_type: Optional[str] = None,
    folder_id: Optional[str] = None,
    user_id: str = Depends(get_current_user)
):
    return await get_user_documents(user_id, search, file_type, folder_id)

@router.get("/{document_id}", response_model=DocumentResponse)
async def get_document(document_id: str, user_id: str = Depends(get_current_user)):
    return await get_document_by_id(user_id, document_id)

@router.get("/{document_id}/url", response_model=SignedUrlResponse)
async def get_document_url(document_id: str, user_id: str = Depends(get_current_user)):
    return await get_signed_url(user_id, document_id)

@router.get("/{document_id}/raw")
async def get_document_raw(document_id: str, user_id: str = Depends(get_current_user)):
    """
    Stream the raw (possibly encrypted) file bytes for the owner.
    Used by the client to decrypt end-to-end encrypted files locally.
    The server only relays ciphertext for encrypted files.
    """
    return await get_raw_file(user_id, document_id)

@router.put("/{document_id}", response_model=DocumentResponse)
async def update_doc(document_id: str, request: DocumentUpdateRequest, user_id: str = Depends(get_current_user)):
    return await update_document(user_id, document_id, request.model_dump(exclude_unset=True))

@router.delete("/{document_id}")
async def delete_doc(document_id: str, user_id: str = Depends(get_current_user)):
    return await delete_document(user_id, document_id)

from app.documents.schemas import DocumentSetPasswordRequest, DocumentUnlockRequest
from app.documents.service import set_document_password, remove_document_password, unlock_document

@router.post("/{document_id}/password")
async def set_password(document_id: str, request: DocumentSetPasswordRequest, user_id: str = Depends(get_current_user)):
    return await set_document_password(user_id, document_id, request.new_password, request.old_password)

@router.delete("/{document_id}/password")
async def remove_password(document_id: str, user_id: str = Depends(get_current_user)):
    return await remove_document_password(user_id, document_id)

@router.post("/{document_id}/unlock", response_model=SignedUrlResponse)
async def unlock_doc(document_id: str, request: DocumentUnlockRequest, user_id: str = Depends(get_current_user)):
    return await unlock_document(user_id, document_id, request.password)
