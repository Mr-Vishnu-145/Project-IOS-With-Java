-- V5 Migration: Firebase identity columns on app_users, linked user_auth_providers, and WebAuthn user_passkeys

ALTER TABLE app_users
    ADD COLUMN IF NOT EXISTS firebase_uid VARCHAR(128);

ALTER TABLE app_users
    ADD COLUMN IF NOT EXISTS email_verified BOOLEAN NOT NULL DEFAULT FALSE;

ALTER TABLE app_users
    ADD COLUMN IF NOT EXISTS phone_number VARCHAR(32);

ALTER TABLE app_users
    ADD COLUMN IF NOT EXISTS profile_image_url VARCHAR(512);

ALTER TABLE app_users
    ALTER COLUMN email DROP NOT NULL;

ALTER TABLE app_users
    ALTER COLUMN password_hash DROP NOT NULL;

CREATE UNIQUE INDEX IF NOT EXISTS uk_app_users_firebase_uid ON app_users (firebase_uid);
CREATE INDEX IF NOT EXISTS idx_app_users_phone_number ON app_users (phone_number);

CREATE TABLE IF NOT EXISTS user_auth_providers (
    id VARCHAR(36) NOT NULL PRIMARY KEY,
    user_id VARCHAR(36) NOT NULL REFERENCES app_users(id) ON DELETE CASCADE,
    provider VARCHAR(24) NOT NULL,
    provider_subject VARCHAR(191) NOT NULL,
    provider_email VARCHAR(160),
    created_at TIMESTAMPTZ NOT NULL,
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
    created_at TIMESTAMPTZ NOT NULL,
    last_used_at TIMESTAMPTZ
);

CREATE INDEX IF NOT EXISTS idx_user_passkeys_user_id ON user_passkeys (user_id);

-- Backfill PASSWORD provider for pre-existing local accounts
INSERT INTO user_auth_providers (id, user_id, provider, provider_subject, provider_email, created_at)
SELECT u.id, u.id, 'PASSWORD', u.id, u.email, u.created_at
FROM app_users u
WHERE u.password_hash IS NOT NULL
  AND NOT EXISTS (
      SELECT 1 FROM user_auth_providers p
      WHERE p.user_id = u.id AND p.provider = 'PASSWORD'
  );
