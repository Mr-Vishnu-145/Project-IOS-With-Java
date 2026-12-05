package com.dailymoodjournal.service;

import com.dailymoodjournal.dto.AuthLoginRequest;
import com.dailymoodjournal.dto.AuthRegisterRequest;
import com.dailymoodjournal.dto.AuthResponse;
import com.dailymoodjournal.dto.UserProfileResponse;
import com.dailymoodjournal.exception.ConflictException;
import com.dailymoodjournal.exception.ForbiddenException;
import com.dailymoodjournal.exception.UnauthorizedException;
import com.dailymoodjournal.model.AccountStatus;
import com.dailymoodjournal.model.AppUser;
import com.dailymoodjournal.model.RevokedToken;
import com.dailymoodjournal.model.Role;
import com.dailymoodjournal.repository.AppUserRepository;
import com.dailymoodjournal.repository.RevokedTokenRepository;
import com.dailymoodjournal.security.AuthenticatedUser;
import com.dailymoodjournal.security.JwtService;
import java.time.Instant;
import org.springframework.security.crypto.password.PasswordEncoder;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

@Service
public class AuthService {

    private final AppUserRepository userRepository;
    private final RevokedTokenRepository revokedTokenRepository;
    private final PasswordEncoder passwordEncoder;
    private final JwtService jwtService;
    private final AuditLogService auditLogService;

    public AuthService(
            AppUserRepository userRepository,
            RevokedTokenRepository revokedTokenRepository,
            PasswordEncoder passwordEncoder,
            JwtService jwtService,
            AuditLogService auditLogService
    ) {
        this.userRepository = userRepository;
        this.revokedTokenRepository = revokedTokenRepository;
        this.passwordEncoder = passwordEncoder;
        this.jwtService = jwtService;
        this.auditLogService = auditLogService;
    }

    @Transactional
    public AuthResponse register(AuthRegisterRequest request) {
        String normalizedEmail = request.email().trim().toLowerCase();
        if (userRepository.existsByEmailIgnoreCase(normalizedEmail)) {
            throw new ConflictException("An account with this email already exists.");
        }

        // Public registration can NEVER assign ADMIN privileges
        AppUser user = new AppUser(
                normalizedEmail,
                request.displayName().trim(),
                passwordEncoder.encode(request.password()),
                Role.USER,
                AccountStatus.ACTIVE
        );
        user.setLastLoginAt(Instant.now());
        AppUser saved = userRepository.save(user);

        JwtService.IssuedToken issued = jwtService.issueToken(saved);
        return new AuthResponse(
                issued.token(),
                "Bearer",
                issued.expiresAt(),
                UserProfileResponse.fromEntity(saved)
        );
    }

    @Transactional
    public AuthResponse login(AuthLoginRequest request) {
        String normalizedEmail = request.email().trim().toLowerCase();
        AppUser user = userRepository.findByEmailIgnoreCase(normalizedEmail)
                .orElseThrow(() -> new UnauthorizedException("Invalid email or password."));

        if (!passwordEncoder.matches(request.password(), user.getPasswordHash())) {
            throw new UnauthorizedException("Invalid email or password.");
        }

        if (user.getStatus() == AccountStatus.SUSPENDED) {
            throw new ForbiddenException("This account is suspended. Please contact an administrator.");
        }

        Instant now = Instant.now();
        user.setLastLoginAt(now);
        user.setUpdatedAt(now);
        AppUser saved = userRepository.save(user);

        if (saved.getRole() == Role.ADMIN) {
            auditLogService.record(
                    saved.getId(),
                    saved.getEmail(),
                    "ADMIN_LOGIN",
                    "SESSION",
                    saved.getId(),
                    "SUCCESS",
                    "Administrator signed in"
            );
        }

        JwtService.IssuedToken issued = jwtService.issueToken(saved);
        return new AuthResponse(
                issued.token(),
                "Bearer",
                issued.expiresAt(),
                UserProfileResponse.fromEntity(saved)
        );
    }

    @Transactional
    public void logout(AuthenticatedUser currentUser) {
        if (currentUser == null || currentUser.tokenId() == null) {
            return;
        }
        if (!revokedTokenRepository.existsByTokenId(currentUser.tokenId())) {
            revokedTokenRepository.save(new RevokedToken(currentUser.tokenId(), currentUser.expiresAt()));
        }
        revokedTokenRepository.deleteExpiredBefore(Instant.now());

        if (currentUser.role() == Role.ADMIN) {
            auditLogService.record(
                    currentUser.userId(),
                    currentUser.email(),
                    "ADMIN_LOGOUT",
                    "SESSION",
                    currentUser.userId(),
                    "SUCCESS",
                    "Administrator signed out"
            );
        }
    }

    @Transactional(readOnly = true)
    public UserProfileResponse getProfile(AuthenticatedUser currentUser) {
        AppUser user = userRepository.findById(currentUser.userId())
                .orElseThrow(() -> new UnauthorizedException("User account no longer exists."));
        if (user.getStatus() == AccountStatus.SUSPENDED) {
            throw new UnauthorizedException("Account is suspended.");
        }
        return UserProfileResponse.fromEntity(user);
    }
}

