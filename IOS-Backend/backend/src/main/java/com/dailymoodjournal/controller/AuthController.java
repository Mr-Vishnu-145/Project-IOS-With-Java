package com.dailymoodjournal.controller;

import com.dailymoodjournal.dto.AuthLoginRequest;
import com.dailymoodjournal.dto.AuthRegisterRequest;
import com.dailymoodjournal.dto.AuthResponse;
import com.dailymoodjournal.dto.FirebaseAuthRequest;
import com.dailymoodjournal.dto.ForgotPasswordRequest;
import com.dailymoodjournal.dto.GenericMessageResponse;
import com.dailymoodjournal.dto.LinkProviderRequest;
import com.dailymoodjournal.dto.PasskeyRegistrationRequest;
import com.dailymoodjournal.dto.RefreshTokenRequest;
import com.dailymoodjournal.dto.ResetPasswordRequest;
import com.dailymoodjournal.dto.UserAuthProviderDto;
import com.dailymoodjournal.dto.UserPasskeyDto;
import com.dailymoodjournal.dto.UserProfileResponse;
import com.dailymoodjournal.model.AuthProviderType;
import com.dailymoodjournal.security.CookieCsrfFilter;
import com.dailymoodjournal.security.CurrentUserProvider;
import com.dailymoodjournal.security.JwtAuthenticationFilter;
import com.dailymoodjournal.security.TokenHashingService;
import com.dailymoodjournal.service.AuthService;
import jakarta.servlet.http.HttpServletRequest;
import jakarta.servlet.http.HttpServletResponse;
import jakarta.validation.Valid;
import java.time.Duration;
import java.time.Instant;
import java.util.List;
import java.util.Map;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.http.HttpHeaders;
import org.springframework.http.HttpStatus;
import org.springframework.http.ResponseCookie;
import org.springframework.web.bind.annotation.DeleteMapping;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.ResponseStatus;
import org.springframework.web.bind.annotation.RestController;

@RestController
@RequestMapping("/api/auth")
public class AuthController {

    private final AuthService authService;
    private final CurrentUserProvider currentUserProvider;
    private final TokenHashingService tokenHashingService;
    private final boolean cookieSecureDefault;
    private final String cookieSameSite;

    public AuthController(
            AuthService authService,
            CurrentUserProvider currentUserProvider,
            TokenHashingService tokenHashingService,
            @Value("${app.security.cookie-secure:false}") boolean cookieSecureDefault,
            @Value("${app.security.cookie-same-site:Lax}") String cookieSameSite
    ) {
        this.authService = authService;
        this.currentUserProvider = currentUserProvider;
        this.tokenHashingService = tokenHashingService;
        this.cookieSecureDefault = cookieSecureDefault;
        this.cookieSameSite = (cookieSameSite == null || cookieSameSite.isBlank()) ? "Lax" : cookieSameSite.trim();
    }

    @PostMapping({"/register", "/signup"})
    @ResponseStatus(HttpStatus.CREATED)
    public AuthResponse register(
            @Valid @RequestBody AuthRegisterRequest request,
            HttpServletRequest httpRequest,
            HttpServletResponse httpResponse
    ) {
        AuthResponse fullResponse = authService.register(request);
        if (Boolean.TRUE.equals(request.useHttpOnlyCookie())) {
            attachAuthCookies(httpRequest, httpResponse, fullResponse);
            return stripTokensForCookieSession(fullResponse);
        }
        return fullResponse;
    }

    @PostMapping("/login")
    public AuthResponse login(
            @Valid @RequestBody AuthLoginRequest request,
            HttpServletRequest httpRequest,
            HttpServletResponse httpResponse
    ) {
        AuthResponse fullResponse = authService.login(request);
        if (Boolean.TRUE.equals(request.useHttpOnlyCookie())) {
            attachAuthCookies(httpRequest, httpResponse, fullResponse);
            return stripTokensForCookieSession(fullResponse);
        }
        return fullResponse;
    }

