package com.dailymoodjournal.service;

import com.dailymoodjournal.dto.JournalEntryResponse;
import com.dailymoodjournal.dto.ReflectionResponseDto;
import com.dailymoodjournal.dto.ReflectionResponseRequest;
import com.dailymoodjournal.exception.ResourceNotFoundException;
import com.dailymoodjournal.exception.UnauthorizedException;
import com.dailymoodjournal.exception.ValidationException;
import com.dailymoodjournal.model.EntryStatus;
import com.dailymoodjournal.model.JournalCategory;
import com.dailymoodjournal.model.JournalEntry;
import com.dailymoodjournal.model.Mood;
import com.dailymoodjournal.model.PromptCategory;
import com.dailymoodjournal.model.ReflectionResponse;
import com.dailymoodjournal.repository.JournalEntryRepository;
import com.dailymoodjournal.repository.ReflectionResponseRepository;
import com.dailymoodjournal.security.AuthenticatedUser;
import com.dailymoodjournal.security.CurrentUserProvider;
import java.time.Instant;
import java.util.List;
import java.util.Optional;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

@Service
public class ReflectionPromptService {

    private static final int MAX_QUESTION_LENGTH = 500;
    private static final int MAX_RESPONSE_LENGTH = 5000;

    private final ReflectionResponseRepository reflectionRepository;
    private final JournalEntryRepository journalRepository;

    @Autowired(required = false)
    private CurrentUserProvider currentUserProvider;

    @org.springframework.beans.factory.annotation.Value("${app.security.allow-legacy-public-entries:false}")
    private boolean allowLegacyPublicEntries = false;

    public ReflectionPromptService(
            ReflectionResponseRepository reflectionRepository,
            JournalEntryRepository journalRepository
    ) {
        this.reflectionRepository = reflectionRepository;
        this.journalRepository = journalRepository;
    }

    @Transactional(readOnly = true)
    public List<ReflectionResponseDto> findAll(PromptCategory category) {
        String ownerId = resolveCurrentOwnerIdOrNull();
        List<ReflectionResponse> rows;
        if (ownerId != null) {
            rows = category != null
                    ? reflectionRepository.findByOwnerUserIdAndPromptCategoryOrderByReflectionDateDescCreatedAtDesc(ownerId, category)
                    : reflectionRepository.findByOwnerUserIdOrderByReflectionDateDescCreatedAtDesc(ownerId);
        } else {
            rows = category != null
                    ? reflectionRepository.findByOwnerUserIdIsNullAndPromptCategoryOrderByReflectionDateDescCreatedAtDesc(category)
                    : reflectionRepository.findByOwnerUserIdIsNullOrderByReflectionDateDescCreatedAtDesc();
        }
        return rows.stream().map(ReflectionResponseDto::fromEntity).toList();
    }

    @Transactional
    public ReflectionResponseDto create(ReflectionResponseRequest request) {
        validateRequest(request);
        String ownerId = resolveCurrentOwnerIdOrNull();
        String linkedId = normalizeLinkedEntryId(request.linkedEntryId(), ownerId);
        ReflectionResponse entity = new ReflectionResponse(
                request.promptCategory(),
                request.promptQuestion().trim(),
                request.responseText().trim(),
                request.mood(),
                request.reflectionDate(),
                linkedId
        );
        entity.setOwnerUserId(ownerId);
        return ReflectionResponseDto.fromEntity(reflectionRepository.save(entity));
    }

    @Transactional
    public ReflectionResponseDto update(String id, ReflectionResponseRequest request) {
        validateRequest(request);
        String ownerId = resolveCurrentOwnerIdOrNull();
        ReflectionResponse entity = findOwnedReflectionOrThrow(id, ownerId);

        entity.setPromptCategory(request.promptCategory());
        entity.setPromptQuestion(request.promptQuestion().trim());
        entity.setResponseText(request.responseText().trim());
        entity.setMood(request.mood());
        entity.setReflectionDate(request.reflectionDate());
        entity.setLinkedEntryId(normalizeLinkedEntryId(request.linkedEntryId(), ownerId));
        entity.setUpdatedAt(Instant.now());

        return ReflectionResponseDto.fromEntity(reflectionRepository.save(entity));
    }

    @Transactional
    public void delete(String id) {
        ReflectionResponse entity = findOwnedReflectionOrThrow(id, resolveCurrentOwnerIdOrNull());
        reflectionRepository.delete(entity);
    }

    @Transactional
    public JournalEntryResponse attachToEntry(String reflectionId, String entryId) {
        String ownerId = resolveCurrentOwnerIdOrNull();
        ReflectionResponse reflection = findOwnedReflectionOrThrow(reflectionId, ownerId);
        JournalEntry entry = findOwnedEntryOrThrow(entryId, ownerId);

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
        String ownerId = resolveCurrentOwnerIdOrNull();
        ReflectionResponse reflection = findOwnedReflectionOrThrow(reflectionId, ownerId);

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
        entry.setOwnerUserId(ownerId);
        JournalEntry saved = journalRepository.save(entry);

        reflection.setLinkedEntryId(saved.getId());
        reflection.setUpdatedAt(Instant.now());
        reflectionRepository.save(reflection);

        return JournalEntryResponse.fromEntity(saved);
    }

    private String resolveCurrentOwnerIdOrNull() {
        Optional<String> ownerId = currentUserProvider != null
                ? currentUserProvider.getCurrentUser().map(AuthenticatedUser::userId)
                : Optional.empty();
        if (ownerId.isPresent()) {
            return ownerId.get();
        }
        if (allowLegacyPublicEntries) {
            return null;
        }
        throw new UnauthorizedException("Authentication is required to access private reflections.");
    }

    private ReflectionResponse findOwnedReflectionOrThrow(String id, String ownerId) {
        Optional<ReflectionResponse> match = ownerId != null
                ? reflectionRepository.findByIdAndOwnerUserId(id, ownerId)
                : reflectionRepository.findByIdAndOwnerUserIdIsNull(id);
        return match.orElseThrow(
                () -> new ResourceNotFoundException("The selected reflection response could not be found."));
    }

    private JournalEntry findOwnedEntryOrThrow(String entryId, String ownerId) {
        Optional<JournalEntry> match = ownerId != null
                ? journalRepository.findByIdAndOwnerUserId(entryId, ownerId)
                : journalRepository.findByIdAndOwnerUserIdIsNull(entryId);
        return match.orElseThrow(
                () -> new ResourceNotFoundException("The selected journal entry could not be found."));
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

    private String normalizeLinkedEntryId(String linkedEntryId, String ownerId) {
        if (linkedEntryId == null || linkedEntryId.isBlank()) {
            return null;
        }
        String trimmed = linkedEntryId.trim();
        findOwnedEntryOrThrow(trimmed, ownerId);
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
