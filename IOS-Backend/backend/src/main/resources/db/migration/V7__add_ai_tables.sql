-- V7 Migration: Personal Growth Intelligence (Dify AI) tables
-- Compatible with PostgreSQL (Neon) and H2 (MODE=PostgreSQL). Preserves all existing tables and data.

CREATE TABLE IF NOT EXISTS ai_conversations (
    id UUID NOT NULL PRIMARY KEY,
    user_id VARCHAR(36) NOT NULL REFERENCES app_users(id) ON DELETE CASCADE,
    dify_conversation_id VARCHAR(255),
    title VARCHAR(200) NOT NULL,
    status VARCHAR(20) NOT NULL DEFAULT 'ACTIVE',
    created_at TIMESTAMP WITH TIME ZONE NOT NULL,
    updated_at TIMESTAMP WITH TIME ZONE NOT NULL
);

CREATE INDEX IF NOT EXISTS idx_ai_conversations_user_id ON ai_conversations (user_id);
CREATE INDEX IF NOT EXISTS idx_ai_conversations_updated_at ON ai_conversations (updated_at);
CREATE INDEX IF NOT EXISTS idx_ai_conversations_user_updated ON ai_conversations (user_id, updated_at);

CREATE TABLE IF NOT EXISTS ai_messages (
    id UUID NOT NULL PRIMARY KEY,
    conversation_id UUID NOT NULL REFERENCES ai_conversations(id) ON DELETE CASCADE,
    user_id VARCHAR(36) NOT NULL REFERENCES app_users(id) ON DELETE CASCADE,
    role VARCHAR(20) NOT NULL,
    content TEXT NOT NULL,
    status VARCHAR(20) NOT NULL,
    created_at TIMESTAMP WITH TIME ZONE NOT NULL
);

CREATE INDEX IF NOT EXISTS idx_ai_messages_conversation_id ON ai_messages (conversation_id);
CREATE INDEX IF NOT EXISTS idx_ai_messages_user_id ON ai_messages (user_id);
CREATE INDEX IF NOT EXISTS idx_ai_messages_created_at ON ai_messages (created_at);

CREATE TABLE IF NOT EXISTS ai_memories (
    id UUID NOT NULL PRIMARY KEY,
    user_id VARCHAR(36) NOT NULL REFERENCES app_users(id) ON DELETE CASCADE,
    memory_type VARCHAR(32) NOT NULL,
    content VARCHAR(1000) NOT NULL,
    source_type VARCHAR(40),
    source_id VARCHAR(64),
    approval_status VARCHAR(20) NOT NULL DEFAULT 'PENDING',
    is_active BOOLEAN NOT NULL DEFAULT TRUE,
    created_at TIMESTAMP WITH TIME ZONE NOT NULL,
    updated_at TIMESTAMP WITH TIME ZONE NOT NULL
);

CREATE INDEX IF NOT EXISTS idx_ai_memories_user_id ON ai_memories (user_id);
CREATE INDEX IF NOT EXISTS idx_ai_memories_user_status_active ON ai_memories (user_id, approval_status, is_active);

CREATE TABLE IF NOT EXISTS ai_feedback (
    id UUID NOT NULL PRIMARY KEY,
    user_id VARCHAR(36) NOT NULL REFERENCES app_users(id) ON DELETE CASCADE,
    conversation_id UUID NOT NULL REFERENCES ai_conversations(id) ON DELETE CASCADE,
    message_id UUID NOT NULL REFERENCES ai_messages(id) ON DELETE CASCADE,
    rating VARCHAR(20) NOT NULL,
    comment VARCHAR(1000),
    created_at TIMESTAMP WITH TIME ZONE NOT NULL,
    CONSTRAINT uk_ai_feedback_user_message UNIQUE (user_id, message_id)
);

CREATE INDEX IF NOT EXISTS idx_ai_feedback_user_id ON ai_feedback (user_id);
CREATE INDEX IF NOT EXISTS idx_ai_feedback_message_id ON ai_feedback (message_id);

CREATE TABLE IF NOT EXISTS ai_journal_analyses (
    id UUID NOT NULL PRIMARY KEY,
    user_id VARCHAR(36) NOT NULL REFERENCES app_users(id) ON DELETE CASCADE,
    journal_entry_id VARCHAR(36) NOT NULL REFERENCES journal_entries(id) ON DELETE CASCADE,
    analysis_type VARCHAR(40) NOT NULL,
    analysis_result TEXT NOT NULL,
    model_version VARCHAR(80),
    source_updated_at TIMESTAMP WITH TIME ZONE,
    created_at TIMESTAMP WITH TIME ZONE NOT NULL,
    updated_at TIMESTAMP WITH TIME ZONE NOT NULL,
    CONSTRAINT uk_ai_journal_analysis_entry UNIQUE (user_id, journal_entry_id, analysis_type)
);

CREATE INDEX IF NOT EXISTS idx_ai_journal_analyses_user_id ON ai_journal_analyses (user_id);
CREATE INDEX IF NOT EXISTS idx_ai_journal_analyses_entry_id ON ai_journal_analyses (journal_entry_id);

CREATE TABLE IF NOT EXISTS ai_usage_records (
    id UUID NOT NULL PRIMARY KEY,
    user_id VARCHAR(36) NOT NULL REFERENCES app_users(id) ON DELETE CASCADE,
    conversation_id UUID REFERENCES ai_conversations(id) ON DELETE SET NULL,
    provider VARCHAR(40) NOT NULL,
    model VARCHAR(80),
    input_tokens INTEGER,
    output_tokens INTEGER,
    status VARCHAR(20) NOT NULL,
    created_at TIMESTAMP WITH TIME ZONE NOT NULL
);

CREATE INDEX IF NOT EXISTS idx_ai_usage_records_user_id ON ai_usage_records (user_id);
CREATE INDEX IF NOT EXISTS idx_ai_usage_records_created_at ON ai_usage_records (created_at);

CREATE TABLE IF NOT EXISTS ai_rate_limits (
    rate_key VARCHAR(128) NOT NULL PRIMARY KEY,
    window_start TIMESTAMP WITH TIME ZONE NOT NULL,
    request_count INTEGER NOT NULL,
    updated_at TIMESTAMP WITH TIME ZONE NOT NULL
);

CREATE INDEX IF NOT EXISTS idx_ai_rate_limits_window_start ON ai_rate_limits (window_start);
