package com.dailymoodjournal.service;

import com.dailymoodjournal.dto.AdminAnalyticsResponse;
import com.dailymoodjournal.dto.AdminDashboardResponse;
import com.dailymoodjournal.dto.DateCountDto;
import com.dailymoodjournal.dto.NamedCountDto;
import com.dailymoodjournal.exception.ValidationException;
import com.dailymoodjournal.model.AccountStatus;
import com.dailymoodjournal.model.AppUser;
import com.dailymoodjournal.model.ContentStatus;
import com.dailymoodjournal.model.EntryStatus;
import com.dailymoodjournal.model.JournalCategory;
import com.dailymoodjournal.model.Mood;
import com.dailymoodjournal.repository.AppUserRepository;
import com.dailymoodjournal.repository.AuditLogRepository;
import com.dailymoodjournal.repository.CalmActivityRepository;
import com.dailymoodjournal.repository.JournalEntryRepository;
import com.dailymoodjournal.repository.ManagedPromptRepository;
import com.dailymoodjournal.repository.ReflectionResponseRepository;
import java.time.LocalDate;
import java.time.ZoneOffset;
import java.time.temporal.ChronoUnit;
import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.security.access.prepost.PreAuthorize;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

@Service
@PreAuthorize("hasRole('ADMIN')")
public class AdminAnalyticsService {

    private static final int MAX_RANGE_DAYS = 365;

    private final AppUserRepository userRepository;
    private final JournalEntryRepository journalRepository;
    private final ReflectionResponseRepository reflectionRepository;
    private final ManagedPromptRepository promptRepository;
    private final CalmActivityRepository calmRepository;
    private final AuditLogRepository auditLogRepository;
    private final int privacyThreshold;

    public AdminAnalyticsService(
            AppUserRepository userRepository,
            JournalEntryRepository journalRepository,
            ReflectionResponseRepository reflectionRepository,
            ManagedPromptRepository promptRepository,
            CalmActivityRepository calmRepository,
            AuditLogRepository auditLogRepository,
            @Value("${app.privacy.min-analytics-group-size:3}") int privacyThreshold
    ) {
        this.userRepository = userRepository;
        this.journalRepository = journalRepository;
        this.reflectionRepository = reflectionRepository;
        this.promptRepository = promptRepository;
        this.calmRepository = calmRepository;
        this.auditLogRepository = auditLogRepository;
        this.privacyThreshold = Math.max(2, privacyThreshold);
    }

    @Transactional(readOnly = true)
    public AdminDashboardResponse getDashboard(LocalDate startDate, LocalDate endDate) {
        DateRange range = resolveRange(startDate, endDate);

        long totalUsers = userRepository.count();
        long activeUsers = userRepository.countByStatus(AccountStatus.ACTIVE);
        long suspendedUsers = userRepository.countByStatus(AccountStatus.SUSPENDED);
        long totalJournalEntries = journalRepository.count();
        long entriesInRange = journalRepository.countByJournalDateBetween(range.start(), range.end());
        long activeContributors = journalRepository.countDistinctContributorsInRange(range.start(), range.end());
        long publishedPrompts = promptRepository.countByStatus(ContentStatus.PUBLISHED);
        long publishedCalmActivities = calmRepository.countByStatus(ContentStatus.PUBLISHED);
        long totalAuditLogs = auditLogRepository.count();

        boolean suppressSmallGroups = shouldSuppressBreakdown(entriesInRange, activeContributors);

        List<DateCountDto> registrations = buildRegistrationsSeries(range.start(), range.end());
        List<DateCountDto> entriesSeries = buildEntriesSeries(range.start(), range.end());
        List<NamedCountDto> moodDistribution = suppressSmallGroups
                ? List.of()
                : mapNamedCounts(journalRepository.countByMoodInRange(range.start(), range.end()), entriesInRange);

        return new AdminDashboardResponse(
                range.start(),
                range.end(),
                totalUsers,
                activeUsers,
                suspendedUsers,
                totalJournalEntries,
                entriesInRange,
                activeContributors,
                publishedPrompts,
                publishedCalmActivities,
                totalAuditLogs,
                suppressSmallGroups,
                privacyThreshold,
                registrations,
                entriesSeries,
                moodDistribution
        );
    }

