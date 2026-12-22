package com.dailymoodjournal.repository;

import com.dailymoodjournal.model.AccountStatus;
import com.dailymoodjournal.model.AppUser;
import com.dailymoodjournal.model.Role;
import java.util.Optional;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.JpaSpecificationExecutor;
import org.springframework.data.jpa.repository.Query;
import org.springframework.data.repository.query.Param;

public interface AppUserRepository extends JpaRepository<AppUser, String>, JpaSpecificationExecutor<AppUser> {

    Optional<AppUser> findByEmailIgnoreCase(String email);

    Optional<AppUser> findByFirebaseUid(String firebaseUid);

    Optional<AppUser> findByPhoneNumber(String phoneNumber);

    /**
     * Verifies both active account status and token non-revocation in a single database round-trip
     * so remote PostgreSQL latency does not double per authenticated request.
     */
    @Query("""
            SELECT u FROM AppUser u
            WHERE u.id = :userId
              AND u.status = :requiredStatus
              AND u.tokenVersion = :tokenVersion
              AND NOT EXISTS (
                  SELECT 1 FROM RevokedToken rt WHERE rt.tokenId = :tokenId
              )
            """)
    Optional<AppUser> findByIdAndStatusAndTokenVersionIfNotRevoked(
            @Param("userId") String userId,
            @Param("requiredStatus") AccountStatus requiredStatus,
            @Param("tokenId") String tokenId,
            @Param("tokenVersion") int tokenVersion
    );

    @Query("""
            SELECT u FROM AppUser u
            WHERE u.id = :userId
              AND u.status = :requiredStatus
              AND NOT EXISTS (
                  SELECT 1 FROM RevokedToken rt WHERE rt.tokenId = :tokenId
              )
            """)
    Optional<AppUser> findByIdAndStatusIfTokenNotRevoked(
            @Param("userId") String userId,
            @Param("requiredStatus") AccountStatus requiredStatus,
            @Param("tokenId") String tokenId
    );

    boolean existsByEmailIgnoreCase(String email);

    long countByStatus(AccountStatus status);

    long countByRole(Role role);
}
