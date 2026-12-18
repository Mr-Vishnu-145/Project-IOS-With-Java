package com.dailymoodjournal.service;

import java.io.IOException;
import java.io.InputStream;
import java.nio.charset.StandardCharsets;
import java.time.Year;
import java.time.ZoneOffset;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.stereotype.Component;
import org.springframework.web.util.HtmlUtils;

@Component
public class OtpEmailTemplate {

    private static final String TEMPLATE_RESOURCE = "/templates/otp-email.html";

    private final String defaultAppName;
    private final String rawTemplate;

    public OtpEmailTemplate() {
        this("Daily Mood Journal");
    }

    @Autowired
    public OtpEmailTemplate(@Value("${app.name:Daily Mood Journal}") String defaultAppName) {
        this.defaultAppName = (defaultAppName == null || defaultAppName.isBlank())
                ? "Daily Mood Journal"
                : defaultAppName.trim();
        this.rawTemplate = loadTemplate();
    }

    public RenderedOtpEmail render(OtpWorkflow workflow, String otpCode, long expiryMinutes) {
        int currentYear = Year.now(ZoneOffset.UTC).getValue();
        return render(workflow, defaultAppName, otpCode, expiryMinutes, currentYear);
    }

    public RenderedOtpEmail render(
            OtpWorkflow workflow,
            String appName,
            String otpCode,
            long expiryMinutes,
            int year
    ) {
        if (workflow == null) {
            throw new IllegalArgumentException("OTP workflow must not be null.");
        }
        if (otpCode == null || otpCode.isBlank()) {
            throw new IllegalArgumentException("OTP code must not be blank.");
        }

        String resolvedAppName = (appName == null || appName.isBlank()) ? defaultAppName : appName.trim();
        long safeExpiryMinutes = Math.max(1L, expiryMinutes);

        String escapedAppName = HtmlUtils.htmlEscape(resolvedAppName);
        String escapedPurpose = HtmlUtils.htmlEscape(workflow.getPurpose());
        String escapedOtp = HtmlUtils.htmlEscape(otpCode.trim());
        String escapedExpiry = HtmlUtils.htmlEscape(String.valueOf(safeExpiryMinutes));
        String escapedYear = HtmlUtils.htmlEscape(String.valueOf(year));

        String html = rawTemplate
                .replace("{{appName}}", escapedAppName)
                .replace("{{purpose}}", escapedPurpose)
                .replace("{{otp}}", escapedOtp)
                .replace("{{expiryMinutes}}", escapedExpiry)
                .replace("{{year}}", escapedYear);

        return new RenderedOtpEmail(workflow.getSubject(), html);
    }

    private static String loadTemplate() {
        try (InputStream stream = OtpEmailTemplate.class.getResourceAsStream(TEMPLATE_RESOURCE)) {
            if (stream == null) {
                throw new IllegalStateException("Missing OTP email template resource: " + TEMPLATE_RESOURCE);
            }
            return new String(stream.readAllBytes(), StandardCharsets.UTF_8);
        } catch (IOException ex) {
            throw new IllegalStateException("Failed to load OTP email template resource: " + TEMPLATE_RESOURCE, ex);
        }
    }

    public enum OtpWorkflow {
        REGISTRATION("Registration", "Verify Your Account"),
        LOGIN("Login", "Your Login Verification Code"),
        PASSWORD_RESET("Password Reset", "Password Reset Verification Code"),
        EMAIL_VERIFICATION("Email Verification", "Verify Your Email Address");

        private final String purpose;
        private final String subject;

        OtpWorkflow(String purpose, String subject) {
            this.purpose = purpose;
            this.subject = subject;
        }

        public String getPurpose() {
            return purpose;
        }

        public String getSubject() {
            return subject;
        }
    }

    public record RenderedOtpEmail(String subject, String html) {
    }
}
