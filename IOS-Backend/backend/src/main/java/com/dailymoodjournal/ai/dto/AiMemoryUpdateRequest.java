package com.dailymoodjournal.ai.dto;

import com.dailymoodjournal.ai.model.AiMemoryApprovalStatus;
import com.dailymoodjournal.ai.model.AiMemoryType;
import jakarta.validation.constraints.Size;

public record AiMemoryUpdateRequest(
        AiMemoryType memoryType,

        @Size(max = 1000, message = "Memory content must be 1000 characters or fewer.")
        String content,

        AiMemoryApprovalStatus approvalStatus,

        Boolean active
) {
}
