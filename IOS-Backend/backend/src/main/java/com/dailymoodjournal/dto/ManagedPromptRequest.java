package com.dailymoodjournal.dto;

import com.dailymoodjournal.model.ContentStatus;
import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.Size;

public record ManagedPromptRequest(
        @NotBlank(message = "Prompt category is required.")
        @Size(max = 40, message = "Category must be 40 characters or fewer.")
        String category,

        @NotBlank(message = "Prompt question is required.")
        @Size(max = 500, message = "Question must be 500 characters or fewer.")
        String question,

        @Size(max = 500, message = "Helper text must be 500 characters or fewer.")
        String helperText,

        ContentStatus status,

        Integer displayOrder
) {
}

