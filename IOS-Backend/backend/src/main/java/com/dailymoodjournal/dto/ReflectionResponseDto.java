package com.dailymoodjournal.dto;

import com.dailymoodjournal.model.Mood;
import com.dailymoodjournal.model.PromptCategory;
import com.dailymoodjournal.model.ReflectionResponse;
import java.time.Instant;
import java.time.LocalDate;

public record ReflectionResponseDto(
        String id,
        PromptCategory promptCategory,
        String promptQuestion,
        String responseText,
        Mood mood,
        String moodEmoji,
        LocalDate reflectionDate,
        String linkedEntryId,
        int wordCount,
        Instant createdAt,
        Instant updatedAt
) {
    public static ReflectionResponseDto fromEntity(ReflectionResponse entity) {
        String trimmed = entity.getResponseText() == null ? "" : entity.getResponseText().trim();
        int words = trimmed.isEmpty() ? 0 : trimmed.split("\\s+").length;
        return new ReflectionResponseDto(
                entity.getId(),
                entity.getPromptCategory(),
                entity.getPromptQuestion(),
                entity.getResponseText(),
                entity.getMood(),
                entity.getMood() != null ? entity.getMood().getEmoji() : null,
                entity.getReflectionDate(),
                entity.getLinkedEntryId(),
                words,
                entity.getCreatedAt(),
                entity.getUpdatedAt()
        );
    }
}
