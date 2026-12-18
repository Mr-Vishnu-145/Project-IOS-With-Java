package com.dailymoodjournal.dto;

import com.dailymoodjournal.model.AccountStatus;
import com.dailymoodjournal.model.AppUser;
import com.dailymoodjournal.model.Role;
import java.time.Instant;

public record UserProfileResponse(
        String id,
        String email,
        String displayName,
        Role role,
        AccountStatus status,
        Instant createdAt,
        Instant lastLoginAt,
        boolean emailVerified,
        String phoneNumber,
        String profileImageUrl
) {
    public UserProfileResponse(
            String id,
            String email,
            String displayName,
            Role role,
            AccountStatus status,
            Instant createdAt,
            Instant lastLoginAt
    ) {
        this(id, email, displayName, role, status, createdAt, lastLoginAt, false, null, null);
    }

    public static UserProfileResponse fromEntity(AppUser user) {
        return new UserProfileResponse(
                user.getId(),
                user.getEmail() != null ? user.getEmail() : "",
                user.getDisplayName(),
                user.getRole(),
                user.getStatus(),
                user.getCreatedAt(),
                user.getLastLoginAt(),
                user.isEmailVerified(),
                user.getPhoneNumber(),
                user.getProfileImageUrl()
        );
    }
}
