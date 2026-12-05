package com.dailymoodjournal.dto;

import java.time.LocalDate;
import java.util.List;

public record AdminAnalyticsResponse(
        LocalDate startDate,
        LocalDate endDate,
        int privacyThreshold,
        boolean privacySuppressedSmallGroups,
        long totalEntriesInRange,
        long activeContributorsInRange,
        long totalPromptResponses,
        List<DateCountDto> registrationsByDay,
        List<DateCountDto> entriesByDay,
        List<NamedCountDto> moodDistribution,
        List<NamedCountDto> categoryDistribution,
        List<NamedCountDto> statusBreakdown
) {
}

