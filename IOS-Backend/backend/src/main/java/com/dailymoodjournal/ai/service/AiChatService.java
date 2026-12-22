package com.dailymoodjournal.ai.service;

import com.dailymoodjournal.ai.config.DifyProperties;
import com.dailymoodjournal.ai.dto.AiChatRequest;
import com.dailymoodjournal.ai.dto.AiChatResponse;
import com.dailymoodjournal.ai.dto.AiConversationDto;
import com.dailymoodjournal.ai.dto.AiConversationUpdateRequest;
import com.dailymoodjournal.ai.dto.AiMessageDto;
import com.dailymoodjournal.ai.dto.DifyChatResponse;
import com.dailymoodjournal.ai.model.AiConversation;
import com.dailymoodjournal.ai.model.AiConversationStatus;
import com.dailymoodjournal.ai.model.AiMemory;
import com.dailymoodjournal.ai.model.AiMessage;
import com.dailymoodjournal.ai.model.AiMessageRole;
import com.dailymoodjournal.ai.model.AiMessageStatus;
import com.dailymoodjournal.ai.model.AiUsageRecord;
import com.dailymoodjournal.ai.model.AiUsageStatus;
import com.dailymoodjournal.ai.repository.AiConversationRepository;
import com.dailymoodjournal.ai.repository.AiFeedbackRepository;
import com.dailymoodjournal.ai.repository.AiMessageRepository;
import com.dailymoodjournal.ai.repository.AiUsageRecordRepository;
import com.dailymoodjournal.dto.PageResponse;
import com.dailymoodjournal.exception.ResourceNotFoundException;
import com.dailymoodjournal.exception.ServiceUnavailableException;
import com.dailymoodjournal.exception.ValidationException;
import com.dailymoodjournal.security.AuthenticatedUser;
import java.time.Instant;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.UUID;
import org.springframework.data.domain.Page;
import org.springframework.data.domain.PageRequest;
import org.springframework.data.domain.Pageable;
import org.springframework.stereotype.Service;
import org.springframework.transaction.PlatformTransactionManager;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.transaction.support.TransactionTemplate;

@Service
public class AiChatService {

    private static final int MAX_RELEVANT_MEMORIES = 5;
    private static final String DIFY_PROVIDER_NAME = "DIFY";

    private final AiConversationRepository conversationRepository;
    private final AiMessageRepository messageRepository;
    private final AiFeedbackRepository feedbackRepository;
    private final AiUsageRecordRepository usageRecordRepository;
    private final AiMemoryService memoryService;
    private final AiRateLimitService rateLimitService;
    private final DifyClient difyClient;
    private final DifyProperties properties;
    private final TransactionTemplate transactionTemplate;

    public AiChatService(
            AiConversationRepository conversationRepository,
            AiMessageRepository messageRepository,
            AiFeedbackRepository feedbackRepository,
            AiUsageRecordRepository usageRecordRepository,
            AiMemoryService memoryService,
            AiRateLimitService rateLimitService,
            DifyClient difyClient,
            DifyProperties properties,
            PlatformTransactionManager transactionManager
    ) {
        this.conversationRepository = conversationRepository;
        this.messageRepository = messageRepository;
        this.feedbackRepository = feedbackRepository;
        this.usageRecordRepository = usageRecordRepository;
        this.memoryService = memoryService;
        this.rateLimitService = rateLimitService;
        this.difyClient = difyClient;
        this.properties = properties;
        this.transactionTemplate = new TransactionTemplate(transactionManager);
    }

