package com.dailymoodjournal;

import com.dailymoodjournal.config.FirebaseConfig;
import com.dailymoodjournal.model.AccountStatus;
import com.dailymoodjournal.model.AppUser;
import com.dailymoodjournal.model.Role;
import com.dailymoodjournal.security.AuthRateLimitFilter;
import com.dailymoodjournal.security.AuthRateLimitService;
import com.dailymoodjournal.security.JwtService;
import com.fasterxml.jackson.databind.ObjectMapper;
import com.google.auth.oauth2.GoogleCredentials;
import com.google.auth.oauth2.ServiceAccountCredentials;
import jakarta.servlet.FilterChain;
import java.nio.file.Files;
import java.nio.file.Path;
import java.security.KeyPair;
import java.security.KeyPairGenerator;
import java.time.Clock;
import java.time.Instant;
import java.time.ZoneOffset;
import java.util.ArrayList;
import java.util.Base64;
import java.util.List;
import java.util.Optional;
import java.util.concurrent.CountDownLatch;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;
import java.util.concurrent.Future;
import java.util.concurrent.TimeUnit;
import java.util.concurrent.atomic.AtomicInteger;
import java.util.concurrent.atomic.AtomicLong;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.io.TempDir;
import org.springframework.beans.factory.BeanCreationException;
import org.springframework.boot.test.context.runner.ApplicationContextRunner;
import org.springframework.core.NestedExceptionUtils;
import org.springframework.mock.web.MockHttpServletRequest;
import org.springframework.mock.web.MockHttpServletResponse;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertNotNull;
import static org.junit.jupiter.api.Assertions.assertNull;
import static org.junit.jupiter.api.Assertions.assertThrows;
import static org.junit.jupiter.api.Assertions.assertTrue;

class Phase1SecurityUnitTest {

    private final ObjectMapper objectMapper = new ObjectMapper();

    @Test
    void rateLimiterEnforcesMaxKeysBoundAndPrunesExpiredEntries() {
        MutableClock clock = new MutableClock(Instant.parse("2026-12-18T10:00:00Z"));
        AuthRateLimitService service = new AuthRateLimitService(true, 2, 60, 5);
        service.configureForTest(2, 60, 5, clock);

        for (int i = 0; i < 10; i++) {
            assertTrue(service.tryConsume("client-" + i + ":/api/auth/login"));
            clock.advanceSeconds(1);
        }

        assertTrue(service.getTrackedKeyCount() <= 5, "Tracked rate-limit keys must remain bounded by maxKeys");

        // Advance beyond the 60s window and verify expired keys are cleaned up cleanly
        clock.advanceSeconds(120);
        int removed = service.cleanupExpiredEntries();
        assertTrue(removed > 0);
        assertEquals(0, service.getTrackedKeyCount());

        // Also verify automatic periodic cleanup at 256 operations prevents leaks without manual trigger
        for (int i = 0; i < 300; i++) {
            service.tryConsume("burst-" + (i % 4) + ":/api/auth/login");
            if (i == 150) {
                clock.advanceSeconds(120);
            }
        }
        assertTrue(service.getTrackedKeyCount() <= 5);
    }

    @Test
    void rateLimitFilterIgnoresUntrustedForwardedHeadersAndStopsSpoofingBypass() throws Exception {
        AuthRateLimitService service = new AuthRateLimitService(true, 2, 60, 100);
        AuthRateLimitFilter untrustedProxyFilter = new AuthRateLimitFilter(service, objectMapper, false, "");
        FilterChain noOpChain = (req, res) -> {};

        for (int attempt = 1; attempt <= 2; attempt++) {
            MockHttpServletRequest req = new MockHttpServletRequest("POST", "/api/auth/login");
            req.setRemoteAddr("203.0.113.10");
            req.addHeader("X-Forwarded-For", "198.51.100." + attempt);
            MockHttpServletResponse res = new MockHttpServletResponse();
            untrustedProxyFilter.doFilter(req, res, noOpChain);
            assertEquals(200, res.getStatus());
        }

        // 3rd request from the same peer IP with a new spoofed X-Forwarded-For must still trigger 429
        MockHttpServletRequest spoofedThird = new MockHttpServletRequest("POST", "/api/auth/login");
        spoofedThird.setRemoteAddr("203.0.113.10");
        spoofedThird.addHeader("X-Forwarded-For", "198.51.100.99");
        MockHttpServletResponse thirdRes = new MockHttpServletResponse();
        untrustedProxyFilter.doFilter(spoofedThird, thirdRes, noOpChain);
        assertEquals(429, thirdRes.getStatus());
        assertEquals("60", thirdRes.getHeader("Retry-After"));
    }

