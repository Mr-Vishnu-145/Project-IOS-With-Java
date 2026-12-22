package com.dailymoodjournal.service;

import com.dailymoodjournal.ai.repository.AiConversationRepository;
import com.dailymoodjournal.ai.repository.AiFeedbackRepository;
import com.dailymoodjournal.ai.repository.AiJournalAnalysisRepository;
import com.dailymoodjournal.ai.repository.AiMemoryRepository;
import com.dailymoodjournal.ai.repository.AiMessageRepository;
import com.dailymoodjournal.ai.repository.AiUsageRecordRepository;
import com.dailymoodjournal.dto.AdminUserDto;
import com.dailymoodjournal.dto.AdminUserStatusRequest;
import com.dailymoodjournal.dto.PageResponse;
import com.dailymoodjournal.exception.ForbiddenException;
import com.dailymoodjournal.exception.ResourceNotFoundException;
import com.dailymoodjournal.exception.ValidationException;
import com.dailymoodjournal.model.AccountStatus;
import com.dailymoodjournal.model.AppUser;
import com.dailymoodjournal.model.Role;
import com.dailymoodjournal.repository.AppUserRepository;
import com.dailymoodjournal.repository.JournalEntryRepository;
import com.dailymoodjournal.repository.PasswordResetTokenRepository;
import com.dailymoodjournal.repository.ReflectionResponseRepository;
import com.dailymoodjournal.repository.RefreshTokenRepository;
import com.dailymoodjournal.repository.UserAuthProviderRepository;
import com.dailymoodjournal.repository.UserPasskeyRepository;
import com.dailymoodjournal.security.AuthenticatedUser;
import jakarta.persistence.criteria.Predicate;
import java.time.Instant;
import java.util.ArrayList;
import java.util.List;
import org.springframework.data.domain.Page;
import org.springframework.data.domain.PageRequest;
import org.springframework.data.domain.Pageable;
import org.springframework.data.domain.Sort;
import org.springframework.data.jpa.domain.Specification;
import org.springframework.security.access.prepost.PreAuthorize;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

@Service
@PreAuthorize("hasRole('ADMIN')")
public class AdminUserService {

    private final AppUserRepository userRepository;
    private final JournalEntryRepository journalRepository;
    private final ReflectionResponseRepository reflectionRepository;
    private final RefreshTokenRepository refreshTokenRepository;
    private final PasswordResetTokenRepository resetTokenRepository;
    private final UserAuthProviderRepository authProviderRepository;
    private final UserPasskeyRepository passkeyRepository;
    private final AiFeedbackRepository aiFeedbackRepository;
    private final AiUsageRecordRepository aiUsageRecordRepository;
    private final AiMessageRepository aiMessageRepository;
    private final AiJournalAnalysisRepository aiJournalAnalysisRepository;
    private final AiMemoryRepository aiMemoryRepository;
    private final AiConversationRepository aiConversationRepository;
    private final AuditLogService auditLogService;

    public AdminUserService(
            AppUserRepository userRepository,
            JournalEntryRepository journalRepository,
            ReflectionResponseRepository reflectionRepository,
            RefreshTokenRepository refreshTokenRepository,
            PasswordResetTokenRepository resetTokenRepository,
            UserAuthProviderRepository authProviderRepository,
            UserPasskeyRepository passkeyRepository,
            AiFeedbackRepository aiFeedbackRepository,
            AiUsageRecordRepository aiUsageRecordRepository,
            AiMessageRepository aiMessageRepository,
            AiJournalAnalysisRepository aiJournalAnalysisRepository,
            AiMemoryRepository aiMemoryRepository,
            AiConversationRepository aiConversationRepository,
            AuditLogService auditLogService
    ) {
        this.userRepository = userRepository;
        this.journalRepository = journalRepository;
        this.reflectionRepository = reflectionRepository;
        this.refreshTokenRepository = refreshTokenRepository;
        this.resetTokenRepository = resetTokenRepository;
        this.authProviderRepository = authProviderRepository;
        this.passkeyRepository = passkeyRepository;
        this.aiFeedbackRepository = aiFeedbackRepository;
        this.aiUsageRecordRepository = aiUsageRecordRepository;
        this.aiMessageRepository = aiMessageRepository;
        this.aiJournalAnalysisRepository = aiJournalAnalysisRepository;
        this.aiMemoryRepository = aiMemoryRepository;
        this.aiConversationRepository = aiConversationRepository;
        this.auditLogService = auditLogService;
    }

