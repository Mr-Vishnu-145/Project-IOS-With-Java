package com.dailymoodjournal;

import com.dailymoodjournal.model.AppUser;
import com.dailymoodjournal.model.PasswordResetToken;
import com.dailymoodjournal.repository.AppUserRepository;
import com.dailymoodjournal.repository.JournalEntryRepository;
import com.dailymoodjournal.repository.PasswordResetTokenRepository;
import com.dailymoodjournal.repository.ReflectionResponseRepository;
import com.dailymoodjournal.repository.RefreshTokenRepository;
import com.dailymoodjournal.repository.RevokedTokenRepository;
import com.dailymoodjournal.security.AuthRateLimitService;
import com.dailymoodjournal.security.TokenHashingService;
import com.dailymoodjournal.service.EmailDeliveryService;
import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import jakarta.servlet.http.Cookie;
import java.time.Instant;
import org.junit.jupiter.api.AfterEach;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.mockito.ArgumentCaptor;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.autoconfigure.web.servlet.AutoConfigureMockMvc;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.http.HttpHeaders;
import org.springframework.http.MediaType;
import org.springframework.test.context.bean.override.mockito.MockitoSpyBean;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.test.web.servlet.MvcResult;

import static org.hamcrest.Matchers.hasSize;
import static org.hamcrest.Matchers.is;
import static org.hamcrest.Matchers.nullValue;
import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertNotEquals;
import static org.junit.jupiter.api.Assertions.assertTrue;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.anyString;
import static org.mockito.Mockito.doNothing;
import static org.mockito.Mockito.doReturn;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.delete;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

@SpringBootTest
@AutoConfigureMockMvc
class AuthenticationFlowsControllerTest {

    @Autowired
    private MockMvc mockMvc;

    @Autowired
    private ObjectMapper objectMapper;

    @Autowired
    private AppUserRepository userRepository;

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
    private AuthRateLimitService rateLimitService;

    @Autowired
    private TokenHashingService tokenHashingService;

    @MockitoSpyBean
    private EmailDeliveryService emailDeliveryService;

    @BeforeEach
    void setup() {
        rateLimitService.configureForTest(100, 60);
        passwordResetTokenRepository.deleteAll();
        refreshTokenRepository.deleteAll();
        revokedTokenRepository.deleteAll();
        reflectionRepository.deleteAll();
        journalRepository.deleteAll();
        userRepository.deleteAll();
    }

    @AfterEach
    void cleanup() {
        rateLimitService.configureForTest(100, 60);
    }

    @Test
    void signupValidationHashingDuplicateAndGenericLoginErrors() throws Exception {
        // Weak password without digit/uppercase rejected
        mockMvc.perform(post("/api/auth/signup")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("""
                                {
                                  "email": "signup.user@dailymood.test",
                                  "displayName": "Signup User",
                                  "password": "weakpass"
                                }
                                """))
                .andExpect(status().isBadRequest());

        // Valid signup creates USER and hashes password with BCrypt
        mockMvc.perform(post("/api/auth/signup")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("""
                                {
                                  "email": "signup.user@dailymood.test",
                                  "displayName": "Signup User",
                                  "password": "StrongUser123!"
                                }
                                """))
                .andExpect(status().isCreated())
                .andExpect(jsonPath("$.user.role", is("USER")))
                .andExpect(jsonPath("$.refreshToken").isNotEmpty());

        AppUser saved = userRepository.findByEmailIgnoreCase("signup.user@dailymood.test").orElseThrow();
        assertNotEquals("StrongUser123!", saved.getPasswordHash());
        assertTrue(saved.getPasswordHash().startsWith("$2"));

        // Duplicate email rejected with 409 Conflict
        mockMvc.perform(post("/api/auth/signup")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("""
                                {
                                  "email": "SIGNUP.USER@dailymood.test",
                                  "displayName": "Duplicate",
                                  "password": "StrongUser123!"
                                }
                                """))
                .andExpect(status().isConflict());

        // Invalid credentials produce generic 401 for both wrong password and unknown email
        MvcResult wrongPass = mockMvc.perform(post("/api/auth/login")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{\"email\":\"signup.user@dailymood.test\",\"password\":\"WrongPass123!\"}"))
                .andExpect(status().isUnauthorized())
                .andReturn();

        MvcResult unknownUser = mockMvc.perform(post("/api/auth/login")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{\"email\":\"nobody@dailymood.test\",\"password\":\"WrongPass123!\"}"))
                .andExpect(status().isUnauthorized())
                .andReturn();

        assertEquals(
                objectMapper.readTree(wrongPass.getResponse().getContentAsString()).get("message").asText(),
                objectMapper.readTree(unknownUser.getResponse().getContentAsString()).get("message").asText()
        );
    }

