package com.dailymoodjournal.dto;

import com.dailymoodjournal.model.EntryStatus;
import com.dailymoodjournal.model.JournalCategory;
import com.dailymoodjournal.model.JournalEntry;
import com.dailymoodjournal.model.Mood;
import com.dailymoodjournal.model.PromptCategory;
import java.time.Instant;
import java.time.LocalDate;
import java.util.Arrays;
import java.util.List;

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
        boolean isPinned,
        boolean isFavorite,
        PromptCategory promptCategory,
        String promptQuestion,
        List<String> tags
) {
    public static JournalEntryResponse fromEntity(JournalEntry entry) {
        List<String> parsedTags = (entry.getEmotionTags() == null || entry.getEmotionTags().isBlank())
                ? List.of()
                : Arrays.stream(entry.getEmotionTags().split(","))
                        .map(String::trim)
                        .filter(s -> !s.isEmpty())
                        .toList();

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
                entry.isPinned(),
                entry.isFavorite(),
                entry.getPromptCategory(),
                entry.getPromptQuestion(),
                parsedTags
        );
    }
}
