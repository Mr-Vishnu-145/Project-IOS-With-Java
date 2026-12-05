package com.dailymoodjournal.controller;

import com.dailymoodjournal.dto.CalmActivityDto;
import com.dailymoodjournal.dto.CalmActivityRequest;
import com.dailymoodjournal.dto.PageResponse;
import com.dailymoodjournal.model.CalmActivityType;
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
@RequestMapping("/api/admin/calm")
@PreAuthorize("hasRole('ADMIN')")
public class AdminCalmController {

    private final AdminContentService contentService;

    public AdminCalmController(AdminContentService contentService) {
        this.contentService = contentService;
    }

    @GetMapping
    public PageResponse<CalmActivityDto> listCalmActivities(
            @RequestParam(required = false) String query,
            @RequestParam(required = false) String type,
            @RequestParam(required = false) String status,
            @RequestParam(defaultValue = "0") int page,
            @RequestParam(defaultValue = "10") int size
    ) {
        CalmActivityType parsedType = (type != null && !type.isBlank())
                ? CalmActivityType.fromValue(type)
                : null;
        ContentStatus parsedStatus = (status != null && !status.isBlank())
                ? ContentStatus.fromValue(status)
                : null;
        return contentService.listCalmActivities(query, parsedType, parsedStatus, page, size);
    }

    @PostMapping
    @ResponseStatus(HttpStatus.CREATED)
    public CalmActivityDto createCalmActivity(@Valid @RequestBody CalmActivityRequest request) {
        return contentService.createCalmActivity(request);
    }

    @PutMapping("/{id}")
    public CalmActivityDto updateCalmActivity(
            @PathVariable String id,
            @Valid @RequestBody CalmActivityRequest request
    ) {
        return contentService.updateCalmActivity(id, request);
    }

    @PatchMapping("/{id}/status")
    public CalmActivityDto updateCalmStatus(
            @PathVariable String id,
            @Valid @RequestBody StatusUpdateRequest request
    ) {
        return contentService.updateCalmStatus(id, request.status());
    }

    @DeleteMapping("/{id}")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    public void deleteCalmActivity(@PathVariable String id) {
        contentService.deleteCalmActivity(id);
    }

    public record StatusUpdateRequest(@NotNull(message = "Status is required.") ContentStatus status) {
    }
}

