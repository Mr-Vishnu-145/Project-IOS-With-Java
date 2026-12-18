package com.dailymoodjournal;

import com.dailymoodjournal.exception.UnauthorizedException;
import com.dailymoodjournal.model.AccountStatus;
import com.dailymoodjournal.model.AppUser;
import com.dailymoodjournal.model.AuthProviderType;
import com.dailymoodjournal.model.Role;
import com.dailymoodjournal.repository.AppUserRepository;
import com.dailymoodjournal.repository.JournalEntryRepository;
import com.dailymoodjournal.repository.PasswordResetTokenRepository;
import com.dailymoodjournal.repository.ReflectionResponseRepository;
import com.dailymoodjournal.repository.RefreshTokenRepository;
import com.dailymoodjournal.repository.RevokedTokenRepository;
import com.dailymoodjournal.repository.UserAuthProviderRepository;
import com.dailymoodjournal.repository.UserPasskeyRepository;
import com.dailymoodjournal.security.FirebaseTokenVerifier;
import com.dailymoodjournal.security.JwtService;
import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import java.time.Instant;
import java.util.Date;
import java.util.UUID;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.autoconfigure.web.servlet.AutoConfigureMockMvc;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.http.HttpHeaders;
import org.springframework.http.MediaType;
import org.springframework.test.context.bean.override.mockito.MockitoBean;
import org.springframework.test.util.ReflectionTestUtils;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.test.web.servlet.MvcResult;

import static org.hamcrest.Matchers.hasSize;
import static org.hamcrest.Matchers.is;
import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertNotNull;
import static org.junit.jupiter.api.Assertions.assertTrue;
import static org.mockito.Mockito.when;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.delete;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

@SpringBootTest(properties = "app.security.allow-legacy-public-entries=false")
@AutoConfigureMockMvc
class FirebaseAuthIntegrationTest {

    @Autowired
    private MockMvc mockMvc;

    @Autowired
    private ObjectMapper objectMapper;

    @Autowired
    private AppUserRepository userRepository;

    @Autowired
    private UserAuthProviderRepository authProviderRepository;

    @Autowired
    private UserPasskeyRepository passkeyRepository;

    @Autowired
    private RefreshTokenRepository refreshTokenRepository;

    @Autowired
    private PasswordResetTokenRepository passwordResetTokenRepository;

    @Autowired
    private RevokedTokenRepository revokedTokenRepository;

    @Autowired
    private ReflectionResponseRepository reflectionRepository;

    @Autowired
    private JournalEntryRepository journalRepository;

    @Autowired
    private JwtService jwtService;

    @MockitoBean
    private FirebaseTokenVerifier firebaseTokenVerifier;

    @BeforeEach
    void cleanState() {
        passkeyRepository.deleteAll();
        authProviderRepository.deleteAll();
        passwordResetTokenRepository.deleteAll();
        refreshTokenRepository.deleteAll();
        revokedTokenRepository.deleteAll();
        reflectionRepository.deleteAll();
        journalRepository.deleteAll();
        userRepository.deleteAll();
    }

