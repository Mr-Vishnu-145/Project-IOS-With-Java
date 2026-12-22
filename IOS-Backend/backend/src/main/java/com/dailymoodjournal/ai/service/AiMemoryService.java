package com.dailymoodjournal.ai.service;

import com.dailymoodjournal.ai.dto.AiMemoryDto;
import com.dailymoodjournal.ai.dto.AiMemoryRequest;
import com.dailymoodjournal.ai.dto.AiMemoryUpdateRequest;
import com.dailymoodjournal.ai.model.AiMemory;
import com.dailymoodjournal.ai.model.AiMemoryApprovalStatus;
import com.dailymoodjournal.ai.model.AiMemoryType;
import com.dailymoodjournal.ai.repository.AiMemoryRepository;
import com.dailymoodjournal.exception.ConflictException;
import com.dailymoodjournal.exception.ResourceNotFoundException;
import com.dailymoodjournal.exception.ValidationException;
import com.dailymoodjournal.security.AuthenticatedUser;
import java.time.Instant;
import java.util.Arrays;
import java.util.Comparator;
import java.util.List;
import java.util.Locale;
import java.util.Set;
import java.util.UUID;
import java.util.stream.Collectors;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

@Service
public class AiMemoryService {

    private final AiMemoryRepository memoryRepository;

    public AiMemoryService(AiMemoryRepository memoryRepository) {
        this.memoryRepository = memoryRepository;
    }

    @Transactional(readOnly = true)
    public List<AiMemoryDto> listMemories(
            AuthenticatedUser currentUser,
            AiMemoryApprovalStatus approvalStatus,
            Boolean activeOnly
    ) {
        List<AiMemory> memories = approvalStatus != null
                ? memoryRepository.findByUserIdAndApprovalStatusOrderByUpdatedAtDesc(currentUser.userId(), approvalStatus)
                : memoryRepository.findByUserIdOrderByUpdatedAtDesc(currentUser.userId());

        return memories.stream()
                .filter(m -> !Boolean.TRUE.equals(activeOnly) || m.isActive())
                .map(AiMemoryDto::fromEntity)
                .toList();
    }

    @Transactional
    public AiMemoryDto createMemory(AuthenticatedUser currentUser, AiMemoryRequest request) {
        String content = normalizeContent(request.content());
        AiMemoryApprovalStatus status = request.approvalStatus() != null
                ? request.approvalStatus()
                : AiMemoryApprovalStatus.PENDING;
        boolean active = status != AiMemoryApprovalStatus.REJECTED;

        if (status == AiMemoryApprovalStatus.APPROVED && active) {
            ensureNoDuplicateActiveApproved(currentUser.userId(), request.memoryType(), content, null);
        }

        AiMemory saved = memoryRepository.save(new AiMemory(
                currentUser.userId(),
                request.memoryType(),
                content,
                trimToNull(request.sourceType()),
                trimToNull(request.sourceId()),
                status,
                active
        ));
        return AiMemoryDto.fromEntity(saved);
    }

    @Transactional
    public AiMemoryDto updateMemory(
            AuthenticatedUser currentUser,
            UUID memoryId,
            AiMemoryUpdateRequest request
    ) {
        AiMemory memory = memoryRepository.findByIdAndUserId(memoryId, currentUser.userId())
                .orElseThrow(() -> new ResourceNotFoundException("Memory item could not be found."));

        AiMemoryType nextType = request.memoryType() != null ? request.memoryType() : memory.getMemoryType();
        String nextContent = request.content() != null
                ? normalizeContent(request.content())
                : memory.getContent();
        AiMemoryApprovalStatus nextStatus = request.approvalStatus() != null
                ? request.approvalStatus()
                : memory.getApprovalStatus();
        boolean nextActive = request.active() != null
                ? request.active()
                : (nextStatus != AiMemoryApprovalStatus.REJECTED && memory.isActive());

        if (nextStatus == AiMemoryApprovalStatus.APPROVED && nextActive) {
            ensureNoDuplicateActiveApproved(currentUser.userId(), nextType, nextContent, memory.getId());
        }

        memory.setMemoryType(nextType);
        memory.setContent(nextContent);
        memory.setApprovalStatus(nextStatus);
        memory.setActive(nextActive);
        memory.setUpdatedAt(Instant.now());

        return AiMemoryDto.fromEntity(memoryRepository.save(memory));
    }

