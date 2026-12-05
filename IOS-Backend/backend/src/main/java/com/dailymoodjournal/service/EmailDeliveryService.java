package com.dailymoodjournal.service;

import java.time.Instant;

public interface EmailDeliveryService {

    boolean isConfigured();

    void sendPasswordResetEmail(
            String recipientEmail,
            String displayName,
            String resetToken,
            Instant expiresAt
    );
}
