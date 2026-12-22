package com.dailymoodjournal;

import com.dailymoodjournal.model.AccountStatus;
import com.dailymoodjournal.model.AppUser;
import com.dailymoodjournal.repository.AppUserRepository;
import com.dailymoodjournal.repository.JournalEntryRepository;
import com.dailymoodjournal.repository.PasswordResetTokenRepository;
import com.dailymoodjournal.repository.ReflectionResponseRepository;
import com.dailymoodjournal.repository.RefreshTokenRepository;
import com.dailymoodjournal.repository.RevokedTokenRepository;
import com.dailymoodjournal.repository.UserAuthProviderRepository;
import com.dailymoodjournal.repository.UserPasskeyRepository;
import com.dailymoodjournal.security.AuthRateLimitService;
import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import com.zaxxer.hikari.HikariDataSource;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.Properties;
import javax.sql.DataSource;
import org.junit.jupiter.api.AfterEach;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.boot.test.autoconfigure.web.servlet.AutoConfigureMockMvc;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.http.HttpHeaders;
import org.springframework.http.MediaType;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.test.web.servlet.MvcResult;

import static org.hamcrest.Matchers.is;
import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertNull;
import static org.junit.jupiter.api.Assertions.assertTrue;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.header;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

@SpringBootTest
@AutoConfigureMockMvc
class Phase1IntegrationTest {

    @Autowired
    private MockMvc mockMvc;

    @Autowired
    private ObjectMapper objectMapper;

    @Autowired
    private DataSource dataSource;

    @Autowired
    private AuthRateLimitService rateLimitService;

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

    @Value("${app.security.allow-ephemeral-jwt-secret:false}")
    private boolean allowEphemeralJwtSecret;

