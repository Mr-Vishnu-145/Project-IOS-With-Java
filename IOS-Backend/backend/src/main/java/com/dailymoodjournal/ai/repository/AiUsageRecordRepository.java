package com.dailymoodjournal.ai.repository;

import com.dailymoodjournal.ai.model.AiUsageRecord;
import java.util.UUID;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Modifying;
import org.springframework.data.jpa.repository.Query;
import org.springframework.data.repository.query.Param;

public interface AiUsageRecordRepository extends JpaRepository<AiUsageRecord, UUID> {

    @Modifying
    @Query("UPDATE AiUsageRecord u SET u.conversationId = NULL WHERE u.conversationId = :conversationId AND u.userId = :userId")
    void clearConversationReference(@Param("conversationId") UUID conversationId, @Param("userId") String userId);

    void deleteByUserId(String userId);
}
