package com.dailymoodjournal.ai.dto;

import jakarta.validation.constraints.NotBlank;
import java.util.UUID;

public record AiChatRequest(
        UUID conversationId,
        @NotBlank(message = "Message content cannot be blank.")
        String message
) {
}