    @Transactional(readOnly = true)
    public PageResponse<AdminUserDto> listUsers(
            String query,
            AccountStatus status,
            Role role,
            int page,
            int size
    ) {
        int safePage = Math.max(0, page);
        int safeSize = Math.max(1, Math.min(100, size));
        Pageable pageable = PageRequest.of(safePage, safeSize, Sort.by(Sort.Order.desc("createdAt")));

        Specification<AppUser> spec = (root, criteriaQuery, cb) -> {
            List<Predicate> predicates = new ArrayList<>();
            if (query != null && !query.trim().isEmpty()) {
                String pattern = "%" + query.trim().toLowerCase() + "%";
                predicates.add(cb.or(
                        cb.like(cb.lower(root.get("email")), pattern),
                        cb.like(cb.lower(root.get("displayName")), pattern)
                ));
            }
            if (status != null) {
                predicates.add(cb.equal(root.get("status"), status));
            }
            if (role != null) {
                predicates.add(cb.equal(root.get("role"), role));
            }
            return cb.and(predicates.toArray(new Predicate[0]));
        };

        Page<AdminUserDto> result = userRepository.findAll(spec, pageable)
                .map(AdminUserDto::fromEntity);
        return PageResponse.from(result);
    }

    @Transactional
    public AdminUserDto updateUserStatus(
            String targetUserId,
            AdminUserStatusRequest request,
            AuthenticatedUser actor
    ) {
        if (targetUserId.equals(actor.userId())) {
            throw new ValidationException("Administrators cannot suspend or modify their own account status.");
        }

        AppUser target = userRepository.findById(targetUserId)
                .orElseThrow(() -> new ResourceNotFoundException("User account could not be found."));

        if (target.getRole() == Role.ADMIN) {
            throw new ForbiddenException("Administrator accounts cannot be modified through standard user management.");
        }

        Instant now = Instant.now();
        target.setStatus(request.status());
        String reason = request.reason() != null ? request.reason().trim() : null;
        if (request.status() == AccountStatus.ACTIVE) {
            target.setStatusReason(null);
        } else {
            target.setStatusReason((reason != null && !reason.isEmpty()) ? reason : "Suspended by administrator");
            target.incrementTokenVersion();
            refreshTokenRepository.revokeAllActiveForUser(target.getId(), now);
        }
        target.setUpdatedAt(now);

        AppUser saved = userRepository.save(target);
        String action = request.status().isActive() ? "REACTIVATE_USER" : "SUSPEND_USER";
        String summary = !request.status().isActive()
                ? "Restricted user account (" + (saved.getStatusReason() != null ? saved.getStatusReason() : "no reason") + ")"
                : "Reactivated user account";

        auditLogService.record(
                actor.userId(),
                actor.email(),
                action,
                "USER",
                saved.getId(),
                "SUCCESS",
                summary
        );

        return AdminUserDto.fromEntity(saved);
    }

    @Transactional
    public void deleteUser(String targetUserId, AuthenticatedUser actor) {
        if (targetUserId.equals(actor.userId())) {
            throw new ValidationException("Administrators cannot delete their own account.");
        }

        AppUser target = userRepository.findById(targetUserId)
                .orElseThrow(() -> new ResourceNotFoundException("User account could not be found."));

        if (target.getRole() == Role.ADMIN) {
            throw new ForbiddenException("Administrator accounts cannot be deleted.");
        }

        Instant now = Instant.now();
        refreshTokenRepository.revokeAllActiveForUser(target.getId(), now);
        resetTokenRepository.invalidateUnusedForUser(target.getId(), now);
        passkeyRepository.deleteByUserId(target.getId());
        authProviderRepository.deleteByUserId(target.getId());
        aiFeedbackRepository.deleteByUserId(target.getId());
        aiUsageRecordRepository.deleteByUserId(target.getId());
        aiMessageRepository.deleteByUserId(target.getId());
        aiJournalAnalysisRepository.deleteByUserId(target.getId());
        aiMemoryRepository.deleteByUserId(target.getId());
        aiConversationRepository.deleteByUserId(target.getId());
        reflectionRepository.deleteByOwnerUserId(target.getId());
        journalRepository.deleteByOwnerUserId(target.getId());
        userRepository.delete(target);

        auditLogService.record(
                actor.userId(),
                actor.email(),
                "DELETE_USER",
                "USER",
                target.getId(),
                "SUCCESS",
                "Deleted user account and retained data cleanup completed"
        );
    }
}
