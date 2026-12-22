package com.dailymoodjournal;

import com.dailymoodjournal.config.SchemaCompatibilityConfig;
import com.dailymoodjournal.exception.UnauthorizedException;
import com.dailymoodjournal.model.AppUser;
import com.dailymoodjournal.model.PasswordResetToken;
import com.dailymoodjournal.repository.JournalEntryRepository;
import com.dailymoodjournal.repository.PasswordResetTokenRepository;
import com.dailymoodjournal.repository.ReflectionResponseRepository;
import com.dailymoodjournal.repository.RefreshTokenRepository;
import com.dailymoodjournal.repository.RevokedTokenRepository;
import com.dailymoodjournal.repository.AppUserRepository;
import com.dailymoodjournal.security.AuthRateLimitService;
import com.dailymoodjournal.security.TokenHashingService;
import com.dailymoodjournal.service.JournalService;
import com.dailymoodjournal.service.ReflectionPromptService;
import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import java.sql.Connection;
import java.sql.Statement;
import java.time.Instant;
import javax.sql.DataSource;
import org.junit.jupiter.api.Assertions;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.InitializingBean;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.jdbc.DataSourceBuilder;
import org.springframework.boot.test.autoconfigure.web.servlet.AutoConfigureMockMvc;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.http.HttpHeaders;
import org.springframework.http.MediaType;
import org.springframework.security.core.context.SecurityContextHolder;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.test.web.servlet.MvcResult;

import static org.hamcrest.Matchers.hasSize;
import static org.hamcrest.Matchers.is;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

@SpringBootTest(properties = "app.security.allow-legacy-public-entries=false")
@AutoConfigureMockMvc
class StrictAuthEnforcementTest {

    @Autowired
    private MockMvc mockMvc;

    @Autowired
    private ObjectMapper objectMapper;

    @Autowired
    private AppUserRepository userRepository;

    @Autowired
    private RefreshTokenRepository refreshTokenRepository;

    @Autowired
    private RevokedTokenRepository revokedTokenRepository;

    @Autowired
    private ReflectionResponseRepository reflectionRepository;

    @Autowired
    private JournalEntryRepository journalRepository;

    @Autowired
    private AuthRateLimitService rateLimitService;

    @Autowired
    private PasswordResetTokenRepository passwordResetTokenRepository;

    @Autowired
    private TokenHashingService tokenHashingService;

    @Autowired
    private JournalService journalService;

    @Autowired
    private ReflectionPromptService reflectionPromptService;

    @BeforeEach
    void setup() {
        SecurityContextHolder.clearContext();
        rateLimitService.configureForTest(100, 60);
        passwordResetTokenRepository.deleteAll();
        refreshTokenRepository.deleteAll();
        revokedTokenRepository.deleteAll();
        reflectionRepository.deleteAll();
        journalRepository.deleteAll();
        userRepository.deleteAll();
    }

    @Test
    void entriesAndReflectionsRequireJwtAndSucceedWithBearerToken() throws Exception {
        // Unauthenticated calls must return 401
        mockMvc.perform(get("/api/entries")).andExpect(status().isUnauthorized());
        mockMvc.perform(get("/api/entries/dashboard")).andExpect(status().isUnauthorized());
        mockMvc.perform(get("/api/entries/streaks")).andExpect(status().isUnauthorized());
        mockMvc.perform(get("/api/entries/memories")).andExpect(status().isUnauthorized());
        mockMvc.perform(get("/api/reflections")).andExpect(status().isUnauthorized());

        // Sign up via /api/auth/signup
        MvcResult signupResult = mockMvc.perform(post("/api/auth/signup")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("""
                                {
                                  "email": "ios.strict.user@dailymood.test",
                                  "displayName": "iOS Strict User",
                                  "password": "StrongUser123!"
                                }
                                """))
                .andExpect(status().isCreated())
                .andReturn();

        JsonNode authJson = objectMapper.readTree(signupResult.getResponse().getContentAsString());
        String accessToken = authJson.get("accessToken").asText();

        // Authenticated endpoints succeed with Bearer JWT
        mockMvc.perform(get("/api/auth/me")
                        .header(HttpHeaders.AUTHORIZATION, "Bearer " + accessToken))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.email", is("ios.strict.user@dailymood.test")));

        mockMvc.perform(get("/api/entries")
                        .header(HttpHeaders.AUTHORIZATION, "Bearer " + accessToken))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$", hasSize(0)));

        mockMvc.perform(get("/api/entries/dashboard")
                        .param("referenceDate", "2026-12-05")
                        .header(HttpHeaders.AUTHORIZATION, "Bearer " + accessToken))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.totalEntries", is(0)));

        mockMvc.perform(get("/api/entries/streaks")
                        .header(HttpHeaders.AUTHORIZATION, "Bearer " + accessToken))
                .andExpect(status().isOk());

        mockMvc.perform(get("/api/entries/memories")
                        .header(HttpHeaders.AUTHORIZATION, "Bearer " + accessToken))
                .andExpect(status().isOk());

        mockMvc.perform(get("/api/reflections")
                        .header(HttpHeaders.AUTHORIZATION, "Bearer " + accessToken))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$", hasSize(0)));

        // Non-existent entry returns 404 (not 401)
        mockMvc.perform(get("/api/entries/nonexistent-id-123")
                        .header(HttpHeaders.AUTHORIZATION, "Bearer " + accessToken))
                .andExpect(status().isNotFound());
    }

