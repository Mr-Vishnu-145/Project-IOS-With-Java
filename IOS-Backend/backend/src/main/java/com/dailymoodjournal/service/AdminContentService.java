package com.dailymoodjournal.service;

import com.dailymoodjournal.dto.CalmActivityDto;
import com.dailymoodjournal.dto.CalmActivityRequest;
import com.dailymoodjournal.dto.ManagedPromptDto;
import com.dailymoodjournal.dto.ManagedPromptRequest;
import com.dailymoodjournal.dto.PageResponse;
import com.dailymoodjournal.exception.ResourceNotFoundException;
import com.dailymoodjournal.exception.ValidationException;
import com.dailymoodjournal.model.CalmActivity;
import com.dailymoodjournal.model.CalmActivityType;
import com.dailymoodjournal.model.ContentStatus;
import com.dailymoodjournal.model.ManagedPrompt;
import com.dailymoodjournal.repository.CalmActivityRepository;
import com.dailymoodjournal.repository.ManagedPromptRepository;
import jakarta.persistence.criteria.Predicate;
import java.time.Instant;
import java.util.ArrayList;
import java.util.List;
import java.util.regex.Pattern;
import org.springframework.data.domain.Page;
import org.springframework.data.domain.PageRequest;
import org.springframework.data.domain.Pageable;
import org.springframework.data.domain.Sort;
import org.springframework.data.jpa.domain.Specification;
import org.springframework.security.access.prepost.PreAuthorize;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

@Service
public class AdminContentService {

    private static final int MIN_CALM_DURATION_SECONDS = 30;
    private static final int MAX_CALM_DURATION_SECONDS = 1800;

    private static final Pattern DISALLOWED_MEDICAL_CLAIM_PATTERN = Pattern.compile(
            "\\b(cure|cures|cured|diagnose|diagnosis|diagnostic|treat disease|medical treatment|prescription|prescribe|replace medication|clinical therapy|clinically proven to treat)\\b",
            Pattern.CASE_INSENSITIVE
    );

    private final ManagedPromptRepository promptRepository;
    private final CalmActivityRepository calmRepository;
    private final AuditLogService auditLogService;

    public AdminContentService(
            ManagedPromptRepository promptRepository,
            CalmActivityRepository calmRepository,
            AuditLogService auditLogService
    ) {
        this.promptRepository = promptRepository;
        this.calmRepository = calmRepository;
        this.auditLogService = auditLogService;
    }

    // --- Reflection Prompts (Admin) ---

    @PreAuthorize("hasRole('ADMIN')")
    @Transactional(readOnly = true)
    public PageResponse<ManagedPromptDto> listPrompts(
            String query,
            String category,
            ContentStatus status,
            int page,
            int size
    ) {
        Pageable pageable = PageRequest.of(
                Math.max(0, page),
                Math.max(1, Math.min(100, size)),
                Sort.by(Sort.Order.asc("displayOrder"), Sort.Order.desc("createdAt"))
        );

        Specification<ManagedPrompt> spec = (root, cq, cb) -> {
            List<Predicate> predicates = new ArrayList<>();
            if (query != null && !query.trim().isEmpty()) {
                String pattern = "%" + query.trim().toLowerCase() + "%";
                predicates.add(cb.or(
                        cb.like(cb.lower(root.get("question")), pattern),
                        cb.like(cb.lower(root.get("category")), pattern)
                ));
            }
            if (category != null && !category.trim().isEmpty()) {
                predicates.add(cb.equal(cb.lower(root.get("category")), category.trim().toLowerCase()));
            }
            if (status != null) {
                predicates.add(cb.equal(root.get("status"), status));
            }
            return cb.and(predicates.toArray(new Predicate[0]));
        };

        Page<ManagedPromptDto> result = promptRepository.findAll(spec, pageable).map(ManagedPromptDto::fromEntity);
        return PageResponse.from(result);
    }

    @PreAuthorize("hasRole('ADMIN')")
    @Transactional
    public ManagedPromptDto createPrompt(ManagedPromptRequest request) {
        String category = requireNonBlank(request.category(), "Prompt category cannot be blank.");
        String question = requireNonBlank(request.question(), "Prompt question cannot be blank.");
        String helperText = trimToNull(request.helperText());
        ContentStatus status = request.status() != null ? request.status() : ContentStatus.DRAFT;
        int order = request.displayOrder() != null ? Math.max(0, request.displayOrder()) : 0;

        ManagedPrompt saved = promptRepository.save(new ManagedPrompt(category, question, helperText, status, order));
        auditLogService.recordForCurrentActor(
                "CREATE_PROMPT",
                "REFLECTION_PROMPT",
                saved.getId(),
                "SUCCESS",
                "Created prompt in category " + saved.getCategory() + " (" + saved.getStatus().getDisplayName() + ")"
        );
        return ManagedPromptDto.fromEntity(saved);
    }

