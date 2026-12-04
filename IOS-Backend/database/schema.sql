-- MySQL 8.0 Schema for Daily Mood & Journal Reflection Log
CREATE DATABASE IF NOT EXISTS daily_mood_journal
  CHARACTER SET utf8mb4
  COLLATE utf8mb4_unicode_ci;

USE daily_mood_journal;

CREATE TABLE IF NOT EXISTS journal_entries (
    id CHAR(36) NOT NULL PRIMARY KEY,
    title VARCHAR(120) NOT NULL,
    notes TEXT NOT NULL,
    mood VARCHAR(32) NOT NULL,
    category VARCHAR(40) NOT NULL,
    journal_date DATE NOT NULL,
    created_at DATETIME(6) NOT NULL,
    updated_at DATETIME(6) NOT NULL,
    status VARCHAR(20) NOT NULL,
    is_pinned BOOLEAN NOT NULL DEFAULT FALSE,
    INDEX idx_journal_date (journal_date),
    INDEX idx_created_at (created_at),
    INDEX idx_updated_at (updated_at),
    INDEX idx_mood (mood),
    INDEX idx_category (category),
    INDEX idx_status (status),
    INDEX idx_pinned (is_pinned)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;
