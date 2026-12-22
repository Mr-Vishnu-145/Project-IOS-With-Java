package com.dailymoodjournal.service;

import com.dailymoodjournal.dto.DashboardStatsResponse;
import com.dailymoodjournal.dto.JournalEntryRequest;
import com.dailymoodjournal.dto.JournalEntryResponse;
import com.dailymoodjournal.dto.MemoriesResponse;
import com.dailymoodjournal.dto.MoodCountDto;
import com.dailymoodjournal.dto.StreakStatsResponse;
import com.dailymoodjournal.exception.ResourceNotFoundException;
import com.dailymoodjournal.exception.UnauthorizedException;
import com.dailymoodjournal.exception.ValidationException;
import com.dailymoodjournal.model.EntryStatus;
import com.dailymoodjournal.model.JournalCategory;
import com.dailymoodjournal.model.JournalEntry;
import com.dailymoodjournal.model.Mood;
import com.dailymoodjournal.repository.JournalEntryRepository;
import jakarta.persistence.criteria.Predicate;
import java.time.DayOfWeek;
import java.time.Instant;
import java.time.LocalDate;
import java.time.Month;
import java.time.Year;
import java.time.temporal.ChronoUnit;
import java.time.temporal.TemporalAdjusters;
import java.util.ArrayList;
import java.util.Comparator;
import java.util.EnumMap;
import java.util.List;
import java.util.Map;
import java.util.Set;
import java.util.TreeSet;
import java.util.stream.Collectors;
import org.springframework.data.domain.Sort;
import org.springframework.data.jpa.domain.Specification;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

@Service
public class JournalService {

    private static final int MAX_TITLE_LENGTH = 120;
    private static final int MAX_NOTES_LENGTH = 5000;
    private static final int DASHBOARD_RECENT_LIMIT = 5;

    private final JournalEntryRepository repository;

    public JournalService(JournalEntryRepository repository) {
        this.repository = repository;
    }

    @Transactional(readOnly = true)
    public List<JournalEntryResponse> findEntries(
            String query,
            Mood mood,
            JournalCategory category,
            EntryStatus status,
            Boolean pinnedOnly,
            LocalDate startDate,
            LocalDate endDate,
            String sortBy
    ) {
        if (startDate != null && endDate != null && startDate.isAfter(endDate)) {
            throw new ValidationException("The start date cannot be later than the end date.");
        }

        Specification<JournalEntry> spec = (root, cq, cb) -> {
            List<Predicate> predicates = new ArrayList<>();

            if (query != null && !query.trim().isEmpty()) {
                String pattern = "%" + query.trim().toLowerCase() + "%";
                predicates.add(cb.or(
                        cb.like(cb.lower(root.get("title")), pattern),
                        cb.like(cb.lower(root.get("notes")), pattern)
                ));
            }
            if (mood != null) {
                predicates.add(cb.equal(root.get("mood"), mood));
            }
            if (category != null) {
                predicates.add(cb.equal(root.get("category"), category));
            }
            if (status != null) {
                predicates.add(cb.equal(root.get("status"), status));
            }
            if (Boolean.TRUE.equals(pinnedOnly)) {
                predicates.add(cb.isTrue(root.get("isPinned")));
            }
            if (startDate != null) {
                predicates.add(cb.greaterThanOrEqualTo(root.get("journalDate"), startDate));
            }
            if (endDate != null) {
                predicates.add(cb.lessThanOrEqualTo(root.get("journalDate"), endDate));
            }
            String ownerId = resolveCurrentOwnerIdOrNull();
            if (ownerId != null) {
                predicates.add(cb.equal(root.get("ownerUserId"), ownerId));
            } else {
                predicates.add(cb.isNull(root.get("ownerUserId")));
            }

            return cb.and(predicates.toArray(new Predicate[0]));
        };

        return repository.findAll(spec, resolveSort(sortBy))
                .stream()
                .map(JournalEntryResponse::fromEntity)
                .toList();
    }

    @Transactional(readOnly = true)
    public JournalEntryResponse findById(String id) {
        JournalEntry entry = findOwnedEntryOrThrow(id);
        return JournalEntryResponse.fromEntity(entry);
    }

