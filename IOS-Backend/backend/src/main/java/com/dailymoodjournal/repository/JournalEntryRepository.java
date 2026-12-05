package com.dailymoodjournal.repository;

import com.dailymoodjournal.model.JournalEntry;
import java.time.LocalDate;
import java.util.List;
import java.util.Optional;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.JpaSpecificationExecutor;
import org.springframework.data.jpa.repository.Query;
import org.springframework.data.repository.query.Param;

public interface JournalEntryRepository extends JpaRepository<JournalEntry, String>, JpaSpecificationExecutor<JournalEntry> {

    Optional<JournalEntry> findByIdAndOwnerUserId(String id, String ownerUserId);

    Optional<JournalEntry> findByIdAndOwnerUserIdIsNull(String id);

    void deleteByOwnerUserId(String ownerUserId);

    long countByJournalDateBetween(LocalDate startDate, LocalDate endDate);

    @Query("""
            select count(distinct coalesce(j.ownerUserId, 'legacy-anonymous'))
            from JournalEntry j
            where j.journalDate between :startDate and :endDate
            """)
    long countDistinctContributorsInRange(@Param("startDate") LocalDate startDate, @Param("endDate") LocalDate endDate);

    @Query("""
            select j.journalDate, count(j)
            from JournalEntry j
            where j.journalDate between :startDate and :endDate
            group by j.journalDate
            order by j.journalDate asc
            """)
    List<Object[]> countEntriesByDay(@Param("startDate") LocalDate startDate, @Param("endDate") LocalDate endDate);

    @Query("""
            select j.mood, count(j)
            from JournalEntry j
            where j.journalDate between :startDate and :endDate
            group by j.mood
            order by count(j) desc
            """)
    List<Object[]> countByMoodInRange(@Param("startDate") LocalDate startDate, @Param("endDate") LocalDate endDate);

    @Query("""
            select j.category, count(j)
            from JournalEntry j
            where j.journalDate between :startDate and :endDate
            group by j.category
            order by count(j) desc
            """)
    List<Object[]> countByCategoryInRange(@Param("startDate") LocalDate startDate, @Param("endDate") LocalDate endDate);

    @Query("""
            select j.status, count(j)
            from JournalEntry j
            where j.journalDate between :startDate and :endDate
            group by j.status
            order by count(j) desc
            """)
    List<Object[]> countByStatusInRange(@Param("startDate") LocalDate startDate, @Param("endDate") LocalDate endDate);
}
