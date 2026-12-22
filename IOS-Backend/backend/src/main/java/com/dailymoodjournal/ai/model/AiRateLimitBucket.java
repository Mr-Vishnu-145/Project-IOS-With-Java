package com.dailymoodjournal.ai.model;

import jakarta.persistence.Column;
import jakarta.persistence.Entity;
import jakarta.persistence.Id;
import jakarta.persistence.Table;
import java.time.Instant;

@Entity
@Table(name = "ai_rate_limits")
public class AiRateLimitBucket {

    @Id
    @Column(name = "rate_key", length = 128, nullable = false, updatable = false)
    private String rateKey;

    @Column(name = "window_start", nullable = false)
    private Instant windowStart;

    @Column(name = "request_count", nullable = false)
    private int requestCount;

    @Column(name = "updated_at", nullable = false)
    private Instant updatedAt;

    public AiRateLimitBucket() {
    }

    public AiRateLimitBucket(String rateKey, Instant windowStart, int requestCount, Instant updatedAt) {
        this.rateKey = rateKey;
        this.windowStart = windowStart;
        this.requestCount = requestCount;
        this.updatedAt = updatedAt;
    }

    public String getRateKey() {
        return rateKey;
    }

    public Instant getWindowStart() {
        return windowStart;
    }

    public void setWindowStart(Instant windowStart) {
        this.windowStart = windowStart;
    }

    public int getRequestCount() {
        return requestCount;
    }

    public void setRequestCount(int requestCount) {
        this.requestCount = requestCount;
    }

    public Instant getUpdatedAt() {
        return updatedAt;
    }

    public void setUpdatedAt(Instant updatedAt) {
        this.updatedAt = updatedAt;
    }
}
