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
    is_pinned BOOLEAN NOT NULL DEFAULT FALSE
);

CREATE INDEX IF NOT EXISTS idx_journal_date ON journal_entries (journal_date);
CREATE INDEX IF NOT EXISTS idx_created_at ON journal_entries (created_at);
CREATE INDEX IF NOT EXISTS idx_updated_at ON journal_entries (updated_at);
CREATE INDEX IF NOT EXISTS idx_mood ON journal_entries (mood);
CREATE INDEX IF NOT EXISTS idx_category ON journal_entries (category);
CREATE INDEX IF NOT EXISTS idx_status ON journal_entries (status);
CREATE INDEX IF NOT EXISTS idx_pinned ON journal_entries (is_pinned);
