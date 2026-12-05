package com.dailymoodjournal.dto;

import java.time.Instant;

public record AuthResponse(
        String accessToken,
        String tokenType,
        Instant expiresAt,
        UserProfileResponse user,
        String refreshToken,
        Instant refreshExpiresAt
) {
    public AuthResponse(
            String accessToken,
            String tokenType,
            Instant expiresAt,
            UserProfileResponse user
    ) {
        this(accessToken, tokenType, expiresAt, user, null, null);
    }
}