    @Test
    void firstTimeAndReturningGoogleAuthWithJournalOwnershipAndRefreshRotation() throws Exception {
        var googleIdentity = new FirebaseTokenVerifier.VerifiedFirebaseIdentity(
                "fb-uid-google-1",
                "alex.google@dailymood.test",
                true,
                "Alex Google",
                null,
                "https://example.com/avatar.png",
                AuthProviderType.GOOGLE,
                "google-sub-1001",
                Instant.now()
        );
        when(firebaseTokenVerifier.verifyIdToken("valid-google-token")).thenReturn(googleIdentity);

        MvcResult firstLogin = mockMvc.perform(post("/api/auth/firebase")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{\"idToken\":\"valid-google-token\"}"))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.accessToken").isNotEmpty())
                .andExpect(jsonPath("$.refreshToken").isNotEmpty())
                .andExpect(jsonPath("$.user.email", is("alex.google@dailymood.test")))
                .andExpect(jsonPath("$.user.role", is("USER")))
                .andExpect(jsonPath("$.user.emailVerified", is(true)))
                .andReturn();

        JsonNode firstJson = objectMapper.readTree(firstLogin.getResponse().getContentAsString());
        String userId = firstJson.get("user").get("id").asText();
        String accessToken1 = firstJson.get("accessToken").asText();
        String refreshToken1 = firstJson.get("refreshToken").asText();

        // Create a journal entry owned by this Google user
        mockMvc.perform(post("/api/entries")
                        .header(HttpHeaders.AUTHORIZATION, "Bearer " + accessToken1)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("""
                                {
                                  "title": "Google Sign-In Entry",
                                  "notes": "Persisted under centralized user ID.",
                                  "mood": "Calm",
                                  "category": "Personal",
                                  "journalDate": "2026-12-18",
                                  "status": "Published",
                                  "isPinned": false
                                }
                                """))
                .andExpect(status().isCreated());

        // Returning Google login must reuse the exact same AppUser ID and not create duplicates
        MvcResult secondLogin = mockMvc.perform(post("/api/auth/firebase")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{\"idToken\":\"valid-google-token\"}"))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.user.id", is(userId)))
                .andReturn();

        assertEquals(1L, userRepository.count());
        assertEquals(1L, authProviderRepository.countByUserId(userId));

        String accessToken2 = objectMapper.readTree(secondLogin.getResponse().getContentAsString())
                .get("accessToken").asText();
        mockMvc.perform(get("/api/entries")
                        .header(HttpHeaders.AUTHORIZATION, "Bearer " + accessToken2))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$", hasSize(1)))
                .andExpect(jsonPath("$[0].title", is("Google Sign-In Entry")));

        // Existing refresh-token rotation works for Firebase-authenticated users
        mockMvc.perform(post("/api/auth/refresh")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{\"refreshToken\":\"" + refreshToken1 + "\"}"))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.accessToken").isNotEmpty())
                .andExpect(jsonPath("$.refreshToken").isNotEmpty());
    }

    @Test
    void applePrivateRelayAndPhoneAuthenticationWorkWithoutDuplicateAccounts() throws Exception {
        var appleFirst = new FirebaseTokenVerifier.VerifiedFirebaseIdentity(
                "fb-uid-apple-1",
                "abc123xyz@privaterelay.appleid.com",
                true,
                "Apple User",
                null,
                null,
                AuthProviderType.APPLE,
                "apple-sub-001",
                Instant.now()
        );
        // Subsequent Apple logins may omit email; provider_subject + firebase_uid still resolve the same user
        var appleReturningNoEmail = new FirebaseTokenVerifier.VerifiedFirebaseIdentity(
                "fb-uid-apple-1",
                null,
                false,
                null,
                null,
                null,
                AuthProviderType.APPLE,
                "apple-sub-001",
                Instant.now()
        );
        when(firebaseTokenVerifier.verifyIdToken("apple-first")).thenReturn(appleFirst);
        when(firebaseTokenVerifier.verifyIdToken("apple-second")).thenReturn(appleReturningNoEmail);

        MvcResult appleRes1 = mockMvc.perform(post("/api/auth/firebase")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{\"idToken\":\"apple-first\"}"))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.user.email", is("abc123xyz@privaterelay.appleid.com")))
                .andReturn();
        String appleUserId = objectMapper.readTree(appleRes1.getResponse().getContentAsString())
                .get("user").get("id").asText();

        mockMvc.perform(post("/api/auth/firebase")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{\"idToken\":\"apple-second\"}"))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.user.id", is(appleUserId)))
                .andExpect(jsonPath("$.user.email", is("abc123xyz@privaterelay.appleid.com")));

        // Phone OTP authentication without email works and accesses /api/auth/me
        var phoneIdentity = new FirebaseTokenVerifier.VerifiedFirebaseIdentity(
                "fb-uid-phone-1",
                null,
                false,
                null,
                "+15551234567",
                null,
                AuthProviderType.PHONE,
                "+15551234567",
                Instant.now()
        );
        when(firebaseTokenVerifier.verifyIdToken("phone-token")).thenReturn(phoneIdentity);

        MvcResult phoneRes = mockMvc.perform(post("/api/auth/firebase")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{\"idToken\":\"phone-token\"}"))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.user.phoneNumber", is("+15551234567")))
                .andReturn();
        String phoneJwt = objectMapper.readTree(phoneRes.getResponse().getContentAsString())
                .get("accessToken").asText();

        mockMvc.perform(get("/api/auth/me")
                        .header(HttpHeaders.AUTHORIZATION, "Bearer " + phoneJwt))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.phoneNumber", is("+15551234567")));
    }