    @Transactional
    public void deleteMemory(AuthenticatedUser currentUser, UUID memoryId) {
        AiMemory memory = memoryRepository.findByIdAndUserId(memoryId, currentUser.userId())
                .orElseThrow(() -> new ResourceNotFoundException("Memory item could not be found."));
        memoryRepository.delete(memory);
    }

    /**
     * Retrieves only active, user-approved memories for the specified owner, ranked by keyword relevance
     * and recency, capped to a bounded context window so full personal memory history is never sent wholesale.
     */
    @Transactional(readOnly = true)
    public List<AiMemory> findRelevantApprovedMemories(String userId, String queryText, int limit) {
        int safeLimit = Math.max(0, Math.min(20, limit));
        if (safeLimit == 0) {
            return List.of();
        }
        List<AiMemory> approved = memoryRepository
                .findByUserIdAndApprovalStatusAndIsActiveTrueOrderByUpdatedAtDesc(
                        userId, AiMemoryApprovalStatus.APPROVED);
        if (approved.isEmpty()) {
            return List.of();
        }

        Set<String> queryTokens = tokenize(queryText);
        if (queryTokens.isEmpty()) {
            return approved.stream().limit(safeLimit).toList();
        }

        return approved.stream()
                .sorted(Comparator
                        .<AiMemory>comparingInt(m -> scoreOverlap(m, queryTokens)).reversed()
                        .thenComparing(AiMemory::getUpdatedAt, Comparator.reverseOrder()))
                .limit(safeLimit)
                .toList();
    }

    private void ensureNoDuplicateActiveApproved(
            String userId,
            AiMemoryType type,
            String content,
            UUID excludeId
    ) {
        if (excludeId == null) {
            if (memoryRepository.existsByUserIdAndMemoryTypeAndApprovalStatusAndIsActiveTrueAndContentIgnoreCase(
                    userId, type, AiMemoryApprovalStatus.APPROVED, content)) {
                throw new ConflictException("An identical active approved memory already exists.");
            }
            return;
        }
        boolean duplicate = memoryRepository
                .findByUserIdAndApprovalStatusAndIsActiveTrueOrderByUpdatedAtDesc(userId, AiMemoryApprovalStatus.APPROVED)
                .stream()
                .anyMatch(existing -> !existing.getId().equals(excludeId)
                        && existing.getMemoryType() == type
                        && existing.getContent().equalsIgnoreCase(content));
        if (duplicate) {
            throw new ConflictException("An identical active approved memory already exists.");
        }
    }

    private String normalizeContent(String raw) {
        if (raw == null || raw.trim().isEmpty()) {
            throw new ValidationException("Memory content cannot be blank.");
        }
        String trimmed = raw.trim();
        if (trimmed.length() > 1000) {
            throw new ValidationException("Memory content must be 1000 characters or fewer.");
        }
        return trimmed;
    }

    private String trimToNull(String value) {
        if (value == null) {
            return null;
        }
        String trimmed = value.trim();
        return trimmed.isEmpty() ? null : trimmed;
    }

    private Set<String> tokenize(String text) {
        if (text == null || text.isBlank()) {
            return Set.of();
        }
        return Arrays.stream(text.toLowerCase(Locale.ROOT).split("[^\\p{Alnum}]+"))
                .filter(tok -> tok.length() >= 3)
                .collect(Collectors.toSet());
    }

    private int scoreOverlap(AiMemory memory, Set<String> queryTokens) {
        Set<String> memTokens = tokenize(memory.getContent());
        int hits = 0;
        for (String token : queryTokens) {
            if (memTokens.contains(token)) {
                hits++;
            }
        }
        return hits;
    }
}
