-- 003_add_role_based_sharing.sql
-- Adds roles table and user_roles junction table for role-based document sharing

-- ============================================================
-- TABLE: roles
-- ============================================================
CREATE TABLE IF NOT EXISTS roles (
    role_id    UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    role_name  TEXT UNIQUE NOT NULL,
    description TEXT,
    created_at TIMESTAMPTZ DEFAULT NOW()
);

-- Insert default roles
INSERT INTO roles (role_name, description) VALUES
    ('viewer',   'Can view shared documents only'),
    ('editor',   'Can view and edit shared documents'),
    ('admin',    'Full access including sharing with others'),
    ('owner',    'Document owner with unrestricted access')
ON CONFLICT (role_name) DO NOTHING;

-- ============================================================
-- TABLE: user_roles (junction: which role a user has on a document)
-- ============================================================
CREATE TABLE IF NOT EXISTS user_roles (
    id          UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id     UUID NOT NULL REFERENCES users(user_id) ON DELETE CASCADE,
    document_id UUID NOT NULL REFERENCES documents(document_id) ON DELETE CASCADE,
    role_id     UUID NOT NULL REFERENCES roles(role_id) ON DELETE CASCADE,
    granted_by  UUID REFERENCES users(user_id) ON DELETE SET NULL,
    granted_at  TIMESTAMPTZ DEFAULT NOW(),
    UNIQUE(user_id, document_id)
);
CREATE INDEX IF NOT EXISTS idx_user_roles_user_id     ON user_roles(user_id);
CREATE INDEX IF NOT EXISTS idx_user_roles_document_id ON user_roles(document_id);
CREATE INDEX IF NOT EXISTS idx_user_roles_role_id     ON user_roles(role_id);

-- ============================================================
-- RLS for roles and user_roles
-- ============================================================
ALTER TABLE roles      ENABLE ROW LEVEL SECURITY;
ALTER TABLE user_roles ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "roles_read" ON roles;
CREATE POLICY "roles_read" ON roles FOR SELECT USING (true);

DROP POLICY IF EXISTS "user_roles_service_access" ON user_roles;
CREATE POLICY "user_roles_service_access" ON user_roles FOR ALL USING (true);
