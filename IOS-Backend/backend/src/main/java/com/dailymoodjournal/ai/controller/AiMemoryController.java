package com.dailymoodjournal.ai.controller;

import com.dailymoodjournal.ai.dto.AiMemoryDto;
import com.dailymoodjournal.ai.dto.AiMemoryRequest;
import com.dailymoodjournal.ai.dto.AiMemoryUpdateRequest;
import com.dailymoodjournal.ai.model.AiMemoryApprovalStatus;
import com.dailymoodjournal.ai.service.AiMemoryService;
import com.dailymoodjournal.security.CurrentUserProvider;
import jakarta.validation.Valid;
import java.util.List;
import java.util.UUID;
import org.springframework.http.HttpStatus;
import org.springframework.web.bind.annotation.DeleteMapping;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PatchMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.ResponseStatus;
import org.springframework.web.bind.annotation.RestController;

@RestController
@RequestMapping("/api/ai/memories")
public class AiMemoryController {

    private final AiMemoryService memoryService;
    private final CurrentUserProvider currentUserProvider;

    public AiMemoryController(
            AiMemoryService memoryService,
            CurrentUserProvider currentUserProvider
    ) {
        this.memoryService = memoryService;
        this.currentUserProvider = currentUserProvider;
    }

    @GetMapping
    public List<AiMemoryDto> listMemories(
            @RequestParam(required = false) AiMemoryApprovalStatus approvalStatus,
            @RequestParam(required = false) Boolean activeOnly
    ) {
        return memoryService.listMemories(currentUserProvider.requireCurrentUser(), approvalStatus, activeOnly);
    }

    @PostMapping
    @ResponseStatus(HttpStatus.CREATED)
    public AiMemoryDto createMemory(@Valid @RequestBody AiMemoryRequest request) {
        return memoryService.createMemory(currentUserProvider.requireCurrentUser(), request);
    }

    @PatchMapping("/{id}")
    public AiMemoryDto updateMemory(
            @PathVariable UUID id,
            @Valid @RequestBody AiMemoryUpdateRequest request
    ) {
        return memoryService.updateMemory(currentUserProvider.requireCurrentUser(), id, request);
    }

    @DeleteMapping("/{id}")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    public void deleteMemory(@PathVariable UUID id) {
        memoryService.deleteMemory(currentUserProvider.requireCurrentUser(), id);
    }
}
