package com.dailymoodjournal.repository;

import com.dailymoodjournal.model.PromptCategory;
import com.dailymoodjournal.model.ReflectionResponse;
import java.util.List;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.stereotype.Repository;

@Repository
public interface ReflectionResponseRepository extends JpaRepository<ReflectionResponse, String> {
    List<ReflectionResponse> findAllByOrderByReflectionDateDescCreatedAtDesc();

    List<ReflectionResponse> findByPromptCategoryOrderByReflectionDateDescCreatedAtDesc(PromptCategory promptCategory);
}
