package com.dailymoodjournal.ai.repository;

import com.dailymoodjournal.ai.model.AiConversation;
import com.dailymoodjournal.ai.model.AiConversationStatus;
import java.util.Optional;
import java.util.UUID;
import org.springframework.data.domain.Page;
import org.springframework.data.domain.Pageable;
import org.springframework.data.jpa.repository.JpaRepository;

public interface AiConversationRepository extends JpaRepository<AiConversation, UUID> {

    Optional<AiConversation> findByIdAndUserId(UUID id, String userId);

    Page<AiConversation> findByUserIdOrderByUpdatedAtDesc(String userId, Pageable pageable);

    Page<AiConversation> findByUserIdAndStatusOrderByUpdatedAtDesc(
            String userId,
            AiConversationStatus status,
            Pageable pageable
    );

    void deleteByUserId(String userId);
}
