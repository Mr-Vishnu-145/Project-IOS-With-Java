package com.dailymoodjournal.service;

import com.dailymoodjournal.dto.AuthLoginRequest;
import com.dailymoodjournal.dto.AuthRegisterRequest;
import com.dailymoodjournal.dto.AuthResponse;
import com.dailymoodjournal.dto.ForgotPasswordRequest;
import com.dailymoodjournal.dto.GenericMessageResponse;
import com.dailymoodjournal.dto.ResetPasswordRequest;
import com.dailymoodjournal.dto.UserProfileResponse;
import com.dailymoodjournal.exception.ConflictException;
import com.dailymoodjournal.exception.ForbiddenException;
import com.dailymoodjournal.exception.ServiceUnavailableException;
import com.dailymoodjournal.exception.UnauthorizedException;
import com.dailymoodjournal.exception.ValidationException;
import com.dailymoodjournal.model.AccountStatus;
import com.dailymoodjournal.model.AppUser;
import com.dailymoodjournal.model.PasswordResetToken;
import com.dailymoodjournal.model.RefreshToken;
import com.dailymoodjournal.model.RevokedToken;
import com.dailymoodjournal.model.Role;
import com.dailymoodjournal.repository.AppUserRepository;
import com.dailymoodjournal.repository.PasswordResetTokenRepository;
import com.dailymoodjournal.repository.RefreshTokenRepository;
import com.dailymoodjournal.repository.RevokedTokenRepository;
import com.dailymoodjournal.security.AuthenticatedUser;
import com.dailymoodjournal.security.JwtService;
import com.dailymoodjournal.security.TokenHashingService;
import java.time.Instant;
import java.util.Optional;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.security.crypto.password.PasswordEncoder;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

@Service
public class AuthService {

    private static final String GENERIC_FORGOT_PASSWORD_MESSAGE =
            "If an account with that email address exists, password reset instructions have been sent.";

    private final AppUserRepository userRepository;
    private final RevokedTokenRepository revokedTokenRepository;
    private final RefreshTokenRepository refreshTokenRepository;
    private final PasswordResetTokenRepository passwordResetTokenRepository;
    private final PasswordEncoder passwordEncoder;
    private final JwtService jwtService;
    private final TokenHashingService tokenHashingService;
    private final EmailDeliveryService emailDeliveryService;
    private final AuditLogService auditLogService;
    private final long refreshExpirationSeconds;
    private final long resetTokenExpirationSeconds;

    public AuthService(
            AppUserRepository userRepository,
            RevokedTokenRepository revokedTokenRepository,
            RefreshTokenRepository refreshTokenRepository,
            PasswordResetTokenRepository passwordResetTokenRepository,
            PasswordEncoder passwordEncoder,
            JwtService jwtService,
            TokenHashingService tokenHashingService,
            EmailDeliveryService emailDeliveryService,
            AuditLogService auditLogService,
            @Value("${app.security.refresh-expiration-seconds:2592000}") long refreshExpirationSeconds,
            @Value("${app.security.reset-token-expiration-seconds:900}") long resetTokenExpirationSeconds
    ) {
        this.userRepository = userRepository;
        this.revokedTokenRepository = revokedTokenRepository;
        this.refreshTokenRepository = refreshTokenRepository;
        this.passwordResetTokenRepository = passwordResetTokenRepository;
        this.passwordEncoder = passwordEncoder;
        this.jwtService = jwtService;
        this.tokenHashingService = tokenHashingService;
        this.emailDeliveryService = emailDeliveryService;
        this.auditLogService = auditLogService;
        this.refreshExpirationSeconds = Math.max(300, refreshExpirationSeconds);
        this.resetTokenExpirationSeconds = Math.max(120, resetTokenExpirationSeconds);
    }

