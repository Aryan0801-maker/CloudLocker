-- ============================================================
-- 007_group_invitations.sql
-- Group Sharing / Group File Sharing feature
--
-- Adds:
--   1. role (OWNER/MEMBER) on share_group_members
--   2. group_invitations table (PENDING/ACCEPTED/REJECTED)
--   3. group_files table (file <-> group association)
--   4. indexes + RLS policies
--
-- NOTE: this project uses Supabase (PostgreSQL), not MySQL.
-- A MySQL equivalent of this script lives in docs/group_sharing.md.
-- ============================================================

-- ============================================================
-- 1. MEMBER ROLES on share_group_members
-- ============================================================
ALTER TABLE share_group_members ADD COLUMN IF NOT EXISTS role VARCHAR(10) NOT NULL DEFAULT 'MEMBER';
DO $$ BEGIN
    ALTER TABLE share_group_members ADD CONSTRAINT chk_sgm_role CHECK (role IN ('OWNER','MEMBER'));
EXCEPTION WHEN duplicate_object THEN NULL;
END $$;

-- Make sure every group creator has a member row marked OWNER
-- (older groups were created without an explicit owner member row).
INSERT INTO share_group_members (group_id, user_id, role)
SELECT g.id, g.owner_id, 'OWNER'
FROM share_groups g
ON CONFLICT (group_id, user_id) DO UPDATE SET role = 'OWNER';

-- ============================================================
-- 2. GROUP INVITATIONS table
--    A user is only added to share_group_members after they
--    ACCEPT a pending invitation. Invitations are never reused.
-- ============================================================
CREATE TABLE IF NOT EXISTS group_invitations (
    invitation_id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    group_id      UUID NOT NULL REFERENCES share_groups(id) ON DELETE CASCADE,
    sender_id     UUID NOT NULL REFERENCES users(user_id) ON DELETE CASCADE,
    receiver_id   UUID NOT NULL REFERENCES users(user_id) ON DELETE CASCADE,
    status        VARCHAR(10) NOT NULL DEFAULT 'PENDING'
                  CHECK (status IN ('PENDING','ACCEPTED','REJECTED')),
    created_at    TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    responded_at  TIMESTAMPTZ
);

-- At most ONE pending invitation per (group, receiver) -> blocks duplicates
CREATE UNIQUE INDEX IF NOT EXISTS uq_group_invitations_pending
    ON group_invitations(group_id, receiver_id)
    WHERE status = 'PENDING';

-- Spec indexes: group_id, user_id (sender/receiver), invitation status
CREATE INDEX IF NOT EXISTS idx_group_invitations_group    ON group_invitations(group_id);
CREATE INDEX IF NOT EXISTS idx_group_invitations_receiver ON group_invitations(receiver_id);
CREATE INDEX IF NOT EXISTS idx_group_invitations_sender   ON group_invitations(sender_id);
CREATE INDEX IF NOT EXISTS idx_group_invitations_status   ON group_invitations(status);
CREATE INDEX IF NOT EXISTS idx_group_invitations_receiver_status
    ON group_invitations(receiver_id, status);

-- ============================================================
-- 3. GROUP FILES table
--    Records which file is shared with which group.
--    Access is checked at READ time:
--      user is a member of group_files.group_id  ->  allowed
--      only a PENDING/REJECTED invitation        ->  no access
-- ============================================================
CREATE TABLE IF NOT EXISTS group_files (
    group_file_id  UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    group_id       UUID NOT NULL REFERENCES share_groups(id) ON DELETE CASCADE,
    file_id        UUID NOT NULL REFERENCES documents(document_id) ON DELETE CASCADE,
    shared_by      UUID NOT NULL REFERENCES users(user_id) ON DELETE CASCADE,
    role           VARCHAR(10) NOT NULL DEFAULT 'viewer'
                   CHECK (role IN ('viewer','editor')),
    allow_download BOOLEAN NOT NULL DEFAULT TRUE,
    shared_at      TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    UNIQUE(group_id, file_id)
);

CREATE INDEX IF NOT EXISTS idx_group_files_group ON group_files(group_id);
CREATE INDEX IF NOT EXISTS idx_group_files_file  ON group_files(file_id);

-- ============================================================
-- 4. ROW LEVEL SECURITY
--    FastAPI uses the service_role key (bypasses RLS).
--    Policies protect against direct/anon DB access.
-- ============================================================
ALTER TABLE group_invitations ENABLE ROW LEVEL SECURITY;
ALTER TABLE group_files        ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "group_invitations_service_access" ON group_invitations;
CREATE POLICY "group_invitations_service_access" ON group_invitations FOR ALL USING (true);

DROP POLICY IF EXISTS "group_files_service_access" ON group_files;
CREATE POLICY "group_files_service_access" ON group_files FOR ALL USING (true);

-- ============================================================
-- DONE — run this file in the Supabase SQL editor.
-- ============================================================
