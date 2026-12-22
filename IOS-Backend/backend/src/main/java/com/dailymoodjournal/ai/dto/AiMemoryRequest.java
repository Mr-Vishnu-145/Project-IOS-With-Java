package com.dailymoodjournal.ai.dto;

import com.dailymoodjournal.ai.model.AiMemoryApprovalStatus;
import com.dailymoodjournal.ai.model.AiMemoryType;
import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.NotNull;
import jakarta.validation.constraints.Size;

public record AiMemoryRequest(
        @NotNull(message = "Memory type is required.")
        AiMemoryType memoryType,

        @NotBlank(message = "Memory content cannot be blank.")
        @Size(max = 1000, message = "Memory content must be 1000 characters or fewer.")
        String content,

        @Size(max = 40, message = "Source type must be 40 characters or fewer.")
        String sourceType,

        @Size(max = 64, message = "Source ID must be 64 characters or fewer.")
        String sourceId,

        AiMemoryApprovalStatus approvalStatus
) {
}
