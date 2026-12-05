package com.dailymoodjournal.dto;

import com.dailymoodjournal.model.AccountStatus;
import jakarta.validation.constraints.NotNull;
import jakarta.validation.constraints.Size;

public record AdminUserStatusRequest(
        @NotNull(message = "Account status is required.")
        AccountStatus status,

        @Size(max = 255, message = "Reason must be 255 characters or fewer.")
        String reason
) {
}

