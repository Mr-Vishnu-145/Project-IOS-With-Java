package com.dailymoodjournal.ai.dto;

import com.dailymoodjournal.ai.model.AiMessage;
import com.dailymoodjournal.ai.model.AiMessageRole;
import com.dailymoodjournal.ai.model.AiMessageStatus;
import java.time.Instant;
import java.util.UUID;

public record AiMessageDto(
        UUID id,
        UUID conversationId,
        AiMessageRole role,
        String content,
        AiMessageStatus status,
        Instant createdAt
) {
    public static AiMessageDto fromEntity(AiMessage entity) {
        return new AiMessageDto(
                entity.getId(),
                entity.getConversationId(),
                entity.getRole(),
                entity.getContent(),
                entity.getStatus(),
                entity.getCreatedAt()
        );
    }
}
