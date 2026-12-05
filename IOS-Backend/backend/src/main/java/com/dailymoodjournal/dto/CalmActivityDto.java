package com.dailymoodjournal.dto;

import com.dailymoodjournal.model.CalmActivity;
import com.dailymoodjournal.model.CalmActivityType;
import com.dailymoodjournal.model.ContentStatus;
import java.time.Instant;

public record CalmActivityDto(
        String id,
        CalmActivityType activityType,
        String title,
        String instructions,
        int durationSeconds,
        String educationalNote,
        ContentStatus status,
        int displayOrder,
        Instant createdAt,
        Instant updatedAt
) {
    public static CalmActivityDto fromEntity(CalmActivity entity) {
        return new CalmActivityDto(
                entity.getId(),
                entity.getActivityType(),
                entity.getTitle(),
                entity.getInstructions(),
                entity.getDurationSeconds(),
                entity.getEducationalNote(),
                entity.getStatus(),
                entity.getDisplayOrder(),
                entity.getCreatedAt(),
                entity.getUpdatedAt()
        );
    }
}