    @BeforeEach
    void setup() {
        rateLimitService.configureForTest(100, 60);
        passkeyRepository.deleteAll();
        authProviderRepository.deleteAll();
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
    void lightweightHealthEndpointsReturnUpWithoutSensitiveDetails() throws Exception {
        mockMvc.perform(get("/health"))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.status", is("UP")));

        mockMvc.perform(get("/api/health"))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.status", is("UP")));
    }

    @Test
    void conservativeHikariPoolAndFailSafeEphemeralJwtSettingAreActive() throws Exception {
        assertFalse(allowEphemeralJwtSecret, "Ephemeral JWT secret fallback must be disabled by default");

        HikariDataSource hikari = dataSource.unwrap(HikariDataSource.class);
        assertEquals("DailyMoodHikariPool", hikari.getPoolName());
        assertEquals(5, hikari.getMaximumPoolSize());
        assertEquals(1, hikari.getMinimumIdle());
        assertEquals(10_000L, hikari.getConnectionTimeout());
        assertEquals(180_000L, hikari.getIdleTimeout());
        assertEquals(600_000L, hikari.getMaxLifetime());
        assertEquals(0L, hikari.getKeepaliveTime());
        assertEquals(3_000L, hikari.getValidationTimeout());
        assertTrue(hikari.getJdbcUrl() != null && !hikari.getJdbcUrl().isBlank());

        Properties mainProps = new Properties();
        try (var reader = Files.newBufferedReader(Path.of("src/main/resources/application.properties"))) {
            mainProps.load(reader);
        }
        assertEquals("${DB_POOL_MAX_SIZE:5}", mainProps.getProperty("spring.datasource.hikari.maximum-pool-size"));
        assertEquals("${DB_POOL_MIN_IDLE:1}", mainProps.getProperty("spring.datasource.hikari.minimum-idle"));
        assertEquals("${DB_POOL_CONNECTION_TIMEOUT_MS:10000}", mainProps.getProperty("spring.datasource.hikari.connection-timeout"));
        assertEquals("${SERVER_TOMCAT_THREADS_MAX:20}", mainProps.getProperty("server.tomcat.threads.max"));
        assertEquals("${SERVER_TOMCAT_ACCEPT_COUNT:50}", mainProps.getProperty("server.tomcat.accept-count"));
        assertEquals("${APP_ALLOW_EPHEMERAL_JWT_SECRET:false}", mainProps.getProperty("app.security.allow-ephemeral-jwt-secret"));
        assertEquals("${APP_TRUST_PROXY_HEADERS:false}", mainProps.getProperty("app.security.rate-limit.trust-proxy-headers"));
        assertEquals("${FIREBASE_SERVICE_ACCOUNT_FILE:}", mainProps.getProperty("app.firebase.service-account-file"));
        assertEquals("${JPA_DDL_AUTO:validate}", mainProps.getProperty("spring.jpa.hibernate.ddl-auto"));
        assertEquals("${FLYWAY_ENABLED:true}", mainProps.getProperty("spring.flyway.enabled"));
        assertEquals("${APP_MAIL_FROM:}", mainProps.getProperty("app.mail.from"));
        assertEquals("${RESEND_API_KEY:}", mainProps.getProperty("app.mail.resend.api-key"));
        assertEquals("${RESEND_API_URL:https://api.resend.com/emails}", mainProps.getProperty("app.mail.resend.api-url"));
        assertNull(mainProps.getProperty("spring.mail.host"));
        assertNull(mainProps.getProperty("spring.jpa.properties.hibernate.dialect"));
    }

    @Test
    void http429IsEnforcedEvenWhenClientRotatesUntrustedForwardedForHeaders() throws Exception {
        rateLimitService.configureForTest(2, 60);

        for (int i = 1; i <= 2; i++) {
            mockMvc.perform(post("/api/auth/login")
                            .header("X-Forwarded-For", "198.51.100." + i)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content("{\"email\":\"nobody@dailymood.test\",\"password\":\"WrongPass123!\"}"))
                    .andExpect(status().isUnauthorized());
        }

        mockMvc.perform(post("/api/auth/login")
                        .header("X-Forwarded-For", "198.51.100.250")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{\"email\":\"nobody@dailymood.test\",\"password\":\"WrongPass123!\"}"))
                .andExpect(status().isTooManyRequests())
                .andExpect(header().exists("Retry-After"))
                .andExpect(jsonPath("$.status", is(429)));
    }

    @Test
    void singleQueryJwtFilterPreservesRevokedTokenAndDisabledStatusEnforcement() throws Exception {
        MvcResult signup = mockMvc.perform(post("/api/auth/signup")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("""
                                {
                                  "email": "jwt.opt@dailymood.test",
                                  "displayName": "JWT Opt User",
                                  "password": "StrongUser123!"
                                }
                                """))
                .andExpect(status().isCreated())
                .andReturn();

        JsonNode authJson = objectMapper.readTree(signup.getResponse().getContentAsString());
        String accessToken = authJson.get("accessToken").asText();

        mockMvc.perform(get("/api/auth/me")
                        .header(HttpHeaders.AUTHORIZATION, "Bearer " + accessToken))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.email", is("jwt.opt@dailymood.test")));

        // Suspend user in DB -> single-query filter must reject access immediately
        AppUser user = userRepository.findByEmailIgnoreCase("jwt.opt@dailymood.test").orElseThrow();
        user.setStatus(AccountStatus.SUSPENDED);
        userRepository.save(user);

        mockMvc.perform(get("/api/auth/me")
                        .header(HttpHeaders.AUTHORIZATION, "Bearer " + accessToken))
                .andExpect(status().isUnauthorized());

        // Restore ACTIVE status -> access works again, then logout revokes token immediately
        user.setStatus(AccountStatus.ACTIVE);
        userRepository.save(user);

        mockMvc.perform(get("/api/auth/me")
                        .header(HttpHeaders.AUTHORIZATION, "Bearer " + accessToken))
                .andExpect(status().isOk());

        mockMvc.perform(post("/api/auth/logout")
                        .header(HttpHeaders.AUTHORIZATION, "Bearer " + accessToken)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{}"))
                .andExpect(status().isNoContent());

        mockMvc.perform(get("/api/auth/me")
                        .header(HttpHeaders.AUTHORIZATION, "Bearer " + accessToken))
                .andExpect(status().isUnauthorized());
    }
}
