package com.dailymoodjournal.ai.service;

import com.dailymoodjournal.ai.dto.DifyChatResponse;
import java.util.Map;

/**
 * Abstraction over Dify HTTP API calls (`POST /chat-messages` in blocking mode initially;
 * extensible for future Server-Sent Events streaming).
 */
public interface DifyClient {

    DifyChatResponse sendChatMessage(
            String userId,
            String query,
            String difyConversationId,
            Map<String, Object> inputs
    );
}
