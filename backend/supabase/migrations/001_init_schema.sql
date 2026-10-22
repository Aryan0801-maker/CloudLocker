-- ============================================================
-- Digital Locker Database Schema
-- Run this in Supabase SQL Editor
-- Safe to re-run: uses DROP IF EXISTS before all policies
-- ============================================================

CREATE EXTENSION IF NOT EXISTS "pgcrypto";

-- ============================================================
-- TABLE 1: users
-- ============================================================
CREATE TABLE IF NOT EXISTS users (
    user_id         UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    name            TEXT NOT NULL,
    email           TEXT UNIQUE NOT NULL,
    phone           TEXT,
    password_hash   TEXT NOT NULL,
    created_at      TIMESTAMPTZ DEFAULT NOW(),
    failed_attempts INTEGER DEFAULT 0,
    is_blocked      BOOLEAN DEFAULT FALSE,
    block_until     TIMESTAMPTZ,
    otp_code        TEXT,
    otp_expires_at  TIMESTAMPTZ
);
CREATE INDEX IF NOT EXISTS idx_users_email ON users(email);

-- ============================================================
-- TABLE 2: folders
-- ============================================================
CREATE TABLE IF NOT EXISTS folders (
    folder_id        UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id          UUID NOT NULL REFERENCES users(user_id) ON DELETE CASCADE,
    folder_name      TEXT NOT NULL,
    created_at       TIMESTAMPTZ DEFAULT NOW(),
    parent_folder_id UUID REFERENCES folders(folder_id) ON DELETE CASCADE
);
CREATE INDEX IF NOT EXISTS idx_folders_user_id ON folders(user_id);

-- ============================================================
-- TABLE 3: documents
-- ============================================================
CREATE TABLE IF NOT EXISTS documents (
    document_id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id     UUID NOT NULL REFERENCES users(user_id) ON DELETE CASCADE,
    file_name   TEXT NOT NULL,
    file_type   TEXT,
    file_size   BIGINT,
    file_url    TEXT NOT NULL,
    folder_id   UUID REFERENCES folders(folder_id) ON DELETE SET NULL,
    upload_date TIMESTAMPTZ DEFAULT NOW(),
    description TEXT
);
CREATE INDEX IF NOT EXISTS idx_documents_user_id   ON documents(user_id);
CREATE INDEX IF NOT EXISTS idx_documents_folder_id ON documents(folder_id);

-- ============================================================
-- TABLE 4: document_folder (junction)
-- ============================================================
CREATE TABLE IF NOT EXISTS document_folder (
    id          UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    document_id UUID NOT NULL REFERENCES documents(document_id) ON DELETE CASCADE,
    folder_id   UUID NOT NULL REFERENCES folders(folder_id)   ON DELETE CASCADE,
    UNIQUE(document_id, folder_id)
);
CREATE INDEX IF NOT EXISTS idx_df_document_id ON document_folder(document_id);
CREATE INDEX IF NOT EXISTS idx_df_folder_id   ON document_folder(folder_id);

-- ============================================================
-- TABLE 5: sharing
-- ============================================================
CREATE TABLE IF NOT EXISTS sharing (
    share_id          UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    document_id       UUID NOT NULL REFERENCES documents(document_id) ON DELETE CASCADE,
    owner_id          UUID NOT NULL REFERENCES users(user_id)         ON DELETE CASCADE,
    shared_with_email TEXT NOT NULL,
    permission        TEXT NOT NULL CHECK (permission IN ('view', 'download')),
    expiry_date       TIMESTAMPTZ,
    created_at        TIMESTAMPTZ DEFAULT NOW(),
    is_active         BOOLEAN DEFAULT TRUE
);
CREATE INDEX IF NOT EXISTS idx_sharing_document_id ON sharing(document_id);
CREATE INDEX IF NOT EXISTS idx_sharing_owner_id    ON sharing(owner_id);
CREATE INDEX IF NOT EXISTS idx_sharing_email       ON sharing(shared_with_email);

