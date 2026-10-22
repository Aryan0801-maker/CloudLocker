from fastapi import APIRouter, Depends
from app.folders.schemas import FolderCreateRequest, FolderUpdateRequest, FolderResponse
from app.folders.service import create_folder, get_user_folders, get_folder_documents, update_folder, delete_folder, assign_document_to_folder, remove_document_from_folder
from app.middleware.auth_guard import get_current_user
from typing import List

router = APIRouter(prefix="/folders", tags=["folders"])

@router.post("/", response_model=FolderResponse)
async def create(request: FolderCreateRequest, user_id: str = Depends(get_current_user)):
    return await create_folder(user_id, request)

@router.get("/", response_model=List[FolderResponse])
async def list_folders(user_id: str = Depends(get_current_user)):
    return await get_user_folders(user_id)

@router.get("/{folder_id}/documents")
async def get_documents(folder_id: str, user_id: str = Depends(get_current_user)):
    return await get_folder_documents(user_id, folder_id)

@router.put("/{folder_id}", response_model=FolderResponse)
async def update(folder_id: str, request: FolderUpdateRequest, user_id: str = Depends(get_current_user)):
    return await update_folder(user_id, folder_id, request)

@router.delete("/{folder_id}")
async def delete(folder_id: str, user_id: str = Depends(get_current_user)):
    return await delete_folder(user_id, folder_id)

@router.post("/{folder_id}/documents/{document_id}")
async def assign_doc(folder_id: str, document_id: str, user_id: str = Depends(get_current_user)):
    return await assign_document_to_folder(user_id, document_id, folder_id)

@router.delete("/{folder_id}/documents/{document_id}")
async def remove_doc(folder_id: str, document_id: str, user_id: str = Depends(get_current_user)):
    return await remove_document_from_folder(user_id, document_id, folder_id)
