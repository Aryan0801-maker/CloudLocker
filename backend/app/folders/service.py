from app.database import supabase
from fastapi import HTTPException
from app.folders.schemas import FolderCreateRequest, FolderUpdateRequest

async def create_folder(user_id: str, request: FolderCreateRequest):
    data = {'user_id': user_id, 'folder_name': request.folder_name, 'parent_folder_id': str(request.parent_folder_id) if request.parent_folder_id else None}
    res = supabase.table('folders').insert(data).execute()
    if not res.data:
        raise HTTPException(status_code=500, detail="Failed to create folder")
    return res.data[0]

async def get_user_folders(user_id: str):
    res = supabase.table('folders').select('*').eq('user_id', user_id).execute()
    # To get document count per folder
    doc_res = supabase.table('documents').select('folder_id').eq('user_id', user_id).execute()
    counts = {}
    for doc in doc_res.data:
        fid = doc.get('folder_id')
        if fid:
            counts[fid] = counts.get(fid, 0) + 1
            
    folders = []
    for f in res.data:
        f['document_count'] = counts.get(f['folder_id'], 0)
        folders.append(f)
    return folders

async def get_folder_documents(user_id: str, folder_id: str):
    res = supabase.table('documents').select('*').eq('user_id', user_id).eq('folder_id', folder_id).execute()
    return res.data

async def update_folder(user_id: str, folder_id: str, request: FolderUpdateRequest):
    res = supabase.table('folders').update({'folder_name': request.folder_name}).eq('user_id', user_id).eq('folder_id', folder_id).execute()
    if not res.data:
        raise HTTPException(status_code=404, detail="Folder not found")
    return res.data[0]

async def delete_folder(user_id: str, folder_id: str):
    # Unassign documents first based on our foreign key constraints
    supabase.table('documents').update({'folder_id': None}).eq('folder_id', folder_id).eq('user_id', user_id).execute()
    res = supabase.table('folders').delete().eq('user_id', user_id).eq('folder_id', folder_id).execute()
    if not res.data:
        raise HTTPException(status_code=404, detail="Folder not found")
    return {"message": "Folder deleted"}

async def assign_document_to_folder(user_id: str, document_id: str, folder_id: str):
    # Check folder ownership
    folder_res = supabase.table('folders').select('folder_id').eq('user_id', user_id).eq('folder_id', folder_id).execute()
    if not folder_res.data:
        raise HTTPException(status_code=404, detail="Folder not found")
        
    doc_res = supabase.table('documents').update({'folder_id': folder_id}).eq('user_id', user_id).eq('document_id', document_id).execute()
    if not doc_res.data:
        raise HTTPException(status_code=404, detail="Document not found")
    
    # Also create in document_folder relation for completeness based on schema
    supabase.table('document_folder').insert({'document_id': document_id, 'folder_id': folder_id}).execute()
        
    return {"message": "Document assigned to folder"}

async def remove_document_from_folder(user_id: str, document_id: str, folder_id: str):
    doc_res = supabase.table('documents').update({'folder_id': None}).eq('user_id', user_id).eq('document_id', document_id).eq('folder_id', folder_id).execute()
    if not doc_res.data:
        raise HTTPException(status_code=404, detail="Document not found in this folder")
        
    supabase.table('document_folder').delete().eq('document_id', document_id).eq('folder_id', folder_id).execute()
    return {"message": "Document removed from folder"}
