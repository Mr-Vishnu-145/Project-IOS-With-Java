package com.dailymoodjournal.ai.dto;

import com.dailymoodjournal.ai.model.AiFeedback;
import com.dailymoodjournal.ai.model.AiFeedbackRating;
import java.time.Instant;
import java.util.UUID;

public record AiFeedbackResponse(
        UUID id,
        UUID conversationId,
        UUID messageId,
        AiFeedbackRating rating,
        String comment,
        Instant createdAt
) {
    public static AiFeedbackResponse fromEntity(AiFeedback entity) {
        return new AiFeedbackResponse(
                entity.getId(),
                entity.getConversationId(),
                entity.getMessageId(),
                entity.getRating(),
                entity.getComment(),
                entity.getCreatedAt()
        );
    }
}
