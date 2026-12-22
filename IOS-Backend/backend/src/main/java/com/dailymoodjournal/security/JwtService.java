package com.dailymoodjournal.security;

import com.dailymoodjournal.model.AppUser;
import com.dailymoodjournal.model.Role;
import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import java.nio.charset.StandardCharsets;
import java.security.MessageDigest;
import java.security.SecureRandom;
import java.time.Instant;
import java.util.Base64;
import java.util.LinkedHashMap;
import java.util.Map;
import java.util.Optional;
import java.util.UUID;
import javax.crypto.Mac;
import javax.crypto.spec.SecretKeySpec;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.stereotype.Service;

@Service
public class JwtService {

    private static final Logger log = LoggerFactory.getLogger(JwtService.class);
    private static final String HMAC_ALG = "HmacSHA256";
    private static final String HEADER_JSON = "{\"alg\":\"HS256\",\"typ\":\"JWT\"}";

    private final byte[] secretBytes;
    private final long expirationSeconds;
    private final ObjectMapper objectMapper;

    public JwtService(
            String configuredSecret,
            long expirationSeconds,
            ObjectMapper objectMapper) {
        this(configuredSecret, expirationSeconds, false, objectMapper);
    }

    @Autowired
    public JwtService(
            @Value("${app.security.jwt-secret:}") String configuredSecret,
            @Value("${app.security.jwt-expiration-seconds:3600}") long expirationSeconds,
            @Value("${app.security.allow-ephemeral-jwt-secret:false}") boolean allowEphemeralSecret,
            ObjectMapper objectMapper) {
        this.expirationSeconds = Math.max(300, expirationSeconds);
        this.objectMapper = objectMapper;
        if (configuredSecret == null || configuredSecret.isBlank()) {
            if (!allowEphemeralSecret) {
                throw new IllegalStateException(
                        "APP_JWT_SECRET must be configured (at least 32 characters). " +
                                "Refusing to start with an ephemeral JWT signing key; enable the 'dev' profile " +
                                "or set APP_ALLOW_EPHEMERAL_JWT_SECRET=true for local development only.");
            }
            byte[] ephemeral = new byte[32];
            new SecureRandom().nextBytes(ephemeral);
            this.secretBytes = ephemeral;
            log.warn(
                    "DEVELOPMENT ONLY: APP_JWT_SECRET is blank and allow-ephemeral-jwt-secret=true; generated an ephemeral signing key.");
        } else {
            byte[] raw = configuredSecret.trim().getBytes(StandardCharsets.UTF_8);
            if (raw.length < 32) {
                throw new IllegalStateException(
                        "APP_JWT_SECRET must be at least 32 UTF-8 bytes (256 bits) for HS256 signing; got "
                                + raw.length + " bytes.");
            }
            this.secretBytes = raw;
        }
    }

    public IssuedToken issueToken(AppUser user) {
        Instant now = Instant.now();
        Instant expiresAt = now.plusSeconds(expirationSeconds);
        String tokenId = UUID.randomUUID().toString();

        try {
            String headerB64 = base64UrlEncode(HEADER_JSON.getBytes(StandardCharsets.UTF_8));
            Map<String, Object> payload = new LinkedHashMap<>();
            payload.put("sub", user.getId());
            payload.put("email", user.getEmail() != null ? user.getEmail() : "");
            payload.put("displayName", user.getDisplayName());
            payload.put("role", user.getRole().name());
            payload.put("ver", user.getTokenVersion());
            payload.put("jti", tokenId);
            payload.put("iat", now.getEpochSecond());
            payload.put("exp", expiresAt.getEpochSecond());

            String payloadB64 = base64UrlEncode(objectMapper.writeValueAsBytes(payload));
            String signingInput = headerB64 + "." + payloadB64;
            String signatureB64 = base64UrlEncode(sign(signingInput));
            return new IssuedToken(signingInput + "." + signatureB64, tokenId, expiresAt);
        } catch (Exception ex) {
            throw new IllegalStateException("Failed to issue authentication token.", ex);
        }
    }

    public Optional<JwtClaims> parseAndValidate(String token) {
        if (token == null || token.isBlank()) {
            return Optional.empty();
        }
        String[] parts = token.split("\\.");
        if (parts.length != 3) {
            return Optional.empty();
        }

        try {
            String signingInput = parts[0] + "." + parts[1];
            byte[] expectedSig = sign(signingInput);
            byte[] actualSig = Base64.getUrlDecoder().decode(parts[2]);
            if (!MessageDigest.isEqual(expectedSig, actualSig)) {
                return Optional.empty();
            }

            byte[] payloadBytes = Base64.getUrlDecoder().decode(parts[1]);
            JsonNode claims = objectMapper.readTree(payloadBytes);
            long expEpoch = claims.path("exp").asLong(0L);
            if (expEpoch <= 0L || Instant.ofEpochSecond(expEpoch).isBefore(Instant.now())) {
                return Optional.empty();
            }

            long iatEpoch = claims.path("iat").asLong(0L);
            String userId = claims.path("sub").asText("");
            String email = claims.path("email").asText("");
            String displayName = claims.path("displayName").asText("");
            String roleStr = claims.path("role").asText("");
            String tokenId = claims.path("jti").asText("");
            int tokenVersion = claims.path("ver").asInt(0);
            if (userId.isBlank() || roleStr.isBlank() || tokenId.isBlank()) {
                return Optional.empty();
            }

            return Optional.of(new JwtClaims(
                    userId,
                    email,
                    displayName,
                    Role.valueOf(roleStr),
                    tokenId,
                    tokenVersion,
                    iatEpoch > 0L ? Instant.ofEpochSecond(iatEpoch) : null,
                    Instant.ofEpochSecond(expEpoch)));
        } catch (Exception ex) {
            return Optional.empty();
        }
    }

    private byte[] sign(String input) throws Exception {
        Mac mac = Mac.getInstance(HMAC_ALG);
        mac.init(new SecretKeySpec(secretBytes, HMAC_ALG));
        return mac.doFinal(input.getBytes(StandardCharsets.UTF_8));
    }

    private String base64UrlEncode(byte[] bytes) {
        return Base64.getUrlEncoder().withoutPadding().encodeToString(bytes);
    }

    public record IssuedToken(String token, String tokenId, Instant expiresAt) {
    }

    public record JwtClaims(
            String userId,
            String email,
            String displayName,
            Role role,
            String tokenId,
            int tokenVersion,
            Instant issuedAt,
            Instant expiresAt) {
        public JwtClaims(
                String userId,
                String email,
                String displayName,
                Role role,
                String tokenId,
                Instant issuedAt,
                Instant expiresAt) {
            this(userId, email, displayName, role, tokenId, 0, issuedAt, expiresAt);
        }

        public JwtClaims(
                String userId,
                String email,
                String displayName,
                Role role,
                String tokenId,
                Instant expiresAt) {
            this(userId, email, displayName, role, tokenId, 0, null, expiresAt);
        }
    }
}
