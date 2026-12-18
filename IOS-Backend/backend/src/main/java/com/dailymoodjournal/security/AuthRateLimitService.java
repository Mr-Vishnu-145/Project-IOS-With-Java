package com.dailymoodjournal.security;

import java.time.Clock;
import java.util.ArrayDeque;
import java.util.Comparator;
import java.util.Deque;
import java.util.Map;
import java.util.concurrent.ConcurrentHashMap;
import java.util.concurrent.atomic.AtomicBoolean;
import java.util.concurrent.atomic.AtomicLong;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.stereotype.Service;

@Service
public class AuthRateLimitService {

    private static final int CLEANUP_OPERATION_INTERVAL = 256;

    private final boolean enabled;
    private volatile int maxAttempts;
    private volatile long windowSeconds;
    private volatile int maxKeys;
    private volatile Clock clock = Clock.systemUTC();

    private final ConcurrentHashMap<String, RateLimitBucket> attemptsByKey = new ConcurrentHashMap<>();
    private final AtomicLong operationCounter = new AtomicLong(0);
    private final AtomicBoolean cleanupInProgress = new AtomicBoolean(false);
    private final Object evictionLock = new Object();

    public AuthRateLimitService(
            boolean enabled,
            int maxAttempts,
            long windowSeconds
    ) {
        this(enabled, maxAttempts, windowSeconds, 10_000);
    }

    @Autowired
    public AuthRateLimitService(
            @Value("${app.security.rate-limit.enabled:true}") boolean enabled,
            @Value("${app.security.rate-limit.max-attempts:20}") int maxAttempts,
            @Value("${app.security.rate-limit.window-seconds:60}") long windowSeconds,
            @Value("${app.security.rate-limit.max-keys:10000}") int maxKeys
    ) {
        this.enabled = enabled;
        this.maxAttempts = Math.max(1, maxAttempts);
        this.windowSeconds = Math.max(1, windowSeconds);
        this.maxKeys = Math.max(1, maxKeys);
    }

    public boolean tryConsume(String key) {
        if (!enabled) {
            return true;
        }
        String safeKey = (key == null || key.isBlank()) ? "unknown" : key;
        long nowMillis = clock.millis();
        long windowMillis = windowSeconds * 1000L;

        if ((operationCounter.incrementAndGet() & (CLEANUP_OPERATION_INTERVAL - 1L)) == 0L) {
            cleanupExpired(nowMillis, windowMillis);
        }

        RateLimitBucket bucket = attemptsByKey.get(safeKey);
        if (bucket == null) {
            enforceCapacityForNewKey(nowMillis, windowMillis);
            bucket = attemptsByKey.computeIfAbsent(safeKey, k -> new RateLimitBucket(nowMillis));
        }

        synchronized (bucket) {
            bucket.lastSeenMillis = nowMillis;
            pruneExpiredTimestamps(bucket, nowMillis, windowMillis);
            if (bucket.timestamps.size() >= maxAttempts) {
                return false;
            }
            bucket.timestamps.addLast(nowMillis);
            return true;
        }
    }

    public int cleanupExpiredEntries() {
        return cleanupExpired(clock.millis(), windowSeconds * 1000L);
    }

    public int getTrackedKeyCount() {
        return attemptsByKey.size();
    }

    public int getMaxKeys() {
        return maxKeys;
    }

    public long getWindowSeconds() {
        return windowSeconds;
    }

    public void configureForTest(int maxAttempts, long windowSeconds) {
        configureForTest(maxAttempts, windowSeconds, 10_000, Clock.systemUTC());
    }

    public void configureForTest(int maxAttempts, long windowSeconds, int maxKeys, Clock clock) {
        this.maxAttempts = Math.max(1, maxAttempts);
        this.windowSeconds = Math.max(1, windowSeconds);
        this.maxKeys = Math.max(1, maxKeys);
        this.clock = clock != null ? clock : Clock.systemUTC();
        this.attemptsByKey.clear();
        this.operationCounter.set(0);
    }

    public void reset() {
        this.attemptsByKey.clear();
        this.operationCounter.set(0);
    }

    private void enforceCapacityForNewKey(long nowMillis, long windowMillis) {
        if (attemptsByKey.size() < maxKeys) {
            return;
        }
        cleanupExpired(nowMillis, windowMillis);
        if (attemptsByKey.size() < maxKeys) {
            return;
        }
        synchronized (evictionLock) {
            cleanupExpired(nowMillis, windowMillis);
            while (attemptsByKey.size() >= maxKeys) {
                Map.Entry<String, RateLimitBucket> oldest = attemptsByKey.entrySet().stream()
                        .min(Comparator.comparingLong(e -> e.getValue().lastSeenMillis))
                        .orElse(null);
                if (oldest == null) {
                    break;
                }
                attemptsByKey.remove(oldest.getKey(), oldest.getValue());
            }
        }
    }

    private int cleanupExpired(long nowMillis, long windowMillis) {
        if (!cleanupInProgress.compareAndSet(false, true)) {
            return 0;
        }
        int removed = 0;
        try {
            for (Map.Entry<String, RateLimitBucket> entry : attemptsByKey.entrySet()) {
                RateLimitBucket bucket = entry.getValue();
                if ((nowMillis - bucket.lastSeenMillis) < windowMillis) {
                    continue;
                }
                synchronized (bucket) {
                    if ((nowMillis - bucket.lastSeenMillis) >= windowMillis) {
                        pruneExpiredTimestamps(bucket, nowMillis, windowMillis);
                        if (bucket.timestamps.isEmpty() && attemptsByKey.remove(entry.getKey(), bucket)) {
                            removed++;
                        }
                    }
                }
            }
            return removed;
        } finally {
            cleanupInProgress.set(false);
        }
    }

    private static void pruneExpiredTimestamps(RateLimitBucket bucket, long nowMillis, long windowMillis) {
        while (!bucket.timestamps.isEmpty() && (nowMillis - bucket.timestamps.peekFirst()) >= windowMillis) {
            bucket.timestamps.pollFirst();
        }
    }

    private static final class RateLimitBucket {
        final Deque<Long> timestamps = new ArrayDeque<>();
        volatile long lastSeenMillis;

        RateLimitBucket(long createdMillis) {
            this.lastSeenMillis = createdMillis;
        }
    }
}
