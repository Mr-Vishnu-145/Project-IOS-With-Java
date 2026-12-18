package com.dailymoodjournal.security;

import com.fasterxml.jackson.databind.ObjectMapper;
import jakarta.servlet.FilterChain;
import jakarta.servlet.ServletException;
import jakarta.servlet.http.HttpServletRequest;
import jakarta.servlet.http.HttpServletResponse;
import java.io.IOException;
import java.net.InetAddress;
import java.time.Instant;
import java.util.ArrayList;
import java.util.Collections;
import java.util.Enumeration;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.Set;
import java.util.regex.Pattern;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.http.MediaType;
import org.springframework.stereotype.Component;
import org.springframework.web.filter.OncePerRequestFilter;

@Component
public class AuthRateLimitFilter extends OncePerRequestFilter {

    private static final Logger log = LoggerFactory.getLogger(AuthRateLimitFilter.class);
    private static final Pattern IPV4_LITERAL_PATTERN = Pattern.compile(
            "^(?:25[0-5]|2[0-4]\\d|1\\d\\d|[1-9]?\\d)(?:\\.(?:25[0-5]|2[0-4]\\d|1\\d\\d|[1-9]?\\d)){3}$"
    );
    private static final Pattern IPV6_CHARS_PATTERN = Pattern.compile("^[0-9a-fA-F:]{2,45}$");

    private static final Set<String> RATE_LIMITED_PATHS = Set.of(
            "/api/auth/login",
            "/api/auth/register",
            "/api/auth/signup",
            "/api/auth/firebase",
            "/api/auth/refresh",
            "/api/auth/forgot-password",
            "/api/auth/reset-password"
    );

    private final AuthRateLimitService rateLimitService;
    private final ObjectMapper objectMapper;
    private final boolean trustProxyHeaders;
    private final List<IpCidrMatcher> trustedProxies;

    public AuthRateLimitFilter(AuthRateLimitService rateLimitService, ObjectMapper objectMapper) {
        this(rateLimitService, objectMapper, false, "");
    }

    @Autowired
    public AuthRateLimitFilter(
            AuthRateLimitService rateLimitService,
            ObjectMapper objectMapper,
            @Value("${app.security.rate-limit.trust-proxy-headers:false}") boolean trustProxyHeaders,
            @Value("${app.security.rate-limit.trusted-proxies:}") String trustedProxiesConfig
    ) {
        this.rateLimitService = rateLimitService;
        this.objectMapper = objectMapper;
        this.trustProxyHeaders = trustProxyHeaders;
        this.trustedProxies = parseTrustedProxies(trustedProxiesConfig);
        if (this.trustProxyHeaders && this.trustedProxies.isEmpty()) {
            log.warn("app.security.rate-limit.trust-proxy-headers is true, but app.security.rate-limit.trusted-proxies is empty. Forwarded IP headers will NOT be trusted.");
        }
    }

    @Override
    protected void doFilterInternal(
            HttpServletRequest request,
            HttpServletResponse response,
            FilterChain filterChain
    ) throws ServletException, IOException {
        if ("POST".equalsIgnoreCase(request.getMethod()) && RATE_LIMITED_PATHS.contains(request.getRequestURI())) {
            String clientIp = extractClientIp(request);
            String key = clientIp + ":" + request.getRequestURI();
            if (!rateLimitService.tryConsume(key)) {
                response.setStatus(429);
                response.setHeader("Retry-After", String.valueOf(rateLimitService.getWindowSeconds()));
                response.setContentType(MediaType.APPLICATION_JSON_VALUE);
                Map<String, Object> body = new LinkedHashMap<>();
                body.put("timestamp", Instant.now().toString());
                body.put("status", 429);
                body.put("error", "Too many authentication attempts. Please wait before trying again.");
                body.put("message", "Too many authentication attempts. Please wait before trying again.");
                objectMapper.writeValue(response.getOutputStream(), body);
                return;
            }
        }
        filterChain.doFilter(request, response);
    }

    String extractClientIp(HttpServletRequest request) {
        String remoteAddr = normalizeIpLiteral(request.getRemoteAddr());
        String fallbackIp = remoteAddr != null ? remoteAddr : "unknown";

        if (!trustProxyHeaders || remoteAddr == null || !isTrustedProxy(remoteAddr)) {
            return fallbackIp;
        }

        List<String> forwardedHops = extractForwardedHops(request);
        if (forwardedHops.isEmpty()) {
            return fallbackIp;
        }

        // Walk from right to left so client-prepended spoofed X-Forwarded-For entries cannot bypass limits.
        String leftmostValid = null;
        for (int i = forwardedHops.size() - 1; i >= 0; i--) {
            String normalizedHop = normalizeIpLiteral(forwardedHops.get(i));
            if (normalizedHop == null) {
                return fallbackIp;
            }
            leftmostValid = normalizedHop;
            if (!isTrustedProxy(normalizedHop)) {
                return normalizedHop;
            }
        }
        return leftmostValid != null ? leftmostValid : fallbackIp;
    }

