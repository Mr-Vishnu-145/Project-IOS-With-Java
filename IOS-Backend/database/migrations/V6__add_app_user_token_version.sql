-- V6 Migration: Add session token_version to app_users so password reset and account suspension
-- immediately invalidate previously issued access JWTs before their expiration timestamp.

ALTER TABLE app_users
    ADD COLUMN IF NOT EXISTS token_version INTEGER NOT NULL DEFAULT 0;
