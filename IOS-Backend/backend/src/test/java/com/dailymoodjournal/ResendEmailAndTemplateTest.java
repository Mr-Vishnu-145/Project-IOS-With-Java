package com.dailymoodjournal;

import com.dailymoodjournal.exception.ServiceUnavailableException;
import com.dailymoodjournal.exception.ValidationException;
import com.dailymoodjournal.service.OtpEmailTemplate;
import com.dailymoodjournal.service.ResendEmailDeliveryService;
import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import com.sun.net.httpserver.HttpServer;
import java.io.InputStream;
import java.io.OutputStream;
import java.net.InetSocketAddress;
import java.net.http.HttpClient;
import java.nio.charset.StandardCharsets;
import java.time.Instant;
import java.util.concurrent.atomic.AtomicInteger;
import java.util.concurrent.atomic.AtomicReference;
import org.junit.jupiter.api.Test;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertThrows;
import static org.junit.jupiter.api.Assertions.assertTrue;

class ResendEmailAndTemplateTest {

    private final ObjectMapper objectMapper = new ObjectMapper();
    private final OtpEmailTemplate otpTemplate = new OtpEmailTemplate("Daily Mood Journal");

    @Test
    void otpTemplateRendersAllWorkflowsAndEscapesHtmlInjection() throws Exception {
        try (InputStream stream = OtpEmailTemplate.class.getResourceAsStream("/templates/otp-email.html")) {
            String raw = new String(stream.readAllBytes(), StandardCharsets.UTF_8);
            assertTrue(raw.contains("{{otp}}"));
            assertTrue(raw.contains("{{purpose}}"));
            assertTrue(raw.contains("{{expiryMinutes}}"));
            assertTrue(raw.contains("{{appName}}"));
            assertTrue(raw.contains("{{year}}"));
            assertFalse(raw.contains("123456"), "Template must not hardcode an OTP");
        }

        OtpEmailTemplate.RenderedOtpEmail reg = otpTemplate.render(OtpEmailTemplate.OtpWorkflow.REGISTRATION, "482910", 10);
        assertEquals("Verify Your Account", reg.subject());
        assertTrue(reg.html().contains("Registration"));
        assertTrue(reg.html().contains("482910"));
        assertTrue(reg.html().contains("10 minutes"));
        assertTrue(reg.html().contains("Secure Verify"));

        OtpEmailTemplate.RenderedOtpEmail login = otpTemplate.render(OtpEmailTemplate.OtpWorkflow.LOGIN, "991122", 5);
        assertEquals("Your Login Verification Code", login.subject());
        assertTrue(login.html().contains("Login"));

        OtpEmailTemplate.RenderedOtpEmail reset = otpTemplate.render(OtpEmailTemplate.OtpWorkflow.PASSWORD_RESET, "773344", 15);
        assertEquals("Password Reset Verification Code", reset.subject());
        assertTrue(reset.html().contains("Password Reset"));

        OtpEmailTemplate.RenderedOtpEmail verify = otpTemplate.render(OtpEmailTemplate.OtpWorkflow.EMAIL_VERIFICATION, "556677", 15);
        assertEquals("Verify Your Email Address", verify.subject());
        assertTrue(verify.html().contains("Email Verification"));

        // Verify HTML escaping against XSS/injection in dynamic values
        OtpEmailTemplate.RenderedOtpEmail escaped = otpTemplate.render(
                OtpEmailTemplate.OtpWorkflow.LOGIN,
                "<script>alert(1)</script>",
                "<b>999000</b>",
                15,
                2026
        );
        assertFalse(escaped.html().contains("<script>"));
        assertFalse(escaped.html().contains("<b>999000</b>"));
        assertTrue(escaped.html().contains("&lt;script&gt;alert(1)&lt;/script&gt;"));
        assertTrue(escaped.html().contains("&lt;b&gt;999000&lt;/b&gt;"));
        assertTrue(escaped.html().contains("2026"));
    }

