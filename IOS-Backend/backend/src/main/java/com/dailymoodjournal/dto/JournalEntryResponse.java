package com.dailymoodjournal.dto;

import com.dailymoodjournal.model.EntryStatus;
import com.dailymoodjournal.model.JournalCategory;
import com.dailymoodjournal.model.JournalEntry;
import com.dailymoodjournal.model.Mood;
import java.time.Instant;
import java.time.LocalDate;

public record JournalEntryResponse(
        String id,
        String title,
        String notes,
        Mood mood,
        String moodEmoji,
        JournalCategory category,
        LocalDate journalDate,
        Instant createdAt,
        Instant updatedAt,
        EntryStatus status,
        boolean isPinned
) {
    public static JournalEntryResponse fromEntity(JournalEntry entry) {
        return new JournalEntryResponse(
                entry.getId(),
                entry.getTitle(),
                entry.getNotes(),
                entry.getMood(),
                entry.getMood().getEmoji(),
                entry.getCategory(),
                entry.getJournalDate(),
                entry.getCreatedAt(),
                entry.getUpdatedAt(),
                entry.getStatus(),
                entry.isPinned()
        );
    }
}
