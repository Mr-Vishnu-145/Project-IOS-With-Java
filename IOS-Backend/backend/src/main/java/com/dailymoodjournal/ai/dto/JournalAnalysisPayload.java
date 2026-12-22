package com.dailymoodjournal.ai.dto;

import com.fasterxml.jackson.annotation.JsonIgnoreProperties;
import java.util.List;

@JsonIgnoreProperties(ignoreUnknown = true)
public record JournalAnalysisPayload(
        List<String> mainThemes,
        List<String> possibleEmotions,
        List<String> challenges,
        List<String> achievements,
        List<String> suggestions,
        String followUpQuestion
) {
}
