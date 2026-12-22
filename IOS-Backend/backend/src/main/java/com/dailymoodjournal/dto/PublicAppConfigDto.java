package com.dailymoodjournal.dto;

import com.dailymoodjournal.model.AppGlobalSettings;
import java.time.Instant;

/**
 * Public-safe application configuration returned by `/api/content/config`.
 * Intentionally omits internal administrator attribution (`updatedBy`).
 */
public record PublicAppConfigDto(
        int defaultWeeklyGoal,
        int minWeeklyGoal,
        int maxWeeklyGoal,
        boolean achievementsEnabled,
        boolean memoriesEnabled,
        boolean calmCornerEnabled,
        String maintenanceBanner,
        Instant updatedAt
) {
    public static PublicAppConfigDto fromEntity(AppGlobalSettings entity) {
        return new PublicAppConfigDto(
                entity.getDefaultWeeklyGoal(),
                entity.getMinWeeklyGoal(),
                entity.getMaxWeeklyGoal(),
                entity.isAchievementsEnabled(),
                entity.isMemoriesEnabled(),
                entity.isCalmCornerEnabled(),
                entity.getMaintenanceBanner(),
                entity.getUpdatedAt()
        );
    }
}
