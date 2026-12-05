package com.dailymoodjournal.service;

import com.dailymoodjournal.dto.JournalEntryResponse;
import com.dailymoodjournal.dto.ReflectionResponseDto;
import com.dailymoodjournal.dto.ReflectionResponseRequest;
import com.dailymoodjournal.exception.ResourceNotFoundException;
import com.dailymoodjournal.exception.ValidationException;
import com.dailymoodjournal.model.EntryStatus;
import com.dailymoodjournal.model.JournalCategory;
import com.dailymoodjournal.model.JournalEntry;
import com.dailymoodjournal.model.Mood;
import com.dailymoodjournal.model.PromptCategory;
import com.dailymoodjournal.model.ReflectionResponse;
import com.dailymoodjournal.repository.JournalEntryRepository;
import com.dailymoodjournal.repository.ReflectionResponseRepository;
import java.time.Instant;
import java.util.List;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

@Service
public class ReflectionPromptService {

    private static final int MAX_QUESTION_LENGTH = 500;
    private static final int MAX_RESPONSE_LENGTH = 5000;

    private final ReflectionResponseRepository reflectionRepository;
    private final JournalEntryRepository journalRepository;

    public ReflectionPromptService(
            ReflectionResponseRepository reflectionRepository,
            JournalEntryRepository journalRepository
    ) {
        this.reflectionRepository = reflectionRepository;
        this.journalRepository = journalRepository;
    }

    @Transactional(readOnly = true)
    public List<ReflectionResponseDto> findAll(PromptCategory category) {
        List<ReflectionResponse> rows = category != null
                ? reflectionRepository.findByPromptCategoryOrderByReflectionDateDescCreatedAtDesc(category)
                : reflectionRepository.findAllByOrderByReflectionDateDescCreatedAtDesc();
        return rows.stream().map(ReflectionResponseDto::fromEntity).toList();
    }

    @Transactional
    public ReflectionResponseDto create(ReflectionResponseRequest request) {
        validateRequest(request);
        String linkedId = normalizeLinkedEntryId(request.linkedEntryId());
        ReflectionResponse entity = new ReflectionResponse(
                request.promptCategory(),
                request.promptQuestion().trim(),
                request.responseText().trim(),
                request.mood(),
                request.reflectionDate(),
                linkedId
        );
        return ReflectionResponseDto.fromEntity(reflectionRepository.save(entity));
    }

    @Transactional
    public ReflectionResponseDto update(String id, ReflectionResponseRequest request) {
        validateRequest(request);
        ReflectionResponse entity = reflectionRepository.findById(id)
                .orElseThrow(() -> new ResourceNotFoundException("The selected reflection response could not be found."));

        entity.setPromptCategory(request.promptCategory());
        entity.setPromptQuestion(request.promptQuestion().trim());
        entity.setResponseText(request.responseText().trim());
        entity.setMood(request.mood());
        entity.setReflectionDate(request.reflectionDate());
        entity.setLinkedEntryId(normalizeLinkedEntryId(request.linkedEntryId()));
        entity.setUpdatedAt(Instant.now());

        return ReflectionResponseDto.fromEntity(reflectionRepository.save(entity));
    }

    @Transactional
    public void delete(String id) {
        ReflectionResponse entity = reflectionRepository.findById(id)
                .orElseThrow(() -> new ResourceNotFoundException("The selected reflection response could not be found."));
        reflectionRepository.delete(entity);
    }

    @Transactional
    public JournalEntryResponse attachToEntry(String reflectionId, String entryId) {
        ReflectionResponse reflection = reflectionRepository.findById(reflectionId)
                .orElseThrow(() -> new ResourceNotFoundException("The selected reflection response could not be found."));
        JournalEntry entry = journalRepository.findById(entryId)
                .orElseThrow(() -> new ResourceNotFoundException("The selected journal entry could not be found."));

        String addition = "Prompt (" + reflection.getPromptCategory().getDisplayName() + "): "
                + reflection.getPromptQuestion() + "\n" + reflection.getResponseText();

        String existingNotes = entry.getNotes() == null ? "" : entry.getNotes().trim();
        String combinedNotes = existingNotes.isEmpty() ? addition : existingNotes + "\n\n" + addition;
        if (combinedNotes.length() > MAX_RESPONSE_LENGTH) {
            throw new ValidationException("Combined journal notes would exceed " + MAX_RESPONSE_LENGTH + " characters.");
        }

        Instant now = Instant.now();
        entry.setNotes(combinedNotes);
        entry.setPromptCategory(reflection.getPromptCategory());
        entry.setPromptQuestion(reflection.getPromptQuestion());
        entry.setUpdatedAt(now);
        JournalEntry savedEntry = journalRepository.save(entry);

        reflection.setLinkedEntryId(savedEntry.getId());
        reflection.setUpdatedAt(now);
        reflectionRepository.save(reflection);

        return JournalEntryResponse.fromEntity(savedEntry);
    }

    @Transactional
    public JournalEntryResponse promoteToJournalEntry(String reflectionId) {
        ReflectionResponse reflection = reflectionRepository.findById(reflectionId)
                .orElseThrow(() -> new ResourceNotFoundException("The selected reflection response could not be found."));

        String title = buildTitleFromPrompt(reflection.getPromptCategory(), reflection.getPromptQuestion());
        Mood mood = reflection.getMood() != null ? reflection.getMood() : Mood.CALM;

        JournalEntry entry = new JournalEntry(
                title,
                reflection.getResponseText(),
                mood,
                JournalCategory.PERSONAL,
                reflection.getReflectionDate(),
                EntryStatus.PUBLISHED,
                false
        );
        entry.setPromptCategory(reflection.getPromptCategory());
        entry.setPromptQuestion(reflection.getPromptQuestion());
        entry.setOwnerUserId(reflection.getOwnerUserId());
        JournalEntry saved = journalRepository.save(entry);

        reflection.setLinkedEntryId(saved.getId());
        reflection.setUpdatedAt(Instant.now());
        reflectionRepository.save(reflection);

        return JournalEntryResponse.fromEntity(saved);
    }

    private void validateRequest(ReflectionResponseRequest request) {
        String question = request.promptQuestion() == null ? "" : request.promptQuestion().trim();
        String text = request.responseText() == null ? "" : request.responseText().trim();

        if (question.isEmpty()) {
            throw new ValidationException("Prompt question cannot be empty.");
        }
        if (question.length() > MAX_QUESTION_LENGTH) {
            throw new ValidationException("Prompt question must be " + MAX_QUESTION_LENGTH + " characters or fewer.");
        }
        if (text.isEmpty()) {
            throw new ValidationException("Please write your reflection response before saving.");
        }
        if (text.length() > MAX_RESPONSE_LENGTH) {
            throw new ValidationException("Reflection response must be " + MAX_RESPONSE_LENGTH + " characters or fewer.");
        }
    }

    private String normalizeLinkedEntryId(String linkedEntryId) {
        if (linkedEntryId == null || linkedEntryId.isBlank()) {
            return null;
        }
        String trimmed = linkedEntryId.trim();
        if (!journalRepository.existsById(trimmed)) {
            throw new ResourceNotFoundException("The linked journal entry could not be found.");
        }
        return trimmed;
    }

    private String buildTitleFromPrompt(PromptCategory category, String question) {
        String prefix = category.getDisplayName() + ": ";
        int remaining = 120 - prefix.length();
        String cleaned = question.replaceAll("\\s+", " ").trim();
        if (cleaned.length() <= remaining) {
            return prefix + cleaned;
        }
        return prefix + cleaned.substring(0, Math.max(0, remaining - 3)) + "...";
    }
}