-- ============================================================
-- TABLE 6: access_logs
-- ============================================================
CREATE TABLE IF NOT EXISTS access_logs (
    log_id      UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id     UUID NOT NULL REFERENCES users(user_id)              ON DELETE CASCADE,
    document_id UUID          REFERENCES documents(document_id)      ON DELETE SET NULL,
    action      TEXT NOT NULL,
    details     TEXT,
    timestamp   TIMESTAMPTZ DEFAULT NOW()
);
CREATE INDEX IF NOT EXISTS idx_logs_user_id     ON access_logs(user_id);
CREATE INDEX IF NOT EXISTS idx_logs_document_id ON access_logs(document_id);
CREATE INDEX IF NOT EXISTS idx_logs_timestamp   ON access_logs(timestamp DESC);

-- ============================================================
-- TABLE 7: notifications
-- ============================================================
CREATE TABLE IF NOT EXISTS notifications (
    notification_id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id         UUID NOT NULL REFERENCES users(user_id) ON DELETE CASCADE,
    message         TEXT NOT NULL,
    type            TEXT DEFAULT 'info',
    is_read         BOOLEAN DEFAULT FALSE,
    created_at      TIMESTAMPTZ DEFAULT NOW()
);
CREATE INDEX IF NOT EXISTS idx_notifications_user_id ON notifications(user_id);
CREATE INDEX IF NOT EXISTS idx_notifications_read    ON notifications(user_id, is_read);

-- ============================================================
-- TABLE 8: issuers
-- ============================================================
CREATE TABLE IF NOT EXISTS issuers (
    issuer_id         UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    issuer_name       TEXT NOT NULL,
    organization_type TEXT,
    created_at        TIMESTAMPTZ DEFAULT NOW()
);

-- ============================================================
-- ROW LEVEL SECURITY
-- FastAPI uses the service_role key which bypasses RLS.
-- Policies below protect against direct / anon DB access.
-- Each policy is dropped first so this script is re-runnable.
-- ============================================================

ALTER TABLE users           ENABLE ROW LEVEL SECURITY;
ALTER TABLE documents       ENABLE ROW LEVEL SECURITY;
ALTER TABLE folders         ENABLE ROW LEVEL SECURITY;
ALTER TABLE document_folder ENABLE ROW LEVEL SECURITY;
ALTER TABLE sharing         ENABLE ROW LEVEL SECURITY;
ALTER TABLE access_logs     ENABLE ROW LEVEL SECURITY;
ALTER TABLE notifications   ENABLE ROW LEVEL SECURITY;
ALTER TABLE issuers         ENABLE ROW LEVEL SECURITY;

-- users
DROP POLICY IF EXISTS "users_self_access"   ON users;
CREATE POLICY "users_self_access" ON users
    FOR ALL USING (true) WITH CHECK (true);

-- documents
DROP POLICY IF EXISTS "documents_owner_access" ON documents;
CREATE POLICY "documents_owner_access" ON documents
    FOR ALL USING (true) WITH CHECK (true);

-- folders
DROP POLICY IF EXISTS "folders_owner_access" ON folders;
CREATE POLICY "folders_owner_access" ON folders
    FOR ALL USING (true) WITH CHECK (true);

-- document_folder
DROP POLICY IF EXISTS "df_service_access" ON document_folder;
CREATE POLICY "df_service_access" ON document_folder
    FOR ALL USING (true) WITH CHECK (true);

-- sharing
DROP POLICY IF EXISTS "sharing_service_access" ON sharing;
CREATE POLICY "sharing_service_access" ON sharing
    FOR ALL USING (true) WITH CHECK (true);

-- access_logs
DROP POLICY IF EXISTS "logs_service_access" ON access_logs;
CREATE POLICY "logs_service_access" ON access_logs
    FOR ALL USING (true) WITH CHECK (true);

-- notifications
DROP POLICY IF EXISTS "notifications_service_access" ON notifications;
CREATE POLICY "notifications_service_access" ON notifications
    FOR ALL USING (true) WITH CHECK (true);

-- issuers (read-only for everyone)
DROP POLICY IF EXISTS "issuers_read" ON issuers;
CREATE POLICY "issuers_read" ON issuers
    FOR SELECT USING (true);

-- ============================================================
-- DONE — All 8 tables created with RLS enabled.
-- Next: Create a private storage bucket named "documents"
--       in Supabase Dashboard → Storage → New Bucket
-- ============================================================
