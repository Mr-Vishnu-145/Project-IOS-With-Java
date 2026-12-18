package com.dailymoodjournal.repository;

import com.dailymoodjournal.model.UserPasskey;
import java.util.List;
import java.util.Optional;
import org.springframework.data.jpa.repository.JpaRepository;

public interface UserPasskeyRepository extends JpaRepository<UserPasskey, String> {

    Optional<UserPasskey> findByCredentialId(String credentialId);

    Optional<UserPasskey> findByIdAndUserId(String id, String userId);

    List<UserPasskey> findByUserIdOrderByCreatedAtAsc(String userId);

    long countByUserId(String userId);

    void deleteByUserId(String userId);
}
