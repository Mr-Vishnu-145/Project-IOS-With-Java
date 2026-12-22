-- V1 Baseline Core Schema (idempotent for fresh environments; existing Neon DBs baseline at V6)

CREATE TABLE IF NOT EXISTS journal_entries (
    id VARCHAR(36) NOT NULL PRIMARY KEY,
    owner_user_id VARCHAR(36),
    title VARCHAR(120) NOT NULL,
    notes TEXT NOT NULL,
    mood VARCHAR(32) NOT NULL,
    category VARCHAR(40) NOT NULL,
    journal_date DATE NOT NULL,
    created_at TIMESTAMP WITH TIME ZONE NOT NULL,
    updated_at TIMESTAMP WITH TIME ZONE NOT NULL,
    status VARCHAR(20) NOT NULL,
    is_pinned BOOLEAN NOT NULL DEFAULT FALSE,
    is_favorite BOOLEAN NOT NULL DEFAULT FALSE,
    prompt_category VARCHAR(40),
    prompt_question VARCHAR(500),
    emotion_tags VARCHAR(500)
);

CREATE INDEX IF NOT EXISTS idx_journal_date ON journal_entries (journal_date);
CREATE INDEX IF NOT EXISTS idx_created_at ON journal_entries (created_at);
CREATE INDEX IF NOT EXISTS idx_updated_at ON journal_entries (updated_at);
CREATE INDEX IF NOT EXISTS idx_mood ON journal_entries (mood);
CREATE INDEX IF NOT EXISTS idx_category ON journal_entries (category);
CREATE INDEX IF NOT EXISTS idx_status ON journal_entries (status);
CREATE INDEX IF NOT EXISTS idx_pinned ON journal_entries (is_pinned);
CREATE INDEX IF NOT EXISTS idx_favorite ON journal_entries (is_favorite);
CREATE INDEX IF NOT EXISTS idx_journal_owner_user ON journal_entries (owner_user_id);

CREATE TABLE IF NOT EXISTS reflection_responses (
    id VARCHAR(36) NOT NULL PRIMARY KEY,
    owner_user_id VARCHAR(36),
    prompt_category VARCHAR(40) NOT NULL,
    prompt_question VARCHAR(500) NOT NULL,
    response_text TEXT NOT NULL,
    mood VARCHAR(32),
    reflection_date DATE NOT NULL,
    linked_entry_id VARCHAR(36),
    created_at TIMESTAMP WITH TIME ZONE NOT NULL,
    updated_at TIMESTAMP WITH TIME ZONE NOT NULL
);

CREATE INDEX IF NOT EXISTS idx_reflection_date ON reflection_responses (reflection_date);
CREATE INDEX IF NOT EXISTS idx_reflection_category ON reflection_responses (prompt_category);
CREATE INDEX IF NOT EXISTS idx_reflection_linked_entry ON reflection_responses (linked_entry_id);
CREATE INDEX IF NOT EXISTS idx_reflection_owner_user ON reflection_responses (owner_user_id);

CREATE TABLE IF NOT EXISTS app_users (
    id VARCHAR(36) NOT NULL PRIMARY KEY,
    firebase_uid VARCHAR(128) UNIQUE,
    email VARCHAR(160) UNIQUE,
    email_verified BOOLEAN NOT NULL DEFAULT FALSE,
    display_name VARCHAR(100) NOT NULL,
    phone_number VARCHAR(32),
    profile_image_url VARCHAR(512),
    password_hash VARCHAR(120),
    role VARCHAR(20) NOT NULL DEFAULT 'USER',
    status VARCHAR(20) NOT NULL DEFAULT 'ACTIVE',
    status_reason VARCHAR(255),
    token_version INTEGER NOT NULL DEFAULT 0,
    created_at TIMESTAMP WITH TIME ZONE NOT NULL,
    updated_at TIMESTAMP WITH TIME ZONE NOT NULL,
    last_login_at TIMESTAMP WITH TIME ZONE
);

CREATE INDEX IF NOT EXISTS idx_app_users_email ON app_users (email);
CREATE INDEX IF NOT EXISTS idx_app_users_role ON app_users (role);
CREATE INDEX IF NOT EXISTS idx_app_users_status ON app_users (status);
CREATE INDEX IF NOT EXISTS idx_app_users_created_at ON app_users (created_at);
CREATE INDEX IF NOT EXISTS idx_app_users_phone_number ON app_users (phone_number);

CREATE TABLE IF NOT EXISTS revoked_tokens (
    token_id VARCHAR(64) NOT NULL PRIMARY KEY,
    expires_at TIMESTAMP WITH TIME ZONE NOT NULL,
    revoked_at TIMESTAMP WITH TIME ZONE NOT NULL
);

