package com.dailymoodjournal.dto;

import com.dailymoodjournal.model.AuthProviderType;
import com.dailymoodjournal.model.UserAuthProvider;
import java.time.Instant;

public record UserAuthProviderDto(
        String id,
        AuthProviderType provider,
        String providerEmail,
        Instant createdAt
) {
    public static UserAuthProviderDto fromEntity(UserAuthProvider entity) {
        return new UserAuthProviderDto(
                entity.getId(),
                entity.getProvider(),
                entity.getProviderEmail(),
                entity.getCreatedAt()
        );
    }
}
