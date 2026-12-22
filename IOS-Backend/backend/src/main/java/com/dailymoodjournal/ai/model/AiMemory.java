package com.dailymoodjournal.ai.model;

import jakarta.persistence.Column;
import jakarta.persistence.Entity;
import jakarta.persistence.EnumType;
import jakarta.persistence.Enumerated;
import jakarta.persistence.Id;
import jakarta.persistence.Table;
import java.time.Instant;
import java.util.UUID;

@Entity
@Table(name = "ai_memories")
public class AiMemory {

    @Id
    @Column(name = "id", nullable = false, updatable = false)
    private UUID id;

    @Column(name = "user_id", length = 36, nullable = false, updatable = false)
    private String userId;

    @Enumerated(EnumType.STRING)
    @Column(name = "memory_type", length = 32, nullable = false)
    private AiMemoryType memoryType;

    @Column(name = "content", length = 1000, nullable = false)
    private String content;

    @Column(name = "source_type", length = 40)
    private String sourceType;

    @Column(name = "source_id", length = 64)
    private String sourceId;

    @Enumerated(EnumType.STRING)
    @Column(name = "approval_status", length = 20, nullable = false)
    private AiMemoryApprovalStatus approvalStatus;

    @Column(name = "is_active", nullable = false)
    private boolean isActive = true;

    @Column(name = "created_at", nullable = false, updatable = false)
    private Instant createdAt;

    @Column(name = "updated_at", nullable = false)
    private Instant updatedAt;

    public AiMemory() {
    }

    public AiMemory(
            String userId,
            AiMemoryType memoryType,
            String content,
            String sourceType,
            String sourceId,
            AiMemoryApprovalStatus approvalStatus,
            boolean isActive
    ) {
        Instant now = Instant.now();
        this.id = UUID.randomUUID();
        this.userId = userId;
        this.memoryType = memoryType;
        this.content = content;
        this.sourceType = sourceType;
        this.sourceId = sourceId;
        this.approvalStatus = approvalStatus;
        this.isActive = isActive;
        this.createdAt = now;
        this.updatedAt = now;
    }

    public UUID getId() {
        return id;
    }

    public String getUserId() {
        return userId;
    }

    public AiMemoryType getMemoryType() {
        return memoryType;
    }

    public void setMemoryType(AiMemoryType memoryType) {
        this.memoryType = memoryType;
    }

    public String getContent() {
        return content;
    }

    public void setContent(String content) {
        this.content = content;
    }

    public String getSourceType() {
        return sourceType;
    }

    public String getSourceId() {
        return sourceId;
    }

    public AiMemoryApprovalStatus getApprovalStatus() {
        return approvalStatus;
    }

    public void setApprovalStatus(AiMemoryApprovalStatus approvalStatus) {
        this.approvalStatus = approvalStatus;
    }

    public boolean isActive() {
        return isActive;
    }

    public void setActive(boolean active) {
        isActive = active;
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