    @Transactional
    public AuthResponse register(AuthRegisterRequest request) {
        String normalizedEmail = request.email().trim().toLowerCase();
        String displayName = request.displayName().trim();
        if (displayName.length() < 2) {
            throw new ValidationException("Display name must be at least 2 characters.");
        }
        validatePasswordStrength(request.password());

        if (userRepository.existsByEmailIgnoreCase(normalizedEmail)) {
            throw new ConflictException("An account with this email already exists.");
        }

        // Public signup can NEVER assign ADMIN privileges
        AppUser user = new AppUser(
                normalizedEmail,
                displayName,
                passwordEncoder.encode(request.password()),
                Role.USER,
                AccountStatus.ACTIVE
        );
        Instant now = Instant.now();
        user.setLastLoginAt(now);
        AppUser saved = userRepository.save(user);

        return issueSessionResponse(saved);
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

        return issueSessionResponse(saved);
    }

    @Transactional(noRollbackFor = UnauthorizedException.class)
    public AuthResponse refresh(String rawRefreshToken) {
        if (rawRefreshToken == null || rawRefreshToken.isBlank()) {
            throw new UnauthorizedException("Refresh token is missing or invalid.");
        }

        Instant now = Instant.now();
        String tokenHash = tokenHashingService.sha256Hex(rawRefreshToken);
        RefreshToken stored = refreshTokenRepository.findByTokenHash(tokenHash)
                .orElseThrow(() -> new UnauthorizedException("Refresh session is invalid or expired."));

        if (stored.getRevokedAt() != null) {
            // Replay of an already-rotated refresh token: revoke all active sessions for safety
            refreshTokenRepository.revokeAllActiveForUser(stored.getUserId(), now);
            throw new UnauthorizedException("Refresh session has already been used or revoked. Please sign in again.");
        }
        if (!stored.isActive(now)) {
            throw new UnauthorizedException("Refresh session has expired. Please sign in again.");
        }

        AppUser user = userRepository.findById(stored.getUserId())
                .orElseThrow(() -> new UnauthorizedException("User account no longer exists."));
        if (user.getStatus() == AccountStatus.SUSPENDED) {
            refreshTokenRepository.revokeAllActiveForUser(user.getId(), now);
            throw new UnauthorizedException("Account is suspended.");
        }

        // Rotate single-use refresh token
        stored.setRevokedAt(now);
        refreshTokenRepository.save(stored);
        refreshTokenRepository.deleteExpiredBefore(now);

        return issueSessionResponse(user);
    }

