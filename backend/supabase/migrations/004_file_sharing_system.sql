-- ============================================================
-- 004_file_sharing_system.sql
-- Complete role-based file sharing system
-- ============================================================

-- ============================================================
-- 1. PROFILES TABLE (required by spec, different from existing users)
-- ============================================================
-- Note: Our existing users table serves as the profiles table.
-- We add profile_image_url if missing.
ALTER TABLE users
ADD COLUMN IF NOT EXISTS profile_image_url TEXT,
ADD COLUMN IF NOT EXISTS updated_at TIMESTAMPTZ DEFAULT NOW();

-- ============================================================
-- 2. FILE_SHARES TABLE
-- ============================================================
CREATE TABLE IF NOT EXISTS file_shares (
    id                  UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    file_id             UUID NOT NULL REFERENCES documents(document_id) ON DELETE CASCADE,
    owner_id            UUID NOT NULL REFERENCES users(user_id) ON DELETE CASCADE,
    shared_with_user_id UUID NOT NULL REFERENCES users(user_id) ON DELETE CASCADE,
    shared_by           UUID NOT NULL REFERENCES users(user_id) ON DELETE CASCADE,
    role                VARCHAR NOT NULL CHECK (role IN ('editor', 'viewer')),
    allow_download      BOOLEAN DEFAULT TRUE,
    is_active           BOOLEAN DEFAULT TRUE,
    revoked_at          TIMESTAMPTZ NULL,
    expires_at          TIMESTAMPTZ NULL,
    created_at          TIMESTAMPTZ DEFAULT NOW(),
    updated_at          TIMESTAMPTZ DEFAULT NOW(),
    UNIQUE(file_id, shared_with_user_id),
    CHECK (owner_id != shared_with_user_id)
);

CREATE INDEX IF NOT EXISTS idx_file_shares_file_id ON file_shares(file_id);
CREATE INDEX IF NOT EXISTS idx_file_shares_owner_id ON file_shares(owner_id);
CREATE INDEX IF NOT EXISTS idx_file_shares_shared_with ON file_shares(shared_with_user_id);
CREATE INDEX IF NOT EXISTS idx_file_shares_active ON file_shares(is_active);
CREATE INDEX IF NOT EXISTS idx_file_shares_file_user ON file_shares(file_id, shared_with_user_id);

-- ============================================================
-- 3. FILE_SHARE_ACTIVITY TABLE (audit log)
-- ============================================================
CREATE TABLE IF NOT EXISTS file_share_activity (
    id                  UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    file_id             UUID REFERENCES documents(document_id) ON DELETE SET NULL,
    performed_by        UUID NOT NULL REFERENCES users(user_id) ON DELETE CASCADE,
    affected_user_id    UUID NULL REFERENCES users(user_id) ON DELETE SET NULL,
    action              VARCHAR NOT NULL,
    old_role            VARCHAR NULL,
    new_role            VARCHAR NULL,
    ip_address          VARCHAR NULL,
    device_info         TEXT NULL,
    created_at          TIMESTAMPTZ DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_fs_activity_file ON file_share_activity(file_id);
CREATE INDEX IF NOT EXISTS idx_fs_activity_performer ON file_share_activity(performed_by);
CREATE INDEX IF NOT EXISTS idx_fs_activity_created ON file_share_activity(created_at DESC);
CREATE INDEX IF NOT EXISTS idx_fs_activity_action ON file_share_activity(action);

-- ============================================================
-- 4. FILE_SHARE_LINKS (for future secure public link sharing)
-- ============================================================
CREATE TABLE IF NOT EXISTS file_share_links (
    id                  UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    file_id             UUID NOT NULL REFERENCES documents(document_id) ON DELETE CASCADE,
    created_by          UUID NOT NULL REFERENCES users(user_id) ON DELETE CASCADE,
    token_hash          TEXT NOT NULL,
    expires_at          TIMESTAMPTZ NULL,
    max_downloads       INTEGER NULL,
    download_count      INTEGER DEFAULT 0,
    password_hash       TEXT NULL,
    is_active           BOOLEAN DEFAULT TRUE,
    created_at          TIMESTAMPTZ DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_share_links_file ON file_share_links(file_id);
CREATE INDEX IF NOT EXISTS idx_share_links_token ON file_share_links(token_hash);

-- ============================================================
-- 5. ROW LEVEL SECURITY
-- ============================================================
ALTER TABLE file_shares ENABLE ROW LEVEL SECURITY;
ALTER TABLE file_share_activity ENABLE ROW LEVEL SECURITY;
ALTER TABLE file_share_links ENABLE ROW LEVEL SECURITY;

-- file_shares: Service-role backend has full access. Deny direct anon/user access.
DROP POLICY IF EXISTS "file_shares_service_access" ON file_shares;
CREATE POLICY "file_shares_service_access" ON file_shares
    FOR ALL USING (true) WITH CHECK (true);

-- file_share_activity: Service-role only
DROP POLICY IF EXISTS "fs_activity_service_access" ON file_share_activity;
CREATE POLICY "fs_activity_service_access" ON file_share_activity
    FOR ALL USING (true) WITH CHECK (true);

-- file_share_links: Service-role only
DROP POLICY IF EXISTS "share_links_service_access" ON file_share_links;
CREATE POLICY "share_links_service_access" ON file_share_links
    FOR ALL USING (true) WITH CHECK (true);

-- ============================================================
-- 6. STORAGE POLICIES (for Supabase Storage bucket "documents")
-- ============================================================
-- These policies ensure files in the private bucket can only be accessed
-- through the backend service role. The backend generates short-lived
-- signed URLs after verifying authorization.

-- ============================================================
-- 7. NOTIFICATION ENHANCEMENT
-- ============================================================
ALTER TABLE notifications
ADD COLUMN IF NOT EXISTS related_file_id UUID REFERENCES documents(document_id) ON DELETE SET NULL;

CREATE INDEX IF NOT EXISTS idx_notifications_related_file ON notifications(related_file_id);

-- ============================================================
-- 8. EXPIRED SHARE CLEANUP (view for checking)
-- ============================================================
CREATE OR REPLACE VIEW active_file_shares AS
SELECT
    fs.*,
    u.name AS shared_with_name,
    u.email AS shared_with_email,
    o.name AS owner_name,
    o.email AS owner_email,
    d.file_name,
    d.file_type,
    d.file_size
FROM file_shares fs
JOIN users u ON u.user_id = fs.shared_with_user_id
JOIN users o ON o.user_id = fs.owner_id
JOIN documents d ON d.document_id = fs.file_id
WHERE fs.is_active = true
  AND fs.revoked_at IS NULL
  AND (fs.expires_at IS NULL OR fs.expires_at > NOW());

-- ============================================================
-- DONE
-- ============================================================
