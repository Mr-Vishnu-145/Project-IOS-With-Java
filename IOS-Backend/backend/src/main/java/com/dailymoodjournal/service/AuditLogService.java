package com.dailymoodjournal.service;

import com.dailymoodjournal.model.AuditLog;
import com.dailymoodjournal.repository.AuditLogRepository;
import com.dailymoodjournal.security.AuthenticatedUser;
import com.dailymoodjournal.security.CurrentUserProvider;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

@Service
public class AuditLogService {

    private static final int MAX_SUMMARY_LENGTH = 500;

    private final AuditLogRepository auditLogRepository;
    private final CurrentUserProvider currentUserProvider;

    public AuditLogService(AuditLogRepository auditLogRepository, CurrentUserProvider currentUserProvider) {
        this.auditLogRepository = auditLogRepository;
        this.currentUserProvider = currentUserProvider;
    }

    @Transactional
    public void record(
            String actorUserId,
            String actorEmail,
            String action,
            String resourceType,
            String resourceId,
            String outcome,
            String summary
    ) {
        String safeEmail = (actorEmail == null || actorEmail.isBlank()) ? "system" : actorEmail.trim();
        String safeSummary = truncate(summary, MAX_SUMMARY_LENGTH);
        AuditLog entry = new AuditLog(
                actorUserId,
                safeEmail,
                action,
                resourceType,
                resourceId,
                outcome != null ? outcome : "SUCCESS",
                safeSummary
        );
        auditLogRepository.save(entry);
    }

    @Transactional
    public void recordForCurrentActor(
            String action,
            String resourceType,
            String resourceId,
            String outcome,
            String summary
    ) {
        AuthenticatedUser actor = currentUserProvider.getCurrentUser().orElse(null);
        String userId = actor != null ? actor.userId() : null;
        String email = actor != null ? actor.email() : "system";
        record(userId, email, action, resourceType, resourceId, outcome, summary);
    }

    private String truncate(String value, int maxLen) {
        if (value == null) {
            return null;
        }
        String trimmed = value.trim();
        if (trimmed.isEmpty()) {
            return null;
        }
        return trimmed.length() <= maxLen ? trimmed : trimmed.substring(0, maxLen - 3) + "...";
    }
}

