package com.dailymoodjournal.ai.controller;

import com.dailymoodjournal.ai.dto.JournalAnalysisResponse;
import com.dailymoodjournal.ai.dto.JournalInsightsResponse;
import com.dailymoodjournal.ai.service.JournalIntelligenceService;
import com.dailymoodjournal.security.CurrentUserProvider;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.RestController;

@RestController
@RequestMapping("/api/ai/journal")
public class AiJournalController {

    private final JournalIntelligenceService journalIntelligenceService;
    private final CurrentUserProvider currentUserProvider;

    public AiJournalController(
            JournalIntelligenceService journalIntelligenceService,
            CurrentUserProvider currentUserProvider
    ) {
        this.journalIntelligenceService = journalIntelligenceService;
        this.currentUserProvider = currentUserProvider;
    }

    @PostMapping("/{entryId}/analyse")
    public JournalAnalysisResponse analyseEntry(
            @PathVariable String entryId,
            @RequestParam(defaultValue = "false") boolean refresh
    ) {
        return journalIntelligenceService.analyseEntry(
                currentUserProvider.requireCurrentUser(), entryId, refresh);
    }

    @GetMapping("/insights")
    public JournalInsightsResponse getInsights() {
        return journalIntelligenceService.getInsights(currentUserProvider.requireCurrentUser());
    }
}
