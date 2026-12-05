package com.dailymoodjournal.controller;

import com.dailymoodjournal.dto.DashboardStatsResponse;
import com.dailymoodjournal.dto.JournalEntryRequest;
import com.dailymoodjournal.dto.JournalEntryResponse;
import com.dailymoodjournal.dto.MemoriesResponse;
import com.dailymoodjournal.dto.StreakStatsResponse;
import com.dailymoodjournal.model.EntryStatus;
import com.dailymoodjournal.model.JournalCategory;
import com.dailymoodjournal.model.Mood;
import com.dailymoodjournal.service.JournalService;
import jakarta.validation.Valid;
import java.time.LocalDate;
import java.util.List;
import java.util.Map;
import org.springframework.format.annotation.DateTimeFormat;
import org.springframework.http.HttpStatus;
import org.springframework.web.bind.annotation.CrossOrigin;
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
@RequestMapping("/api/entries")
@CrossOrigin(origins = "*")
public class JournalEntryController {

    private final JournalService service;

    public JournalEntryController(JournalService service) {
        this.service = service;
    }

    @GetMapping
    public List<JournalEntryResponse> listEntries(
            @RequestParam(required = false) String query,
            @RequestParam(required = false) String mood,
            @RequestParam(required = false) String category,
            @RequestParam(required = false) String status,
            @RequestParam(required = false) Boolean pinnedOnly,
            @RequestParam(required = false) @DateTimeFormat(iso = DateTimeFormat.ISO.DATE) LocalDate startDate,
            @RequestParam(required = false) @DateTimeFormat(iso = DateTimeFormat.ISO.DATE) LocalDate endDate,
            @RequestParam(defaultValue = "newestFirst") String sortBy
    ) {
        Mood parsedMood = (mood != null && !mood.isBlank()) ? Mood.fromValue(mood) : null;
        JournalCategory parsedCategory = (category != null && !category.isBlank()) ? JournalCategory.fromValue(category) : null;
        EntryStatus parsedStatus = (status != null && !status.isBlank()) ? EntryStatus.fromValue(status) : null;

        return service.findEntries(query, parsedMood, parsedCategory, parsedStatus, pinnedOnly, startDate, endDate, sortBy);
    }

    @GetMapping("/dashboard")
    public DashboardStatsResponse getDashboard(
            @RequestParam(required = false) @DateTimeFormat(iso = DateTimeFormat.ISO.DATE) LocalDate referenceDate
    ) {
        return service.getDashboardStats(referenceDate);
    }

    @GetMapping("/streaks")
    public StreakStatsResponse getStreaks(
            @RequestParam(required = false) @DateTimeFormat(iso = DateTimeFormat.ISO.DATE) LocalDate referenceDate,
            @RequestParam(defaultValue = "5") int weeklyGoal
    ) {
        return service.getStreakStats(referenceDate, weeklyGoal);
    }

    @GetMapping("/memories")
    public MemoriesResponse getMemories(
            @RequestParam(required = false) @DateTimeFormat(iso = DateTimeFormat.ISO.DATE) LocalDate referenceDate
    ) {
        return service.getMemories(referenceDate);
    }

    @GetMapping("/{id}")
    public JournalEntryResponse getEntry(@PathVariable String id) {
        return service.findById(id);
    }

    @PostMapping
    @ResponseStatus(HttpStatus.CREATED)
    public JournalEntryResponse createEntry(@Valid @RequestBody JournalEntryRequest request) {
        return service.createEntry(request);
    }

    @PutMapping("/{id}")
    public JournalEntryResponse updateEntry(
            @PathVariable String id,
            @Valid @RequestBody JournalEntryRequest request
    ) {
        return service.updateEntry(id, request);
    }

    @PatchMapping("/{id}/pin")
    public JournalEntryResponse setPinned(
            @PathVariable String id,
            @RequestBody Map<String, Boolean> payload
    ) {
        boolean pinned = Boolean.TRUE.equals(payload.get("pinned"));
        return service.setPinned(id, pinned);
    }

    @PatchMapping("/{id}/favorite")
    public JournalEntryResponse setFavorite(
            @PathVariable String id,
            @RequestBody Map<String, Boolean> payload
    ) {
        boolean favorite = Boolean.TRUE.equals(payload.get("favorite"));
        return service.setFavorite(id, favorite);
    }

    @PatchMapping("/{id}/status")
    public JournalEntryResponse updateStatus(
            @PathVariable String id,
            @RequestBody Map<String, String> payload
    ) {
        EntryStatus nextStatus = EntryStatus.fromValue(payload.get("status"));
        return service.updateStatus(id, nextStatus);
    }

    @DeleteMapping("/{id}")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    public void deleteEntry(@PathVariable String id) {
        service.deleteEntry(id);
    }

    @DeleteMapping
    @ResponseStatus(HttpStatus.NO_CONTENT)
    public void deleteAllEntries() {
        service.deleteAllEntries();
    }
}
