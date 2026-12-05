package com.dailymoodjournal.dto;

import java.time.LocalDate;
import java.util.List;

public record AdminDashboardResponse(
        LocalDate startDate,
        LocalDate endDate,
        long totalUsers,
        long activeUsers,
        long suspendedUsers,
        long totalJournalEntries,
        long entriesInRange,
        long activeContributorsInRange,
        long publishedPrompts,
        long publishedCalmActivities,
        long totalAuditLogs,
        boolean privacySuppressedSmallGroups,
        int privacyThreshold,
        List<DateCountDto> registrationsOverTime,
        List<DateCountDto> entriesOverTime,
        List<NamedCountDto> moodDistribution
) {
}