    @Test
    void schemaCompatibilityUpgradesLegacyJournalTableWithExistingRows() throws Exception {
        DataSource legacyDs = DataSourceBuilder.create()
                .driverClassName("org.h2.Driver")
                .url("jdbc:h2:mem:legacy_upgrade_test;MODE=PostgreSQL;DB_CLOSE_DELAY=-1")
                .username("sa")
                .password("")
                .build();

        try (Connection conn = legacyDs.getConnection(); Statement stmt = conn.createStatement()) {
            stmt.execute("""
                    CREATE TABLE journal_entries (
                        id VARCHAR(36) NOT NULL PRIMARY KEY,
                        title VARCHAR(120) NOT NULL,
                        notes TEXT NOT NULL,
                        mood VARCHAR(32) NOT NULL,
                        category VARCHAR(40) NOT NULL,
                        journal_date DATE NOT NULL,
                        created_at TIMESTAMP NOT NULL,
                        updated_at TIMESTAMP NOT NULL,
                        status VARCHAR(20) NOT NULL,
                        is_pinned BOOLEAN NOT NULL DEFAULT FALSE
                    )
                    """);
            stmt.execute("""
                    INSERT INTO journal_entries (id, title, notes, mood, category, journal_date, created_at, updated_at, status, is_pinned)
                    VALUES ('legacy-1', 'Old Entry', 'Pre-migration entry', 'CALM', 'PERSONAL', '2026-01-01', CURRENT_TIMESTAMP, CURRENT_TIMESTAMP, 'PUBLISHED', FALSE)
                    """);
        }

        SchemaCompatibilityConfig config = new SchemaCompatibilityConfig();
        InitializingBean initializer = config.schemaCompatibilityInitializer(legacyDs);
        initializer.afterPropertiesSet();

        try (Connection conn = legacyDs.getConnection(); Statement stmt = conn.createStatement()) {
            var rs = stmt.executeQuery("SELECT is_favorite, prompt_category, prompt_question, emotion_tags, owner_user_id FROM journal_entries WHERE id = 'legacy-1'");
            org.junit.jupiter.api.Assertions.assertTrue(rs.next());
            org.junit.jupiter.api.Assertions.assertFalse(rs.getBoolean("is_favorite"));
        }
    }

    @Test
    void passwordResetImmediatelyInvalidatesActiveAccessJwtAndServiceRejectsMissingAuth() throws Exception {
        // Unauthenticated direct service invocations must fail when allow-legacy-public-entries=false
        SecurityContextHolder.clearContext();
        Assertions.assertThrows(UnauthorizedException.class,
                () -> journalService.findEntries(null, null, null, null, null, null, null, null));
        Assertions.assertThrows(UnauthorizedException.class,
                () -> reflectionPromptService.findAll(null));

        // Sign up user and obtain active JWT
        MvcResult signupResult = mockMvc.perform(post("/api/auth/signup")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("""
                                {
                                  "email": "reset.jwt.test@dailymood.test",
                                  "displayName": "Reset Test",
                                  "password": "StrongUser123!"
                                }
                                """))
                .andExpect(status().isCreated())
                .andReturn();

        JsonNode authJson = objectMapper.readTree(signupResult.getResponse().getContentAsString());
        String oldAccessToken = authJson.get("accessToken").asText();
        String oldRefreshToken = authJson.get("refreshToken").asText();
        AppUser user = userRepository.findByEmailIgnoreCase("reset.jwt.test@dailymood.test").orElseThrow();

        // Issue a password reset token and reset password
        String rawResetToken = "reset-secret-token-value-123";
        passwordResetTokenRepository.save(new PasswordResetToken(
                user.getId(),
                tokenHashingService.sha256Hex(rawResetToken),
                Instant.now().plusSeconds(600)
        ));

        mockMvc.perform(post("/api/auth/reset-password")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("""
                                {
                                  "token": "%s",
                                  "newPassword": "NewStrongPassword456!"
                                }
                                """.formatted(rawResetToken)))
                .andExpect(status().isOk());

        // Pre-reset access JWT and refresh token are both rejected immediately
        mockMvc.perform(get("/api/auth/me")
                        .header(HttpHeaders.AUTHORIZATION, "Bearer " + oldAccessToken))
                .andExpect(status().isUnauthorized());

        mockMvc.perform(post("/api/auth/refresh")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{\"refreshToken\":\"" + oldRefreshToken + "\"}"))
                .andExpect(status().isUnauthorized());
    }
}
