<<<<<<< HEAD
# ?? SecureVault — Cloud-Based Digital Locker

A production-ready, secure digital document locker.

## Stack
- Flutter (Android) — Material 3 dark UI with animations
- FastAPI (Python) — Async REST API with JWT + 2FA  
- Supabase — PostgreSQL database + private file storage

## Quick Start

### Step 1: Supabase Setup
1. Go to Supabase Dashboard ? SQL Editor
2. Run the file: backend/supabase/migrations/001_init_schema.sql
3. Go to Storage ? New Bucket ? name: "documents" ? Private

### Step 2: Backend
```powershell
cd backend
python -m venv venv
venv\Scripts\activate
pip install -r requirements.txt
python run.py
```
API: http://localhost:8000 | Docs: http://localhost:8000/docs

### Step 3: Flutter
```powershell
cd frontend
flutter pub get
flutter run
```
=======
# CloudLocker
>>>>>>> b1ca22b16a12d534ee0b01a65a58eb8eef24696e