    @Test
    void rateLimitFilterTrustsRightmostNonProxyIpOnlyFromConfiguredTrustedProxies() throws Exception {
        AuthRateLimitService service = new AuthRateLimitService(true, 1, 60, 100);
        AuthRateLimitFilter proxyAwareFilter = new AuthRateLimitFilter(
                service,
                objectMapper,
                true,
                "10.0.0.0/8, 127.0.0.1/32"
        );
        FilterChain noOpChain = (req, res) -> {};

        // 1. Direct untrusted peer cannot spoof X-Forwarded-For
        MockHttpServletRequest untrusted = new MockHttpServletRequest("POST", "/api/auth/login");
        untrusted.setRemoteAddr("203.0.113.55");
        untrusted.addHeader("X-Forwarded-For", "198.51.100.1");
        MockHttpServletResponse res1 = new MockHttpServletResponse();
        proxyAwareFilter.doFilter(untrusted, res1, noOpChain);
        assertEquals(200, res1.getStatus());

        MockHttpServletRequest untrustedSecond = new MockHttpServletRequest("POST", "/api/auth/login");
        untrustedSecond.setRemoteAddr("203.0.113.55");
        untrustedSecond.addHeader("X-Forwarded-For", "198.51.100.2");
        MockHttpServletResponse res2 = new MockHttpServletResponse();
        proxyAwareFilter.doFilter(untrustedSecond, res2, noOpChain);
        assertEquals(429, res2.getStatus());

        // 2. Trusted proxy chain: attacker prepended 9.9.9.9, proxy appended real IP 198.51.100.42 & internal hop 10.1.0.5
        MockHttpServletRequest viaProxy1 = new MockHttpServletRequest("POST", "/api/auth/login");
        viaProxy1.setRemoteAddr("10.0.0.12");
        viaProxy1.addHeader("X-Forwarded-For", "9.9.9.9, 198.51.100.42, 10.1.0.5");
        MockHttpServletResponse proxyRes1 = new MockHttpServletResponse();
        proxyAwareFilter.doFilter(viaProxy1, proxyRes1, noOpChain);
        assertEquals(200, proxyRes1.getStatus());

        // Attacker tries changing prepended spoof IP (8.8.8.8) -> still resolves to real 198.51.100.42 and hits 429
        MockHttpServletRequest viaProxy2 = new MockHttpServletRequest("POST", "/api/auth/login");
        viaProxy2.setRemoteAddr("10.0.0.12");
        viaProxy2.addHeader("X-Forwarded-For", "8.8.8.8, 198.51.100.42, 10.1.0.5");
        MockHttpServletResponse proxyRes2 = new MockHttpServletResponse();
        proxyAwareFilter.doFilter(viaProxy2, proxyRes2, noOpChain);
        assertEquals(429, proxyRes2.getStatus());

        // 3. Malformed X-Forwarded-For from trusted proxy falls back safely to remoteAddr without DNS lookup
        MockHttpServletRequest malformed = new MockHttpServletRequest("POST", "/api/auth/login");
        malformed.setRemoteAddr("127.0.0.1");
        malformed.addHeader("X-Forwarded-For", "not-an-ip.example.invalid");
        MockHttpServletResponse malformedRes = new MockHttpServletResponse();
        proxyAwareFilter.doFilter(malformed, malformedRes, noOpChain);
        assertEquals(200, malformedRes.getStatus());
    }

