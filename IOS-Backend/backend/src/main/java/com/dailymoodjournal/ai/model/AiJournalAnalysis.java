package com.dailymoodjournal.ai.model;

import jakarta.persistence.Column;
import jakarta.persistence.Entity;
import jakarta.persistence.Id;
import jakarta.persistence.Table;
import java.time.Instant;
import java.util.UUID;

@Entity
@Table(name = "ai_journal_analyses")
public class AiJournalAnalysis {

    @Id
    @Column(name = "id", nullable = false, updatable = false)
    private UUID id;

    @Column(name = "user_id", length = 36, nullable = false, updatable = false)
    private String userId;

    @Column(name = "journal_entry_id", length = 36, nullable = false, updatable = false)
    private String journalEntryId;

    @Column(name = "analysis_type", length = 40, nullable = false)
    private String analysisType;

    @Column(name = "analysis_result", columnDefinition = "TEXT", nullable = false)
    private String analysisResult;

    @Column(name = "model_version", length = 80)
    private String modelVersion;

    @Column(name = "source_updated_at")
    private Instant sourceUpdatedAt;

    @Column(name = "created_at", nullable = false, updatable = false)
    private Instant createdAt;

    @Column(name = "updated_at", nullable = false)
    private Instant updatedAt;

    public AiJournalAnalysis() {
    }

    public AiJournalAnalysis(
            String userId,
            String journalEntryId,
            String analysisType,
            String analysisResult,
            String modelVersion,
            Instant sourceUpdatedAt
    ) {
        Instant now = Instant.now();
        this.id = UUID.randomUUID();
        this.userId = userId;
        this.journalEntryId = journalEntryId;
        this.analysisType = analysisType;
        this.analysisResult = analysisResult;
        this.modelVersion = modelVersion;
        this.sourceUpdatedAt = sourceUpdatedAt;
        this.createdAt = now;
        this.updatedAt = now;
    }

    public UUID getId() {
        return id;
    }

    public String getUserId() {
        return userId;
    }

    public String getJournalEntryId() {
        return journalEntryId;
    }

    public String getAnalysisType() {
        return analysisType;
    }

    public String getAnalysisResult() {
        return analysisResult;
    }

    public void setAnalysisResult(String analysisResult) {
        this.analysisResult = analysisResult;
    }

    public String getModelVersion() {
        return modelVersion;
    }

    public void setModelVersion(String modelVersion) {
        this.modelVersion = modelVersion;
    }

    public Instant getSourceUpdatedAt() {
        return sourceUpdatedAt;
    }

    public void setSourceUpdatedAt(Instant sourceUpdatedAt) {
        this.sourceUpdatedAt = sourceUpdatedAt;
    }

    public Instant getCreatedAt() {
        return createdAt;
    }

    public Instant getUpdatedAt() {
        return updatedAt;
    }

    public void setUpdatedAt(Instant updatedAt) {
        this.updatedAt = updatedAt;
    }
}
