package com.dailymoodjournal.ai.repository;

import com.dailymoodjournal.ai.model.AiFeedback;
import java.util.Optional;
import java.util.UUID;
import org.springframework.data.jpa.repository.JpaRepository;

public interface AiFeedbackRepository extends JpaRepository<AiFeedback, UUID> {

    boolean existsByUserIdAndMessageId(String userId, UUID messageId);

    Optional<AiFeedback> findByUserIdAndMessageId(String userId, UUID messageId);

    void deleteByConversationIdAndUserId(UUID conversationId, String userId);

    void deleteByUserId(String userId);
}
