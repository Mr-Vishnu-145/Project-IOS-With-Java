package com.dailymoodjournal.service;

import com.dailymoodjournal.dto.AppGlobalSettingsDto;
import com.dailymoodjournal.dto.AppGlobalSettingsRequest;
import com.dailymoodjournal.dto.PublicAppConfigDto;
import com.dailymoodjournal.exception.ValidationException;
import com.dailymoodjournal.model.AppGlobalSettings;
import com.dailymoodjournal.repository.AppGlobalSettingsRepository;
import com.dailymoodjournal.security.AuthenticatedUser;
import java.time.Instant;
import org.springframework.security.access.prepost.PreAuthorize;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

@Service
public class AdminSettingsService {

    private final AppGlobalSettingsRepository settingsRepository;
    private final AuditLogService auditLogService;

    public AdminSettingsService(
            AppGlobalSettingsRepository settingsRepository,
            AuditLogService auditLogService
    ) {
        this.settingsRepository = settingsRepository;
        this.auditLogService = auditLogService;
    }

    @Transactional(readOnly = true)
    public AppGlobalSettingsDto getSettings() {
        AppGlobalSettings entity = settingsRepository.findById(AppGlobalSettings.DEFAULT_ID)
                .orElseGet(AppGlobalSettings::createDefault);
        return AppGlobalSettingsDto.fromEntity(entity);
    }

    @Transactional(readOnly = true)
    public PublicAppConfigDto getPublicConfig() {
        AppGlobalSettings entity = settingsRepository.findById(AppGlobalSettings.DEFAULT_ID)
                .orElseGet(AppGlobalSettings::createDefault);
        return PublicAppConfigDto.fromEntity(entity);
    }

    @PreAuthorize("hasRole('ADMIN')")
    @Transactional
    public AppGlobalSettingsDto updateSettings(AppGlobalSettingsRequest request, AuthenticatedUser actor) {
        int minGoal = request.minWeeklyGoal();
        int maxGoal = request.maxWeeklyGoal();
        int defaultGoal = request.defaultWeeklyGoal();

        if (minGoal > maxGoal) {
            throw new ValidationException("Minimum weekly goal cannot exceed maximum weekly goal.");
        }
        if (defaultGoal < minGoal || defaultGoal > maxGoal) {
            throw new ValidationException("Default weekly goal must fall between minimum and maximum weekly goals.");
        }

        AppGlobalSettings settings = settingsRepository.findById(AppGlobalSettings.DEFAULT_ID)
                .orElseGet(AppGlobalSettings::createDefault);

        settings.setMinWeeklyGoal(minGoal);
        settings.setMaxWeeklyGoal(maxGoal);
        settings.setDefaultWeeklyGoal(defaultGoal);
        settings.setAchievementsEnabled(Boolean.TRUE.equals(request.achievementsEnabled()));
        settings.setMemoriesEnabled(Boolean.TRUE.equals(request.memoriesEnabled()));
        settings.setCalmCornerEnabled(Boolean.TRUE.equals(request.calmCornerEnabled()));
        settings.setMaintenanceBanner(trimToNull(request.maintenanceBanner()));
        settings.setUpdatedBy(actor.email());
        settings.setUpdatedAt(Instant.now());

        AppGlobalSettings saved = settingsRepository.save(settings);
        auditLogService.record(
                actor.userId(),
                actor.email(),
                "UPDATE_SETTINGS",
                "GLOBAL_SETTINGS",
                AppGlobalSettings.DEFAULT_ID,
                "SUCCESS",
                "Updated global settings (weekly goal default=" + saved.getDefaultWeeklyGoal() + ")"
        );
        return AppGlobalSettingsDto.fromEntity(saved);
    }

    @PreAuthorize("hasRole('ADMIN')")
    @Transactional
    public AppGlobalSettingsDto resetDefaults(AuthenticatedUser actor) {
        AppGlobalSettings defaults = AppGlobalSettings.createDefault();
        defaults.setUpdatedBy(actor.email());
        defaults.setUpdatedAt(Instant.now());

        AppGlobalSettings saved = settingsRepository.save(defaults);
        auditLogService.record(
                actor.userId(),
                actor.email(),
                "RESET_SETTINGS",
                "GLOBAL_SETTINGS",
                AppGlobalSettings.DEFAULT_ID,
                "SUCCESS",
                "Reset global settings to safe defaults"
        );
        return AppGlobalSettingsDto.fromEntity(saved);
    }

    private String trimToNull(String value) {
        if (value == null) {
            return null;
        }
        String trimmed = value.trim();
        return trimmed.isEmpty() ? null : trimmed;
    }
}

