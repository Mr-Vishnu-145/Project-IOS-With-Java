package com.dailymoodjournal.ai.controller;

import com.dailymoodjournal.ai.dto.AiChatRequest;
import com.dailymoodjournal.ai.dto.AiChatResponse;
import com.dailymoodjournal.ai.dto.AiConversationDto;
import com.dailymoodjournal.ai.dto.AiConversationUpdateRequest;
import com.dailymoodjournal.ai.dto.AiMessageDto;
import com.dailymoodjournal.ai.model.AiConversationStatus;
import com.dailymoodjournal.ai.service.AiChatService;
import com.dailymoodjournal.dto.PageResponse;
import com.dailymoodjournal.security.CurrentUserProvider;
import jakarta.validation.Valid;
import java.util.UUID;
import org.springframework.http.HttpStatus;
import org.springframework.web.bind.annotation.DeleteMapping;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PatchMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.ResponseStatus;
import org.springframework.web.bind.annotation.RestController;

@RestController
@RequestMapping("/api/ai")
public class AiChatController {

    private final AiChatService chatService;
    private final CurrentUserProvider currentUserProvider;

    public AiChatController(
            AiChatService chatService,
            CurrentUserProvider currentUserProvider
    ) {
        this.chatService = chatService;
        this.currentUserProvider = currentUserProvider;
    }

    @PostMapping("/chat")
    public AiChatResponse chat(@Valid @RequestBody AiChatRequest request) {
        return chatService.chat(currentUserProvider.requireCurrentUser(), request);
    }

    @GetMapping("/conversations")
    public PageResponse<AiConversationDto> listConversations(
            @RequestParam(required = false) AiConversationStatus status,
            @RequestParam(defaultValue = "0") int page,
            @RequestParam(defaultValue = "20") int size
    ) {
        return chatService.listConversations(currentUserProvider.requireCurrentUser(), status, page, size);
    }

    @GetMapping("/conversations/{id}")
    public AiConversationDto getConversation(@PathVariable UUID id) {
        return chatService.getConversation(currentUserProvider.requireCurrentUser(), id);
    }

    @GetMapping("/conversations/{id}/messages")
    public PageResponse<AiMessageDto> listMessages(
            @PathVariable UUID id,
            @RequestParam(defaultValue = "0") int page,
            @RequestParam(defaultValue = "50") int size
    ) {
        return chatService.listMessages(currentUserProvider.requireCurrentUser(), id, page, size);
    }

    @PatchMapping("/conversations/{id}")
    public AiConversationDto updateConversation(
            @PathVariable UUID id,
            @Valid @RequestBody AiConversationUpdateRequest request
    ) {
        return chatService.updateConversation(currentUserProvider.requireCurrentUser(), id, request);
    }

    @DeleteMapping("/conversations/{id}")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    public void deleteConversation(@PathVariable UUID id) {
        chatService.deleteConversation(currentUserProvider.requireCurrentUser(), id);
    }
}
