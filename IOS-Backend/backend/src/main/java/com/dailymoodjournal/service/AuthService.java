package com.dailymoodjournal.service;

import com.dailymoodjournal.dto.AuthLoginRequest;
import com.dailymoodjournal.dto.AuthRegisterRequest;
import com.dailymoodjournal.dto.AuthResponse;
import com.dailymoodjournal.dto.FirebaseAuthRequest;
import com.dailymoodjournal.dto.ForgotPasswordRequest;
import com.dailymoodjournal.dto.GenericMessageResponse;
import com.dailymoodjournal.dto.LinkProviderRequest;
import com.dailymoodjournal.dto.PasskeyRegistrationRequest;
import com.dailymoodjournal.dto.ResetPasswordRequest;
import com.dailymoodjournal.dto.UserAuthProviderDto;
import com.dailymoodjournal.dto.UserPasskeyDto;
import com.dailymoodjournal.dto.UserProfileResponse;
import com.dailymoodjournal.exception.ConflictException;
import com.dailymoodjournal.exception.ForbiddenException;
import com.dailymoodjournal.exception.ResourceNotFoundException;
import com.dailymoodjournal.exception.ServiceUnavailableException;
import com.dailymoodjournal.exception.UnauthorizedException;
import com.dailymoodjournal.exception.ValidationException;
import com.dailymoodjournal.model.AccountStatus;
import com.dailymoodjournal.model.AppUser;
import com.dailymoodjournal.model.AuthProviderType;
import com.dailymoodjournal.model.PasswordResetToken;
import com.dailymoodjournal.model.RefreshToken;
import com.dailymoodjournal.model.RevokedToken;
import com.dailymoodjournal.model.Role;
import com.dailymoodjournal.model.UserAuthProvider;
import com.dailymoodjournal.model.UserPasskey;
import com.dailymoodjournal.repository.AppUserRepository;
import com.dailymoodjournal.repository.PasswordResetTokenRepository;
import com.dailymoodjournal.repository.RefreshTokenRepository;
import com.dailymoodjournal.repository.RevokedTokenRepository;
import com.dailymoodjournal.repository.UserAuthProviderRepository;
import com.dailymoodjournal.repository.UserPasskeyRepository;
import com.dailymoodjournal.security.AuthenticatedUser;
import com.dailymoodjournal.security.FirebaseTokenVerifier;
import com.dailymoodjournal.security.JwtService;
import com.dailymoodjournal.security.TokenHashingService;
import java.time.Duration;
import java.time.Instant;
import java.util.List;
import java.util.Optional;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.dao.DataIntegrityViolationException;
import org.springframework.security.crypto.password.PasswordEncoder;
import org.springframework.stereotype.Service;
import org.springframework.transaction.PlatformTransactionManager;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.transaction.support.TransactionTemplate;

@Service
public class AuthService {

    private static final String GENERIC_FORGOT_PASSWORD_MESSAGE =
            "If an account with that email address exists, password reset instructions have been sent.";
    private static final Duration RECENT_AUTH_WINDOW = Duration.ofMinutes(15);

    private final AppUserRepository userRepository;
    private final UserAuthProviderRepository authProviderRepository;
    private final UserPasskeyRepository passkeyRepository;
    private final RevokedTokenRepository revokedTokenRepository;
    private final RefreshTokenRepository refreshTokenRepository;
    private final PasswordResetTokenRepository passwordResetTokenRepository;
    private final PasswordEncoder passwordEncoder;
    private final JwtService jwtService;
    private final TokenHashingService tokenHashingService;
    private final EmailDeliveryService emailDeliveryService;
    private final AuditLogService auditLogService;
    private final FirebaseTokenVerifier firebaseTokenVerifier;
    private final TransactionTemplate transactionTemplate;
    private final long refreshExpirationSeconds;
    private final long resetTokenExpirationSeconds;