    public AiChatResponse chat(AuthenticatedUser currentUser, AiChatRequest request) {
        if (!properties.isEnabled()) {
            throw new ServiceUnavailableException("AI assistant features are currently disabled.");
        }

        String cleanedMessage = validateAndCleanMessage(request.message());
        rateLimitService.checkAndConsumeOrThrow(currentUser.userId(), "chat");

        // TX 1: Resolve/create owned conversation, fetch approved context, and save user message BEFORE external HTTP call
        PreparedChatTurn prepared = transactionTemplate.execute(status -> {
            AiConversation conversation;
            if (request.conversationId() != null) {
                conversation = conversationRepository
                        .findByIdAndUserId(request.conversationId(), currentUser.userId())
                        .orElseThrow(() -> new ResourceNotFoundException("Conversation could not be found."));
            } else {
                conversation = conversationRepository.save(
                        new AiConversation(currentUser.userId(), deriveTitle(cleanedMessage)));
            }

            List<AiMemory> relevantMemories = memoryService.findRelevantApprovedMemories(
                    currentUser.userId(), cleanedMessage, MAX_RELEVANT_MEMORIES);

            messageRepository.save(new AiMessage(
                    conversation.getId(),
                    currentUser.userId(),
                    AiMessageRole.USER,
                    cleanedMessage,
                    AiMessageStatus.SUCCESS
            ));

            return new PreparedChatTurn(
                    conversation.getId(),
                    conversation.getDifyConversationId(),
                    formatAuthorizedMemories(relevantMemories)
            );
        });

        if (prepared == null) {
            throw new IllegalStateException("Failed to prepare AI chat transaction.");
        }

        // External call intentionally outside DB transactions so Hikari connections are never held during AI latency
        Map<String, Object> inputs = new LinkedHashMap<>();
        inputs.put("approved_memories", prepared.memoriesContext());
        inputs.put("task_mode", "personal_growth_chat");

        DifyChatResponse difyResponse;
        try {
            difyResponse = difyClient.sendChatMessage(
                    currentUser.userId(),
                    cleanedMessage,
                    prepared.difyConversationId(),
                    inputs
            );
        } catch (RuntimeException providerFailure) {
            recordFailedTurn(currentUser.userId(), prepared.conversationId());
            throw providerFailure;
        }

        // TX 2: Persist assistant message, private difyConversationId, and usage telemetry
        return transactionTemplate.execute(status -> {
            Instant now = Instant.now();
            AiConversation conversation = conversationRepository
                    .findByIdAndUserId(prepared.conversationId(), currentUser.userId())
                    .orElseThrow(() -> new ResourceNotFoundException("Conversation could not be found."));

            if (difyResponse.conversationId() != null && !difyResponse.conversationId().isBlank()) {
                conversation.setDifyConversationId(difyResponse.conversationId().trim());
            }
            conversation.setUpdatedAt(now);
            conversationRepository.save(conversation);

            AiMessage assistantMsg = messageRepository.save(new AiMessage(
                    conversation.getId(),
                    currentUser.userId(),
                    AiMessageRole.ASSISTANT,
                    difyResponse.answer().trim(),
                    AiMessageStatus.SUCCESS
            ));

            DifyChatResponse.Usage usage = difyResponse.metadata() != null ? difyResponse.metadata().usage() : null;
            usageRecordRepository.save(new AiUsageRecord(
                    currentUser.userId(),
                    conversation.getId(),
                    DIFY_PROVIDER_NAME,
                    usage != null ? trimToNull(usage.model()) : null,
                    usage != null ? usage.promptTokens() : null,
                    usage != null ? usage.completionTokens() : null,
                    AiUsageStatus.SUCCESS
            ));

            return new AiChatResponse(
                    conversation.getId(),
                    assistantMsg.getId(),
                    assistantMsg.getContent(),
                    assistantMsg.getStatus(),
                    assistantMsg.getCreatedAt()
            );
        });
    }

    @Transactional(readOnly = true)
    public PageResponse<AiConversationDto> listConversations(
            AuthenticatedUser currentUser,
            AiConversationStatus status,
            int page,
            int size
    ) {
        Pageable pageable = PageRequest.of(Math.max(0, page), Math.max(1, Math.min(50, size)));
        Page<AiConversation> result = status != null
                ? conversationRepository.findByUserIdAndStatusOrderByUpdatedAtDesc(currentUser.userId(), status, pageable)
                : conversationRepository.findByUserIdOrderByUpdatedAtDesc(currentUser.userId(), pageable);
        return PageResponse.from(result.map(AiConversationDto::fromEntity));
    }

    @Transactional(readOnly = true)
    public AiConversationDto getConversation(AuthenticatedUser currentUser, UUID conversationId) {
        AiConversation conversation = conversationRepository.findByIdAndUserId(conversationId, currentUser.userId())
                .orElseThrow(() -> new ResourceNotFoundException("Conversation could not be found."));
        return AiConversationDto.fromEntity(conversation);
    }

