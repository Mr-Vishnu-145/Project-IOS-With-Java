package com.dailymoodjournal.ai.dto;

import com.fasterxml.jackson.annotation.JsonInclude;
import com.fasterxml.jackson.annotation.JsonProperty;
import java.util.Map;

@JsonInclude(JsonInclude.Include.NON_NULL)
public record DifyChatRequest(
        Map<String, Object> inputs,
        String query,
        @JsonProperty("response_mode") String responseMode,
        @JsonProperty("conversation_id") String conversationId,
        String user
) {
}
