package com.dailymoodjournal.controller;

import com.dailymoodjournal.dto.ManagedPromptDto;
import com.dailymoodjournal.dto.ManagedPromptRequest;
import com.dailymoodjournal.dto.PageResponse;
import com.dailymoodjournal.model.ContentStatus;
import com.dailymoodjournal.service.AdminContentService;
import jakarta.validation.Valid;
import jakarta.validation.constraints.NotNull;
import org.springframework.http.HttpStatus;
import org.springframework.security.access.prepost.PreAuthorize;
import org.springframework.web.bind.annotation.DeleteMapping;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PatchMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.PutMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.ResponseStatus;
import org.springframework.web.bind.annotation.RestController;

@RestController
@RequestMapping("/api/admin/prompts")
@PreAuthorize("hasRole('ADMIN')")
public class AdminPromptController {

    private final AdminContentService contentService;

    public AdminPromptController(AdminContentService contentService) {
        this.contentService = contentService;
    }

    @GetMapping
    public PageResponse<ManagedPromptDto> listPrompts(
            @RequestParam(required = false) String query,
            @RequestParam(required = false) String category,
            @RequestParam(required = false) String status,
            @RequestParam(defaultValue = "0") int page,
            @RequestParam(defaultValue = "10") int size
    ) {
        ContentStatus parsedStatus = (status != null && !status.isBlank())
                ? ContentStatus.fromValue(status)
                : null;
        return contentService.listPrompts(query, category, parsedStatus, page, size);
    }

    @PostMapping
    @ResponseStatus(HttpStatus.CREATED)
    public ManagedPromptDto createPrompt(@Valid @RequestBody ManagedPromptRequest request) {
        return contentService.createPrompt(request);
    }

    @PutMapping("/{id}")
    public ManagedPromptDto updatePrompt(
            @PathVariable String id,
            @Valid @RequestBody ManagedPromptRequest request
    ) {
        return contentService.updatePrompt(id, request);
    }

    @PatchMapping("/{id}/status")
    public ManagedPromptDto updatePromptStatus(
            @PathVariable String id,
            @Valid @RequestBody StatusUpdateRequest request
    ) {
        return contentService.updatePromptStatus(id, request.status());
    }

    @DeleteMapping("/{id}")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    public void deletePrompt(@PathVariable String id) {
        contentService.deletePrompt(id);
    }

    public record StatusUpdateRequest(@NotNull(message = "Status is required.") ContentStatus status) {
    }
}

