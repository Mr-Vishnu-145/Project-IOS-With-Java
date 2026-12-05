package com.dailymoodjournal.service;

import com.dailymoodjournal.exception.ServiceUnavailableException;
import java.time.Instant;
import java.time.ZoneOffset;
import java.time.format.DateTimeFormatter;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.mail.SimpleMailMessage;
import org.springframework.mail.javamail.JavaMailSender;
import org.springframework.stereotype.Service;

@Service
public class SmtpEmailDeliveryService implements EmailDeliveryService {

    private static final Logger log = LoggerFactory.getLogger(SmtpEmailDeliveryService.class);

    private final JavaMailSender mailSender;
    private final String mailHost;
    private final String fromAddress;
    private final String resetUrlBase;

    public SmtpEmailDeliveryService(
            @Autowired(required = false) JavaMailSender mailSender,
            @Value("${spring.mail.host:}") String mailHost,
            @Value("${app.mail.from:}") String fromAddress,
            @Value("${app.mail.reset-url-base:}") String resetUrlBase
    ) {
        this.mailSender = mailSender;
        this.mailHost = mailHost;
        this.fromAddress = fromAddress;
        this.resetUrlBase = resetUrlBase;
    }

    @Override
    public boolean isConfigured() {
        return mailSender != null
                && mailHost != null && !mailHost.isBlank()
                && fromAddress != null && !fromAddress.isBlank();
    }

    @Override
    public void sendPasswordResetEmail(
            String recipientEmail,
            String displayName,
            String resetToken,
            Instant expiresAt
    ) {
        if (!isConfigured()) {
            throw new ServiceUnavailableException(
                    "Password recovery email delivery is not configured on this server. " +
                    "Configure SMTP_HOST, SMTP_PORT, SMTP_USERNAME, SMTP_PASSWORD, and APP_MAIL_FROM."
            );
        }

        String formattedExpiry = DateTimeFormatter.ISO_INSTANT.format(expiresAt.atOffset(ZoneOffset.UTC));
        String safeName = (displayName == null || displayName.isBlank()) ? "there" : displayName.trim();

        StringBuilder body = new StringBuilder();
        body.append("Hello ").append(safeName).append(",\n\n");
        body.append("A password reset was requested for your Daily Mood & Journal Reflection Log account.\n\n");
        body.append("Use the single-use verification token below in the app to set a new password:\n\n");
        body.append("Reset Token: ").append(resetToken).append("\n\n");
        if (resetUrlBase != null && !resetUrlBase.isBlank()) {
            String separator = resetUrlBase.contains("?") ? "&" : "?";
            body.append("Or open: ").append(resetUrlBase.trim()).append(separator).append("token=").append(resetToken).append("\n\n");
        }
        body.append("This token expires at ").append(formattedExpiry).append(" UTC and can be used once.\n");
        body.append("If you did not request a password reset, you can safely ignore this message.\n");

        SimpleMailMessage message = new SimpleMailMessage();
        message.setFrom(fromAddress.trim());
        message.setTo(recipientEmail);
        message.setSubject("Daily Mood Journal - Password Reset Request");
        message.setText(body.toString());

        try {
            mailSender.send(message);
            log.info("Dispatched password reset email request");
        } catch (Exception ex) {
            log.error("Failed to dispatch password reset email via SMTP: {}", ex.getMessage());
            throw new ServiceUnavailableException("Unable to deliver password reset email at this time. Please try again later.");
        }
    }
}