    @Transactional
    public void logout(AuthenticatedUser currentUser, String rawRefreshToken) {
        Instant now = Instant.now();
        if (currentUser != null && currentUser.tokenId() != null) {
            if (!revokedTokenRepository.existsByTokenId(currentUser.tokenId())) {
                revokedTokenRepository.save(new RevokedToken(currentUser.tokenId(), currentUser.expiresAt()));
            }
        }
        revokedTokenRepository.deleteExpiredBefore(now);

        if (rawRefreshToken != null && !rawRefreshToken.isBlank()) {
            String hash = tokenHashingService.sha256Hex(rawRefreshToken);
            refreshTokenRepository.findByTokenHash(hash).ifPresent(token -> {
                if (token.getRevokedAt() == null) {
                    token.setRevokedAt(now);
                    refreshTokenRepository.save(token);
                }
            });
        } else if (currentUser != null) {
            refreshTokenRepository.revokeAllActiveForUser(currentUser.userId(), now);
        }

        if (currentUser != null && currentUser.role() == Role.ADMIN) {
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

    @Transactional
    public GenericMessageResponse forgotPassword(ForgotPasswordRequest request) {
        if (!emailDeliveryService.isConfigured()) {
            throw new ServiceUnavailableException(
                    "Password recovery email delivery is not configured on this server. " +
                    "Set SMTP_HOST, SMTP_PORT, SMTP_USERNAME, SMTP_PASSWORD, and APP_MAIL_FROM."
            );
        }

        String normalizedEmail = request.email().trim().toLowerCase();
        Instant now = Instant.now();
        passwordResetTokenRepository.deleteExpiredBefore(now);

        Optional<AppUser> maybeUser = userRepository.findByEmailIgnoreCase(normalizedEmail);
        if (maybeUser.isPresent()) {
            AppUser user = maybeUser.get();
            if (user.getStatus() == AccountStatus.ACTIVE) {
                passwordResetTokenRepository.invalidateUnusedForUser(user.getId(), now);
                String rawResetToken = tokenHashingService.generateOpaqueToken(24);
                String tokenHash = tokenHashingService.sha256Hex(rawResetToken);
                Instant expiresAt = now.plusSeconds(resetTokenExpirationSeconds);
                passwordResetTokenRepository.save(new PasswordResetToken(user.getId(), tokenHash, expiresAt));
                emailDeliveryService.sendPasswordResetEmail(user.getEmail(), user.getDisplayName(), rawResetToken, expiresAt);
            }
        }

        // Generic response avoids disclosing whether an email address is registered
        return new GenericMessageResponse(GENERIC_FORGOT_PASSWORD_MESSAGE);
    }

    @Transactional
    public GenericMessageResponse resetPassword(ResetPasswordRequest request) {
        validatePasswordStrength(request.newPassword());

        Instant now = Instant.now();
        String tokenHash = tokenHashingService.sha256Hex(request.token());
        PasswordResetToken resetToken = passwordResetTokenRepository.findByTokenHash(tokenHash)
                .orElseThrow(() -> new ValidationException("Reset token is invalid or has expired."));

        if (!resetToken.isValidAt(now)) {
            throw new ValidationException("Reset token is invalid or has expired.");
        }

        AppUser user = userRepository.findById(resetToken.getUserId())
                .orElseThrow(() -> new ValidationException("Reset token is invalid or has expired."));
        if (user.getStatus() == AccountStatus.SUSPENDED) {
            throw new ForbiddenException("This account is suspended. Please contact an administrator.");
        }

        // Single-use invalidation + session revocation
        resetToken.setUsedAt(now);
        passwordResetTokenRepository.save(resetToken);
        passwordResetTokenRepository.invalidateUnusedForUser(user.getId(), now);

        user.setPasswordHash(passwordEncoder.encode(request.newPassword()));
        user.setUpdatedAt(now);
        userRepository.save(user);

        refreshTokenRepository.revokeAllActiveForUser(user.getId(), now);

        return new GenericMessageResponse("Password has been updated. Please sign in with your new password.");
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

    public static void validatePasswordStrength(String password) {
        if (password == null || password.length() < 8 || password.length() > 100) {
            throw new ValidationException("Password must be between 8 and 100 characters.");
        }
        boolean hasUpper = password.chars().anyMatch(Character::isUpperCase);
        boolean hasLower = password.chars().anyMatch(Character::isLowerCase);
        boolean hasDigit = password.chars().anyMatch(Character::isDigit);
        if (!hasUpper || !hasLower || !hasDigit) {
            throw new ValidationException(
                    "Password must include at least one uppercase letter, one lowercase letter, and one number."
            );
        }
    }

    private AuthResponse issueSessionResponse(AppUser user) {
        JwtService.IssuedToken issued = jwtService.issueToken(user);
        String rawRefreshToken = tokenHashingService.generateOpaqueToken(32);
        Instant refreshExpiresAt = Instant.now().plusSeconds(refreshExpirationSeconds);
        RefreshToken refreshEntity = new RefreshToken(
                user.getId(),
                tokenHashingService.sha256Hex(rawRefreshToken),
                refreshExpiresAt
        );
        refreshTokenRepository.save(refreshEntity);

        return new AuthResponse(
                issued.token(),
                "Bearer",
                issued.expiresAt(),
                UserProfileResponse.fromEntity(user),
                rawRefreshToken,
                refreshExpiresAt
        );
    }
}
