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
@Table(name = "journal_entries")
public class JournalEntry {

    @Id
    @Column(name = "id", length = 36, nullable = false, updatable = false)
    private String id;

    @Column(name = "owner_user_id", length = 36)
    private String ownerUserId;

    @Column(name = "title", length = 120, nullable = false)
    private String title;

    @Column(name = "notes", columnDefinition = "TEXT", nullable = false)
    private String notes;

    @Enumerated(EnumType.STRING)
    @Column(name = "mood", length = 32, nullable = false)
    private Mood mood;

    @Enumerated(EnumType.STRING)
    @Column(name = "category", length = 40, nullable = false)
    private JournalCategory category;

    @Column(name = "journal_date", nullable = false)
    private LocalDate journalDate;

    @Column(name = "created_at", nullable = false, updatable = false)
    private Instant createdAt;

    @Column(name = "updated_at", nullable = false)
    private Instant updatedAt;

    @Enumerated(EnumType.STRING)
    @Column(name = "status", length = 20, nullable = false)
    private EntryStatus status;

    @Column(name = "is_pinned", nullable = false)
    private boolean isPinned;

    @Column(name = "is_favorite", nullable = false)
    private boolean isFavorite = false;

    @Enumerated(EnumType.STRING)
    @Column(name = "prompt_category", length = 40)
    private PromptCategory promptCategory;

    @Column(name = "prompt_question", length = 500)
    private String promptQuestion;

    @Column(name = "emotion_tags", length = 500)
    private String emotionTags;

    public JournalEntry() {
    }

    public JournalEntry(
            String title,
            String notes,
            Mood mood,
            JournalCategory category,
            LocalDate journalDate,
            EntryStatus status,
            boolean isPinned
    ) {
        Instant now = Instant.now();
        this.id = UUID.randomUUID().toString();
        this.title = title;
        this.notes = notes;
        this.mood = mood;
        this.category = category;
        this.journalDate = journalDate;
        this.createdAt = now;
        this.updatedAt = now;
        this.status = status;
        this.isPinned = isPinned;
    }

    public String getId() {
        return id;
    }

    public void setId(String id) {
        this.id = id;
    }

    public String getTitle() {
        return title;
    }

    public void setTitle(String title) {
        this.title = title;
    }

    public String getNotes() {
        return notes;
    }

    public void setNotes(String notes) {
        this.notes = notes;
    }

    public Mood getMood() {
        return mood;
    }

    public void setMood(Mood mood) {
        this.mood = mood;
    }

    public JournalCategory getCategory() {
        return category;
    }

    public void setCategory(JournalCategory category) {
        this.category = category;
    }

    public LocalDate getJournalDate() {
        return journalDate;
    }

    public void setJournalDate(LocalDate journalDate) {
        this.journalDate = journalDate;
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

    public EntryStatus getStatus() {
        return status;
    }

    public void setStatus(EntryStatus status) {
        this.status = status;
    }

    public boolean isPinned() {
        return isPinned;
    }

    public void setPinned(boolean pinned) {
        isPinned = pinned;
    }

    public boolean isFavorite() {
        return isFavorite;
    }

    public void setFavorite(boolean favorite) {
        isFavorite = favorite;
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

    public String getEmotionTags() {
        return emotionTags;
    }

    public void setEmotionTags(String emotionTags) {
        this.emotionTags = emotionTags;
    }

    public String getOwnerUserId() {
        return ownerUserId;
    }

    public void setOwnerUserId(String ownerUserId) {
        this.ownerUserId = ownerUserId;
    }
}
