package com.dailymoodjournal.repository;

import com.dailymoodjournal.model.ContentStatus;
import com.dailymoodjournal.model.ManagedPrompt;
import java.util.List;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.JpaSpecificationExecutor;

public interface ManagedPromptRepository extends JpaRepository<ManagedPrompt, String>, JpaSpecificationExecutor<ManagedPrompt> {

    long countByStatus(ContentStatus status);

    List<ManagedPrompt> findByStatusOrderByDisplayOrderAscCreatedAtDesc(ContentStatus status);

    List<ManagedPrompt> findByStatusAndCategoryIgnoreCaseOrderByDisplayOrderAscCreatedAtDesc(ContentStatus status, String category);
}

