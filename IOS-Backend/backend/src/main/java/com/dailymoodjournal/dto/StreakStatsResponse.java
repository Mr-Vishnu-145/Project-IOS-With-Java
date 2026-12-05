package com.dailymoodjournal.dto;

import java.time.LocalDate;
import java.util.List;

public record StreakStatsResponse(
        int currentStreak,
        int longestStreak,
        int weeklyGoal,
        int entriesThisWeek,
        boolean todayLogged,
        List<LocalDate> activeDatesThisWeek,
        List<LocalDate> activeDatesInMonth,
        int totalActiveDays
) {
}
