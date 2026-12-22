package com.dailymoodjournal.ai.dto;

import com.dailymoodjournal.ai.model.AiMemory;
import com.dailymoodjournal.ai.model.AiMemoryApprovalStatus;
import com.dailymoodjournal.ai.model.AiMemoryType;
import java.time.Instant;
import java.util.UUID;

public record AiMemoryDto(
        UUID id,
        AiMemoryType memoryType,
        String content,
        String sourceType,
        String sourceId,
        AiMemoryApprovalStatus approvalStatus,
        boolean active,
        Instant createdAt,
        Instant updatedAt
) {
    public static AiMemoryDto fromEntity(AiMemory entity) {
        return new AiMemoryDto(
                entity.getId(),
                entity.getMemoryType(),
                entity.getContent(),
                entity.getSourceType(),
                entity.getSourceId(),
                entity.getApprovalStatus(),
                entity.isActive(),
                entity.getCreatedAt(),
                entity.getUpdatedAt()
        );
    }
}