    public AuthService(
            AppUserRepository userRepository,
            UserAuthProviderRepository authProviderRepository,
            UserPasskeyRepository passkeyRepository,
            RevokedTokenRepository revokedTokenRepository,
            RefreshTokenRepository refreshTokenRepository,
            PasswordResetTokenRepository passwordResetTokenRepository,
            PasswordEncoder passwordEncoder,
            JwtService jwtService,
            TokenHashingService tokenHashingService,
            EmailDeliveryService emailDeliveryService,
            AuditLogService auditLogService,
            FirebaseTokenVerifier firebaseTokenVerifier,
            PlatformTransactionManager transactionManager,
            @Value("${app.security.refresh-expiration-seconds:2592000}") long refreshExpirationSeconds,
            @Value("${app.security.reset-token-expiration-seconds:900}") long resetTokenExpirationSeconds
    ) {
        this.userRepository = userRepository;
        this.authProviderRepository = authProviderRepository;
        this.passkeyRepository = passkeyRepository;
        this.revokedTokenRepository = revokedTokenRepository;
        this.refreshTokenRepository = refreshTokenRepository;
        this.passwordResetTokenRepository = passwordResetTokenRepository;
        this.passwordEncoder = passwordEncoder;
        this.jwtService = jwtService;
        this.tokenHashingService = tokenHashingService;
        this.emailDeliveryService = emailDeliveryService;
        this.auditLogService = auditLogService;
        this.firebaseTokenVerifier = firebaseTokenVerifier;
        this.transactionTemplate = new TransactionTemplate(transactionManager);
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
        authProviderRepository.save(new UserAuthProvider(
                saved.getId(),
                AuthProviderType.PASSWORD,
                saved.getId(),
                saved.getEmail()
        ));

        return issueSessionResponse(saved);
    }