    @Transactional(readOnly = true)
    public PageResponse<AiMessageDto> listMessages(
            AuthenticatedUser currentUser,
            UUID conversationId,
            int page,
            int size
    ) {
        conversationRepository.findByIdAndUserId(conversationId, currentUser.userId())
                .orElseThrow(() -> new ResourceNotFoundException("Conversation could not be found."));
        Pageable pageable = PageRequest.of(Math.max(0, page), Math.max(1, Math.min(100, size)));
        Page<AiMessage> messages = messageRepository.findByConversationIdAndUserIdOrderByCreatedAtAsc(
                conversationId, currentUser.userId(), pageable);
        return PageResponse.from(messages.map(AiMessageDto::fromEntity));
    }

    @Transactional
    public AiConversationDto updateConversation(
            AuthenticatedUser currentUser,
            UUID conversationId,
            AiConversationUpdateRequest request
    ) {
        AiConversation conversation = conversationRepository.findByIdAndUserId(conversationId, currentUser.userId())
                .orElseThrow(() -> new ResourceNotFoundException("Conversation could not be found."));

        if (request.title() != null) {
            String trimmedTitle = request.title().trim();
            if (trimmedTitle.isEmpty()) {
                throw new ValidationException("Conversation title cannot be blank.");
            }
            if (trimmedTitle.length() > 200) {
                throw new ValidationException("Conversation title must be 200 characters or fewer.");
            }
            conversation.setTitle(trimmedTitle);
        }
        if (request.status() != null) {
            conversation.setStatus(request.status());
        }
        conversation.setUpdatedAt(Instant.now());
        return AiConversationDto.fromEntity(conversationRepository.save(conversation));
    }

    @Transactional
    public void deleteConversation(AuthenticatedUser currentUser, UUID conversationId) {
        AiConversation conversation = conversationRepository.findByIdAndUserId(conversationId, currentUser.userId())
                .orElseThrow(() -> new ResourceNotFoundException("Conversation could not be found."));

        feedbackRepository.deleteByConversationIdAndUserId(conversationId, currentUser.userId());
        usageRecordRepository.clearConversationReference(conversationId, currentUser.userId());
        messageRepository.deleteByConversationIdAndUserId(conversationId, currentUser.userId());
        conversationRepository.delete(conversation);
    }

    private void recordFailedTurn(String userId, UUID conversationId) {
        transactionTemplate.executeWithoutResult(status -> {
            conversationRepository.findByIdAndUserId(conversationId, userId).ifPresent(conv -> {
                conv.setUpdatedAt(Instant.now());
                conversationRepository.save(conv);
            });
            messageRepository.save(new AiMessage(
                    conversationId,
                    userId,
                    AiMessageRole.ASSISTANT,
                    "Unable to generate a response due to a temporary AI provider issue.",
                    AiMessageStatus.FAILED
            ));
            usageRecordRepository.save(new AiUsageRecord(
                    userId,
                    conversationId,
                    DIFY_PROVIDER_NAME,
                    null,
                    null,
                    null,
                    AiUsageStatus.FAILED
            ));
        });
    }

    private String validateAndCleanMessage(String rawMessage) {
        if (rawMessage == null || rawMessage.trim().isEmpty()) {
            throw new ValidationException("Message content cannot be blank.");
        }
        String cleaned = rawMessage.trim();
        int maxLen = Math.max(100, properties.getMaxMessageLength());
        if (cleaned.length() > maxLen) {
            throw new ValidationException("Message must be " + maxLen + " characters or fewer.");
        }
        return cleaned;
    }

    private String deriveTitle(String message) {
        String singleLine = message.replaceAll("\\s+", " ").trim();
        if (singleLine.length() <= 60) {
            return singleLine;
        }
        return singleLine.substring(0, 57) + "...";
    }

    private String formatAuthorizedMemories(List<AiMemory> memories) {
        if (memories.isEmpty()) {
            return "None saved.";
        }
        StringBuilder sb = new StringBuilder();
        for (AiMemory memory : memories) {
            sb.append("- [")
                    .append(memory.getMemoryType().name())
                    .append("] ")
                    .append(memory.getContent())
                    .append("\n");
        }
        return sb.toString().trim();
    }

    private String trimToNull(String value) {
        if (value == null) {
            return null;
        }
        String trimmed = value.trim();
        return trimmed.isEmpty() ? null : trimmed;
    }

    private record PreparedChatTurn(
            UUID conversationId,
            String difyConversationId,
            String memoriesContext
    ) {
    }
}
