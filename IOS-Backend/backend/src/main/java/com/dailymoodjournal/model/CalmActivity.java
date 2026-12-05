package com.dailymoodjournal.model;

import jakarta.persistence.Column;
import jakarta.persistence.Entity;
import jakarta.persistence.EnumType;
import jakarta.persistence.Enumerated;
import jakarta.persistence.Id;
import jakarta.persistence.Table;
import java.time.Instant;
import java.util.UUID;

@Entity
@Table(name = "calm_activities")
public class CalmActivity {

    @Id
    @Column(name = "id", length = 36, nullable = false, updatable = false)
    private String id;

    @Enumerated(EnumType.STRING)
    @Column(name = "activity_type", length = 30, nullable = false)
    private CalmActivityType activityType;

    @Column(name = "title", length = 140, nullable = false)
    private String title;

    @Column(name = "instructions", columnDefinition = "TEXT", nullable = false)
    private String instructions;

    @Column(name = "duration_seconds", nullable = false)
    private int durationSeconds;

    @Column(name = "educational_note", length = 600)
    private String educationalNote;

    @Enumerated(EnumType.STRING)
    @Column(name = "status", length = 20, nullable = false)
    private ContentStatus status;

    @Column(name = "display_order", nullable = false)
    private int displayOrder;

    @Column(name = "created_at", nullable = false, updatable = false)
    private Instant createdAt;

    @Column(name = "updated_at", nullable = false)
    private Instant updatedAt;

    public CalmActivity() {
    }

    public CalmActivity(
            CalmActivityType activityType,
            String title,
            String instructions,
            int durationSeconds,
            String educationalNote,
            ContentStatus status,
            int displayOrder
    ) {
        Instant now = Instant.now();
        this.id = UUID.randomUUID().toString();
        this.activityType = activityType;
        this.title = title;
        this.instructions = instructions;
        this.durationSeconds = durationSeconds;
        this.educationalNote = educationalNote;
        this.status = status != null ? status : ContentStatus.DRAFT;
        this.displayOrder = displayOrder;
        this.createdAt = now;
        this.updatedAt = now;
    }

    public String getId() {
        return id;
    }

    public void setId(String id) {
        this.id = id;
    }

    public CalmActivityType getActivityType() {
        return activityType;
    }

    public void setActivityType(CalmActivityType activityType) {
        this.activityType = activityType;
    }

    public String getTitle() {
        return title;
    }

    public void setTitle(String title) {
        this.title = title;
    }

    public String getInstructions() {
        return instructions;
    }

    public void setInstructions(String instructions) {
        this.instructions = instructions;
    }

    public int getDurationSeconds() {
        return durationSeconds;
    }

    public void setDurationSeconds(int durationSeconds) {
        this.durationSeconds = durationSeconds;
    }

    public String getEducationalNote() {
        return educationalNote;
    }

    public void setEducationalNote(String educationalNote) {
        this.educationalNote = educationalNote;
    }

    public ContentStatus getStatus() {
        return status;
    }

    public void setStatus(ContentStatus status) {
        this.status = status;
    }

    public int getDisplayOrder() {
        return displayOrder;
    }

    public void setDisplayOrder(int displayOrder) {
        this.displayOrder = displayOrder;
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
}

