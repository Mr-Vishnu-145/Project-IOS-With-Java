package com.dailymoodjournal.dto;

import com.dailymoodjournal.model.AppGlobalSettings;
import java.time.Instant;

public record AppGlobalSettingsDto(
        int defaultWeeklyGoal,
        int minWeeklyGoal,
        int maxWeeklyGoal,
        boolean achievementsEnabled,
        boolean memoriesEnabled,
        boolean calmCornerEnabled,
        String maintenanceBanner,
        String updatedBy,
        Instant updatedAt
) {
    public static AppGlobalSettingsDto fromEntity(AppGlobalSettings entity) {
        return new AppGlobalSettingsDto(
                entity.getDefaultWeeklyGoal(),
                entity.getMinWeeklyGoal(),
                entity.getMaxWeeklyGoal(),
                entity.isAchievementsEnabled(),
                entity.isMemoriesEnabled(),
                entity.isCalmCornerEnabled(),
                entity.getMaintenanceBanner(),
                entity.getUpdatedBy(),
                entity.getUpdatedAt()
        );
    }
}

