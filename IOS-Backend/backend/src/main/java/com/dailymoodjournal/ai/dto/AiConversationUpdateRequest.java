package com.dailymoodjournal.ai.dto;

import com.dailymoodjournal.ai.model.AiConversationStatus;
import jakarta.validation.constraints.Size;

public record AiConversationUpdateRequest(
        @Size(max = 200, message = "Title must be 200 characters or fewer.")
        String title,
        AiConversationStatus status
) {
}
