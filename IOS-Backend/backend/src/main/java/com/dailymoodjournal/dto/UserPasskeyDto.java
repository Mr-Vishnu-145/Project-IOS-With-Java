package com.dailymoodjournal.dto;

import com.dailymoodjournal.model.UserPasskey;
import java.time.Instant;

public record UserPasskeyDto(
        String id,
        String credentialId,
        long signCount,
        String deviceName,
        Instant createdAt,
        Instant lastUsedAt
) {
    public static UserPasskeyDto fromEntity(UserPasskey entity) {
        return new UserPasskeyDto(
                entity.getId(),
                entity.getCredentialId(),
                entity.getSignCount(),
                entity.getDeviceName(),
                entity.getCreatedAt(),
                entity.getLastUsedAt()
        );
    }
}
