package com.dailymoodjournal.ai.dto;

import com.dailymoodjournal.ai.model.AiMessageStatus;
import java.time.Instant;
import java.util.UUID;

public record AiChatResponse(
        UUID conversationId,
        UUID messageId,
        String answer,
        AiMessageStatus status,
        Instant createdAt
) {
}