    private List<String> extractForwardedHops(HttpServletRequest request) {
        Enumeration<String> headers = request.getHeaders("X-Forwarded-For");
        if (headers == null) {
            return List.of();
        }
        List<String> hops = new ArrayList<>();
        for (String headerValue : Collections.list(headers)) {
            if (headerValue == null || headerValue.isBlank()) {
                continue;
            }
            for (String part : headerValue.split(",")) {
                String trimmed = part.trim();
                if (!trimmed.isEmpty()) {
                    hops.add(trimmed);
                }
            }
        }
        return hops;
    }

    private boolean isTrustedProxy(String ipLiteral) {
        InetAddress addr = parseNumericAddress(ipLiteral);
        if (addr == null) {
            return false;
        }
        for (IpCidrMatcher matcher : trustedProxies) {
            if (matcher.matches(addr)) {
                return true;
            }
        }
        return false;
    }

    private static List<IpCidrMatcher> parseTrustedProxies(String config) {
        if (config == null || config.isBlank()) {
            return List.of();
        }
        List<IpCidrMatcher> matchers = new ArrayList<>();
        for (String token : config.split(",")) {
            String trimmed = token.trim();
            if (!trimmed.isEmpty()) {
                IpCidrMatcher matcher = IpCidrMatcher.tryParse(trimmed);
                if (matcher != null) {
                    matchers.add(matcher);
                } else {
                    log.warn("Ignoring invalid trusted proxy entry: {}", trimmed);
                }
            }
        }
        return List.copyOf(matchers);
    }

    private static String normalizeIpLiteral(String raw) {
        if (raw == null || raw.isBlank()) {
            return null;
        }
        String candidate = raw.trim();
        if (candidate.startsWith("[") && candidate.contains("]")) {
            int closeIdx = candidate.indexOf(']');
            candidate = candidate.substring(1, closeIdx);
        } else if (candidate.chars().filter(ch -> ch == ':').count() == 1 && candidate.contains(".")) {
            // Strip IPv4:port
            candidate = candidate.substring(0, candidate.indexOf(':'));
        }
        int zoneIdx = candidate.indexOf('%');
        if (zoneIdx > 0) {
            candidate = candidate.substring(0, zoneIdx);
        }
        InetAddress parsed = parseNumericAddress(candidate);
        return parsed != null ? parsed.getHostAddress() : null;
    }

    private static InetAddress parseNumericAddress(String candidate) {
        if (candidate == null) {
            return null;
        }
        boolean validSyntax = IPV4_LITERAL_PATTERN.matcher(candidate).matches()
                || (candidate.contains(":") && IPV6_CHARS_PATTERN.matcher(candidate).matches());
        if (!validSyntax) {
            return null;
        }
        try {
            return InetAddress.getByName(candidate);
        } catch (Exception ex) {
            return null;
        }
    }

    private static final class IpCidrMatcher {
        private final byte[] networkBytes;
        private final int prefixLength;

        private IpCidrMatcher(byte[] networkBytes, int prefixLength) {
            this.networkBytes = networkBytes;
            this.prefixLength = prefixLength;
        }

        static IpCidrMatcher tryParse(String spec) {
            String[] parts = spec.split("/", 2);
            InetAddress addr = parseNumericAddress(parts[0].trim());
            if (addr == null) {
                return null;
            }
            byte[] bytes = addr.getAddress();
            int maxBits = bytes.length * 8;
            int prefix = maxBits;
            if (parts.length == 2) {
                try {
                    prefix = Integer.parseInt(parts[1].trim());
                } catch (NumberFormatException ex) {
                    return null;
                }
                if (prefix < 0 || prefix > maxBits) {
                    return null;
                }
            }
            return new IpCidrMatcher(bytes, prefix);
        }

        boolean matches(InetAddress candidate) {
            byte[] target = candidate.getAddress();
            if (target.length != networkBytes.length) {
                return false;
            }
            int fullBytes = prefixLength / 8;
            for (int i = 0; i < fullBytes; i++) {
                if (target[i] != networkBytes[i]) {
                    return false;
                }
            }
            int remainingBits = prefixLength % 8;
            if (remainingBits == 0) {
                return true;
            }
            int mask = 0xFF << (8 - remainingBits);
            return (target[fullBytes] & mask) == (networkBytes[fullBytes] & mask);
        }
    }
}
