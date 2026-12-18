package com.dailymoodjournal.repository;

import com.dailymoodjournal.model.AuthProviderType;
import com.dailymoodjournal.model.UserAuthProvider;
import java.util.List;
import java.util.Optional;
import org.springframework.data.jpa.repository.JpaRepository;

public interface UserAuthProviderRepository extends JpaRepository<UserAuthProvider, String> {

    Optional<UserAuthProvider> findByProviderAndProviderSubject(AuthProviderType provider, String providerSubject);

    Optional<UserAuthProvider> findByUserIdAndProvider(String userId, AuthProviderType provider);

    List<UserAuthProvider> findByUserIdOrderByCreatedAtAsc(String userId);

    long countByUserId(String userId);

    void deleteByUserId(String userId);
}
