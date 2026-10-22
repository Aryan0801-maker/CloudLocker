-- ============================================================
-- 006_e2e_encryption.sql
-- End-to-end AES-256-GCM file encryption (client-side only).
-- The server NEVER sees file plaintext, user passwords, or
-- any key that can decrypt file contents.
--
-- Key model (all crypto happens in the Flutter client):
--   master_key  = PBKDF2(password, encryption_salt)  -> NEVER leaves the client
--   file key    = random 32 bytes, wrapped for the owner with the master key
--                 and stored in documents.wrapped_key
--   file bytes  = AES-256-GCM(file key)              -> stored in Supabase Storage
--   sharing     = file key re-wrapped per recipient via X25519 (ECDH + HKDF)
--                 and stored in file_shares.recipient_key
-- ============================================================

-- ============================================================
-- 1. USERS: client-generated encryption identity
-- ============================================================
ALTER TABLE users
    ADD COLUMN IF NOT EXISTS encryption_salt TEXT,
    ADD COLUMN IF NOT EXISTS encryption_public_key TEXT,
    ADD COLUMN IF NOT EXISTS encrypted_private_key TEXT;

-- ============================================================
-- 2. DOCUMENTS: encrypted-at-rest flag + owner-wrapped file key
-- ============================================================
ALTER TABLE documents
    ADD COLUMN IF NOT EXISTS is_encrypted BOOLEAN NOT NULL DEFAULT FALSE,
    ADD COLUMN IF NOT EXISTS wrapped_key TEXT,
    ADD COLUMN IF NOT EXISTS enc_version INTEGER DEFAULT 1;

CREATE INDEX IF NOT EXISTS idx_documents_is_encrypted ON documents(is_encrypted);

-- ============================================================
-- 3. FILE_SHARES: per-recipient wrapped file key (JSON)
--    Format: {"v":1,"o":"<owner x25519 public key b64>","k":"<b64(nonce||ct||tag)>"}
-- ============================================================
ALTER TABLE file_shares
    ADD COLUMN IF NOT EXISTS recipient_key TEXT;

-- ============================================================
-- 4. Recreate the expiry view so it exposes the new columns.
--    (Postgres views freeze their column list at creation time,
--    so DROP + CREATE is required — ALTER cannot rename/extend.)
-- ============================================================
DROP VIEW IF EXISTS active_file_shares;
CREATE VIEW active_file_shares AS
SELECT
    fs.*,
    u.name AS shared_with_name,
    u.email AS shared_with_email,
    o.name AS owner_name,
    o.email AS owner_email,
    d.file_name,
    d.file_type,
    d.file_size,
    d.is_encrypted
FROM file_shares fs
JOIN users u ON u.user_id = fs.shared_with_user_id
JOIN users o ON o.user_id = fs.owner_id
JOIN documents d ON d.document_id = fs.file_id
WHERE fs.is_active = true
  AND fs.revoked_at IS NULL
  AND (fs.expires_at IS NULL OR fs.expires_at > NOW());

-- ============================================================
-- 5. RLS: keep everything service-role only (same policy as 004).
--    New columns inherit the table policies automatically.
-- ============================================================

-- ============================================================
-- DONE
-- Run this file in the Supabase SQL Editor.
-- Until it runs, the app keeps working exactly as before
-- (the backend probes for these columns and disables E2E
-- upload encryption automatically while they are missing).
-- ============================================================