    @Test
    void resendServiceSendsExpectedHttpsPayloadAndAuthorizationHeader() throws Exception {
        AtomicReference<String> authHeader = new AtomicReference<>();
        AtomicReference<String> contentTypeHeader = new AtomicReference<>();
        AtomicReference<String> bodyCapture = new AtomicReference<>();
        AtomicInteger callCount = new AtomicInteger();

        HttpServer server = HttpServer.create(new InetSocketAddress("127.0.0.1", 0), 0);
        server.createContext("/emails", exchange -> {
            callCount.incrementAndGet();
            authHeader.set(exchange.getRequestHeaders().getFirst("Authorization"));
            contentTypeHeader.set(exchange.getRequestHeaders().getFirst("Content-Type"));
            bodyCapture.set(new String(exchange.getRequestBody().readAllBytes(), StandardCharsets.UTF_8));
            byte[] responseBytes = "{\"id\":\"email_123\"}".getBytes(StandardCharsets.UTF_8);
            exchange.sendResponseHeaders(200, responseBytes.length);
            try (OutputStream os = exchange.getResponseBody()) {
                os.write(responseBytes);
            }
        });
        server.start();

        try {
            String url = "http://127.0.0.1:" + server.getAddress().getPort() + "/emails";
            ResendEmailDeliveryService service = new ResendEmailDeliveryService(
                    HttpClient.newHttpClient(),
                    objectMapper,
                    otpTemplate,
                    "\"re_test_secret_123\"",
                    "\"Secure Verify <verified@example.com>\"",
                    url,
                    5000L
            );

            assertTrue(service.isConfigured());
            service.sendPasswordResetEmail(
                    "alex@example.com",
                    "Alex",
                    "reset-token-abc",
                    Instant.now().plusSeconds(900)
            );

            assertEquals(1, callCount.get());
            assertEquals("Bearer re_test_secret_123", authHeader.get());
            assertEquals("application/json", contentTypeHeader.get());

            JsonNode json = objectMapper.readTree(bodyCapture.get());
            assertEquals("Secure Verify <verified@example.com>", json.get("from").asText());
            assertEquals("alex@example.com", json.get("to").get(0).asText());
            assertEquals("Password Reset Verification Code", json.get("subject").asText());
            String html = json.get("html").asText();
            assertTrue(html.contains("Secure Verify"));
            assertTrue(html.contains("reset-token-abc"));
            assertTrue(html.contains("Password Reset"));

            // Also test invalid recipient is rejected BEFORE hitting Resend
            assertThrows(ValidationException.class, () -> service.sendOtpEmail(
                    "bad\r\nBcc:evil@example.com",
                    OtpEmailTemplate.OtpWorkflow.REGISTRATION,
                    "123456",
                    10
            ));
            assertEquals(1, callCount.get());
        } finally {
            server.stop(0);
        }
    }

    @Test
    void resendServiceHandlesApiErrorsTimeoutsAndMissingConfigurationSafely() throws Exception {
        // Missing configuration
        ResendEmailDeliveryService unconfigured = new ResendEmailDeliveryService(
                HttpClient.newHttpClient(),
                objectMapper,
                otpTemplate,
                "",
                "",
                "http://127.0.0.1:1/emails",
                5000L
        );
        assertFalse(unconfigured.isConfigured());
        assertThrows(ServiceUnavailableException.class, () -> unconfigured.sendOtpEmail(
                "user@example.com",
                OtpEmailTemplate.OtpWorkflow.LOGIN,
                "123456",
                5
        ));

        // Non-2xx Resend API response (e.g., 422 / 500) must throw without exposing API key
        HttpServer server = HttpServer.create(new InetSocketAddress("127.0.0.1", 0), 0);
        server.createContext("/emails", exchange -> {
            byte[] errBytes = "{\"message\":\"Invalid domain\"}".getBytes(StandardCharsets.UTF_8);
            exchange.sendResponseHeaders(422, errBytes.length);
            try (OutputStream os = exchange.getResponseBody()) {
                os.write(errBytes);
            }
        });
        server.start();

        try {
            String url = "http://127.0.0.1:" + server.getAddress().getPort() + "/emails";
            ResendEmailDeliveryService failingService = new ResendEmailDeliveryService(
                    HttpClient.newHttpClient(),
                    objectMapper,
                    otpTemplate,
                    "re_do_not_leak_this_key",
                    "Secure Verify <verified@example.com>",
                    url,
                    2000L
            );
            ServiceUnavailableException ex = assertThrows(
                    ServiceUnavailableException.class,
                    () -> failingService.sendOtpEmail(
                            "user@example.com",
                            OtpEmailTemplate.OtpWorkflow.EMAIL_VERIFICATION,
                            "654321",
                            15
                    )
            );
            assertFalse(ex.getMessage().contains("re_do_not_leak_this_key"));
        } finally {
            server.stop(0);
        }

        // Network failure (closed port) handled cleanly
        int closedPort;
        try (var socket = new java.net.ServerSocket(0)) {
            closedPort = socket.getLocalPort();
        }
        ResendEmailDeliveryService networkFailService = new ResendEmailDeliveryService(
                HttpClient.newHttpClient(),
                objectMapper,
                otpTemplate,
                "re_do_not_leak_this_key",
                "Secure Verify <verified@example.com>",
                "http://127.0.0.1:" + closedPort + "/emails",
                1000L
        );
        ServiceUnavailableException netEx = assertThrows(
                ServiceUnavailableException.class,
                () -> networkFailService.sendOtpEmail(
                        "user@example.com",
                        OtpEmailTemplate.OtpWorkflow.LOGIN,
                        "654321",
                        10
                )
        );
        assertFalse(netEx.getMessage().contains("re_do_not_leak_this_key"));
    }
}