    @Test
    void jwtServiceFailsFastWhenSecretMissingInProductionAndAllowsExplicitDevOverride() {
        IllegalStateException missingBlank = assertThrows(
                IllegalStateException.class,
                () -> new JwtService("", 3600, false, objectMapper)
        );
        assertTrue(missingBlank.getMessage().contains("APP_JWT_SECRET"));

        assertThrows(
                IllegalStateException.class,
                () -> new JwtService("   ", 3600, false, objectMapper)
        );

        // Explicit development override creates usable ephemeral key
        JwtService devService = new JwtService("", 3600, true, objectMapper);
        AppUser user = new AppUser("dev@dailymood.test", "Dev User", "hash", Role.USER, AccountStatus.ACTIVE);
        JwtService.IssuedToken issued = devService.issueToken(user);
        assertNotNull(issued.token());
        assertTrue(devService.parseAndValidate(issued.token()).isPresent());

        // Configured secret validates intact tokens and rejects tampering
        JwtService prodService = new JwtService("prod-secret-at-least-32-characters-long-123456", 3600, false, objectMapper);
        JwtService.IssuedToken prodToken = prodService.issueToken(user);
        Optional<JwtService.JwtClaims> parsed = prodService.parseAndValidate(prodToken.token());
        assertTrue(parsed.isPresent());
        assertEquals(user.getId(), parsed.get().userId());
        assertEquals(Role.USER, parsed.get().role());

        assertFalse(prodService.parseAndValidate(prodToken.token() + "tamper").isPresent());
        assertFalse(devService.parseAndValidate(prodToken.token()).isPresent());

        // Verify Spring context startup fails when secret is missing and allow-ephemeral-jwt-secret=false
        new ApplicationContextRunner()
                .withBean(ObjectMapper.class, ObjectMapper::new)
                .withBean(JwtService.class)
                .withPropertyValues(
                        "app.security.jwt-secret=",
                        "app.security.allow-ephemeral-jwt-secret=false"
                )
                .run(context -> {
                    assertNotNull(context.getStartupFailure());
                    assertTrue(context.getStartupFailure() instanceof BeanCreationException);
                    Throwable root = NestedExceptionUtils.getMostSpecificCause(context.getStartupFailure());
                    assertTrue(root instanceof IllegalStateException);
                    assertTrue(root.getMessage().contains("APP_JWT_SECRET"));
                });

        // Configured short secrets (< 32 UTF-8 bytes) must be rejected rather than hashed
        IllegalStateException shortProd = assertThrows(
                IllegalStateException.class,
                () -> new JwtService("short-secret-16b", 3600, false, objectMapper)
        );
        assertTrue(shortProd.getMessage().contains("32 UTF-8 bytes"));

        assertThrows(
                IllegalStateException.class,
                () -> new JwtService("short-secret-16b", 3600, true, objectMapper)
        );

        new ApplicationContextRunner()
                .withBean(ObjectMapper.class, ObjectMapper::new)
                .withBean(JwtService.class)
                .withPropertyValues(
                        "app.security.jwt-secret=too-short-secret",
                        "app.security.allow-ephemeral-jwt-secret=false"
                )
                .run(context -> {
                    assertNotNull(context.getStartupFailure());
                    assertTrue(context.getStartupFailure() instanceof BeanCreationException);
                    Throwable root = NestedExceptionUtils.getMostSpecificCause(context.getStartupFailure());
                    assertTrue(root instanceof IllegalStateException);
                    assertTrue(root.getMessage().contains("32 UTF-8 bytes"));
                });

        // Verify Spring context starts when explicit dev flag is enabled
        new ApplicationContextRunner()
                .withBean(ObjectMapper.class, ObjectMapper::new)
                .withBean(JwtService.class)
                .withPropertyValues(
                        "app.security.jwt-secret=",
                        "app.security.allow-ephemeral-jwt-secret=true"
                )
                .run(context -> {
                    assertNull(context.getStartupFailure());
                    assertNotNull(context.getBean(JwtService.class));
                });
    }

