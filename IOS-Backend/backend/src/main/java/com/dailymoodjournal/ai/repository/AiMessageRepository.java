package com.dailymoodjournal.ai.repository;

import com.dailymoodjournal.ai.model.AiMessage;
import java.util.List;
import java.util.Optional;
import java.util.UUID;
import org.springframework.data.domain.Page;
import org.springframework.data.domain.Pageable;
import org.springframework.data.jpa.repository.JpaRepository;

public interface AiMessageRepository extends JpaRepository<AiMessage, UUID> {

    Optional<AiMessage> findByIdAndUserId(UUID id, String userId);

    List<AiMessage> findByConversationIdAndUserIdOrderByCreatedAtAsc(UUID conversationId, String userId);

    Page<AiMessage> findByConversationIdAndUserIdOrderByCreatedAtAsc(
            UUID conversationId,
            String userId,
            Pageable pageable
    );

    void deleteByConversationIdAndUserId(UUID conversationId, String userId);

    void deleteByUserId(String userId);
}