CREATE INDEX IF NOT EXISTS idx_revoked_tokens_expires ON revoked_tokens (expires_at);

CREATE TABLE IF NOT EXISTS managed_prompts (
    id VARCHAR(36) NOT NULL PRIMARY KEY,
    category VARCHAR(40) NOT NULL,
    question VARCHAR(500) NOT NULL,
    helper_text VARCHAR(500),
    status VARCHAR(20) NOT NULL DEFAULT 'DRAFT',
    display_order INTEGER NOT NULL DEFAULT 0,
    created_at TIMESTAMP WITH TIME ZONE NOT NULL,
    updated_at TIMESTAMP WITH TIME ZONE NOT NULL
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
    created_at TIMESTAMP WITH TIME ZONE NOT NULL,
    updated_at TIMESTAMP WITH TIME ZONE NOT NULL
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
    updated_at TIMESTAMP WITH TIME ZONE NOT NULL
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
    created_at TIMESTAMP WITH TIME ZONE NOT NULL
);

CREATE INDEX IF NOT EXISTS idx_audit_logs_created_at ON audit_logs (created_at);
CREATE INDEX IF NOT EXISTS idx_audit_logs_action ON audit_logs (action);
CREATE INDEX IF NOT EXISTS idx_audit_logs_actor ON audit_logs (actor_email);

CREATE TABLE IF NOT EXISTS refresh_tokens (
    id VARCHAR(36) NOT NULL PRIMARY KEY,
    user_id VARCHAR(36) NOT NULL,
    token_hash VARCHAR(64) NOT NULL UNIQUE,
    expires_at TIMESTAMP WITH TIME ZONE NOT NULL,
    created_at TIMESTAMP WITH TIME ZONE NOT NULL,
    revoked_at TIMESTAMP WITH TIME ZONE
);

CREATE INDEX IF NOT EXISTS idx_refresh_tokens_user ON refresh_tokens (user_id);
CREATE INDEX IF NOT EXISTS idx_refresh_tokens_hash ON refresh_tokens (token_hash);
CREATE INDEX IF NOT EXISTS idx_refresh_tokens_expires ON refresh_tokens (expires_at);

CREATE TABLE IF NOT EXISTS password_reset_tokens (
    id VARCHAR(36) NOT NULL PRIMARY KEY,
    user_id VARCHAR(36) NOT NULL,
    token_hash VARCHAR(64) NOT NULL UNIQUE,
    expires_at TIMESTAMP WITH TIME ZONE NOT NULL,
    used_at TIMESTAMP WITH TIME ZONE,
    created_at TIMESTAMP WITH TIME ZONE NOT NULL
);

CREATE INDEX IF NOT EXISTS idx_password_reset_user ON password_reset_tokens (user_id);
CREATE INDEX IF NOT EXISTS idx_password_reset_hash ON password_reset_tokens (token_hash);
CREATE INDEX IF NOT EXISTS idx_password_reset_expires ON password_reset_tokens (expires_at);

CREATE TABLE IF NOT EXISTS user_auth_providers (
    id VARCHAR(36) NOT NULL PRIMARY KEY,
    user_id VARCHAR(36) NOT NULL REFERENCES app_users(id) ON DELETE CASCADE,
    provider VARCHAR(24) NOT NULL,
    provider_subject VARCHAR(191) NOT NULL,
    provider_email VARCHAR(160),
    created_at TIMESTAMP WITH TIME ZONE NOT NULL,
    CONSTRAINT uk_user_auth_provider_identity UNIQUE (provider, provider_subject),
    CONSTRAINT uk_user_auth_user_provider UNIQUE (user_id, provider)
);

CREATE INDEX IF NOT EXISTS idx_user_auth_providers_user_id ON user_auth_providers (user_id);

CREATE TABLE IF NOT EXISTS user_passkeys (
    id VARCHAR(36) NOT NULL PRIMARY KEY,
    user_id VARCHAR(36) NOT NULL REFERENCES app_users(id) ON DELETE CASCADE,
    credential_id VARCHAR(255) NOT NULL UNIQUE,
    public_key TEXT NOT NULL,
    sign_count BIGINT NOT NULL DEFAULT 0,
    device_name VARCHAR(120),
    created_at TIMESTAMP WITH TIME ZONE NOT NULL,
    last_used_at TIMESTAMP WITH TIME ZONE
);

CREATE INDEX IF NOT EXISTS idx_user_passkeys_user_id ON user_passkeys (user_id);
