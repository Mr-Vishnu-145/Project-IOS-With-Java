-- Optional sample seed rows for testing in MySQL Workbench
USE daily_mood_journal;

INSERT INTO journal_entries (
    id, title, notes, mood, category, journal_date, created_at, updated_at, status, is_pinned
) VALUES
(
    UUID(),
    'Morning Walk & Clear Mind',
    'Took a slow 25-minute walk before breakfast. Focusing on steady breathing helped set a calm tone for the day.',
    'CALM',
    'HEALTH_AND_WELLNESS',
    CURDATE(),
    NOW(6),
    NOW(6),
    'PUBLISHED',
    TRUE
),
(
    UUID(),
    'Backend Architecture Study',
    'Set up Spring Boot REST endpoints connected to MySQL using Spring Data JPA.',
    'GRATEFUL',
    'STUDIES',
    DATE_SUB(CURDATE(), INTERVAL 1 DAY),
    NOW(6),
    NOW(6),
    'PUBLISHED',
    FALSE
),
(
    UUID(),
    'Weekend Family Plans',
    'Need to finalize dinner plans with family.',
    'HAPPY',
    'FAMILY',
    DATE_SUB(CURDATE(), INTERVAL 2 DAY),
    NOW(6),
    NOW(6),
    'DRAFT',
    FALSE
);