    @Test
    void refreshTokenRotationReplayProtectionAndLogoutRevocation() throws Exception {
        MvcResult signup = mockMvc.perform(post("/api/auth/signup")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("""
                                {
                                  "email": "refresh.user@dailymood.test",
                                  "displayName": "Refresh User",
                                  "password": "StrongUser123!"
                                }
                                """))
                .andExpect(status().isCreated())
                .andReturn();

        JsonNode signupJson = objectMapper.readTree(signup.getResponse().getContentAsString());
        String firstAccess = signupJson.get("accessToken").asText();
        String firstRefresh = signupJson.get("refreshToken").asText();

        // Refresh rotates token pair
        MvcResult refreshed = mockMvc.perform(post("/api/auth/refresh")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{\"refreshToken\":\"%s\"}".formatted(firstRefresh)))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.accessToken").isNotEmpty())
                .andExpect(jsonPath("$.refreshToken").isNotEmpty())
                .andReturn();

        JsonNode refreshedJson = objectMapper.readTree(refreshed.getResponse().getContentAsString());
        String secondAccess = refreshedJson.get("accessToken").asText();
        String secondRefresh = refreshedJson.get("refreshToken").asText();
        assertNotEquals(firstRefresh, secondRefresh);

        // Replaying already-used refresh token is rejected AND revokes newer active session too
        mockMvc.perform(post("/api/auth/refresh")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{\"refreshToken\":\"%s\"}".formatted(firstRefresh)))
                .andExpect(status().isUnauthorized());

        mockMvc.perform(post("/api/auth/refresh")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{\"refreshToken\":\"%s\"}".formatted(secondRefresh)))
                .andExpect(status().isUnauthorized());

        // Fresh login + logout invalidates both access and refresh tokens
        MvcResult relogin = mockMvc.perform(post("/api/auth/login")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{\"email\":\"refresh.user@dailymood.test\",\"password\":\"StrongUser123!\"}"))
                .andExpect(status().isOk())
                .andReturn();
        JsonNode reloginJson = objectMapper.readTree(relogin.getResponse().getContentAsString());
        String activeAccess = reloginJson.get("accessToken").asText();
        String activeRefresh = reloginJson.get("refreshToken").asText();

        mockMvc.perform(post("/api/auth/logout")
                        .header(HttpHeaders.AUTHORIZATION, "Bearer " + activeAccess)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{\"refreshToken\":\"%s\"}".formatted(activeRefresh)))
                .andExpect(status().isNoContent());

        mockMvc.perform(get("/api/auth/me")
                        .header(HttpHeaders.AUTHORIZATION, "Bearer " + activeAccess))
                .andExpect(status().isUnauthorized());

        mockMvc.perform(post("/api/auth/refresh")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{\"refreshToken\":\"%s\"}".formatted(activeRefresh)))
                .andExpect(status().isUnauthorized());
    }

    @Test
    void httpOnlyCookieLoginAndCsrfEnforcement() throws Exception {
        mockMvc.perform(post("/api/auth/signup")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("""
                                {
                                  "email": "cookie.user@dailymood.test",
                                  "displayName": "Cookie User",
                                  "password": "StrongUser123!"
                                }
                                """))
                .andExpect(status().isCreated());

        MvcResult cookieLogin = mockMvc.perform(post("/api/auth/login")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("""
                                {
                                  "email": "cookie.user@dailymood.test",
                                  "password": "StrongUser123!",
                                  "useHttpOnlyCookie": true
                                }
                                """))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.accessToken", is(nullValue())))
                .andExpect(jsonPath("$.refreshToken", is(nullValue())))
                .andExpect(jsonPath("$.tokenType", is("Cookie")))
                .andReturn();

        Cookie accessCookie = cookieLogin.getResponse().getCookie("dmj_access_token");
        Cookie refreshCookie = cookieLogin.getResponse().getCookie("dmj_refresh_token");
        Cookie xsrfCookie = cookieLogin.getResponse().getCookie("XSRF-TOKEN");

        assertTrue(accessCookie != null && accessCookie.isHttpOnly());
        assertTrue(refreshCookie != null && refreshCookie.isHttpOnly());
        assertTrue(xsrfCookie != null && !xsrfCookie.getValue().isBlank());

        // Safe GET succeeds with HttpOnly cookie
        mockMvc.perform(get("/api/auth/me").cookie(accessCookie, xsrfCookie))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.email", is("cookie.user@dailymood.test")));

        // Mutating cookie request WITHOUT X-XSRF-TOKEN header rejected with 403
        mockMvc.perform(post("/api/auth/logout").cookie(accessCookie, refreshCookie, xsrfCookie))
                .andExpect(status().isForbidden());

        // Mutating cookie request WITH matching X-XSRF-TOKEN succeeds
        mockMvc.perform(post("/api/auth/logout")
                        .cookie(accessCookie, refreshCookie, xsrfCookie)
                        .header("X-XSRF-TOKEN", xsrfCookie.getValue()))
                .andExpect(status().isNoContent());
    }