    @Test
    void invalidAndExpiredFirebaseTokensAreRejectedAndEmailDoesNotAutoMergeAccounts() throws Exception {
        when(firebaseTokenVerifier.verifyIdToken("invalid-token"))
                .thenThrow(new UnauthorizedException("Invalid Firebase ID token."));
        when(firebaseTokenVerifier.verifyIdToken("expired-token"))
                .thenThrow(new UnauthorizedException("Firebase session has expired or been revoked. Please sign in again."));

        mockMvc.perform(post("/api/auth/firebase")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{\"idToken\":\"invalid-token\"}"))
                .andExpect(status().isUnauthorized());

        mockMvc.perform(post("/api/auth/firebase")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{\"idToken\":\"expired-token\"}"))
                .andExpect(status().isUnauthorized());

        // Existing password user with matching email must NOT be auto-merged on unauthenticated Google login
        mockMvc.perform(post("/api/auth/signup")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("""
                                {
                                  "email": "existing@dailymood.test",
                                  "displayName": "Existing User",
                                  "password": "StrongPassword123!"
                                }
                                """))
                .andExpect(status().isCreated());

        var conflictingGoogle = new FirebaseTokenVerifier.VerifiedFirebaseIdentity(
                "fb-uid-unlinked",
                "existing@dailymood.test",
                true,
                "Other Person",
                null,
                null,
                AuthProviderType.GOOGLE,
                "google-sub-unlinked",
                Instant.now()
        );
        when(firebaseTokenVerifier.verifyIdToken("unlinked-google")).thenReturn(conflictingGoogle);

        mockMvc.perform(post("/api/auth/firebase")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{\"idToken\":\"unlinked-google\"}"))
                .andExpect(status().isConflict());

        assertEquals(1L, userRepository.count());
    }

