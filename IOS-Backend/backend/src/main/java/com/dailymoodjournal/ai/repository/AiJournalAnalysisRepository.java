package com.dailymoodjournal.ai.repository;

import com.dailymoodjournal.ai.model.AiJournalAnalysis;
import java.util.List;
import java.util.Optional;
import java.util.UUID;
import org.springframework.data.jpa.repository.JpaRepository;

public interface AiJournalAnalysisRepository extends JpaRepository<AiJournalAnalysis, UUID> {

    Optional<AiJournalAnalysis> findByUserIdAndJournalEntryIdAndAnalysisType(
            String userId,
            String journalEntryId,
            String analysisType
    );

    List<AiJournalAnalysis> findByUserIdOrderByUpdatedAtDesc(String userId);

    void deleteByJournalEntryIdAndUserId(String journalEntryId, String userId);

    void deleteByUserId(String userId);
}
