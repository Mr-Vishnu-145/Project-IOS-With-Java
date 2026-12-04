-- Optional sample seed rows for testing in PostgreSQL (Neon / neondb)
INSERT INTO journal_entries (
    id, title, notes, mood, category, journal_date, created_at, updated_at, status, is_pinned
) VALUES
(
    gen_random_uuid()::text,
    'Morning Walk & Clear Mind',
    'Took a slow 25-minute walk before breakfast. Focusing on steady breathing helped set a calm tone for the day.',
    'CALM',
    'HEALTH_AND_WELLNESS',
    CURRENT_DATE,
    NOW(),
    NOW(),
    'PUBLISHED',
    TRUE
),
(
    gen_random_uuid()::text,
    'Backend Architecture Study',
    'Set up Spring Boot REST endpoints connected to PostgreSQL using Spring Data JPA.',
    'GRATEFUL',
    'STUDIES',
    CURRENT_DATE - INTERVAL '1 day',
    NOW(),
    NOW(),
    'PUBLISHED',
    FALSE
),
(
    gen_random_uuid()::text,
    'Weekend Family Plans',
    'Need to finalize dinner plans with family.',
    'HAPPY',
    'FAMILY',
    CURRENT_DATE - INTERVAL '2 days',
    NOW(),
    NOW(),
    'DRAFT',
    FALSE
);