    @PreAuthorize("hasRole('ADMIN')")
    @Transactional
    public ManagedPromptDto updatePrompt(String id, ManagedPromptRequest request) {
        ManagedPrompt entity = promptRepository.findById(id)
                .orElseThrow(() -> new ResourceNotFoundException("Reflection prompt could not be found."));

        entity.setCategory(requireNonBlank(request.category(), "Prompt category cannot be blank."));
        entity.setQuestion(requireNonBlank(request.question(), "Prompt question cannot be blank."));
        entity.setHelperText(trimToNull(request.helperText()));
        if (request.status() != null) {
            entity.setStatus(request.status());
        }
        if (request.displayOrder() != null) {
            entity.setDisplayOrder(Math.max(0, request.displayOrder()));
        }
        entity.setUpdatedAt(Instant.now());

        ManagedPrompt saved = promptRepository.save(entity);
        auditLogService.recordForCurrentActor(
                "UPDATE_PROMPT",
                "REFLECTION_PROMPT",
                saved.getId(),
                "SUCCESS",
                "Updated prompt (" + saved.getStatus().getDisplayName() + ")"
        );
        return ManagedPromptDto.fromEntity(saved);
    }

    @PreAuthorize("hasRole('ADMIN')")
    @Transactional
    public ManagedPromptDto updatePromptStatus(String id, ContentStatus status) {
        ManagedPrompt entity = promptRepository.findById(id)
                .orElseThrow(() -> new ResourceNotFoundException("Reflection prompt could not be found."));
        entity.setStatus(status);
        entity.setUpdatedAt(Instant.now());
        ManagedPrompt saved = promptRepository.save(entity);

        auditLogService.recordForCurrentActor(
                "UPDATE_PROMPT_STATUS",
                "REFLECTION_PROMPT",
                saved.getId(),
                "SUCCESS",
                "Changed prompt status to " + saved.getStatus().getDisplayName()
        );
        return ManagedPromptDto.fromEntity(saved);
    }

    @PreAuthorize("hasRole('ADMIN')")
    @Transactional
    public void deletePrompt(String id) {
        ManagedPrompt entity = promptRepository.findById(id)
                .orElseThrow(() -> new ResourceNotFoundException("Reflection prompt could not be found."));
        promptRepository.delete(entity);
        auditLogService.recordForCurrentActor(
                "DELETE_PROMPT",
                "REFLECTION_PROMPT",
                id,
                "SUCCESS",
                "Deleted reflection prompt"
        );
    }

    // --- Calm Corner Activities (Admin) ---

    @PreAuthorize("hasRole('ADMIN')")
    @Transactional(readOnly = true)
    public PageResponse<CalmActivityDto> listCalmActivities(
            String query,
            CalmActivityType type,
            ContentStatus status,
            int page,
            int size
    ) {
        Pageable pageable = PageRequest.of(
                Math.max(0, page),
                Math.max(1, Math.min(100, size)),
                Sort.by(Sort.Order.asc("displayOrder"), Sort.Order.desc("createdAt"))
        );

        Specification<CalmActivity> spec = (root, cq, cb) -> {
            List<Predicate> predicates = new ArrayList<>();
            if (query != null && !query.trim().isEmpty()) {
                String pattern = "%" + query.trim().toLowerCase() + "%";
                predicates.add(cb.or(
                        cb.like(cb.lower(root.get("title")), pattern),
                        cb.like(cb.lower(root.get("instructions")), pattern)
                ));
            }
            if (type != null) {
                predicates.add(cb.equal(root.get("activityType"), type));
            }
            if (status != null) {
                predicates.add(cb.equal(root.get("status"), status));
            }
            return cb.and(predicates.toArray(new Predicate[0]));
        };

        Page<CalmActivityDto> result = calmRepository.findAll(spec, pageable).map(CalmActivityDto::fromEntity);
        return PageResponse.from(result);
    }

    @PreAuthorize("hasRole('ADMIN')")
    @Transactional
    public CalmActivityDto createCalmActivity(CalmActivityRequest request) {
        validateCalmRequest(request);
        ContentStatus status = request.status() != null ? request.status() : ContentStatus.DRAFT;
        int order = request.displayOrder() != null ? Math.max(0, request.displayOrder()) : 0;

        CalmActivity saved = calmRepository.save(new CalmActivity(
                request.activityType(),
                request.title().trim(),
                request.instructions().trim(),
                request.durationSeconds(),
                trimToNull(request.educationalNote()),
                status,
                order
        ));

        auditLogService.recordForCurrentActor(
                "CREATE_CALM_ACTIVITY",
                "CALM_ACTIVITY",
                saved.getId(),
                "SUCCESS",
                "Created Calm Corner activity: " + saved.getTitle()
        );
        return CalmActivityDto.fromEntity(saved);
    }