    @PostMapping("/firebase")
    public AuthResponse loginWithFirebase(
            @Valid @RequestBody FirebaseAuthRequest request,
            HttpServletRequest httpRequest,
            HttpServletResponse httpResponse
    ) {
        AuthResponse fullResponse = authService.loginWithFirebase(request);
        if (Boolean.TRUE.equals(request.useHttpOnlyCookie())) {
            attachAuthCookies(httpRequest, httpResponse, fullResponse);
            return stripTokensForCookieSession(fullResponse);
        }
        return fullResponse;
    }

    @PostMapping("/refresh")
    public AuthResponse refresh(
            @RequestBody(required = false) RefreshTokenRequest request,
            HttpServletRequest httpRequest,
            HttpServletResponse httpResponse
    ) {
        String bodyRefresh = request != null ? request.refreshToken() : null;
        String cookieRefresh = JwtAuthenticationFilter.extractCookieValue(
                httpRequest, JwtAuthenticationFilter.REFRESH_COOKIE_NAME);
        boolean usedCookie = (bodyRefresh == null || bodyRefresh.isBlank()) && cookieRefresh != null;

        String resolvedRefresh = (bodyRefresh != null && !bodyRefresh.isBlank()) ? bodyRefresh : cookieRefresh;
        AuthResponse fullResponse = authService.refresh(resolvedRefresh);

        if (usedCookie) {
            attachAuthCookies(httpRequest, httpResponse, fullResponse);
            return stripTokensForCookieSession(fullResponse);
        }
        return fullResponse;
    }

    @PostMapping("/logout")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    public void logout(
            @RequestBody(required = false) RefreshTokenRequest request,
            HttpServletRequest httpRequest,
            HttpServletResponse httpResponse
    ) {
        String bodyRefresh = request != null ? request.refreshToken() : null;
        String cookieRefresh = JwtAuthenticationFilter.extractCookieValue(
                httpRequest, JwtAuthenticationFilter.REFRESH_COOKIE_NAME);
        String resolvedRefresh = (bodyRefresh != null && !bodyRefresh.isBlank()) ? bodyRefresh : cookieRefresh;

        authService.logout(currentUserProvider.requireCurrentUser(), resolvedRefresh);
        clearAuthCookies(httpRequest, httpResponse);
    }

    @PostMapping("/forgot-password")
    public GenericMessageResponse forgotPassword(@Valid @RequestBody ForgotPasswordRequest request) {
        return authService.forgotPassword(request);
    }

    @PostMapping("/reset-password")
    public GenericMessageResponse resetPassword(@Valid @RequestBody ResetPasswordRequest request) {
        return authService.resetPassword(request);
    }

    @GetMapping("/me")
    public UserProfileResponse me() {
        return authService.getProfile(currentUserProvider.requireCurrentUser());
    }

    @GetMapping("/providers")
    public List<UserAuthProviderDto> listProviders() {
        return authService.listProviders(currentUserProvider.requireCurrentUser());
    }

    @PostMapping("/providers/link")
    public List<UserAuthProviderDto> linkProvider(@Valid @RequestBody LinkProviderRequest request) {
        return authService.linkProvider(currentUserProvider.requireCurrentUser(), request);
    }

    @DeleteMapping("/providers/{provider}")
    public List<UserAuthProviderDto> unlinkProvider(@PathVariable AuthProviderType provider) {
        return authService.unlinkProvider(currentUserProvider.requireCurrentUser(), provider);
    }

    @GetMapping("/passkeys")
    public List<UserPasskeyDto> listPasskeys() {
        return authService.listPasskeys(currentUserProvider.requireCurrentUser());
    }

    @PostMapping("/passkeys")
    @ResponseStatus(HttpStatus.CREATED)
    public UserPasskeyDto registerPasskey(@Valid @RequestBody PasskeyRegistrationRequest request) {
        return authService.registerPasskey(currentUserProvider.requireCurrentUser(), request);
    }

    @DeleteMapping("/passkeys/{passkeyId}")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    public void deletePasskey(@PathVariable String passkeyId) {
        authService.deletePasskey(currentUserProvider.requireCurrentUser(), passkeyId);
    }