    @Test
    void accountLinkingDuplicateProviderRejectionRecentAuthAndPasskeys() throws Exception {
        // 1. Register user A with email/password (PASSWORD provider linked)
        MvcResult regA = mockMvc.perform(post("/api/auth/signup")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("""
                                {
                                  "email": "usera@dailymood.test",
                                  "displayName": "User A",
                                  "password": "StrongPassword123!"
                                }
                                """))
                .andExpect(status().isCreated())
                .andReturn();
        String tokenA = objectMapper.readTree(regA.getResponse().getContentAsString()).get("accessToken").asText();
        String userAId = objectMapper.readTree(regA.getResponse().getContentAsString()).get("user").get("id").asText();

        // Unauthenticated linking rejected
        mockMvc.perform(post("/api/auth/providers/link")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{\"idToken\":\"some-token\"}"))
                .andExpect(status().isUnauthorized());

        // Link Google + Apple + Phone to User A
        when(firebaseTokenVerifier.verifyIdToken("link-google-a")).thenReturn(
                new FirebaseTokenVerifier.VerifiedFirebaseIdentity(
                        "fb-uid-user-a", "usera@dailymood.test", true, "User A", null, null,
                        AuthProviderType.GOOGLE, "google-sub-a", Instant.now()
                )
        );
        when(firebaseTokenVerifier.verifyIdToken("link-apple-a")).thenReturn(
                new FirebaseTokenVerifier.VerifiedFirebaseIdentity(
                        "fb-uid-user-a", "relay@privaterelay.appleid.com", true, "User A", null, null,
                        AuthProviderType.APPLE, "apple-sub-a", Instant.now()
                )
        );

        mockMvc.perform(post("/api/auth/providers/link")
                        .header(HttpHeaders.AUTHORIZATION, "Bearer " + tokenA)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{\"idToken\":\"link-google-a\"}"))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$", hasSize(2)));

        mockMvc.perform(post("/api/auth/providers/link")
                        .header(HttpHeaders.AUTHORIZATION, "Bearer " + tokenA)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{\"idToken\":\"link-apple-a\"}"))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$", hasSize(3)));

        // Register User B and verify duplicate Google identity cannot be linked to User B -> 409 Conflict
        MvcResult regB = mockMvc.perform(post("/api/auth/signup")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("""
                                {
                                  "email": "userb@dailymood.test",
                                  "displayName": "User B",
                                  "password": "StrongPassword123!"
                                }
                                """))
                .andExpect(status().isCreated())
                .andReturn();
        String tokenB = objectMapper.readTree(regB.getResponse().getContentAsString()).get("accessToken").asText();

        mockMvc.perform(post("/api/auth/providers/link")
                        .header(HttpHeaders.AUTHORIZATION, "Bearer " + tokenB)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{\"idToken\":\"link-google-a\"}"))
                .andExpect(status().isConflict());

        // Stale JWT (> 15 min) without currentPassword fails recent-auth check -> 403 Forbidden
        AppUser userB = userRepository.findByEmailIgnoreCase("userb@dailymood.test").orElseThrow();
        String staleJwtB = createBackdatedToken(userB, 1200);
        when(firebaseTokenVerifier.verifyIdToken("link-google-b")).thenReturn(
                new FirebaseTokenVerifier.VerifiedFirebaseIdentity(
                        "fb-uid-user-b", "userb@dailymood.test", true, "User B", null, null,
                        AuthProviderType.GOOGLE, "google-sub-b", Instant.now()
                )
        );
        mockMvc.perform(post("/api/auth/providers/link")
                        .header(HttpHeaders.AUTHORIZATION, "Bearer " + staleJwtB)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{\"idToken\":\"link-google-b\"}"))
                .andExpect(status().isForbidden());

        // Passkey registration, duplicate rejection, and last-auth-method protection
        MvcResult passkeyRes = mockMvc.perform(post("/api/auth/passkeys")
                        .header(HttpHeaders.AUTHORIZATION, "Bearer " + tokenB)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("""
                                {
                                  "credentialId": "cred-webauthn-b-1",
                                  "publicKey": "pQECAyYgASFYIK...",
                                  "signCount": 0,
                                  "deviceName": "iPhone 16 Pro"
                                }
                                """))
                .andExpect(status().isCreated())
                .andExpect(jsonPath("$.credentialId", is("cred-webauthn-b-1")))
                .andExpect(jsonPath("$.deviceName", is("iPhone 16 Pro")))
                .andReturn();
        String passkeyId = objectMapper.readTree(passkeyRes.getResponse().getContentAsString()).get("id").asText();

        mockMvc.perform(post("/api/auth/passkeys")
                        .header(HttpHeaders.AUTHORIZATION, "Bearer " + tokenB)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("""
                                {
                                  "credentialId": "cred-webauthn-b-1",
                                  "publicKey": "pQECAyYgASFYIK...",
                                  "signCount": 1
                                }
                                """))
                .andExpect(status().isConflict());

        // Unlinking PASSWORD on User B succeeds because passkey remains; then deleting last passkey is blocked (400)
        mockMvc.perform(delete("/api/auth/providers/PASSWORD")
                        .header(HttpHeaders.AUTHORIZATION, "Bearer " + tokenB))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$", hasSize(0)));

        mockMvc.perform(delete("/api/auth/passkeys/{id}", passkeyId)
                        .header(HttpHeaders.AUTHORIZATION, "Bearer " + tokenB))
                .andExpect(status().isBadRequest());

        assertNotNull(userRepository.findById(userAId));
        assertTrue(authProviderRepository.findByUserIdAndProvider(userAId, AuthProviderType.GOOGLE).isPresent());
    }

    private String createBackdatedToken(AppUser user, long secondsAgo) {
        // Issue a token whose iat is older than 15 minutes while still valid before exp
        Instant pastIat = Instant.now().minusSeconds(secondsAgo);
        Instant futureExp = Instant.now().plusSeconds(1800);
        String headerB64 = java.util.Base64.getUrlEncoder().withoutPadding()
                .encodeToString("{\"alg\":\"HS256\",\"typ\":\"JWT\"}".getBytes(java.nio.charset.StandardCharsets.UTF_8));
        String payloadJson = """
                {"sub":"%s","email":"%s","displayName":"%s","role":"%s","jti":"%s","iat":%d,"exp":%d}
                """.formatted(
                user.getId(),
                user.getEmail(),
                user.getDisplayName(),
                user.getRole().name(),
                UUID.randomUUID().toString(),
                pastIat.getEpochSecond(),
                futureExp.getEpochSecond()
        ).trim();
        String payloadB64 = java.util.Base64.getUrlEncoder().withoutPadding()
                .encodeToString(payloadJson.getBytes(java.nio.charset.StandardCharsets.UTF_8));
        String signingInput = headerB64 + "." + payloadB64;
        byte[] sig = ReflectionTestUtils.invokeMethod(jwtService, "sign", signingInput);
        return signingInput + "." + java.util.Base64.getUrlEncoder().withoutPadding().encodeToString(sig);
    }
}
