package com.dailymoodjournal.ai.dto;

import java.time.Instant;
import java.util.List;

public record JournalAnalysisResponse(
        String journalEntryId,
        List<String> mainThemes,
        List<String> possibleEmotions,
        List<String> challenges,
        List<String> achievements,
        List<String> suggestions,
        String followUpQuestion,
        String interpretationNotice,
        boolean refreshed,
        Instant updatedAt
) {
}
