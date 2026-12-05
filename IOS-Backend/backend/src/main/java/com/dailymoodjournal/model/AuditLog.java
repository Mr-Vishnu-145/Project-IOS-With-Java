package com.dailymoodjournal.model;

import jakarta.persistence.Column;
import jakarta.persistence.Entity;
import jakarta.persistence.Id;
import jakarta.persistence.Table;
import java.time.Instant;
import java.util.UUID;

@Entity
@Table(name = "audit_logs")
public class AuditLog {

    @Id
    @Column(name = "id", length = 36, nullable = false, updatable = false)
    private String id;

    @Column(name = "actor_user_id", length = 36, updatable = false)
    private String actorUserId;

    @Column(name = "actor_email", length = 160, nullable = false, updatable = false)
    private String actorEmail;

    @Column(name = "action", length = 64, nullable = false, updatable = false)
    private String action;

    @Column(name = "resource_type", length = 64, nullable = false, updatable = false)
    private String resourceType;

    @Column(name = "resource_id", length = 64, updatable = false)
    private String resourceId;

    @Column(name = "outcome", length = 24, nullable = false, updatable = false)
    private String outcome;

    @Column(name = "summary", length = 500, updatable = false)
    private String summary;

    @Column(name = "created_at", nullable = false, updatable = false)
    private Instant createdAt;

    public AuditLog() {
    }

    public AuditLog(
            String actorUserId,
            String actorEmail,
            String action,
            String resourceType,
            String resourceId,
            String outcome,
            String summary
    ) {
        this.id = UUID.randomUUID().toString();
        this.actorUserId = actorUserId;
        this.actorEmail = actorEmail;
        this.action = action;
        this.resourceType = resourceType;
        this.resourceId = resourceId;
        this.outcome = outcome;
        this.summary = summary;
        this.createdAt = Instant.now();
    }

    public String getId() {
        return id;
    }

    public String getActorUserId() {
        return actorUserId;
    }

    public String getActorEmail() {
        return actorEmail;
    }

    public String getAction() {
        return action;
    }

    public String getResourceType() {
        return resourceType;
    }

    public String getResourceId() {
        return resourceId;
    }

    public String getOutcome() {
        return outcome;
    }

    public String getSummary() {
        return summary;
    }

    public Instant getCreatedAt() {
        return createdAt;
    }
}

