# Digital Locker — Preview Run Doc

## How to reproduce artifacts

1. `cd frontend && flutter pub get` — install Dart/Flutter dependencies
2. No `.env` needed — API URL is hardcoded to `http://127.0.0.1:8000` in `lib/core/constants/app_constants.dart`
3. **One-time DB migration (end-to-end encryption):** run
   `backend/supabase/migrations/006_e2e_encryption.sql` in the Supabase SQL
   Editor, then restart the backend. Until it runs, the app keeps working
   exactly as before — the backend probes for the new columns and reports
   `e2e_enabled: false`, so the client skips upload encryption automatically.
4. **One-time DB migration (group sharing):** run
   `backend/supabase/migrations/007_group_invitations.sql` in the Supabase SQL
   Editor (idempotent — safe to re-run), then restart the backend. Required for
   the Group Sharing feature (invitations, member roles, group files).
   Verify everything end-to-end afterwards:
   `cd backend && venv\Scripts\python.exe verify_group_sharing.py`
   (needs the backend running; exits 0 when all checks pass).
   Design docs: `docs/group_sharing.md` (ER diagram, API flows, file list).

## How to run the server

```bash
cd frontend
flutter run -d web-server --web-port=3000 --web-hostname=127.0.0.1
```

The app serves on **http://127.0.0.1:3000**.

### Windows detach (PowerShell)

```powershell
Start-Process -FilePath 'cmd.exe' -ArgumentList '/c','cd /d <workspace>\frontend && flutter run -d web-server --web-port=3000 --web-hostname=127.0.0.1 > <log> 2>&1' -WindowStyle Hidden -PassThru
```

### Notes

- Backend must be running on port 8000 for API calls to work: `cd backend && venv\Scripts\python.exe -m uvicorn app.main:app --reload --host 127.0.0.1 --port 8000`
- The app will show the splash screen, then redirect to `/login`
- Without a running backend, login/signup will fail but the UI renders fully
