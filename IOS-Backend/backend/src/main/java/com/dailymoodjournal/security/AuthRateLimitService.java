package com.dailymoodjournal.security;

import java.time.Instant;
import java.util.ArrayDeque;
import java.util.Deque;
import java.util.concurrent.ConcurrentHashMap;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.stereotype.Service;

@Service
public class AuthRateLimitService {

    private final boolean enabled;
    private volatile int maxAttempts;
    private volatile long windowSeconds;
    private final ConcurrentHashMap<String, Deque<Long>> attemptsByKey = new ConcurrentHashMap<>();

    public AuthRateLimitService(
            @Value("${app.security.rate-limit.enabled:true}") boolean enabled,
            @Value("${app.security.rate-limit.max-attempts:20}") int maxAttempts,
            @Value("${app.security.rate-limit.window-seconds:60}") long windowSeconds
    ) {
        this.enabled = enabled;
        this.maxAttempts = Math.max(1, maxAttempts);
        this.windowSeconds = Math.max(1, windowSeconds);
    }

    public boolean tryConsume(String key) {
        if (!enabled) {
            return true;
        }
        long nowMillis = Instant.now().toEpochMilli();
        long windowMillis = windowSeconds * 1000L;
        Deque<Long> timestamps = attemptsByKey.computeIfAbsent(key, k -> new ArrayDeque<>());
        synchronized (timestamps) {
            while (!timestamps.isEmpty() && (nowMillis - timestamps.peekFirst()) >= windowMillis) {
                timestamps.pollFirst();
            }
            if (timestamps.size() >= maxAttempts) {
                return false;
            }
            timestamps.addLast(nowMillis);
            return true;
        }
    }

    public long getWindowSeconds() {
        return windowSeconds;
    }

    public void configureForTest(int maxAttempts, long windowSeconds) {
        this.maxAttempts = Math.max(1, maxAttempts);
        this.windowSeconds = Math.max(1, windowSeconds);
        this.attemptsByKey.clear();
    }

    public void reset() {
        this.attemptsByKey.clear();
    }
}
