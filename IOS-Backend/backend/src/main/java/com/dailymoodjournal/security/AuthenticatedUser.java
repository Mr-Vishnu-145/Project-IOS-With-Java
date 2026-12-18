package com.dailymoodjournal.security;

import com.dailymoodjournal.model.Role;
import java.time.Instant;

public record AuthenticatedUser(
        String userId,
        String email,
        String displayName,
        Role role,
        String tokenId,
        Instant issuedAt,
        Instant expiresAt
) {
    public AuthenticatedUser(
            String userId,
            String email,
            String displayName,
            Role role,
            String tokenId,
            Instant expiresAt
    ) {
        this(userId, email, displayName, role, tokenId, null, expiresAt);
    }
}
