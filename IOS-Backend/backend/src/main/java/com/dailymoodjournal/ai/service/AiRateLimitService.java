package com.dailymoodjournal.ai.service;

import com.dailymoodjournal.ai.config.DifyProperties;
import com.dailymoodjournal.ai.model.AiRateLimitBucket;
import com.dailymoodjournal.ai.repository.AiRateLimitRepository;
import com.dailymoodjournal.exception.TooManyRequestsException;
import java.time.Clock;
import java.time.Instant;
import java.util.concurrent.atomic.AtomicLong;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.dao.DataIntegrityViolationException;
import org.springframework.stereotype.Service;
import org.springframework.transaction.PlatformTransactionManager;
import org.springframework.transaction.TransactionDefinition;
import org.springframework.transaction.support.TransactionTemplate;

/**
 * Shared PostgreSQL-backed per-user AI rate limiter so limits apply consistently across
 * multiple Render instances without external paid infrastructure.
 */
@Service
public class AiRateLimitService {

    private static final int CLEANUP_INTERVAL = 64;

    private final AiRateLimitRepository rateLimitRepository;
    private final DifyProperties properties;
    private final TransactionTemplate transactionTemplate;
    private final AtomicLong operationCounter = new AtomicLong(0);
    private volatile Clock clock = Clock.systemUTC();

    @Autowired
    public AiRateLimitService(
            AiRateLimitRepository rateLimitRepository,
            DifyProperties properties,
            PlatformTransactionManager transactionManager
    ) {
        this.rateLimitRepository = rateLimitRepository;
        this.properties = properties;
        this.transactionTemplate = new TransactionTemplate(transactionManager);
        this.transactionTemplate.setPropagationBehavior(TransactionDefinition.PROPAGATION_REQUIRES_NEW);
    }

    public void checkAndConsumeOrThrow(String userId, String scope) {
        String key = scope + ":" + userId;
        int maxRequests = Math.max(1, properties.getRateLimit().getMaxRequests());
        long windowSeconds = Math.max(1L, properties.getRateLimit().getWindowSeconds());

        boolean allowed = consumeWithRetry(key, maxRequests, windowSeconds);
        if (!allowed) {
            throw new TooManyRequestsException(
                    "AI rate limit exceeded (" + maxRequests + " requests per " + windowSeconds + " seconds). Please wait before trying again.");
        }
    }

    public void setClockForTest(Clock clock) {
        this.clock = clock != null ? clock : Clock.systemUTC();
    }

    private boolean consumeWithRetry(String key, int maxRequests, long windowSeconds) {
        for (int attempt = 0; attempt < 2; attempt++) {
            try {
                Boolean result = transactionTemplate.execute(status -> consumeInsideTransaction(key, maxRequests, windowSeconds));
                return Boolean.TRUE.equals(result);
            } catch (DataIntegrityViolationException concurrentInsert) {
                // Retry once if another instance inserted the bucket row concurrently
            }
        }
        return false;
    }

    private boolean consumeInsideTransaction(String key, int maxRequests, long windowSeconds) {
        Instant now = clock.instant();
        Instant windowCutoff = now.minusSeconds(windowSeconds);

        if ((operationCounter.incrementAndGet() & (CLEANUP_INTERVAL - 1L)) == 0L) {
            rateLimitRepository.deleteExpiredBefore(now.minusSeconds(Math.max(windowSeconds * 2L, 300L)));
        }

        AiRateLimitBucket bucket = rateLimitRepository.findByRateKeyForUpdate(key).orElse(null);
        if (bucket == null) {
            rateLimitRepository.saveAndFlush(new AiRateLimitBucket(key, now, 1, now));
            return true;
        }

        if (bucket.getWindowStart().isBefore(windowCutoff)) {
            bucket.setWindowStart(now);
            bucket.setRequestCount(1);
            bucket.setUpdatedAt(now);
            rateLimitRepository.save(bucket);
            return true;
        }

        if (bucket.getRequestCount() >= maxRequests) {
            return false;
        }

        bucket.setRequestCount(bucket.getRequestCount() + 1);
        bucket.setUpdatedAt(now);
        rateLimitRepository.save(bucket);
        return true;
    }
}
