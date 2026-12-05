package com.dailymoodjournal.dto;

import com.dailymoodjournal.model.AuditLog;
import java.time.Instant;

public record AuditLogDto(
        String id,
        String actorUserId,
        String actorEmail,
        String action,
        String resourceType,
        String resourceId,
        String outcome,
        String summary,
        Instant createdAt
) {
    public static AuditLogDto fromEntity(AuditLog entity) {
        return new AuditLogDto(
                entity.getId(),
                entity.getActorUserId(),
                entity.getActorEmail(),
                entity.getAction(),
                entity.getResourceType(),
                entity.getResourceId(),
                entity.getOutcome(),
                entity.getSummary(),
                entity.getCreatedAt()
        );
    }
}

