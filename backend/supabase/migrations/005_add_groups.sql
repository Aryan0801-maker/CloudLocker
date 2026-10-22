-- ============================================================
-- 005_add_groups.sql
-- User-created groups for batch file sharing
-- ============================================================

-- ============================================================
-- 1. SHARE_GROUPS table
-- ============================================================
CREATE TABLE IF NOT EXISTS share_groups (
    id          UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    owner_id    UUID NOT NULL REFERENCES users(user_id) ON DELETE CASCADE,
    name        VARCHAR(100) NOT NULL,
    description TEXT,
    icon        VARCHAR(50) DEFAULT 'group',
    color       VARCHAR(20) DEFAULT '#6366f1',
    created_at  TIMESTAMPTZ DEFAULT NOW(),
    updated_at  TIMESTAMPTZ DEFAULT NOW(),
    UNIQUE(owner_id, name)
);

CREATE INDEX IF NOT EXISTS idx_share_groups_owner ON share_groups(owner_id);

-- ============================================================
-- 2. SHARE_GROUP_MEMBERS table
-- ============================================================
CREATE TABLE IF NOT EXISTS share_group_members (
    id          UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    group_id    UUID NOT NULL REFERENCES share_groups(id) ON DELETE CASCADE,
    user_id     UUID NOT NULL REFERENCES users(user_id) ON DELETE CASCADE,
    added_at    TIMESTAMPTZ DEFAULT NOW(),
    UNIQUE(group_id, user_id)
);

CREATE INDEX IF NOT EXISTS idx_sgm_group ON share_group_members(group_id);
CREATE INDEX IF NOT EXISTS idx_sgm_user ON share_group_members(user_id);

-- ============================================================
-- 3. Add group_id and expires_at to file_shares
-- ============================================================
ALTER TABLE file_shares
ADD COLUMN IF NOT EXISTS group_id UUID REFERENCES share_groups(id) ON DELETE SET NULL;

CREATE INDEX IF NOT EXISTS idx_file_shares_group ON file_shares(group_id);

-- ============================================================
-- 4. RLS
-- ============================================================
ALTER TABLE share_groups ENABLE ROW LEVEL SECURITY;
ALTER TABLE share_group_members ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "share_groups_service_access" ON share_groups;
CREATE POLICY "share_groups_service_access" ON share_groups FOR ALL USING (true);

DROP POLICY IF EXISTS "sgm_service_access" ON share_group_members;
CREATE POLICY "sgm_service_access" ON share_group_members FOR ALL USING (true);

-- ============================================================
-- 5. Expiry enforcement view (for quick queries)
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
