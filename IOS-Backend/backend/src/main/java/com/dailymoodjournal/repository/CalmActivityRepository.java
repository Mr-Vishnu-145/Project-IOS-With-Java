package com.dailymoodjournal.repository;

import com.dailymoodjournal.model.CalmActivity;
import com.dailymoodjournal.model.CalmActivityType;
import com.dailymoodjournal.model.ContentStatus;
import java.util.List;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.JpaSpecificationExecutor;

public interface CalmActivityRepository extends JpaRepository<CalmActivity, String>, JpaSpecificationExecutor<CalmActivity> {

    long countByStatus(ContentStatus status);

    List<CalmActivity> findByStatusOrderByDisplayOrderAscCreatedAtDesc(ContentStatus status);

    List<CalmActivity> findByStatusAndActivityTypeOrderByDisplayOrderAscCreatedAtDesc(
            ContentStatus status,
            CalmActivityType activityType
    );
}

