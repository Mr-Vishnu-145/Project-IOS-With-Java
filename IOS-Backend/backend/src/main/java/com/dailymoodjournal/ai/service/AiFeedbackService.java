package com.dailymoodjournal.ai.service;

import com.dailymoodjournal.ai.dto.AiFeedbackRequest;
import com.dailymoodjournal.ai.dto.AiFeedbackResponse;
import com.dailymoodjournal.ai.model.AiFeedback;
import com.dailymoodjournal.ai.model.AiMessage;
import com.dailymoodjournal.ai.model.AiMessageRole;
import com.dailymoodjournal.ai.repository.AiFeedbackRepository;
import com.dailymoodjournal.ai.repository.AiMessageRepository;
import com.dailymoodjournal.exception.ConflictException;
import com.dailymoodjournal.exception.ResourceNotFoundException;
import com.dailymoodjournal.exception.ValidationException;
import com.dailymoodjournal.security.AuthenticatedUser;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

@Service
public class AiFeedbackService {

    private final AiFeedbackRepository feedbackRepository;
    private final AiMessageRepository messageRepository;

    public AiFeedbackService(
            AiFeedbackRepository feedbackRepository,
            AiMessageRepository messageRepository
    ) {
        this.feedbackRepository = feedbackRepository;
        this.messageRepository = messageRepository;
    }

    @Transactional
    public AiFeedbackResponse submitFeedback(AuthenticatedUser currentUser, AiFeedbackRequest request) {
        AiMessage message = messageRepository.findByIdAndUserId(request.messageId(), currentUser.userId())
                .orElseThrow(() -> new ResourceNotFoundException("AI message could not be found."));

        if (message.getRole() != AiMessageRole.ASSISTANT) {
            throw new ValidationException("Feedback can only be submitted for assistant responses.");
        }
        if (request.conversationId() != null && !request.conversationId().equals(message.getConversationId())) {
            throw new ValidationException("Message does not belong to the specified conversation.");
        }
        if (feedbackRepository.existsByUserIdAndMessageId(currentUser.userId(), message.getId())) {
            throw new ConflictException("Feedback has already been submitted for this response.");
        }

        String cleanedComment = trimToNull(request.comment());
        AiFeedback saved = feedbackRepository.save(new AiFeedback(
                currentUser.userId(),
                message.getConversationId(),
                message.getId(),
                request.rating(),
                cleanedComment
        ));
        return AiFeedbackResponse.fromEntity(saved);
    }

    private String trimToNull(String value) {
        if (value == null) {
            return null;
        }
        String trimmed = value.trim();
        return trimmed.isEmpty() ? null : trimmed;
    }
}
