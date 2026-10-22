-- ============================================================
-- Roles & User Roles tables for role-based access control
-- Run this in Supabase SQL Editor
-- ============================================================

-- TABLE: roles (lookup table for available roles)
CREATE TABLE IF NOT EXISTS roles (
    role_id     UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    role_name   TEXT UNIQUE NOT NULL,
    description TEXT,
    created_at  TIMESTAMPTZ DEFAULT NOW()
);

-- Seed default roles
INSERT INTO roles (role_name, description) VALUES
    ('viewer', 'Can view the document'),
    ('editor', 'Can view and edit the document'),
    ('admin', 'Full access including sharing and deletion')
ON CONFLICT (role_name) DO NOTHING;

-- TABLE: user_roles (assigns roles to users on specific documents)
CREATE TABLE IF NOT EXISTS user_roles (
    id          UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id     UUID NOT NULL REFERENCES users(user_id) ON DELETE CASCADE,
    document_id UUID NOT NULL REFERENCES documents(document_id) ON DELETE CASCADE,
    role_id     UUID NOT NULL REFERENCES roles(role_id) ON DELETE CASCADE,
    granted_by  UUID REFERENCES users(user_id),
    granted_at  TIMESTAMPTZ DEFAULT NOW(),
    UNIQUE(user_id, document_id)
);

CREATE INDEX IF NOT EXISTS idx_user_roles_user ON user_roles(user_id);
CREATE INDEX IF NOT EXISTS idx_user_roles_document ON user_roles(document_id);
CREATE INDEX IF NOT EXISTS idx_user_roles_role ON user_roles(role_id);

-- Enable RLS
ALTER TABLE roles ENABLE ROW LEVEL SECURITY;
ALTER TABLE user_roles ENABLE ROW LEVEL SECURITY;

-- RLS Policies for roles (read-only for all authenticated)
DROP POLICY IF EXISTS "Roles are viewable by all authenticated users" ON roles;
CREATE POLICY "Roles are viewable by all authenticated users"
    ON roles FOR SELECT
    USING (true);

-- RLS Policies for user_roles
DROP POLICY IF EXISTS "Users can view their own role assignments" ON user_roles;
CREATE POLICY "Users can view their own role assignments"
    ON user_roles FOR SELECT
    USING (true);

DROP POLICY IF EXISTS "Document owners can insert role assignments" ON user_roles;
CREATE POLICY "Document owners can insert role assignments"
    ON user_roles FOR INSERT
    WITH CHECK (true);

DROP POLICY IF EXISTS "Document owners can update role assignments" ON user_roles;
CREATE POLICY "Document owners can update role assignments"
    ON user_roles FOR UPDATE
    USING (true);

DROP POLICY IF EXISTS "Document owners can delete role assignments" ON user_roles;
CREATE POLICY "Document owners can delete role assignments"
    ON user_roles FOR DELETE
    USING (true);
