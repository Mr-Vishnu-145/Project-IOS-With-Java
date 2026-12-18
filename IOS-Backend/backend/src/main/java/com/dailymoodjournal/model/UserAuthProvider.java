package com.dailymoodjournal.model;

import jakarta.persistence.Column;
import jakarta.persistence.Entity;
import jakarta.persistence.EnumType;
import jakarta.persistence.Enumerated;
import jakarta.persistence.Id;
import jakarta.persistence.Index;
import jakarta.persistence.Table;
import jakarta.persistence.UniqueConstraint;
import java.time.Instant;
import java.util.UUID;

@Entity
@Table(
        name = "user_auth_providers",
        uniqueConstraints = {
                @UniqueConstraint(name = "uk_user_auth_provider_identity", columnNames = {"provider", "provider_subject"}),
                @UniqueConstraint(name = "uk_user_auth_user_provider", columnNames = {"user_id", "provider"})
        },
        indexes = {
                @Index(name = "idx_user_auth_providers_user_id", columnList = "user_id")
        }
)
public class UserAuthProvider {

    @Id
    @Column(name = "id", length = 36, nullable = false, updatable = false)
    private String id;

    @Column(name = "user_id", length = 36, nullable = false, updatable = false)
    private String userId;

    @Enumerated(EnumType.STRING)
    @Column(name = "provider", length = 24, nullable = false)
    private AuthProviderType provider;

    @Column(name = "provider_subject", length = 191, nullable = false)
    private String providerSubject;

    @Column(name = "provider_email", length = 160)
    private String providerEmail;

    @Column(name = "created_at", nullable = false, updatable = false)
    private Instant createdAt;

    public UserAuthProvider() {
    }

    public UserAuthProvider(
            String userId,
            AuthProviderType provider,
            String providerSubject,
            String providerEmail
    ) {
        this.id = UUID.randomUUID().toString();
        this.userId = userId;
        this.provider = provider;
        this.providerSubject = providerSubject;
        this.providerEmail = (providerEmail != null && !providerEmail.isBlank())
                ? providerEmail.trim().toLowerCase()
                : null;
        this.createdAt = Instant.now();
    }

    public String getId() {
        return id;
    }

    public String getUserId() {
        return userId;
    }

    public AuthProviderType getProvider() {
        return provider;
    }

    public String getProviderSubject() {
        return providerSubject;
    }

    public String getProviderEmail() {
        return providerEmail;
    }

    public void setProviderEmail(String providerEmail) {
        this.providerEmail = (providerEmail != null && !providerEmail.isBlank())
                ? providerEmail.trim().toLowerCase()
                : null;
    }

    public Instant getCreatedAt() {
        return createdAt;
    }
}
