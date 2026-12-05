package com.dailymoodjournal.repository;

import com.dailymoodjournal.model.PromptCategory;
import com.dailymoodjournal.model.ReflectionResponse;
import java.time.LocalDate;
import java.util.List;
import java.util.Optional;
import org.springframework.data.jpa.repository.JpaRepository;

public interface ReflectionResponseRepository extends JpaRepository<ReflectionResponse, String> {

    List<ReflectionResponse> findAllByOrderByReflectionDateDescCreatedAtDesc();

    List<ReflectionResponse> findByPromptCategoryOrderByReflectionDateDescCreatedAtDesc(PromptCategory promptCategory);

    List<ReflectionResponse> findByOwnerUserIdOrderByReflectionDateDescCreatedAtDesc(String ownerUserId);

    List<ReflectionResponse> findByOwnerUserIdAndPromptCategoryOrderByReflectionDateDescCreatedAtDesc(
            String ownerUserId,
            PromptCategory promptCategory
    );

    List<ReflectionResponse> findByOwnerUserIdIsNullOrderByReflectionDateDescCreatedAtDesc();

    List<ReflectionResponse> findByOwnerUserIdIsNullAndPromptCategoryOrderByReflectionDateDescCreatedAtDesc(
            PromptCategory promptCategory
    );

    Optional<ReflectionResponse> findByIdAndOwnerUserId(String id, String ownerUserId);

    Optional<ReflectionResponse> findByIdAndOwnerUserIdIsNull(String id);

    void deleteByOwnerUserId(String ownerUserId);

    long countByReflectionDateBetween(LocalDate startDate, LocalDate endDate);
}
