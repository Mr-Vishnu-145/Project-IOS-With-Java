-- Backward-compatible PostgreSQL migration V2
-- Safely extends journal_entries and creates reflection_responses without dropping or altering existing data.

ALTER TABLE journal_entries
    ADD COLUMN IF NOT EXISTS is_favorite BOOLEAN NOT NULL DEFAULT FALSE;

ALTER TABLE journal_entries
    ADD COLUMN IF NOT EXISTS prompt_category VARCHAR(40);

ALTER TABLE journal_entries
    ADD COLUMN IF NOT EXISTS prompt_question VARCHAR(500);

ALTER TABLE journal_entries
    ADD COLUMN IF NOT EXISTS emotion_tags VARCHAR(500);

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