    @Test
    void forgotAndResetPasswordFlowSingleUseExpiryAndUnconfiguredCheck() throws Exception {
        mockMvc.perform(post("/api/auth/signup")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("""
                                {
                                  "email": "recover.user@dailymood.test",
                                  "displayName": "Recover User",
                                  "password": "InitialPass123!"
                                }
                                """))
                .andExpect(status().isCreated());

        // Without configured SMTP, forgot-password returns 503 instead of simulating email delivery
        mockMvc.perform(post("/api/auth/forgot-password")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{\"email\":\"recover.user@dailymood.test\"}"))
                .andExpect(status().isServiceUnavailable());

        // Configure spy mail service and capture reset token
        doReturn(true).when(emailDeliveryService).isConfigured();
        ArgumentCaptor<String> tokenCaptor = ArgumentCaptor.forClass(String.class);
        doNothing().when(emailDeliveryService).sendPasswordResetEmail(
                anyString(), anyString(), tokenCaptor.capture(), any(Instant.class));

        // Unknown email and existing email return same generic 200 message
        MvcResult unknownRes = mockMvc.perform(post("/api/auth/forgot-password")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{\"email\":\"missing.user@dailymood.test\"}"))
                .andExpect(status().isOk())
                .andReturn();

        MvcResult knownRes = mockMvc.perform(post("/api/auth/forgot-password")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{\"email\":\"recover.user@dailymood.test\"}"))
                .andExpect(status().isOk())
                .andReturn();

        assertEquals(unknownRes.getResponse().getContentAsString(), knownRes.getResponse().getContentAsString());

        String rawResetToken = tokenCaptor.getValue();
        // Reset succeeds once
        mockMvc.perform(post("/api/auth/reset-password")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("""
                                {
                                  "token": "%s",
                                  "newPassword": "UpdatedPass456!"
                                }
                                """.formatted(rawResetToken)))
                .andExpect(status().isOk());

        // Single-use: second attempt fails
        mockMvc.perform(post("/api/auth/reset-password")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("""
                                {
                                  "token": "%s",
                                  "newPassword": "AnotherPass789!"
                                }
                                """.formatted(rawResetToken)))
                .andExpect(status().isBadRequest());

        // Expired token rejected
        AppUser user = userRepository.findByEmailIgnoreCase("recover.user@dailymood.test").orElseThrow();
        String expiredRaw = "expired-reset-token-example-value";
        passwordResetTokenRepository.save(new PasswordResetToken(
                user.getId(),
                tokenHashingService.sha256Hex(expiredRaw),
                Instant.now().minusSeconds(60)
        ));
        mockMvc.perform(post("/api/auth/reset-password")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("""
                                {
                                  "token": "%s",
                                  "newPassword": "AnotherPass789!"
                                }
                                """.formatted(expiredRaw)))
                .andExpect(status().isBadRequest());

        // Login works with updated password
        mockMvc.perform(post("/api/auth/login")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{\"email\":\"recover.user@dailymood.test\",\"password\":\"UpdatedPass456!\"}"))
                .andExpect(status().isOk());
    }

    @Test
    void reflectionOwnershipIsolationAndRateLimiting() throws Exception {
        String aliceToken = signupAndExtractToken("alice.ref@dailymood.test", "Alice");
        String bobToken = signupAndExtractToken("bob.ref@dailymood.test", "Bob");

        MvcResult created = mockMvc.perform(post("/api/reflections")
                        .header(HttpHeaders.AUTHORIZATION, "Bearer " + aliceToken)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("""
                                {
                                  "promptCategory": "Gratitude",
                                  "promptQuestion": "What gave you peace?",
                                  "responseText": "Alice private prompt answer.",
                                  "mood": "Calm",
                                  "reflectionDate": "2026-12-05"
                                }
                                """))
                .andExpect(status().isCreated())
                .andReturn();
        String reflectionId = objectMapper.readTree(created.getResponse().getContentAsString()).get("id").asText();

        mockMvc.perform(get("/api/reflections")
                        .header(HttpHeaders.AUTHORIZATION, "Bearer " + bobToken))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$", hasSize(0)));

        mockMvc.perform(delete("/api/reflections/{id}", reflectionId)
                        .header(HttpHeaders.AUTHORIZATION, "Bearer " + bobToken))
                .andExpect(status().isNotFound());

        // Enforce rate limit after 2 attempts in window
        rateLimitService.configureForTest(2, 60);
        mockMvc.perform(post("/api/auth/login")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{\"email\":\"alice.ref@dailymood.test\",\"password\":\"Wrong123!\"}"))
                .andExpect(status().isUnauthorized());
        mockMvc.perform(post("/api/auth/login")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{\"email\":\"alice.ref@dailymood.test\",\"password\":\"Wrong123!\"}"))
                .andExpect(status().isUnauthorized());
        mockMvc.perform(post("/api/auth/login")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{\"email\":\"alice.ref@dailymood.test\",\"password\":\"Wrong123!\"}"))
                .andExpect(status().isTooManyRequests());
    }

    private String signupAndExtractToken(String email, String name) throws Exception {
        MvcResult res = mockMvc.perform(post("/api/auth/signup")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("""
                                {
                                  "email": "%s",
                                  "displayName": "%s",
                                  "password": "StrongUser123!"
                                }
                                """.formatted(email, name)))
                .andExpect(status().isCreated())
                .andReturn();
        return objectMapper.readTree(res.getResponse().getContentAsString()).get("accessToken").asText();
    }
}