    @Transactional
    public AuthResponse login(AuthLoginRequest request) {
        String normalizedEmail = request.email().trim().toLowerCase();
        AppUser user = userRepository.findByEmailIgnoreCase(normalizedEmail)
                .orElseThrow(() -> new UnauthorizedException("Invalid email or password."));

        if (user.getPasswordHash() == null || !passwordEncoder.matches(request.password(), user.getPasswordHash())) {
            throw new UnauthorizedException("Invalid email or password.");
        }

        ensureUserActiveForLogin(user);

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

    public AuthResponse loginWithFirebase(FirebaseAuthRequest request) {
        FirebaseTokenVerifier.VerifiedFirebaseIdentity identity =
                firebaseTokenVerifier.verifyIdToken(request.idToken());

        try {
            return transactionTemplate.execute(status -> loginOrProvisionFirebaseUser(identity));
        } catch (DataIntegrityViolationException raceEx) {
            // Retry once in a fresh transaction in case of concurrent first-time sign-in
            return transactionTemplate.execute(status -> loginExistingFirebaseUserAfterRace(identity));
        }
    }

    private AuthResponse loginOrProvisionFirebaseUser(FirebaseTokenVerifier.VerifiedFirebaseIdentity identity) {
        Instant now = Instant.now();
        Optional<UserAuthProvider> existingProvider = authProviderRepository
                .findByProviderAndProviderSubject(identity.provider(), identity.providerSubject());

        AppUser user;
        if (existingProvider.isPresent()) {
            UserAuthProvider providerLink = existingProvider.get();
            user = userRepository.findById(providerLink.getUserId())
                    .orElseThrow(() -> new UnauthorizedException("User account no longer exists."));
            ensureUserActiveForLogin(user);
            bindFirebaseUidSafely(user, identity.uid());
            if (identity.email() != null && !identity.email().isBlank()) {
                providerLink.setProviderEmail(identity.email());
                authProviderRepository.save(providerLink);
            }
        } else {
            Optional<AppUser> byFirebaseUid = userRepository.findByFirebaseUid(identity.uid());
            if (byFirebaseUid.isPresent()) {
                user = byFirebaseUid.get();
                ensureUserActiveForLogin(user);
                ensureProviderAttachedForSameUser(user, identity);
            } else {
                // Never auto-merge separate accounts solely on matching email or phone
                if (identity.email() != null && !identity.email().isBlank()
                        && userRepository.findByEmailIgnoreCase(identity.email().trim().toLowerCase()).isPresent()) {
                    throw new ConflictException(
                            "An account with this email already exists. Sign in with your existing method and link this provider in account settings."
                    );
                }
                if (identity.phoneNumber() != null && !identity.phoneNumber().isBlank()
                        && userRepository.findByPhoneNumber(identity.phoneNumber().trim()).isPresent()) {
                    throw new ConflictException(
                            "An account with this phone number already exists. Sign in with your existing method and link this provider in account settings."
                    );
                }

                user = AppUser.fromFirebaseIdentity(
                        identity.uid(),
                        identity.email(),
                        identity.emailVerified(),
                        resolveDisplayName(identity),
                        identity.phoneNumber(),
                        identity.pictureUrl()
                );
                user = userRepository.saveAndFlush(user);
                authProviderRepository.saveAndFlush(new UserAuthProvider(
                        user.getId(),
                        identity.provider(),
                        identity.providerSubject(),
                        identity.email()
                ));
                return issueSessionResponse(user);
            }
        }

        updateReturningFirebaseUserProfile(user, identity, now);
        AppUser saved = userRepository.save(user);
        if (saved.getRole() == Role.ADMIN) {
            auditLogService.record(
                    saved.getId(),
                    saved.getEmail(),
                    "ADMIN_LOGIN",
                    "SESSION",
                    saved.getId(),
                    "SUCCESS",
                    "Administrator signed in via Firebase (" + identity.provider().name() + ")"
            );
        }
        return issueSessionResponse(saved);
    }

    private AuthResponse loginExistingFirebaseUserAfterRace(FirebaseTokenVerifier.VerifiedFirebaseIdentity identity) {
        Optional<UserAuthProvider> existingProvider = authProviderRepository
                .findByProviderAndProviderSubject(identity.provider(), identity.providerSubject());
        AppUser user = existingProvider
                .flatMap(p -> userRepository.findById(p.getUserId()))
                .or(() -> userRepository.findByFirebaseUid(identity.uid()))
                .orElseThrow(() -> new ConflictException(
                        "An account with this email or identity already exists. Sign in with your existing method."
                ));

        ensureUserActiveForLogin(user);
        updateReturningFirebaseUserProfile(user, identity, Instant.now());
        AppUser saved = userRepository.save(user);
        return issueSessionResponse(saved);
    }

    @Transactional(readOnly = true)
    public List<UserAuthProviderDto> listProviders(AuthenticatedUser currentUser) {
        requireActiveUser(currentUser.userId());
        return authProviderRepository.findByUserIdOrderByCreatedAtAsc(currentUser.userId())
                .stream()
                .map(UserAuthProviderDto::fromEntity)
                .toList();
    }

    @Transactional
    public List<UserAuthProviderDto> linkProvider(AuthenticatedUser currentUser, LinkProviderRequest request) {
        AppUser user = requireActiveUser(currentUser.userId());
        requireRecentAuthentication(currentUser, user, request.currentPassword());

        FirebaseTokenVerifier.VerifiedFirebaseIdentity identity =
                firebaseTokenVerifier.verifyIdToken(request.idToken());

        Optional<UserAuthProvider> existingIdentity = authProviderRepository
                .findByProviderAndProviderSubject(identity.provider(), identity.providerSubject());
        if (existingIdentity.isPresent()) {
            if (!existingIdentity.get().getUserId().equals(user.getId())) {
                throw new ConflictException("This sign-in provider identity is already linked to another account.");
            }
            return listProviders(currentUser);
        }

        Optional<UserAuthProvider> existingProviderSlot = authProviderRepository
                .findByUserIdAndProvider(user.getId(), identity.provider());
        if (existingProviderSlot.isPresent()) {
            throw new ConflictException("A credential for " + identity.provider() + " is already linked to this account.");
        }

        Optional<AppUser> ownerOfFirebaseUid = userRepository.findByFirebaseUid(identity.uid());
        if (ownerOfFirebaseUid.isPresent() && !ownerOfFirebaseUid.get().getId().equals(user.getId())) {
            throw new ConflictException("This Firebase identity is already linked to another account.");
        }
        bindFirebaseUidSafely(user, identity.uid());

        if (identity.emailVerified() && user.getEmail() != null
                && user.getEmail().equalsIgnoreCase(identity.email())) {
            user.setEmailVerified(true);
        }
        if (user.getPhoneNumber() == null && identity.phoneNumber() != null && !identity.phoneNumber().isBlank()) {
            user.setPhoneNumber(identity.phoneNumber().trim());
        }
        if (user.getProfileImageUrl() == null && identity.pictureUrl() != null && !identity.pictureUrl().isBlank()) {
            user.setProfileImageUrl(identity.pictureUrl().trim());
        }
        user.setUpdatedAt(Instant.now());
        userRepository.save(user);

        authProviderRepository.save(new UserAuthProvider(
                user.getId(),
                identity.provider(),
                identity.providerSubject(),
                identity.email()
        ));

        return authProviderRepository.findByUserIdOrderByCreatedAtAsc(user.getId())
                .stream()
                .map(UserAuthProviderDto::fromEntity)
                .toList();
    }

    @Transactional
    public List<UserAuthProviderDto> unlinkProvider(AuthenticatedUser currentUser, AuthProviderType provider) {
        AppUser user = requireActiveUser(currentUser.userId());
        requireRecentAuthentication(currentUser, user, null);

        UserAuthProvider link = authProviderRepository.findByUserIdAndProvider(user.getId(), provider)
                .orElseThrow(() -> new ResourceNotFoundException("The selected sign-in provider is not linked."));

        long totalAuthMethods = authProviderRepository.countByUserId(user.getId())
                + passkeyRepository.countByUserId(user.getId());
        if (totalAuthMethods <= 1) {
            throw new ValidationException("Cannot remove your last usable authentication method.");
        }

        authProviderRepository.delete(link);
        if (provider == AuthProviderType.PASSWORD) {
            user.setPasswordHash(null);
            user.setUpdatedAt(Instant.now());
            userRepository.save(user);
        }

        return authProviderRepository.findByUserIdOrderByCreatedAtAsc(user.getId())
                .stream()
                .map(UserAuthProviderDto::fromEntity)
                .toList();
    }

    @Transactional(readOnly = true)
    public List<UserPasskeyDto> listPasskeys(AuthenticatedUser currentUser) {
        requireActiveUser(currentUser.userId());
        return passkeyRepository.findByUserIdOrderByCreatedAtAsc(currentUser.userId())
                .stream()
                .map(UserPasskeyDto::fromEntity)
                .toList();
    }

    @Transactional
    public UserPasskeyDto registerPasskey(AuthenticatedUser currentUser, PasskeyRegistrationRequest request) {
        AppUser user = requireActiveUser(currentUser.userId());
        requireRecentAuthentication(currentUser, user, null);

        String trimmedCredentialId = request.credentialId().trim();
        if (passkeyRepository.findByCredentialId(trimmedCredentialId).isPresent()) {
            throw new ConflictException("This passkey credential is already registered.");
        }

        long initialSignCount = request.signCount() != null ? request.signCount() : 0L;
        UserPasskey saved = passkeyRepository.save(new UserPasskey(
                user.getId(),
                trimmedCredentialId,
                request.publicKey().trim(),
                initialSignCount,
                request.deviceName()
        ));
        return UserPasskeyDto.fromEntity(saved);
    }

    @Transactional
    public void deletePasskey(AuthenticatedUser currentUser, String passkeyId) {
        AppUser user = requireActiveUser(currentUser.userId());
        requireRecentAuthentication(currentUser, user, null);

        UserPasskey passkey = passkeyRepository.findByIdAndUserId(passkeyId, user.getId())
                .orElseThrow(() -> new ResourceNotFoundException("Passkey credential could not be found."));

        long totalAuthMethods = authProviderRepository.countByUserId(user.getId())
                + passkeyRepository.countByUserId(user.getId());
        if (totalAuthMethods <= 1) {
            throw new ValidationException("Cannot remove your last usable authentication method.");
        }

        passkeyRepository.delete(passkey);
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
        if (!user.getStatus().isActive()) {
            refreshTokenRepository.revokeAllActiveForUser(user.getId(), now);
            throw new UnauthorizedException("Account is restricted or disabled.");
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
            if (user.getStatus().isActive()) {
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
        if (!user.getStatus().isActive()) {
            throw new ForbiddenException("This account is restricted or disabled. Please contact an administrator.");
        }

        // Single-use invalidation + session revocation
        resetToken.setUsedAt(now);
        passwordResetTokenRepository.save(resetToken);
        passwordResetTokenRepository.invalidateUnusedForUser(user.getId(), now);

        user.setPasswordHash(passwordEncoder.encode(request.newPassword()));
        user.setUpdatedAt(now);
        userRepository.save(user);

        if (authProviderRepository.findByUserIdAndProvider(user.getId(), AuthProviderType.PASSWORD).isEmpty()) {
            authProviderRepository.save(new UserAuthProvider(
                    user.getId(),
                    AuthProviderType.PASSWORD,
                    user.getId(),
                    user.getEmail()
            ));
        }

        refreshTokenRepository.revokeAllActiveForUser(user.getId(), now);

        return new GenericMessageResponse("Password has been updated. Please sign in with your new password.");
    }

    @Transactional(readOnly = true)
    public UserProfileResponse getProfile(AuthenticatedUser currentUser) {
        AppUser user = userRepository.findById(currentUser.userId())
                .orElseThrow(() -> new UnauthorizedException("User account no longer exists."));
        if (!user.getStatus().isActive()) {
            throw new UnauthorizedException("Account is restricted or disabled.");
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

    private AppUser requireActiveUser(String userId) {
        AppUser user = userRepository.findById(userId)
                .orElseThrow(() -> new UnauthorizedException("User account no longer exists."));
        if (!user.getStatus().isActive()) {
            throw new ForbiddenException("This account is restricted or disabled. Please contact an administrator.");
        }
        return user;
    }

    private static void ensureUserActiveForLogin(AppUser user) {
        if (!user.getStatus().isActive()) {
            throw new ForbiddenException("This account is restricted or disabled. Please contact an administrator.");
        }
    }

    private void requireRecentAuthentication(
            AuthenticatedUser currentUser,
            AppUser user,
            String currentPassword
    ) {
        if (currentPassword != null && !currentPassword.isBlank()) {
            if (user.getPasswordHash() != null && passwordEncoder.matches(currentPassword, user.getPasswordHash())) {
                return;
            }
            throw new UnauthorizedException("Current password verification failed.");
        }
        Instant issuedAt = currentUser.issuedAt();
        if (issuedAt != null && !issuedAt.isBefore(Instant.now().minus(RECENT_AUTH_WINDOW))) {
            return;
        }
        throw new ForbiddenException("Recent authentication is required for this security action. Please sign in again.");
    }

    private static void bindFirebaseUidSafely(AppUser user, String firebaseUid) {
        if (user.getFirebaseUid() == null) {
            user.setFirebaseUid(firebaseUid);
        } else if (!user.getFirebaseUid().equals(firebaseUid)) {
            throw new ConflictException("This account is already bound to a different Firebase identity.");
        }
    }

    private void ensureProviderAttachedForSameUser(
            AppUser user,
            FirebaseTokenVerifier.VerifiedFirebaseIdentity identity
    ) {
        Optional<UserAuthProvider> byIdentity = authProviderRepository
                .findByProviderAndProviderSubject(identity.provider(), identity.providerSubject());
        if (byIdentity.isPresent()) {
            if (!byIdentity.get().getUserId().equals(user.getId())) {
                throw new ConflictException("This sign-in identity belongs to a different account.");
            }
            return;
        }
        Optional<UserAuthProvider> bySlot = authProviderRepository
                .findByUserIdAndProvider(user.getId(), identity.provider());
        if (bySlot.isPresent()) {
            throw new ConflictException("A different credential for " + identity.provider() + " is already linked.");
        }
        authProviderRepository.save(new UserAuthProvider(
                user.getId(),
                identity.provider(),
                identity.providerSubject(),
                identity.email()
        ));
    }

    private static void updateReturningFirebaseUserProfile(
            AppUser user,
            FirebaseTokenVerifier.VerifiedFirebaseIdentity identity,
            Instant now
    ) {
        if (identity.emailVerified() && user.getEmail() != null
                && user.getEmail().equalsIgnoreCase(identity.email())) {
            user.setEmailVerified(true);
        }
        if ((user.getEmail() == null || user.getEmail().isBlank())
                && identity.email() != null && !identity.email().isBlank()) {
            user.setEmail(identity.email());
            user.setEmailVerified(identity.emailVerified());
        }
        if ((user.getPhoneNumber() == null || user.getPhoneNumber().isBlank())
                && identity.phoneNumber() != null && !identity.phoneNumber().isBlank()) {
            user.setPhoneNumber(identity.phoneNumber().trim());
        }
        if ((user.getProfileImageUrl() == null || user.getProfileImageUrl().isBlank())
                && identity.pictureUrl() != null && !identity.pictureUrl().isBlank()) {
            user.setProfileImageUrl(identity.pictureUrl().trim());
        }
        user.setLastLoginAt(now);
        user.setUpdatedAt(now);
    }

    private static String resolveDisplayName(FirebaseTokenVerifier.VerifiedFirebaseIdentity identity) {
        if (identity.displayName() != null && !identity.displayName().isBlank()) {
            String trimmed = identity.displayName().trim();
            return trimmed.length() > 100 ? trimmed.substring(0, 100) : trimmed;
        }
        if (identity.email() != null && identity.email().contains("@")) {
            String localPart = identity.email().substring(0, identity.email().indexOf('@')).trim();
            if (localPart.length() >= 2) {
                return localPart.length() > 100 ? localPart.substring(0, 100) : localPart;
            }
        }
        return "Journal User";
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
