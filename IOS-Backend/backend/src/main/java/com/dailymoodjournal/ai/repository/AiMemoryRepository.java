package com.dailymoodjournal.ai.repository;

import com.dailymoodjournal.ai.model.AiMemory;
import com.dailymoodjournal.ai.model.AiMemoryApprovalStatus;
import com.dailymoodjournal.ai.model.AiMemoryType;
import java.util.List;
import java.util.Optional;
import java.util.UUID;
import org.springframework.data.jpa.repository.JpaRepository;

public interface AiMemoryRepository extends JpaRepository<AiMemory, UUID> {

    Optional<AiMemory> findByIdAndUserId(UUID id, String userId);

    List<AiMemory> findByUserIdOrderByUpdatedAtDesc(String userId);

    List<AiMemory> findByUserIdAndApprovalStatusOrderByUpdatedAtDesc(
            String userId,
            AiMemoryApprovalStatus approvalStatus
    );

    List<AiMemory> findByUserIdAndApprovalStatusAndIsActiveTrueOrderByUpdatedAtDesc(
            String userId,
            AiMemoryApprovalStatus approvalStatus
    );

    boolean existsByUserIdAndMemoryTypeAndApprovalStatusAndIsActiveTrueAndContentIgnoreCase(
            String userId,
            AiMemoryType memoryType,
            AiMemoryApprovalStatus approvalStatus,
            String content
    );

    void deleteByUserId(String userId);
}
