package com.dailymoodjournal.security;

import com.dailymoodjournal.model.AccountStatus;
import com.dailymoodjournal.model.AppUser;
import com.dailymoodjournal.repository.AppUserRepository;
import com.dailymoodjournal.repository.RevokedTokenRepository;
import jakarta.servlet.FilterChain;
import jakarta.servlet.ServletException;
import jakarta.servlet.http.Cookie;
import jakarta.servlet.http.HttpServletRequest;
import jakarta.servlet.http.HttpServletResponse;
import java.io.IOException;
import java.util.List;
import java.util.Optional;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.http.HttpHeaders;
import org.springframework.security.authentication.UsernamePasswordAuthenticationToken;
import org.springframework.security.core.authority.SimpleGrantedAuthority;
import org.springframework.security.core.context.SecurityContextHolder;
import org.springframework.stereotype.Component;
import org.springframework.web.filter.OncePerRequestFilter;

@Component
public class JwtAuthenticationFilter extends OncePerRequestFilter {

    public static final String ACCESS_COOKIE_NAME = "dmj_access_token";
    public static final String REFRESH_COOKIE_NAME = "dmj_refresh_token";
    public static final String AUTH_FROM_COOKIE_ATTR = "DMJ_AUTH_FROM_COOKIE";
    private static final String BEARER_PREFIX = "Bearer ";

    private final JwtService jwtService;
    private final AppUserRepository appUserRepository;

    @Autowired
    public JwtAuthenticationFilter(
            JwtService jwtService,
            AppUserRepository appUserRepository
    ) {
        this.jwtService = jwtService;
        this.appUserRepository = appUserRepository;
    }

    public JwtAuthenticationFilter(
            JwtService jwtService,
            RevokedTokenRepository revokedTokenRepository,
            AppUserRepository appUserRepository
    ) {
        this(jwtService, appUserRepository);
    }

    @Override
    protected void doFilterInternal(
            HttpServletRequest request,
            HttpServletResponse response,
            FilterChain filterChain
    ) throws ServletException, IOException {
        String header = request.getHeader(HttpHeaders.AUTHORIZATION);
        String token = null;
        boolean fromCookie = false;

        if (header != null && header.startsWith(BEARER_PREFIX)) {
            token = header.substring(BEARER_PREFIX.length()).trim();
        } else {
            String cookieToken = extractCookieValue(request, ACCESS_COOKIE_NAME);
            if (cookieToken != null && !cookieToken.isBlank()) {
                token = cookieToken;
                fromCookie = true;
            }
        }

        if (token != null) {
            Optional<JwtService.JwtClaims> maybeClaims = jwtService.parseAndValidate(token);
            if (maybeClaims.isPresent()) {
                JwtService.JwtClaims claims = maybeClaims.get();
                Optional<AppUser> maybeUser = appUserRepository.findByIdAndStatusAndTokenVersionIfNotRevoked(
                        claims.userId(),
                        AccountStatus.ACTIVE,
                        claims.tokenId(),
                        claims.tokenVersion()
                );

                if (maybeUser.isPresent()) {
                    AppUser user = maybeUser.get();
                    AuthenticatedUser principal = new AuthenticatedUser(
                            user.getId(),
                            user.getEmail() != null ? user.getEmail() : "",
                            user.getDisplayName(),
                            user.getRole(),
                            claims.tokenId(),
                            claims.issuedAt(),
                            claims.expiresAt()
                    );
                    UsernamePasswordAuthenticationToken auth = new UsernamePasswordAuthenticationToken(
                            principal,
                            null,
                            List.of(new SimpleGrantedAuthority("ROLE_" + user.getRole().name()))
                    );
                    SecurityContextHolder.getContext().setAuthentication(auth);
                    if (fromCookie) {
                        request.setAttribute(AUTH_FROM_COOKIE_ATTR, Boolean.TRUE);
                    }
                } else {
                    SecurityContextHolder.clearContext();
                }
            } else {
                SecurityContextHolder.clearContext();
            }
        }

        filterChain.doFilter(request, response);
    }

    public static String extractCookieValue(HttpServletRequest request, String name) {
        Cookie[] cookies = request.getCookies();
        if (cookies == null) {
            return null;
        }
        for (Cookie cookie : cookies) {
            if (name.equals(cookie.getName())) {
                return cookie.getValue();
            }
        }
        return null;
    }
}
