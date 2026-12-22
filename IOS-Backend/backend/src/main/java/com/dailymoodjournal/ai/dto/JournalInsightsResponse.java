package com.dailymoodjournal.ai.dto;

import java.util.List;

public record JournalInsightsResponse(
        int analyzedEntriesCount,
        boolean sufficientEvidence,
        String evidenceNotice,
        List<ThemeFrequency> topThemes,
        List<ThemeFrequency> topPossibleEmotions,
        List<JournalAnalysisResponse> recentAnalyses
) {
    public record ThemeFrequency(String label, long count) {
    }
}
