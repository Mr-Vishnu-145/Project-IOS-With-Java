package com.dailymoodjournal.dto;

import jakarta.validation.constraints.Max;
import jakarta.validation.constraints.Min;
import jakarta.validation.constraints.NotNull;
import jakarta.validation.constraints.Size;

public record AppGlobalSettingsRequest(
        @NotNull(message = "Default weekly goal is required.")
        @Min(value = 1, message = "Default weekly goal must be at least 1.")
        @Max(value = 7, message = "Default weekly goal cannot exceed 7.")
        Integer defaultWeeklyGoal,

        @NotNull(message = "Minimum weekly goal is required.")
        @Min(value = 1, message = "Minimum weekly goal must be at least 1.")
        @Max(value = 7, message = "Minimum weekly goal cannot exceed 7.")
        Integer minWeeklyGoal,

        @NotNull(message = "Maximum weekly goal is required.")
        @Min(value = 1, message = "Maximum weekly goal must be at least 1.")
        @Max(value = 7, message = "Maximum weekly goal cannot exceed 7.")
        Integer maxWeeklyGoal,

        @NotNull(message = "Achievements toggle is required.")
        Boolean achievementsEnabled,

        @NotNull(message = "Memories toggle is required.")
        Boolean memoriesEnabled,

        @NotNull(message = "Calm Corner toggle is required.")
        Boolean calmCornerEnabled,

        @Size(max = 280, message = "Maintenance banner must be 280 characters or fewer.")
        String maintenanceBanner
) {
}

