package com.dailymoodjournal.security;

import com.dailymoodjournal.model.AuthProviderType;
import java.time.Instant;

public interface FirebaseTokenVerifier {

    VerifiedFirebaseIdentity verifyIdToken(String idToken);

    boolean isConfigured();

    record VerifiedFirebaseIdentity(
            String uid,
            String email,
            boolean emailVerified,
            String displayName,
            String phoneNumber,
            String pictureUrl,
            AuthProviderType provider,
            String providerSubject,
            Instant authTime
    ) {
    }
}
