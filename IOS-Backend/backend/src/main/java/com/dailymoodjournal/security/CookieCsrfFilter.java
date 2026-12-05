package com.dailymoodjournal.security;

import com.fasterxml.jackson.databind.ObjectMapper;
import jakarta.servlet.FilterChain;
import jakarta.servlet.ServletException;
import jakarta.servlet.http.HttpServletRequest;
import jakarta.servlet.http.HttpServletResponse;
import java.io.IOException;
import java.nio.charset.StandardCharsets;
import java.security.MessageDigest;
import java.time.Instant;
import java.util.LinkedHashMap;
import java.util.Map;
import java.util.Set;
import org.springframework.http.HttpHeaders;
import org.springframework.http.MediaType;
import org.springframework.stereotype.Component;
import org.springframework.web.filter.OncePerRequestFilter;

@Component
public class CookieCsrfFilter extends OncePerRequestFilter {

    public static final String XSRF_COOKIE_NAME = "XSRF-TOKEN";
    public static final String XSRF_HEADER_NAME = "X-XSRF-TOKEN";
    private static final Set<String> SAFE_METHODS = Set.of("GET", "HEAD", "OPTIONS");

    private final ObjectMapper objectMapper;

    public CookieCsrfFilter(ObjectMapper objectMapper) {
        this.objectMapper = objectMapper;
    }

    @Override
    protected void doFilterInternal(
            HttpServletRequest request,
            HttpServletResponse response,
            FilterChain filterChain
    ) throws ServletException, IOException {
        if (!SAFE_METHODS.contains(request.getMethod().toUpperCase())) {
            boolean hasBearerHeader = hasBearerAuthorization(request);
            boolean authFromCookie = Boolean.TRUE.equals(
                    request.getAttribute(JwtAuthenticationFilter.AUTH_FROM_COOKIE_ATTR));
            boolean refreshCookieCall = "/api/auth/refresh".equals(request.getRequestURI())
                    && JwtAuthenticationFilter.extractCookieValue(request, JwtAuthenticationFilter.REFRESH_COOKIE_NAME) != null;

            if (!hasBearerHeader && (authFromCookie || refreshCookieCall)) {
                String cookieToken = JwtAuthenticationFilter.extractCookieValue(request, XSRF_COOKIE_NAME);
                String headerToken = request.getHeader(XSRF_HEADER_NAME);

                if (cookieToken == null || cookieToken.isBlank()
                        || headerToken == null || headerToken.isBlank()
                        || !MessageDigest.isEqual(
                                cookieToken.getBytes(StandardCharsets.UTF_8),
                                headerToken.getBytes(StandardCharsets.UTF_8))) {
                    response.setStatus(HttpServletResponse.SC_FORBIDDEN);
                    response.setContentType(MediaType.APPLICATION_JSON_VALUE);
                    Map<String, Object> body = new LinkedHashMap<>();
                    body.put("timestamp", Instant.now().toString());
                    body.put("status", 403);
                    body.put("error", "Invalid or missing CSRF token.");
                    body.put("message", "Invalid or missing CSRF token.");
                    objectMapper.writeValue(response.getOutputStream(), body);
                    return;
                }
            }
        }

        filterChain.doFilter(request, response);
    }

    private boolean hasBearerAuthorization(HttpServletRequest request) {
        String header = request.getHeader(HttpHeaders.AUTHORIZATION);
        return header != null && header.startsWith("Bearer ");
    }
}
