package com.dailymoodjournal.ai.dto;

import com.fasterxml.jackson.annotation.JsonIgnoreProperties;
import com.fasterxml.jackson.annotation.JsonProperty;

@JsonIgnoreProperties(ignoreUnknown = true)
public record DifyChatResponse(
        @JsonProperty("message_id") String messageId,
        @JsonProperty("conversation_id") String conversationId,
        String mode,
        String answer,
        Metadata metadata,
        @JsonProperty("created_at") Long createdAt
) {
    @JsonIgnoreProperties(ignoreUnknown = true)
    public record Metadata(Usage usage) {
    }

    @JsonIgnoreProperties(ignoreUnknown = true)
    public record Usage(
            @JsonProperty("prompt_tokens") Integer promptTokens,
            @JsonProperty("completion_tokens") Integer completionTokens,
            @JsonProperty("total_tokens") Integer totalTokens,
            String model
    ) {
    }
}
