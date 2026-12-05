package com.dailymoodjournal.controller;

import com.dailymoodjournal.dto.AppGlobalSettingsDto;
import com.dailymoodjournal.dto.AppGlobalSettingsRequest;
import com.dailymoodjournal.security.CurrentUserProvider;
import com.dailymoodjournal.service.AdminSettingsService;
import jakarta.validation.Valid;
import org.springframework.security.access.prepost.PreAuthorize;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.PutMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RestController;

@RestController
@RequestMapping("/api/admin/settings")
@PreAuthorize("hasRole('ADMIN')")
public class AdminSettingsController {

    private final AdminSettingsService settingsService;
    private final CurrentUserProvider currentUserProvider;

    public AdminSettingsController(AdminSettingsService settingsService, CurrentUserProvider currentUserProvider) {
        this.settingsService = settingsService;
        this.currentUserProvider = currentUserProvider;
    }

    @GetMapping
    public AppGlobalSettingsDto getSettings() {
        return settingsService.getSettings();
    }

    @PutMapping
    public AppGlobalSettingsDto updateSettings(@Valid @RequestBody AppGlobalSettingsRequest request) {
        return settingsService.updateSettings(request, currentUserProvider.requireCurrentUser());
    }

    @PostMapping("/reset")
    public AppGlobalSettingsDto resetDefaults() {
        return settingsService.resetDefaults(currentUserProvider.requireCurrentUser());
    }
}

