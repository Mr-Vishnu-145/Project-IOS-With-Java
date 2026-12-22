package com.dailymoodjournal.ai.config;

import jakarta.annotation.PostConstruct;
import java.net.URI;
import org.springframework.boot.context.properties.ConfigurationProperties;

@ConfigurationProperties(prefix = "app.ai")
public class DifyProperties {

    private boolean enabled = false;
    private int maxMessageLength = 10_000;
    private Dify dify = new Dify();
    private RateLimit rateLimit = new RateLimit();

    @PostConstruct
    public void validateWhenEnabled() {
        if (!enabled) {
            return;
        }
        if (dify.getApiKey() == null || dify.getApiKey().isBlank()) {
            throw new IllegalStateException(
                    "DIFY_API_KEY must be configured when AI_ENABLED=true.");
        }
        if (dify.getBaseUrl() == null || dify.getBaseUrl().isBlank()) {
            throw new IllegalStateException(
                    "DIFY_BASE_URL must be configured when AI_ENABLED=true.");
        }
        URI uri;
        try {
            uri = URI.create(dify.getBaseUrl().trim());
        } catch (Exception ex) {
            throw new IllegalStateException("DIFY_BASE_URL is not a valid URI.", ex);
        }
        String scheme = uri.getScheme();
        if (scheme == null || (!scheme.equalsIgnoreCase("https") && !scheme.equalsIgnoreCase("http"))) {
            throw new IllegalStateException("DIFY_BASE_URL must use http or https.");
        }
        if (dify.getTimeoutMs() < 1000) {
            dify.setTimeoutMs(1000);
        }
        if (maxMessageLength < 100) {
            maxMessageLength = 100;
        }
    }

    public boolean isEnabled() {
        return enabled;
    }

    public void setEnabled(boolean enabled) {
        this.enabled = enabled;
    }

    public int getMaxMessageLength() {
        return maxMessageLength;
    }

    public void setMaxMessageLength(int maxMessageLength) {
        this.maxMessageLength = maxMessageLength;
    }

    public Dify getDify() {
        return dify;
    }

    public void setDify(Dify dify) {
        this.dify = dify;
    }

    public RateLimit getRateLimit() {
        return rateLimit;
    }

    public void setRateLimit(RateLimit rateLimit) {
        this.rateLimit = rateLimit;
    }

    public static class Dify {
        private String baseUrl = "https://api.dify.ai/v1";
        private String apiKey = "";
        private int timeoutMs = 30_000;

        public String getBaseUrl() {
            return baseUrl;
        }

        public void setBaseUrl(String baseUrl) {
            this.baseUrl = baseUrl;
        }

        public String getApiKey() {
            return apiKey;
        }

        public void setApiKey(String apiKey) {
            this.apiKey = apiKey;
        }

        public int getTimeoutMs() {
            return timeoutMs;
        }

        public void setTimeoutMs(int timeoutMs) {
            this.timeoutMs = timeoutMs;
        }
    }

    public static class RateLimit {
        private int maxRequests = 10;
        private long windowSeconds = 60;

        public int getMaxRequests() {
            return maxRequests;
        }

        public void setMaxRequests(int maxRequests) {
            this.maxRequests = Math.max(1, maxRequests);
        }

        public long getWindowSeconds() {
            return windowSeconds;
        }

        public void setWindowSeconds(long windowSeconds) {
            this.windowSeconds = Math.max(1L, windowSeconds);
        }
    }
}
