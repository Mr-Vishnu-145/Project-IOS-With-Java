package com.dailymoodjournal.controller;

import com.dailymoodjournal.dto.JournalEntryResponse;
import com.dailymoodjournal.dto.ReflectionResponseDto;
import com.dailymoodjournal.dto.ReflectionResponseRequest;
import com.dailymoodjournal.model.PromptCategory;
import com.dailymoodjournal.service.ReflectionPromptService;
import jakarta.validation.Valid;
import java.util.List;
import org.springframework.http.HttpStatus;
import org.springframework.web.bind.annotation.CrossOrigin;
import org.springframework.web.bind.annotation.DeleteMapping;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.PutMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.ResponseStatus;
import org.springframework.web.bind.annotation.RestController;

@RestController
@RequestMapping("/api/reflections")
@CrossOrigin(origins = "*")
public class ReflectionPromptController {

    private final ReflectionPromptService service;

    public ReflectionPromptController(ReflectionPromptService service) {
        this.service = service;
    }

    @GetMapping
    public List<ReflectionResponseDto> listReflections(@RequestParam(required = false) String category) {
        PromptCategory parsed = (category != null && !category.isBlank()) ? PromptCategory.fromValue(category) : null;
        return service.findAll(parsed);
    }

    @PostMapping
    @ResponseStatus(HttpStatus.CREATED)
    public ReflectionResponseDto createReflection(@Valid @RequestBody ReflectionResponseRequest request) {
        return service.create(request);
    }

    @PutMapping("/{id}")
    public ReflectionResponseDto updateReflection(
            @PathVariable String id,
            @Valid @RequestBody ReflectionResponseRequest request
    ) {
        return service.update(id, request);
    }

    @DeleteMapping("/{id}")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    public void deleteReflection(@PathVariable String id) {
        service.delete(id);
    }

    @PostMapping("/{id}/attach/{entryId}")
    public JournalEntryResponse attachToEntry(@PathVariable String id, @PathVariable String entryId) {
        return service.attachToEntry(id, entryId);
    }

    @PostMapping("/{id}/promote")
    @ResponseStatus(HttpStatus.CREATED)
    public JournalEntryResponse promoteToJournalEntry(@PathVariable String id) {
        return service.promoteToJournalEntry(id);
    }
}
