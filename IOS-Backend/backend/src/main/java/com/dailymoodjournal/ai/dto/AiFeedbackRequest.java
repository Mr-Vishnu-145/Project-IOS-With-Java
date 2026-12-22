package com.dailymoodjournal.ai.dto;

import com.dailymoodjournal.ai.model.AiFeedbackRating;
import jakarta.validation.constraints.NotNull;
import jakarta.validation.constraints.Size;
import java.util.UUID;

public record AiFeedbackRequest(
        UUID conversationId,

        @NotNull(message = "Message ID is required.")
        UUID messageId,

        @NotNull(message = "Feedback rating is required.")
        AiFeedbackRating rating,

        @Size(max = 1000, message = "Feedback comment must be 1000 characters or fewer.")
        String comment
) {
}