    @Transactional(readOnly = true)
    public DashboardStatsResponse getDashboardStats(LocalDate referenceDate) {
        LocalDate ref = referenceDate != null ? referenceDate : LocalDate.now();
        LocalDate weekStart = ref.with(TemporalAdjusters.previousOrSame(DayOfWeek.SUNDAY));
        LocalDate weekEnd = weekStart.plusDays(6);

        List<JournalEntry> allEntries = findAllOwnedEntries(resolveSort("newestFirst"));

        long thisWeek = 0;
        long published = 0;
        long drafts = 0;
        long pinned = 0;
        Map<Mood, Long> moodCounts = new EnumMap<>(Mood.class);

        for (JournalEntry entry : allEntries) {
            LocalDate d = entry.getJournalDate();
            if (!d.isBefore(weekStart) && !d.isAfter(weekEnd)) {
                thisWeek++;
            }
            if (entry.getStatus() == EntryStatus.PUBLISHED) {
                published++;
            } else {
                drafts++;
            }
            if (entry.isPinned()) {
                pinned++;
            }
            moodCounts.merge(entry.getMood(), 1L, Long::sum);
        }

        List<MoodCountDto> distribution = moodCounts.entrySet().stream()
                .map(e -> new MoodCountDto(e.getKey(), e.getKey().getEmoji(), e.getValue()))
                .sorted(Comparator.comparingLong(MoodCountDto::count).reversed()
                        .thenComparing(m -> m.mood().getDisplayName()))
                .toList();

        List<JournalEntryResponse> recent = allEntries.stream()
                .limit(DASHBOARD_RECENT_LIMIT)
                .map(JournalEntryResponse::fromEntity)
                .toList();

        return new DashboardStatsResponse(
                allEntries.size(),
                thisWeek,
                published,
                drafts,
                pinned,
                distribution,
                recent
        );
    }

    @Transactional(readOnly = true)
    public StreakStatsResponse getStreakStats(LocalDate referenceDate, int weeklyGoal) {
        LocalDate ref = referenceDate != null ? referenceDate : LocalDate.now();
        int clampedGoal = Math.max(1, Math.min(7, weeklyGoal));
        LocalDate weekStart = ref.with(TemporalAdjusters.previousOrSame(DayOfWeek.SUNDAY));
        LocalDate weekEnd = weekStart.plusDays(6);
        LocalDate monthStart = ref.withDayOfMonth(1);
        LocalDate monthEnd = ref.withDayOfMonth(ref.lengthOfMonth());

        TreeSet<LocalDate> activeDates = findAllOwnedEntries(Sort.unsorted()).stream()
                .map(JournalEntry::getJournalDate)
                .collect(Collectors.toCollection(TreeSet::new));

        boolean todayLogged = activeDates.contains(ref);

        int currentStreak = 0;
        LocalDate cursor = todayLogged ? ref : (activeDates.contains(ref.minusDays(1)) ? ref.minusDays(1) : null);
        while (cursor != null && activeDates.contains(cursor)) {
            currentStreak++;
            cursor = cursor.minusDays(1);
        }

        int longestStreak = 0;
        int run = 0;
        LocalDate prev = null;
        for (LocalDate d : activeDates) {
            if (prev != null && ChronoUnit.DAYS.between(prev, d) == 1) {
                run++;
            } else {
                run = 1;
            }
            if (run > longestStreak) {
                longestStreak = run;
            }
            prev = d;
        }

        List<LocalDate> activeDatesThisWeek = activeDates.stream()
                .filter(d -> !d.isBefore(weekStart) && !d.isAfter(weekEnd))
                .toList();

        List<LocalDate> activeDatesInMonth = activeDates.stream()
                .filter(d -> !d.isBefore(monthStart) && !d.isAfter(monthEnd))
                .toList();

        return new StreakStatsResponse(
                currentStreak,
                longestStreak,
                clampedGoal,
                activeDatesThisWeek.size(),
                todayLogged,
                activeDatesThisWeek,
                activeDatesInMonth,
                activeDates.size()
        );
    }

