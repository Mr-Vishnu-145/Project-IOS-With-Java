package com.dailymoodjournal.security;

import com.dailymoodjournal.exception.ServiceUnavailableException;
import com.dailymoodjournal.exception.UnauthorizedException;
import com.dailymoodjournal.model.AuthProviderType;
import com.google.firebase.auth.AuthErrorCode;
import com.google.firebase.auth.FirebaseAuth;
import com.google.firebase.auth.FirebaseAuthException;
import com.google.firebase.auth.FirebaseToken;
import java.time.Instant;
import java.util.List;
import java.util.Map;
import java.util.Optional;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.stereotype.Service;

@Service
public class FirebaseAdminTokenVerifier implements FirebaseTokenVerifier {

    private final Optional<FirebaseAuth> firebaseAuth;
    private final String expectedProjectId;

    public FirebaseAdminTokenVerifier(
            Optional<FirebaseAuth> firebaseAuth,
            @Value("${app.firebase.project-id:}") String expectedProjectId
    ) {
        this.firebaseAuth = firebaseAuth;
        this.expectedProjectId = expectedProjectId != null ? expectedProjectId.trim() : "";
    }

    @Override
    public boolean isConfigured() {
        return firebaseAuth.isPresent();
    }

    @Override
    public VerifiedFirebaseIdentity verifyIdToken(String idToken) {
        FirebaseAuth auth = firebaseAuth.orElseThrow(() ->
                new ServiceUnavailableException("Firebase authentication is not configured on this server."));

        if (idToken == null || idToken.isBlank()) {
            throw new UnauthorizedException("Firebase ID token is missing.");
        }

        try {
            FirebaseToken decoded = auth.verifyIdToken(idToken.trim(), true);
            if (!expectedProjectId.isEmpty()) {
                String expectedIssuer = "https://securetoken.google.com/" + expectedProjectId;
                if (!expectedIssuer.equals(decoded.getIssuer())) {
                    throw new UnauthorizedException("Firebase ID token issuer does not match configured project.");
                }
            }

            Map<String, Object> claims = decoded.getClaims();
            String phoneNumber = extractStringClaim(claims, "phone_number");
            Instant authTime = extractAuthTime(claims);

            ProviderInfo providerInfo = extractProviderInfo(claims, decoded.getUid(), phoneNumber);

            return new VerifiedFirebaseIdentity(
                    decoded.getUid(),
                    decoded.getEmail(),
                    decoded.isEmailVerified(),
                    decoded.getName(),
                    phoneNumber,
                    decoded.getPicture(),
                    providerInfo.provider(),
                    providerInfo.subject(),
                    authTime
            );
        } catch (FirebaseAuthException ex) {
            AuthErrorCode code = ex.getAuthErrorCode();
            if (code == AuthErrorCode.EXPIRED_ID_TOKEN || code == AuthErrorCode.REVOKED_ID_TOKEN) {
                throw new UnauthorizedException("Firebase session has expired or been revoked. Please sign in again.");
            }
            throw new UnauthorizedException("Invalid Firebase ID token.");
        }
    }

    @SuppressWarnings("unchecked")
    private static ProviderInfo extractProviderInfo(Map<String, Object> claims, String uid, String phoneNumber) {
        Object firebaseObj = claims.get("firebase");
        String signInProvider = "";
        Map<String, Object> identities = Map.of();

        if (firebaseObj instanceof Map<?, ?> firebaseMap) {
            Object sp = firebaseMap.get("sign_in_provider");
            if (sp != null) {
                signInProvider = sp.toString();
            }
            Object idObj = firebaseMap.get("identities");
            if (idObj instanceof Map<?, ?> idMap) {
                identities = (Map<String, Object>) idMap;
            }
        }

        AuthProviderType provider = switch (signInProvider) {
            case "google.com" -> AuthProviderType.GOOGLE;
            case "apple.com" -> AuthProviderType.APPLE;
            case "phone" -> AuthProviderType.PHONE;
            default -> AuthProviderType.PASSWORD;
        };

        String subject = firstIdentity(identities.get(signInProvider));
        if (subject == null || subject.isBlank()) {
            subject = (provider == AuthProviderType.PHONE && phoneNumber != null && !phoneNumber.isBlank())
                    ? phoneNumber.trim()
                    : uid;
        }

        return new ProviderInfo(provider, subject);
    }

    private static String firstIdentity(Object identityList) {
        if (identityList instanceof List<?> list && !list.isEmpty() && list.get(0) != null) {
            return list.get(0).toString();
        }
        return null;
    }

    private static String extractStringClaim(Map<String, Object> claims, String key) {
        Object value = claims.get(key);
        return value != null ? value.toString() : null;
    }

    private static Instant extractAuthTime(Map<String, Object> claims) {
        Object value = claims.get("auth_time");
        if (value instanceof Number num) {
            return Instant.ofEpochSecond(num.longValue());
        }
        return null;
    }

    private record ProviderInfo(AuthProviderType provider, String subject) {
    }
}
