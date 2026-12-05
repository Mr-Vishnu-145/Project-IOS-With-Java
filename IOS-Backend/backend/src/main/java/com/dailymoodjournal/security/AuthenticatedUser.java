package com.dailymoodjournal.security;

import com.dailymoodjournal.model.Role;
import java.time.Instant;

public record AuthenticatedUser(
        String userId,
        String email,
        String displayName,
        Role role,
        String tokenId,
        Instant expiresAt
) {
}