    @Test
    void rateLimiterEnforcesMaxKeysBoundUnderConcurrentInsertionRaces() throws Exception {
        int maxKeys = 40;
        int threads = 16;
        int iterationsPerThread = 150;
        AuthRateLimitService service = new AuthRateLimitService(true, 3, 60, maxKeys);

        ExecutorService pool = Executors.newFixedThreadPool(threads);
        CountDownLatch readyLatch = new CountDownLatch(threads);
        CountDownLatch startLatch = new CountDownLatch(1);
        AtomicInteger maxObservedSize = new AtomicInteger(0);
        List<Future<?>> futures = new ArrayList<>();

        for (int t = 0; t < threads; t++) {
            final int threadIdx = t;
            futures.add(pool.submit(() -> {
                readyLatch.countDown();
                startLatch.await();
                for (int i = 0; i < iterationsPerThread; i++) {
                    String uniqueKey = "race-" + threadIdx + "-" + i + ":/api/auth/login";
                    service.tryConsume(uniqueKey);
                    int observed = service.getTrackedKeyCount();
                    maxObservedSize.accumulateAndGet(observed, Math::max);
                    if (observed > maxKeys) {
                        throw new AssertionError("Tracked keys exceeded maxKeys during concurrent race: " + observed);
                    }
                }
                return null;
            }));
        }

        assertTrue(readyLatch.await(5, TimeUnit.SECONDS));
        startLatch.countDown();
        for (Future<?> future : futures) {
            future.get(15, TimeUnit.SECONDS);
        }
        pool.shutdownNow();

        assertTrue(service.getTrackedKeyCount() <= maxKeys);
        assertTrue(maxObservedSize.get() <= maxKeys);

        // Hot-key attempt enforcement still works after concurrent churn
        assertTrue(service.tryConsume("hot-ip:/api/auth/login"));
        assertTrue(service.tryConsume("hot-ip:/api/auth/login"));
        assertTrue(service.tryConsume("hot-ip:/api/auth/login"));
        assertFalse(service.tryConsume("hot-ip:/api/auth/login"));
    }

    @Test
    void firebaseConfigLoadsCredentialsFromServiceAccountFileProperty(@TempDir Path tempDir) throws Exception {
        KeyPairGenerator keyGen = KeyPairGenerator.getInstance("RSA");
        keyGen.initialize(2048);
        KeyPair keyPair = keyGen.generateKeyPair();
        String pemBody = Base64.getMimeEncoder(64, new byte[]{'\n'}).encodeToString(keyPair.getPrivate().getEncoded());
        String escapedPrivateKey = ("-----BEGIN PRIVATE KEY-----\n" + pemBody + "\n-----END PRIVATE KEY-----\n")
                .replace("\n", "\\n");

        String serviceAccountJson = """
                {
                  "type": "service_account",
                  "project_id": "test-firebase-project",
                  "private_key_id": "test-key-id",
                  "private_key": "%s",
                  "client_email": "firebase-adminsdk@test-firebase-project.iam.gserviceaccount.com",
                  "client_id": "1234567890",
                  "auth_uri": "https://accounts.google.com/o/oauth2/auth",
                  "token_uri": "https://oauth2.googleapis.com/token"
                }
                """.formatted(escapedPrivateKey);

        Path saFile = tempDir.resolve("render-firebase-sa.json");
        Files.writeString(saFile, serviceAccountJson);

        GoogleCredentials fromFile = FirebaseConfig.loadCredentials("", "", saFile.toString());
        assertNotNull(fromFile);
        assertTrue(fromFile instanceof ServiceAccountCredentials);
        assertEquals("test-firebase-project", ((ServiceAccountCredentials) fromFile).getProjectId());

        // Also supports inline JSON placed in FIREBASE_SERVICE_ACCOUNT_FILE
        GoogleCredentials fromInline = FirebaseConfig.loadCredentials("", "", serviceAccountJson);
        assertNotNull(fromInline);
        assertEquals("test-firebase-project", ((ServiceAccountCredentials) fromInline).getProjectId());

        // Non-existent path returns null safely without failing app startup
        assertNull(FirebaseConfig.loadCredentials("", "", tempDir.resolve("missing.json").toString()));
    }

    private static final class MutableClock extends Clock {
        private final AtomicLong millis;

        MutableClock(Instant initial) {
            this.millis = new AtomicLong(initial.toEpochMilli());
        }

        void advanceSeconds(long seconds) {
            millis.addAndGet(seconds * 1000L);
        }

        @Override
        public ZoneOffset getZone() {
            return ZoneOffset.UTC;
        }

        @Override
        public Clock withZone(java.time.ZoneId zone) {
            return this;
        }

        @Override
        public Instant instant() {
            return Instant.ofEpochMilli(millis.get());
        }
    }
}
