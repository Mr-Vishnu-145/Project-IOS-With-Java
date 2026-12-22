package com.dailymoodjournal.security;

import com.fasterxml.jackson.databind.ObjectMapper;
import jakarta.servlet.DispatcherType;
import jakarta.servlet.http.HttpServletResponse;
import java.io.IOException;
import java.time.Instant;
import java.util.Arrays;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Configuration;
import org.springframework.http.HttpMethod;
import org.springframework.http.MediaType;
import org.springframework.security.config.Customizer;
import org.springframework.security.config.annotation.method.configuration.EnableMethodSecurity;
import org.springframework.security.config.annotation.web.builders.HttpSecurity;
import org.springframework.security.config.annotation.web.configurers.AbstractHttpConfigurer;
import org.springframework.security.config.http.SessionCreationPolicy;
import org.springframework.security.crypto.bcrypt.BCryptPasswordEncoder;
import org.springframework.security.crypto.password.PasswordEncoder;
import org.springframework.security.web.SecurityFilterChain;
import org.springframework.security.web.authentication.UsernamePasswordAuthenticationFilter;
import org.springframework.web.cors.CorsConfiguration;
import org.springframework.web.cors.CorsConfigurationSource;
import org.springframework.web.cors.UrlBasedCorsConfigurationSource;

@Configuration
@EnableMethodSecurity
public class SecurityConfig {

    private final AuthRateLimitFilter authRateLimitFilter;
    private final JwtAuthenticationFilter jwtAuthenticationFilter;
    private final CookieCsrfFilter cookieCsrfFilter;
    private final ObjectMapper objectMapper;
    private final boolean allowLegacyPublicEntries;
    private final String corsAllowedOrigins;

    public SecurityConfig(
            AuthRateLimitFilter authRateLimitFilter,
            JwtAuthenticationFilter jwtAuthenticationFilter,
            CookieCsrfFilter cookieCsrfFilter,
            ObjectMapper objectMapper,
            @Value("${app.security.allow-legacy-public-entries:false}") boolean allowLegacyPublicEntries,
            @Value("${app.security.cors-allowed-origins:http://localhost:5174,http://127.0.0.1:5174,http://localhost:5173}") String corsAllowedOrigins
    ) {
        this.authRateLimitFilter = authRateLimitFilter;
        this.jwtAuthenticationFilter = jwtAuthenticationFilter;
        this.cookieCsrfFilter = cookieCsrfFilter;
        this.objectMapper = objectMapper;
        this.allowLegacyPublicEntries = allowLegacyPublicEntries;
        this.corsAllowedOrigins = corsAllowedOrigins;
    }

    @Bean
    public SecurityFilterChain securityFilterChain(HttpSecurity http) throws Exception {
        http
                .csrf(AbstractHttpConfigurer::disable)
                .cors(Customizer.withDefaults())
                .sessionManagement(session -> session.sessionCreationPolicy(SessionCreationPolicy.STATELESS))
                .exceptionHandling(ex -> ex
                        .authenticationEntryPoint((request, response, authException) ->
                                writeJsonError(response, HttpServletResponse.SC_UNAUTHORIZED, "Unauthorized",
                                        "Authentication is required to access this resource."))
                        .accessDeniedHandler((request, response, accessDeniedException) ->
                                writeJsonError(response, HttpServletResponse.SC_FORBIDDEN, "Forbidden",
                                        "You do not have permission to perform this action."))
                )
                .authorizeHttpRequests(auth -> {
                    auth.dispatcherTypeMatchers(DispatcherType.ERROR, DispatcherType.FORWARD).permitAll();
                    auth.requestMatchers(HttpMethod.OPTIONS, "/**").permitAll();
                    auth.requestMatchers(HttpMethod.GET, "/health", "/api/health").permitAll();
                    auth.requestMatchers(
                            "/api/auth/login",
                            "/api/auth/register",
                            "/api/auth/signup",
                            "/api/auth/firebase",
                            "/api/auth/refresh",
                            "/api/auth/forgot-password",
                            "/api/auth/reset-password",
                            "/api/auth/csrf"
                    ).permitAll();
                    auth.requestMatchers(
                            "/api/auth/logout",
                            "/api/auth/me",
                            "/api/auth/providers/**",
                            "/api/auth/passkeys/**"
                    ).authenticated();
                    auth.requestMatchers(HttpMethod.GET, "/api/content/**").permitAll();

                    // Audit logs are immutable: even ADMIN cannot modify or delete audit entries
                    auth.requestMatchers(HttpMethod.POST, "/api/admin/audit-logs/**").denyAll();
                    auth.requestMatchers(HttpMethod.PUT, "/api/admin/audit-logs/**").denyAll();
                    auth.requestMatchers(HttpMethod.PATCH, "/api/admin/audit-logs/**").denyAll();
                    auth.requestMatchers(HttpMethod.DELETE, "/api/admin/audit-logs/**").denyAll();

                    auth.requestMatchers("/api/admin/**").hasRole("ADMIN");
                    auth.requestMatchers("/api/ai/**").authenticated();

                    if (allowLegacyPublicEntries) {
                        auth.requestMatchers("/api/entries/**", "/api/reflections/**").permitAll();
                    } else {
                        auth.requestMatchers("/api/entries/**", "/api/reflections/**").authenticated();
                    }
                    auth.anyRequest().authenticated();
                })
                .addFilterBefore(authRateLimitFilter, UsernamePasswordAuthenticationFilter.class)
                .addFilterBefore(jwtAuthenticationFilter, UsernamePasswordAuthenticationFilter.class)
                .addFilterAfter(cookieCsrfFilter, JwtAuthenticationFilter.class);

        return http.build();
    }

    @Bean
    public PasswordEncoder passwordEncoder() {
        return new BCryptPasswordEncoder();
    }

    @Bean
    public CorsConfigurationSource corsConfigurationSource() {
        CorsConfiguration configuration = new CorsConfiguration();
        List<String> origins = Arrays.stream(corsAllowedOrigins.split(","))
                .map(String::trim)
                .filter(s -> !s.isEmpty())
                .toList();
        configuration.setAllowedOrigins(origins);
        configuration.setAllowedMethods(List.of("GET", "POST", "PUT", "PATCH", "DELETE", "OPTIONS"));
        configuration.setAllowedHeaders(List.of("Authorization", "Content-Type", "Accept", "Origin", "X-XSRF-TOKEN"));
        configuration.setExposedHeaders(List.of("Retry-After"));
        configuration.setAllowCredentials(true);
        configuration.setMaxAge(3600L);

        UrlBasedCorsConfigurationSource source = new UrlBasedCorsConfigurationSource();
        source.registerCorsConfiguration("/**", configuration);
        return source;
    }

    private void writeJsonError(
            HttpServletResponse response,
            int status,
            String error,
            String message
    ) throws IOException {
        response.setStatus(status);
        response.setContentType(MediaType.APPLICATION_JSON_VALUE);
        Map<String, Object> body = new LinkedHashMap<>();
        body.put("timestamp", Instant.now().toString());
        body.put("status", status);
        body.put("error", error);
        body.put("message", message);
        objectMapper.writeValue(response.getOutputStream(), body);
    }
}
