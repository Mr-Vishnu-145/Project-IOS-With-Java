package com.dailymoodjournal.controller;

import com.dailymoodjournal.dto.AppGlobalSettingsDto;
import com.dailymoodjournal.dto.CalmActivityDto;
import com.dailymoodjournal.dto.ManagedPromptDto;
import com.dailymoodjournal.model.CalmActivityType;
import com.dailymoodjournal.service.AdminContentService;
import com.dailymoodjournal.service.AdminSettingsService;
import java.util.List;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.RestController;

@RestController
@RequestMapping("/api/content")
public class PublicContentController {

    private final AdminContentService contentService;
    private final AdminSettingsService settingsService;

    public PublicContentController(AdminContentService contentService, AdminSettingsService settingsService) {
        this.contentService = contentService;
        this.settingsService = settingsService;
    }

    @GetMapping("/prompts")
    public List<ManagedPromptDto> listPublishedPrompts(@RequestParam(required = false) String category) {
        return contentService.listPublishedPrompts(category);
    }

    @GetMapping("/calm")
    public List<CalmActivityDto> listPublishedCalmActivities(@RequestParam(required = false) String type) {
        CalmActivityType parsedType = (type != null && !type.isBlank())
                ? CalmActivityType.fromValue(type)
                : null;
        return contentService.listPublishedCalmActivities(parsedType);
    }

    @GetMapping("/config")
    public AppGlobalSettingsDto getPublicConfig() {
        return settingsService.getSettings();
    }
}

