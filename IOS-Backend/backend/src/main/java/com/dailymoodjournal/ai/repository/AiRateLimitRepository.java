package com.dailymoodjournal.ai.repository;

import com.dailymoodjournal.ai.model.AiRateLimitBucket;
import jakarta.persistence.LockModeType;
import java.time.Instant;
import java.util.Optional;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Lock;
import org.springframework.data.jpa.repository.Modifying;
import org.springframework.data.jpa.repository.Query;
import org.springframework.data.repository.query.Param;

public interface AiRateLimitRepository extends JpaRepository<AiRateLimitBucket, String> {

    @Lock(LockModeType.PESSIMISTIC_WRITE)
    @Query("SELECT b FROM AiRateLimitBucket b WHERE b.rateKey = :rateKey")
    Optional<AiRateLimitBucket> findByRateKeyForUpdate(@Param("rateKey") String rateKey);

    @Modifying
    @Query("DELETE FROM AiRateLimitBucket b WHERE b.windowStart < :cutoff")
    int deleteExpiredBefore(@Param("cutoff") Instant cutoff);
}