    @PreAuthorize("hasRole('ADMIN')")
    @Transactional
    public CalmActivityDto updateCalmActivity(String id, CalmActivityRequest request) {
        validateCalmRequest(request);
        CalmActivity entity = calmRepository.findById(id)
                .orElseThrow(() -> new ResourceNotFoundException("Calm Corner activity could not be found."));

        entity.setActivityType(request.activityType());
        entity.setTitle(request.title().trim());
        entity.setInstructions(request.instructions().trim());
        entity.setDurationSeconds(request.durationSeconds());
        entity.setEducationalNote(trimToNull(request.educationalNote()));
        if (request.status() != null) {
            entity.setStatus(request.status());
        }
        if (request.displayOrder() != null) {
            entity.setDisplayOrder(Math.max(0, request.displayOrder()));
        }
        entity.setUpdatedAt(Instant.now());

        CalmActivity saved = calmRepository.save(entity);
        auditLogService.recordForCurrentActor(
                "UPDATE_CALM_ACTIVITY",
                "CALM_ACTIVITY",
                saved.getId(),
                "SUCCESS",
                "Updated Calm Corner activity: " + saved.getTitle()
        );
        return CalmActivityDto.fromEntity(saved);
    }

    @PreAuthorize("hasRole('ADMIN')")
    @Transactional
    public CalmActivityDto updateCalmStatus(String id, ContentStatus status) {
        CalmActivity entity = calmRepository.findById(id)
                .orElseThrow(() -> new ResourceNotFoundException("Calm Corner activity could not be found."));
        entity.setStatus(status);
        entity.setUpdatedAt(Instant.now());
        CalmActivity saved = calmRepository.save(entity);

        auditLogService.recordForCurrentActor(
                "UPDATE_CALM_STATUS",
                "CALM_ACTIVITY",
                saved.getId(),
                "SUCCESS",
                "Changed Calm Corner status to " + saved.getStatus().getDisplayName()
        );
        return CalmActivityDto.fromEntity(saved);
    }

    @PreAuthorize("hasRole('ADMIN')")
    @Transactional
    public void deleteCalmActivity(String id) {
        CalmActivity entity = calmRepository.findById(id)
                .orElseThrow(() -> new ResourceNotFoundException("Calm Corner activity could not be found."));
        calmRepository.delete(entity);
        auditLogService.recordForCurrentActor(
                "DELETE_CALM_ACTIVITY",
                "CALM_ACTIVITY",
                id,
                "SUCCESS",
                "Deleted Calm Corner activity"
        );
    }

    // --- Public Read-Only Published Feeds (iOS App) ---

    @Transactional(readOnly = true)
    public List<ManagedPromptDto> listPublishedPrompts(String category) {
        List<ManagedPrompt> entities = (category != null && !category.isBlank())
                ? promptRepository.findByStatusAndCategoryIgnoreCaseOrderByDisplayOrderAscCreatedAtDesc(
                        ContentStatus.PUBLISHED, category.trim())
                : promptRepository.findByStatusOrderByDisplayOrderAscCreatedAtDesc(ContentStatus.PUBLISHED);
        return entities.stream().map(ManagedPromptDto::fromEntity).toList();
    }

    @Transactional(readOnly = true)
    public List<CalmActivityDto> listPublishedCalmActivities(CalmActivityType type) {
        List<CalmActivity> entities = (type != null)
                ? calmRepository.findByStatusAndActivityTypeOrderByDisplayOrderAscCreatedAtDesc(
                        ContentStatus.PUBLISHED, type)
                : calmRepository.findByStatusOrderByDisplayOrderAscCreatedAtDesc(ContentStatus.PUBLISHED);
        return entities.stream().map(CalmActivityDto::fromEntity).toList();
    }

    private void validateCalmRequest(CalmActivityRequest request) {
        int seconds = request.durationSeconds() != null ? request.durationSeconds() : 0;
        if (seconds < MIN_CALM_DURATION_SECONDS || seconds > MAX_CALM_DURATION_SECONDS) {
            throw new ValidationException("Activity duration must be between 30 and 1800 seconds.");
        }
        checkNoMedicalClaims(request.title());
        checkNoMedicalClaims(request.instructions());
        checkNoMedicalClaims(request.educationalNote());
    }

    private void checkNoMedicalClaims(String text) {
        if (text != null && DISALLOWED_MEDICAL_CLAIM_PATTERN.matcher(text).find()) {
            throw new ValidationException(
                    "Calm Corner activities must focus on general mindfulness and wellness, without medical diagnoses or cure claims."
            );
        }
    }

    private String requireNonBlank(String value, String message) {
        if (value == null || value.trim().isEmpty()) {
            throw new ValidationException(message);
        }
        return value.trim();
    }

    private String trimToNull(String value) {
        if (value == null) {
            return null;
        }
        String trimmed = value.trim();
        return trimmed.isEmpty() ? null : trimmed;
    }
}