    @Transactional(readOnly = true)
    public MemoriesResponse getMemories(LocalDate referenceDate) {
        LocalDate ref = referenceDate != null ? referenceDate : LocalDate.now();
        LocalDate monthStart = ref.withDayOfMonth(1);
        LocalDate thirtyDaysAgo = ref.minusDays(30);
        boolean isNonLeapFeb28 = !Year.isLeap(ref.getYear())
                && ref.getMonth() == Month.FEBRUARY
                && ref.getDayOfMonth() == 28;

        List<JournalEntry> allNewestFirst = findAllOwnedEntries(resolveSort("newestFirst"));

        List<JournalEntryResponse> onThisDay = allNewestFirst.stream()
                .filter(e -> {
                    LocalDate d = e.getJournalDate();
                    if (d.getYear() >= ref.getYear()) {
                        return false;
                    }
                    boolean exactMatch = d.getMonth() == ref.getMonth() && d.getDayOfMonth() == ref.getDayOfMonth();
                    boolean leapMatch = isNonLeapFeb28 && d.getMonth() == Month.FEBRUARY && d.getDayOfMonth() == 29;
                    return exactMatch || leapMatch;
                })
                .map(JournalEntryResponse::fromEntity)
                .toList();

        List<JournalEntryResponse> previousMonths = allNewestFirst.stream()
                .filter(e -> e.getJournalDate().isBefore(monthStart))
                .map(JournalEntryResponse::fromEntity)
                .toList();

        List<JournalEntryResponse> favorites = allNewestFirst.stream()
                .filter(JournalEntry::isFavorite)
                .map(JournalEntryResponse::fromEntity)
                .toList();

        List<JournalEntryResponse> timeline = allNewestFirst.stream()
                .filter(e -> e.getJournalDate().isBefore(thirtyDaysAgo))
                .map(JournalEntryResponse::fromEntity)
                .toList();

        return new MemoriesResponse(onThisDay, previousMonths, favorites, timeline);
    }

    @Transactional
    public JournalEntryResponse createEntry(JournalEntryRequest request) {
        validateBusinessRules(request);
        JournalEntry entry = new JournalEntry(
                request.title().trim(),
                request.notes().trim(),
                request.mood(),
                request.category(),
                request.journalDate(),
                request.status(),
                request.isPinned()
        );
        entry.setFavorite(Boolean.TRUE.equals(request.isFavorite()));
        entry.setPromptCategory(request.promptCategory());
        entry.setPromptQuestion(trimToNull(request.promptQuestion()));
        entry.setEmotionTags(serializeTags(request.tags()));
        entry.setOwnerUserId(resolveCurrentOwnerIdOrNull());
        return JournalEntryResponse.fromEntity(repository.save(entry));
    }

    @Transactional
    public JournalEntryResponse updateEntry(String id, JournalEntryRequest request) {
        validateBusinessRules(request);
        JournalEntry entry = findOwnedEntryOrThrow(id);

        entry.setTitle(request.title().trim());
        entry.setNotes(request.notes().trim());
        entry.setMood(request.mood());
        entry.setCategory(request.category());
        entry.setJournalDate(request.journalDate());
        entry.setStatus(request.status());
        entry.setPinned(request.isPinned());
        if (request.isFavorite() != null) {
            entry.setFavorite(request.isFavorite());
        }
        if (request.promptCategory() != null) {
            entry.setPromptCategory(request.promptCategory());
        }
        if (request.promptQuestion() != null) {
            entry.setPromptQuestion(trimToNull(request.promptQuestion()));
        }
        if (request.tags() != null) {
            entry.setEmotionTags(serializeTags(request.tags()));
        }
        entry.setUpdatedAt(Instant.now());

        return JournalEntryResponse.fromEntity(repository.save(entry));
    }

    @Transactional
    public JournalEntryResponse setFavorite(String id, boolean favorite) {
        JournalEntry entry = findOwnedEntryOrThrow(id);
        if (entry.isFavorite() != favorite) {
            entry.setFavorite(favorite);
            entry.setUpdatedAt(Instant.now());
            entry = repository.save(entry);
        }
        return JournalEntryResponse.fromEntity(entry);
    }

    @Transactional
    public JournalEntryResponse setPinned(String id, boolean pinned) {
        JournalEntry entry = findOwnedEntryOrThrow(id);
        if (entry.isPinned() != pinned) {
            entry.setPinned(pinned);
            entry.setUpdatedAt(Instant.now());
            entry = repository.save(entry);
        }
        return JournalEntryResponse.fromEntity(entry);
    }

    @Transactional
    public JournalEntryResponse updateStatus(String id, EntryStatus status) {
        JournalEntry entry = findOwnedEntryOrThrow(id);
        if (entry.getStatus() != status) {
            entry.setStatus(status);
            entry.setUpdatedAt(Instant.now());
            entry = repository.save(entry);
        }
        return JournalEntryResponse.fromEntity(entry);
    }

    @Transactional
    public void deleteEntry(String id) {
        JournalEntry entry = findOwnedEntryOrThrow(id);
        if (aiJournalAnalysisRepository != null && entry.getOwnerUserId() != null) {
            aiJournalAnalysisRepository.deleteByJournalEntryIdAndUserId(entry.getId(), entry.getOwnerUserId());
        }
        repository.delete(entry);
    }

