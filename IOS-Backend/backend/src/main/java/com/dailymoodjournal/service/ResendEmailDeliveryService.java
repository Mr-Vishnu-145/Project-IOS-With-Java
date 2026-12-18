package com.dailymoodjournal.service;

import com.dailymoodjournal.exception.ServiceUnavailableException;
import com.dailymoodjournal.exception.ValidationException;
import com.fasterxml.jackson.core.JsonProcessingException;
import com.fasterxml.jackson.databind.ObjectMapper;
import java.io.IOException;
import java.net.URI;
import java.net.http.HttpClient;
import java.net.http.HttpRequest;
import java.net.http.HttpResponse;
import java.nio.charset.StandardCharsets;
import java.time.Duration;
import java.time.Instant;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.regex.Pattern;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.stereotype.Service;

@Service
public class ResendEmailDeliveryService implements EmailDeliveryService {

    private static final Logger log = LoggerFactory.getLogger(ResendEmailDeliveryService.class);
    private static final String DEFAULT_RESEND_API_URL = "https://api.resend.com/emails";
    private static final Pattern EMAIL_PATTERN = Pattern.compile(
            "^[A-Za-z0-9._%+\\-]+@[A-Za-z0-9.\\-]+\\.[A-Za-z]{2,}$"
    );

    private final HttpClient httpClient;
    private final ObjectMapper objectMapper;
    private final OtpEmailTemplate otpEmailTemplate;
    private final String apiKey;
    private final String fromAddress;
    private final String apiUrl;
    private final long timeoutMillis;

    @Autowired
    public ResendEmailDeliveryService(
            ObjectMapper objectMapper,
            OtpEmailTemplate otpEmailTemplate,
            @Value("${app.mail.resend.api-key:}") String apiKey,
            @Value("${app.mail.from:}") String fromAddress,
            @Value("${app.mail.resend.api-url:" + DEFAULT_RESEND_API_URL + "}") String apiUrl,
            @Value("${app.mail.resend.timeout-ms:10000}") long timeoutMillis
    ) {
        this(
                HttpClient.newBuilder()
                        .connectTimeout(Duration.ofMillis(Math.max(1000L, timeoutMillis)))
                        .build(),
                objectMapper,
                otpEmailTemplate,
                apiKey,
                fromAddress,
                apiUrl,
                timeoutMillis
        );
    }

    public ResendEmailDeliveryService(
            HttpClient httpClient,
            ObjectMapper objectMapper,
            OtpEmailTemplate otpEmailTemplate,
            String apiKey,
            String fromAddress,
            String apiUrl,
            long timeoutMillis
    ) {
        this.httpClient = httpClient;
        this.objectMapper = objectMapper;
        this.otpEmailTemplate = otpEmailTemplate;
        this.apiKey = stripSurroundingQuotes(apiKey);
        this.fromAddress = stripSurroundingQuotes(fromAddress);
        this.apiUrl = (apiUrl == null || apiUrl.isBlank()) ? DEFAULT_RESEND_API_URL : apiUrl.trim();
        this.timeoutMillis = Math.max(1000L, timeoutMillis);
    }

    @Override
    public boolean isConfigured() {
        return !apiKey.isEmpty() && !fromAddress.isEmpty();
    }

    @Override
    public void sendPasswordResetEmail(
            String recipientEmail,
            String displayName,
            String resetToken,
            Instant expiresAt
    ) {
        long remainingSeconds = expiresAt != null
                ? Math.max(60L, Duration.between(Instant.now(), expiresAt).getSeconds())
                : 900L;
        long expiryMinutes = Math.max(1L, (remainingSeconds + 59L) / 60L);
        sendOtpEmail(recipientEmail, OtpEmailTemplate.OtpWorkflow.PASSWORD_RESET, resetToken, expiryMinutes);
    }

    @Override
    public void sendOtpEmail(
            String recipientEmail,
            OtpEmailTemplate.OtpWorkflow workflow,
            String otpCode,
            long expiryMinutes
    ) {
        if (!isConfigured()) {
            throw new ServiceUnavailableException(
                    "Verification email delivery is not configured on this server. Set RESEND_API_KEY and APP_MAIL_FROM."
            );
        }

        String normalizedRecipient = validateAndNormalizeRecipient(recipientEmail);
        OtpEmailTemplate.RenderedOtpEmail rendered = otpEmailTemplate.render(workflow, otpCode, expiryMinutes);

        Map<String, Object> payload = new LinkedHashMap<>();
        payload.put("from", fromAddress);
        payload.put("to", List.of(normalizedRecipient));
        payload.put("subject", rendered.subject());
        payload.put("html", rendered.html());

        String requestBody;
        try {
            requestBody = objectMapper.writeValueAsString(payload);
        } catch (JsonProcessingException ex) {
            throw new IllegalStateException("Failed to serialize Resend email request.", ex);
        }

        HttpRequest request = HttpRequest.newBuilder()
                .uri(URI.create(apiUrl))
                .timeout(Duration.ofMillis(timeoutMillis))
                .header("Authorization", "Bearer " + apiKey)
                .header("Content-Type", "application/json")
                .header("Accept", "application/json")
                .POST(HttpRequest.BodyPublishers.ofString(requestBody, StandardCharsets.UTF_8))
                .build();

        try {
            HttpResponse<String> response = httpClient.send(
                    request,
                    HttpResponse.BodyHandlers.ofString(StandardCharsets.UTF_8)
            );
            int statusCode = response.statusCode();
            if (statusCode < 200 || statusCode >= 300) {
                log.error("Resend email delivery rejected request with HTTP status {} for workflow {}",
                        statusCode, workflow.name());
                throw new ServiceUnavailableException(
                        "Unable to deliver verification email at this time. Please try again later."
                );
            }
            log.info("Dispatched {} verification email via Resend.", workflow.name());
        } catch (InterruptedException ex) {
            Thread.currentThread().interrupt();
            log.error("Resend email delivery interrupted for workflow {}.", workflow.name());
            throw new ServiceUnavailableException(
                    "Unable to deliver verification email at this time. Please try again later."
            );
        } catch (IOException ex) {
            log.error("Resend email delivery failed for workflow {}: {}",
                    workflow.name(), ex.getClass().getSimpleName());
            throw new ServiceUnavailableException(
                    "Unable to deliver verification email at this time. Please try again later."
            );
        }
    }

    private static String stripSurroundingQuotes(String value) {
        if (value == null) {
            return "";
        }
        String trimmed = value.trim();
        if (trimmed.length() >= 2
                && ((trimmed.startsWith("\"") && trimmed.endsWith("\""))
                || (trimmed.startsWith("'") && trimmed.endsWith("'")))) {
            return trimmed.substring(1, trimmed.length() - 1).trim();
        }
        return trimmed;
    }

    private static String validateAndNormalizeRecipient(String recipientEmail) {
        if (recipientEmail == null) {
            throw new ValidationException("Recipient email address is required.");
        }
        String trimmed = recipientEmail.trim();
        if (trimmed.isEmpty()
                || trimmed.length() > 160
                || trimmed.indexOf('\r') >= 0
                || trimmed.indexOf('\n') >= 0
                || !EMAIL_PATTERN.matcher(trimmed).matches()) {
            throw new ValidationException("Recipient email address is invalid.");
        }
        return trimmed;
    }
}
