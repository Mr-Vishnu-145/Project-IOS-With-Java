package com.dailymoodjournal.ai.dto;

import com.dailymoodjournal.ai.model.AiConversation;
import com.dailymoodjournal.ai.model.AiConversationStatus;
import java.time.Instant;
import java.util.UUID;

/**
 * Public-facing conversation DTO. Intentionally omits internal `difyConversationId`.
 */
public record AiConversationDto(
        UUID id,
        String title,
        AiConversationStatus status,
        Instant createdAt,
        Instant updatedAt
) {
    public static AiConversationDto fromEntity(AiConversation entity) {
        return new AiConversationDto(
                entity.getId(),
                entity.getTitle(),
                entity.getStatus(),
                entity.getCreatedAt(),
                entity.getUpdatedAt()
        );
    }
}
