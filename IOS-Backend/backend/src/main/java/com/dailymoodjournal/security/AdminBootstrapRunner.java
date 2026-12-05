package com.dailymoodjournal.security;

import com.dailymoodjournal.model.AccountStatus;
import com.dailymoodjournal.model.AppUser;
import com.dailymoodjournal.model.Role;
import com.dailymoodjournal.repository.AppUserRepository;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.boot.CommandLineRunner;
import org.springframework.security.crypto.password.PasswordEncoder;
import org.springframework.stereotype.Component;

@Component
public class AdminBootstrapRunner implements CommandLineRunner {

    private static final Logger log = LoggerFactory.getLogger(AdminBootstrapRunner.class);

    private final AppUserRepository userRepository;
    private final PasswordEncoder passwordEncoder;
    private final String bootstrapEmail;
    private final String bootstrapDisplayName;
    private final String bootstrapPassword;

    public AdminBootstrapRunner(
            AppUserRepository userRepository,
            PasswordEncoder passwordEncoder,
            @Value("${app.security.admin-bootstrap.email:}") String bootstrapEmail,
            @Value("${app.security.admin-bootstrap.display-name:Platform Administrator}") String bootstrapDisplayName,
            @Value("${app.security.admin-bootstrap.password:}") String bootstrapPassword
    ) {
        this.userRepository = userRepository;
        this.passwordEncoder = passwordEncoder;
        this.bootstrapEmail = bootstrapEmail;
        this.bootstrapDisplayName = bootstrapDisplayName;
        this.bootstrapPassword = bootstrapPassword;
    }

    @Override
    public void run(String... args) {
        if (bootstrapEmail == null || bootstrapEmail.isBlank()
                || bootstrapPassword == null || bootstrapPassword.isBlank()) {
            return;
        }
        String normalizedEmail = bootstrapEmail.trim().toLowerCase();
        if (userRepository.existsByEmailIgnoreCase(normalizedEmail)) {
            return;
        }
        if (bootstrapPassword.length() < 10) {
            log.warn("Skipped admin bootstrap for {}: password must be at least 10 characters.", normalizedEmail);
            return;
        }

        String displayName = (bootstrapDisplayName == null || bootstrapDisplayName.isBlank())
                ? "Platform Administrator"
                : bootstrapDisplayName.trim();
        AppUser admin = new AppUser(
                normalizedEmail,
                displayName,
                passwordEncoder.encode(bootstrapPassword),
                Role.ADMIN,
                AccountStatus.ACTIVE
        );
        userRepository.save(admin);
        log.info("Bootstrapped initial administrator account for {}", normalizedEmail);
    }
}

