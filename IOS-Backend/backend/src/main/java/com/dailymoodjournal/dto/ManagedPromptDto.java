package com.dailymoodjournal.dto;

import com.dailymoodjournal.model.ContentStatus;
import com.dailymoodjournal.model.ManagedPrompt;
import java.time.Instant;

public record ManagedPromptDto(
        String id,
        String category,
        String question,
        String helperText,
        ContentStatus status,
        int displayOrder,
        Instant createdAt,
        Instant updatedAt
) {
    public static ManagedPromptDto fromEntity(ManagedPrompt entity) {
        return new ManagedPromptDto(
                entity.getId(),
                entity.getCategory(),
                entity.getQuestion(),
                entity.getHelperText(),
                entity.getStatus(),
                entity.getDisplayOrder(),
                entity.getCreatedAt(),
                entity.getUpdatedAt()
        );
    }
}

