-- 002_add_password_protection_and_roles.sql

-- 1. Add Password Protection columns to documents table
ALTER TABLE documents 
ADD COLUMN IF NOT EXISTS is_password_protected BOOLEAN DEFAULT FALSE,
ADD COLUMN IF NOT EXISTS password_hash TEXT;

-- 2. Update sharing table permission constraint
-- We need to drop the existing constraint and add a new one that includes 'editor' and 'admin'
ALTER TABLE sharing DROP CONSTRAINT IF EXISTS sharing_permission_check;

ALTER TABLE sharing 
ADD CONSTRAINT sharing_permission_check 
CHECK (permission IN ('view', 'download', 'editor', 'admin'));