    @Transactional
    public void deleteAllEntries() {
        String ownerId = resolveCurrentOwnerIdOrNull();
        if (ownerId != null) {
            if (aiJournalAnalysisRepository != null) {
                aiJournalAnalysisRepository.deleteByUserId(ownerId);
            }
            repository.deleteByOwnerUserId(ownerId);
        } else {
            repository.deleteAll(findAllOwnedEntries(Sort.unsorted()));
        }
    }

    private void validateBusinessRules(JournalEntryRequest request) {
        String trimmedTitle = request.title() == null ? "" : request.title().trim();
        String trimmedNotes = request.notes() == null ? "" : request.notes().trim();

        if (trimmedTitle.isEmpty()) {
            throw new ValidationException("Please enter a title for your journal entry.");
        }
        if (request.title().length() > MAX_TITLE_LENGTH) {
            throw new ValidationException("Title must be " + MAX_TITLE_LENGTH + " characters or fewer.");
        }
        if (request.notes().length() > MAX_NOTES_LENGTH) {
            throw new ValidationException("Notes must be " + MAX_NOTES_LENGTH + " characters or fewer.");
        }
        if (request.status() == EntryStatus.PUBLISHED && trimmedNotes.isEmpty()) {
            throw new ValidationException("Please write some reflection notes before publishing, or save this entry as a Draft.");
        }
        if (request.promptQuestion() != null && request.promptQuestion().length() > 500) {
            throw new ValidationException("Prompt question must be 500 characters or fewer.");
        }
    }

    private String trimToNull(String value) {
        if (value == null) {
            return null;
        }
        String trimmed = value.trim();
        return trimmed.isEmpty() ? null : trimmed;
    }

    private String serializeTags(List<String> tags) {
        if (tags == null || tags.isEmpty()) {
            return null;
        }
        String joined = tags.stream()
                .filter(t -> t != null && !t.trim().isEmpty())
                .map(t -> t.trim().replace(",", ""))
                .distinct()
                .collect(Collectors.joining(","));
        if (joined.length() > 500) {
            throw new ValidationException("Combined emotion tags must be 500 characters or fewer.");
        }
        return joined.isEmpty() ? null : joined;
    }

    private Sort resolveSort(String sortBy) {
        if (sortBy == null) {
            return Sort.by(Sort.Order.desc("journalDate"), Sort.Order.desc("createdAt"));
        }
        return switch (sortBy) {
            case "oldestFirst" -> Sort.by(Sort.Order.asc("journalDate"), Sort.Order.asc("createdAt"));
            case "createdNewestFirst" -> Sort.by(Sort.Order.desc("createdAt"));
            case "createdOldestFirst" -> Sort.by(Sort.Order.asc("createdAt"));
            case "recentlyUpdated" -> Sort.by(Sort.Order.desc("updatedAt"));
            default -> Sort.by(Sort.Order.desc("journalDate"), Sort.Order.desc("createdAt"));
        };
    }

    @org.springframework.beans.factory.annotation.Autowired(required = false)
    private com.dailymoodjournal.security.CurrentUserProvider currentUserProvider;

    @org.springframework.beans.factory.annotation.Autowired(required = false)
    private com.dailymoodjournal.ai.repository.AiJournalAnalysisRepository aiJournalAnalysisRepository;

    @org.springframework.beans.factory.annotation.Value("${app.security.allow-legacy-public-entries:false}")
    private boolean allowLegacyPublicEntries = false;

    private String resolveCurrentOwnerIdOrNull() {
        java.util.Optional<String> ownerId = currentUserProvider != null
                ? currentUserProvider.getCurrentUser().map(com.dailymoodjournal.security.AuthenticatedUser::userId)
                : java.util.Optional.empty();
        if (ownerId.isPresent()) {
            return ownerId.get();
        }
        if (allowLegacyPublicEntries) {
            return null;
        }
        throw new UnauthorizedException("Authentication is required to access private journal entries.");
    }

    private JournalEntry findOwnedEntryOrThrow(String id) {
        String ownerId = resolveCurrentOwnerIdOrNull();
        java.util.Optional<JournalEntry> match = ownerId != null
                ? repository.findByIdAndOwnerUserId(id, ownerId)
                : repository.findByIdAndOwnerUserIdIsNull(id);
        return match.orElseThrow(
                () -> new ResourceNotFoundException("The selected journal entry could not be found."));
    }

    private List<JournalEntry> findAllOwnedEntries(Sort sort) {
        String ownerId = resolveCurrentOwnerIdOrNull();
        Specification<JournalEntry> ownerSpec = (root, cq, cb) -> ownerId != null
                ? cb.equal(root.get("ownerUserId"), ownerId)
                : cb.isNull(root.get("ownerUserId"));
        return repository.findAll(ownerSpec, sort);
    }
}
