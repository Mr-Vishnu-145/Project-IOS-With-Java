-- Optional sample seed rows for testing in Turso / libSQL
INSERT INTO journal_entries (
    id, title, notes, mood, category, journal_date, created_at, updated_at, status, is_pinned
) VALUES
(
    lower(hex(randomblob(4)) || '-' || hex(randomblob(2)) || '-4' || substr(hex(randomblob(2)),2) || '-' || substr('89ab',abs(random()) % 4 + 1, 1) || substr(hex(randomblob(2)),2) || '-' || hex(randomblob(6))),
    'Morning Walk & Clear Mind',
    'Took a slow 25-minute walk before breakfast. Focusing on steady breathing helped set a calm tone for the day.',
    'CALM',
    'HEALTH_AND_WELLNESS',
    date('now'),
    datetime('now'),
    datetime('now'),
    'PUBLISHED',
    1
),
(
    lower(hex(randomblob(4)) || '-' || hex(randomblob(2)) || '-4' || substr(hex(randomblob(2)),2) || '-' || substr('89ab',abs(random()) % 4 + 1, 1) || substr(hex(randomblob(2)),2) || '-' || hex(randomblob(6))),
    'Backend Architecture Study',
    'Set up Spring Boot REST endpoints connected to Turso (libSQL) using Spring Data JPA.',
    'GRATEFUL',
    'STUDIES',
    date('now', '-1 day'),
    datetime('now'),
    datetime('now'),
    'PUBLISHED',
    0
),
(
    lower(hex(randomblob(4)) || '-' || hex(randomblob(2)) || '-4' || substr(hex(randomblob(2)),2) || '-' || substr('89ab',abs(random()) % 4 + 1, 1) || substr(hex(randomblob(2)),2) || '-' || hex(randomblob(6))),
    'Weekend Family Plans',
    'Need to finalize dinner plans with family.',
    'HAPPY',
    'FAMILY',
    date('now', '-2 days'),
    datetime('now'),
    datetime('now'),
    'DRAFT',
    0
);
