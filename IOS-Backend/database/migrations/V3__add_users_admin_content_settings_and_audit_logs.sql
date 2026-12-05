-- V3 Migration: Admin authentication, user ownership isolation, managed content, global settings, and immutable audit logs

ALTER TABLE journal_entries
    ADD COLUMN IF NOT EXISTS owner_user_id VARCHAR(36);

CREATE INDEX IF NOT EXISTS idx_journal_owner_user ON journal_entries (owner_user_id);

ALTER TABLE reflection_responses
    ADD COLUMN IF NOT EXISTS owner_user_id VARCHAR(36);

CREATE INDEX IF NOT EXISTS idx_reflection_owner_user ON reflection_responses (owner_user_id);

CREATE TABLE IF NOT EXISTS app_users (
    id VARCHAR(36) NOT NULL PRIMARY KEY,
    email VARCHAR(160) NOT NULL UNIQUE,
    display_name VARCHAR(100) NOT NULL,
    password_hash VARCHAR(120) NOT NULL,
    role VARCHAR(20) NOT NULL DEFAULT 'USER',
    status VARCHAR(20) NOT NULL DEFAULT 'ACTIVE',
    status_reason VARCHAR(255),
    created_at TIMESTAMPTZ NOT NULL,
    updated_at TIMESTAMPTZ NOT NULL,
    last_login_at TIMESTAMPTZ
);

CREATE INDEX IF NOT EXISTS idx_app_users_email ON app_users (email);
CREATE INDEX IF NOT EXISTS idx_app_users_role ON app_users (role);
CREATE INDEX IF NOT EXISTS idx_app_users_status ON app_users (status);
CREATE INDEX IF NOT EXISTS idx_app_users_created_at ON app_users (created_at);

CREATE TABLE IF NOT EXISTS revoked_tokens (
    token_id VARCHAR(64) NOT NULL PRIMARY KEY,
    expires_at TIMESTAMPTZ NOT NULL,
    revoked_at TIMESTAMPTZ NOT NULL
);

CREATE INDEX IF NOT EXISTS idx_revoked_tokens_expires ON revoked_tokens (expires_at);

CREATE TABLE IF NOT EXISTS managed_prompts (
    id VARCHAR(36) NOT NULL PRIMARY KEY,
    category VARCHAR(40) NOT NULL,
    question VARCHAR(500) NOT NULL,
    helper_text VARCHAR(500),
    status VARCHAR(20) NOT NULL DEFAULT 'DRAFT',
    display_order INTEGER NOT NULL DEFAULT 0,
    created_at TIMESTAMPTZ NOT NULL,
    updated_at TIMESTAMPTZ NOT NULL
);

CREATE INDEX IF NOT EXISTS idx_managed_prompts_status ON managed_prompts (status);
CREATE INDEX IF NOT EXISTS idx_managed_prompts_category ON managed_prompts (category);

CREATE TABLE IF NOT EXISTS calm_activities (
    id VARCHAR(36) NOT NULL PRIMARY KEY,
    activity_type VARCHAR(30) NOT NULL,
    title VARCHAR(140) NOT NULL,
    instructions TEXT NOT NULL,
    duration_seconds INTEGER NOT NULL,
    educational_note VARCHAR(600),
    status VARCHAR(20) NOT NULL DEFAULT 'DRAFT',
    display_order INTEGER NOT NULL DEFAULT 0,
    created_at TIMESTAMPTZ NOT NULL,
    updated_at TIMESTAMPTZ NOT NULL
);

CREATE INDEX IF NOT EXISTS idx_calm_activities_status ON calm_activities (status);
CREATE INDEX IF NOT EXISTS idx_calm_activities_type ON calm_activities (activity_type);

CREATE TABLE IF NOT EXISTS app_global_settings (
    id VARCHAR(36) NOT NULL PRIMARY KEY,
    default_weekly_goal INTEGER NOT NULL DEFAULT 3,
    min_weekly_goal INTEGER NOT NULL DEFAULT 1,
    max_weekly_goal INTEGER NOT NULL DEFAULT 7,
    achievements_enabled BOOLEAN NOT NULL DEFAULT TRUE,
    memories_enabled BOOLEAN NOT NULL DEFAULT TRUE,
    calm_corner_enabled BOOLEAN NOT NULL DEFAULT TRUE,
    maintenance_banner VARCHAR(280),
    updated_by VARCHAR(160),
    updated_at TIMESTAMPTZ NOT NULL
);

CREATE TABLE IF NOT EXISTS audit_logs (
    id VARCHAR(36) NOT NULL PRIMARY KEY,
    actor_user_id VARCHAR(36),
    actor_email VARCHAR(160) NOT NULL,
    action VARCHAR(64) NOT NULL,
    resource_type VARCHAR(64) NOT NULL,
    resource_id VARCHAR(64),
    outcome VARCHAR(24) NOT NULL,
    summary VARCHAR(500),
    created_at TIMESTAMPTZ NOT NULL
);

CREATE INDEX IF NOT EXISTS idx_audit_logs_created_at ON audit_logs (created_at);
CREATE INDEX IF NOT EXISTS idx_audit_logs_action ON audit_logs (action);
CREATE INDEX IF NOT EXISTS idx_audit_logs_actor ON audit_logs (actor_email);

