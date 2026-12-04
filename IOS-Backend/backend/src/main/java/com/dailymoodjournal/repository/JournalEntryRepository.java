package com.dailymoodjournal.repository;

import com.dailymoodjournal.model.JournalEntry;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.JpaSpecificationExecutor;
import org.springframework.stereotype.Repository;

@Repository
public interface JournalEntryRepository extends JpaRepository<JournalEntry, String>, JpaSpecificationExecutor<JournalEntry> {
}
