package com.dailymoodjournal.dto;

import com.dailymoodjournal.model.EntryStatus;
import com.dailymoodjournal.model.JournalCategory;
import com.dailymoodjournal.model.Mood;
import com.dailymoodjournal.model.PromptCategory;
import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.NotNull;
import jakarta.validation.constraints.Size;
import java.time.LocalDate;
import java.util.List;

public record JournalEntryRequest(
        @NotBlank(message = "Please enter a title for your journal entry.")
        @Size(max = 120, message = "Title must be 120 characters or fewer.")
        String title,

        @NotNull(message = "Notes cannot be null.")
        @Size(max = 5000, message = "Notes must be 5000 characters or fewer.")
        String notes,

        @NotNull(message = "Mood is required.")
        Mood mood,

        @NotNull(message = "Category is required.")
        JournalCategory category,

        @NotNull(message = "Journal date is required.")
        LocalDate journalDate,

        @NotNull(message = "Entry status is required.")
        EntryStatus status,

        boolean isPinned,

        Boolean isFavorite,

        PromptCategory promptCategory,

        @Size(max = 500, message = "Prompt question must be 500 characters or fewer.")
        String promptQuestion,

        List<String> tags
) {
}
