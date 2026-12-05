-- PostgreSQL Schema for Daily Mood & Journal Reflection Log (Neon / neondb)
CREATE TABLE IF NOT EXISTS journal_entries (
    id VARCHAR(36) NOT NULL PRIMARY KEY,
    title VARCHAR(120) NOT NULL,
    notes TEXT NOT NULL,
    mood VARCHAR(32) NOT NULL,
    category VARCHAR(40) NOT NULL,
    journal_date DATE NOT NULL,
    created_at TIMESTAMPTZ NOT NULL,
    updated_at TIMESTAMPTZ NOT NULL,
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

CREATE TABLE IF NOT EXISTS reflection_responses (
    id VARCHAR(36) NOT NULL PRIMARY KEY,
    prompt_category VARCHAR(40) NOT NULL,
    prompt_question VARCHAR(500) NOT NULL,
    response_text TEXT NOT NULL,
    mood VARCHAR(32),
    reflection_date DATE NOT NULL,
    linked_entry_id VARCHAR(36),
    created_at TIMESTAMPTZ NOT NULL,
    updated_at TIMESTAMPTZ NOT NULL
);

CREATE INDEX IF NOT EXISTS idx_reflection_date ON reflection_responses (reflection_date);
CREATE INDEX IF NOT EXISTS idx_reflection_category ON reflection_responses (prompt_category);
CREATE INDEX IF NOT EXISTS idx_reflection_linked_entry ON reflection_responses (linked_entry_id);
