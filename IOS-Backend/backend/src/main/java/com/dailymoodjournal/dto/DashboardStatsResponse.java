package com.dailymoodjournal.dto;

import java.util.List;

public record DashboardStatsResponse(
        long totalEntries,
        long entriesThisWeek,
        long publishedCount,
        long draftCount,
        long pinnedCount,
        List<MoodCountDto> moodDistribution,
        List<JournalEntryResponse> recentEntries
) {
}
