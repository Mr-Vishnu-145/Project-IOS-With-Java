package com.dailymoodjournal.model;

import jakarta.persistence.Column;
import jakarta.persistence.Entity;
import jakarta.persistence.EnumType;
import jakarta.persistence.Enumerated;
import jakarta.persistence.Id;
import jakarta.persistence.Table;
import java.time.Instant;
import java.time.LocalDate;
import java.util.UUID;

@Entity
@Table(name = "reflection_responses")
public class ReflectionResponse {

    @Id
    @Column(name = "id", length = 36, nullable = false, updatable = false)
    private String id;

    @Enumerated(EnumType.STRING)
    @Column(name = "prompt_category", length = 40, nullable = false)
    private PromptCategory promptCategory;

    @Column(name = "prompt_question", length = 500, nullable = false)
    private String promptQuestion;

    @Column(name = "response_text", columnDefinition = "TEXT", nullable = false)
    private String responseText;

    @Enumerated(EnumType.STRING)
    @Column(name = "mood", length = 32)
    private Mood mood;

    @Column(name = "reflection_date", nullable = false)
    private LocalDate reflectionDate;

    @Column(name = "linked_entry_id", length = 36)
    private String linkedEntryId;

    @Column(name = "owner_user_id", length = 36)
    private String ownerUserId;

    @Column(name = "created_at", nullable = false, updatable = false)
    private Instant createdAt;

    @Column(name = "updated_at", nullable = false)
    private Instant updatedAt;

    public ReflectionResponse() {
    }

    public ReflectionResponse(
            PromptCategory promptCategory,
            String promptQuestion,
            String responseText,
            Mood mood,
            LocalDate reflectionDate,
            String linkedEntryId
    ) {
        Instant now = Instant.now();
        this.id = UUID.randomUUID().toString();
        this.promptCategory = promptCategory;
        this.promptQuestion = promptQuestion;
        this.responseText = responseText;
        this.mood = mood;
        this.reflectionDate = reflectionDate;
        this.linkedEntryId = linkedEntryId;
        this.createdAt = now;
        this.updatedAt = now;
    }

    public String getId() {
        return id;
    }

    public void setId(String id) {
        this.id = id;
    }

    public PromptCategory getPromptCategory() {
        return promptCategory;
    }

    public void setPromptCategory(PromptCategory promptCategory) {
        this.promptCategory = promptCategory;
    }

    public String getPromptQuestion() {
        return promptQuestion;
    }

    public void setPromptQuestion(String promptQuestion) {
        this.promptQuestion = promptQuestion;
    }

    public String getResponseText() {
        return responseText;
    }

    public void setResponseText(String responseText) {
        this.responseText = responseText;
    }

    public Mood getMood() {
        return mood;
    }

    public void setMood(Mood mood) {
        this.mood = mood;
    }

    public LocalDate getReflectionDate() {
        return reflectionDate;
    }

    public void setReflectionDate(LocalDate reflectionDate) {
        this.reflectionDate = reflectionDate;
    }

    public String getLinkedEntryId() {
        return linkedEntryId;
    }

    public void setLinkedEntryId(String linkedEntryId) {
        this.linkedEntryId = linkedEntryId;
    }

    public Instant getCreatedAt() {
        return createdAt;
    }

    public void setCreatedAt(Instant createdAt) {
        this.createdAt = createdAt;
    }

    public Instant getUpdatedAt() {
        return updatedAt;
    }

    public void setUpdatedAt(Instant updatedAt) {
        this.updatedAt = updatedAt;
    }

    public String getOwnerUserId() {
        return ownerUserId;
    }

    public void setOwnerUserId(String ownerUserId) {
        this.ownerUserId = ownerUserId;
    }
}
