package com.dailymoodjournal.dto;

import com.dailymoodjournal.model.AccountStatus;
import com.dailymoodjournal.model.AppUser;
import com.dailymoodjournal.model.Role;
import java.time.Instant;

public record AdminUserDto(
        String id,
        String email,
        String displayName,
        Role role,
        AccountStatus status,
        String statusReason,
        Instant createdAt,
        Instant updatedAt,
        Instant lastLoginAt
) {
    public static AdminUserDto fromEntity(AppUser user) {
        return new AdminUserDto(
                user.getId(),
                user.getEmail(),
                user.getDisplayName(),
                user.getRole(),
                user.getStatus(),
                user.getStatusReason(),
                user.getCreatedAt(),
                user.getUpdatedAt(),
                user.getLastLoginAt()
        );
    }
}

