package com.dailymoodjournal.dto;

import com.dailymoodjournal.model.Mood;
import com.dailymoodjournal.model.PromptCategory;
import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.NotNull;
import jakarta.validation.constraints.Size;
import java.time.LocalDate;

public record ReflectionResponseRequest(
        @NotNull(message = "Prompt category is required.")
        PromptCategory promptCategory,

        @NotBlank(message = "Prompt question cannot be empty.")
        @Size(max = 500, message = "Prompt question must be 500 characters or fewer.")
        String promptQuestion,

        @NotBlank(message = "Please write your reflection response before saving.")
        @Size(max = 5000, message = "Reflection response must be 5000 characters or fewer.")
        String responseText,

        Mood mood,

        @NotNull(message = "Reflection date is required.")
        LocalDate reflectionDate,

        String linkedEntryId
) {
}