    @Transactional(readOnly = true)
    public AdminAnalyticsResponse getAnalytics(LocalDate startDate, LocalDate endDate) {
        DateRange range = resolveRange(startDate, endDate);

        long totalEntriesInRange = journalRepository.countByJournalDateBetween(range.start(), range.end());
        long activeContributors = journalRepository.countDistinctContributorsInRange(range.start(), range.end());
        long totalPromptResponses = reflectionRepository.countByReflectionDateBetween(range.start(), range.end());

        boolean suppressSmallGroups = shouldSuppressBreakdown(totalEntriesInRange, activeContributors);

        List<DateCountDto> registrationsByDay = buildRegistrationsSeries(range.start(), range.end());
        List<DateCountDto> entriesByDay = buildEntriesSeries(range.start(), range.end());

        List<NamedCountDto> moodDistribution = suppressSmallGroups
                ? List.of()
                : mapNamedCounts(journalRepository.countByMoodInRange(range.start(), range.end()), totalEntriesInRange);
        List<NamedCountDto> categoryDistribution = suppressSmallGroups
                ? List.of()
                : mapNamedCounts(journalRepository.countByCategoryInRange(range.start(), range.end()), totalEntriesInRange);
        List<NamedCountDto> statusBreakdown = suppressSmallGroups
                ? List.of()
                : mapNamedCounts(journalRepository.countByStatusInRange(range.start(), range.end()), totalEntriesInRange);

        return new AdminAnalyticsResponse(
                range.start(),
                range.end(),
                privacyThreshold,
                suppressSmallGroups,
                totalEntriesInRange,
                activeContributors,
                totalPromptResponses,
                registrationsByDay,
                entriesByDay,
                moodDistribution,
                categoryDistribution,
                statusBreakdown
        );
    }

    private boolean shouldSuppressBreakdown(long entriesInRange, long activeContributors) {
        if (entriesInRange == 0) {
            return false;
        }
        return activeContributors < privacyThreshold || entriesInRange < privacyThreshold;
    }

    private DateRange resolveRange(LocalDate startDate, LocalDate endDate) {
        LocalDate end = endDate != null ? endDate : LocalDate.now();
        LocalDate start = startDate != null ? startDate : end.minusDays(29);
        if (start.isAfter(end)) {
            throw new ValidationException("Start date cannot be after end date.");
        }
        if (ChronoUnit.DAYS.between(start, end) > MAX_RANGE_DAYS) {
            throw new ValidationException("Date range cannot exceed " + MAX_RANGE_DAYS + " days.");
        }
        return new DateRange(start, end);
    }

    private List<DateCountDto> buildRegistrationsSeries(LocalDate start, LocalDate end) {
        Map<LocalDate, Long> counts = initDateBuckets(start, end);
        for (AppUser user : userRepository.findAll()) {
            if (user.getCreatedAt() == null) {
                continue;
            }
            LocalDate regDate = user.getCreatedAt().atZone(ZoneOffset.UTC).toLocalDate();
            if (!regDate.isBefore(start) && !regDate.isAfter(end)) {
                counts.merge(regDate, 1L, Long::sum);
            }
        }
        return toSeriesList(counts);
    }

    private List<DateCountDto> buildEntriesSeries(LocalDate start, LocalDate end) {
        Map<LocalDate, Long> counts = initDateBuckets(start, end);
        for (Object[] row : journalRepository.countEntriesByDay(start, end)) {
            LocalDate date = (LocalDate) row[0];
            long count = ((Number) row[1]).longValue();
            if (counts.containsKey(date)) {
                counts.put(date, count);
            }
        }
        return toSeriesList(counts);
    }

    private Map<LocalDate, Long> initDateBuckets(LocalDate start, LocalDate end) {
        Map<LocalDate, Long> buckets = new LinkedHashMap<>();
        LocalDate cursor = start;
        while (!cursor.isAfter(end)) {
            buckets.put(cursor, 0L);
            cursor = cursor.plusDays(1);
        }
        return buckets;
    }

    private List<DateCountDto> toSeriesList(Map<LocalDate, Long> map) {
        List<DateCountDto> list = new ArrayList<>(map.size());
        for (Map.Entry<LocalDate, Long> entry : map.entrySet()) {
            list.add(new DateCountDto(entry.getKey(), entry.getValue()));
        }
        return list;
    }

    private List<NamedCountDto> mapNamedCounts(List<Object[]> rows, long total) {
        if (rows == null || rows.isEmpty() || total <= 0) {
            return List.of();
        }
        List<NamedCountDto> list = new ArrayList<>(rows.size());
        for (Object[] row : rows) {
            Object key = row[0];
            long count = ((Number) row[1]).longValue();
            String label = formatLabel(key);
            double pct = Math.round((count * 1000.0) / total) / 10.0;
            list.add(new NamedCountDto(label, count, pct));
        }
        return list;
    }

    private String formatLabel(Object key) {
        if (key instanceof Mood mood) {
            return mood.getDisplayName();
        }
        if (key instanceof JournalCategory category) {
            return category.getDisplayName();
        }
        if (key instanceof EntryStatus status) {
            return status.getDisplayName();
        }
        return String.valueOf(key);
    }

    private record DateRange(LocalDate start, LocalDate end) {
    }
}