    @GetMapping("/csrf")
    public Map<String, String> csrf(HttpServletRequest httpRequest, HttpServletResponse httpResponse) {
        String existing = JwtAuthenticationFilter.extractCookieValue(httpRequest, CookieCsrfFilter.XSRF_COOKIE_NAME);
        String token = (existing != null && !existing.isBlank())
                ? existing
                : tokenHashingService.generateOpaqueToken(24);
        boolean secure = isSecureRequest(httpRequest);
        ResponseCookie xsrfCookie = ResponseCookie.from(CookieCsrfFilter.XSRF_COOKIE_NAME, token)
                .httpOnly(false)
                .secure(secure)
                .sameSite(cookieSameSite)
                .path("/")
                .maxAge(Duration.ofDays(30))
                .build();
        httpResponse.addHeader(HttpHeaders.SET_COOKIE, xsrfCookie.toString());
        return Map.of("csrfToken", token);
    }

    private void attachAuthCookies(
            HttpServletRequest httpRequest,
            HttpServletResponse httpResponse,
            AuthResponse auth
    ) {
        boolean secure = isSecureRequest(httpRequest);
        long accessMaxAge = Math.max(60L, Duration.between(Instant.now(), auth.expiresAt()).getSeconds());
        long refreshMaxAge = auth.refreshExpiresAt() != null
                ? Math.max(60L, Duration.between(Instant.now(), auth.refreshExpiresAt()).getSeconds())
                : Duration.ofDays(30).getSeconds();

        ResponseCookie accessCookie = ResponseCookie.from(JwtAuthenticationFilter.ACCESS_COOKIE_NAME, auth.accessToken())
                .httpOnly(true)
                .secure(secure)
                .sameSite(cookieSameSite)
                .path("/api")
                .maxAge(accessMaxAge)
                .build();

        ResponseCookie refreshCookie = ResponseCookie.from(JwtAuthenticationFilter.REFRESH_COOKIE_NAME, auth.refreshToken())
                .httpOnly(true)
                .secure(secure)
                .sameSite(cookieSameSite)
                .path("/api/auth")
                .maxAge(refreshMaxAge)
                .build();

        String csrfToken = tokenHashingService.generateOpaqueToken(24);
        ResponseCookie csrfCookie = ResponseCookie.from(CookieCsrfFilter.XSRF_COOKIE_NAME, csrfToken)
                .httpOnly(false)
                .secure(secure)
                .sameSite(cookieSameSite)
                .path("/")
                .maxAge(refreshMaxAge)
                .build();

        httpResponse.addHeader(HttpHeaders.SET_COOKIE, accessCookie.toString());
        httpResponse.addHeader(HttpHeaders.SET_COOKIE, refreshCookie.toString());
        httpResponse.addHeader(HttpHeaders.SET_COOKIE, csrfCookie.toString());
    }

    private void clearAuthCookies(HttpServletRequest httpRequest, HttpServletResponse httpResponse) {
        boolean secure = isSecureRequest(httpRequest);
        httpResponse.addHeader(HttpHeaders.SET_COOKIE, ResponseCookie.from(JwtAuthenticationFilter.ACCESS_COOKIE_NAME, "")
                .httpOnly(true).secure(secure).sameSite(cookieSameSite).path("/api").maxAge(0).build().toString());
        httpResponse.addHeader(HttpHeaders.SET_COOKIE, ResponseCookie.from(JwtAuthenticationFilter.REFRESH_COOKIE_NAME, "")
                .httpOnly(true).secure(secure).sameSite(cookieSameSite).path("/api/auth").maxAge(0).build().toString());
        httpResponse.addHeader(HttpHeaders.SET_COOKIE, ResponseCookie.from(CookieCsrfFilter.XSRF_COOKIE_NAME, "")
                .httpOnly(false).secure(secure).sameSite(cookieSameSite).path("/").maxAge(0).build().toString());
    }

    private boolean isSecureRequest(HttpServletRequest request) {
        return cookieSecureDefault || request.isSecure();
    }

    private AuthResponse stripTokensForCookieSession(AuthResponse fullResponse) {
        return new AuthResponse(
                null,
                "Cookie",
                fullResponse.expiresAt(),
                fullResponse.user(),
                null,
                fullResponse.refreshExpiresAt()
        );
    }
}
