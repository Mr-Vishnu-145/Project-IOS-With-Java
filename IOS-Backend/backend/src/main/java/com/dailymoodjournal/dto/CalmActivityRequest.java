package com.dailymoodjournal.dto;

import com.dailymoodjournal.model.CalmActivityType;
import com.dailymoodjournal.model.ContentStatus;
import jakarta.validation.constraints.Max;
import jakarta.validation.constraints.Min;
import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.NotNull;
import jakarta.validation.constraints.Size;

public record CalmActivityRequest(
        @NotNull(message = "Activity type is required.")
        CalmActivityType activityType,

        @NotBlank(message = "Title is required.")
        @Size(max = 140, message = "Title must be 140 characters or fewer.")
        String title,

        @NotBlank(message = "Instructions are required.")
        @Size(max = 3000, message = "Instructions must be 3000 characters or fewer.")
        String instructions,

        @NotNull(message = "Duration in seconds is required.")
        @Min(value = 30, message = "Duration must be at least 30 seconds.")
        @Max(value = 1800, message = "Duration must be 1800 seconds (30 minutes) or fewer.")
        Integer durationSeconds,

        @Size(max = 600, message = "Educational note must be 600 characters or fewer.")
        String educationalNote,

        ContentStatus status,

        Integer displayOrder
) {
}

