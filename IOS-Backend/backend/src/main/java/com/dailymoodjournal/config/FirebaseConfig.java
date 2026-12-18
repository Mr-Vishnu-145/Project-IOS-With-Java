package com.dailymoodjournal.config;

import com.google.auth.oauth2.GoogleCredentials;
import com.google.auth.oauth2.ServiceAccountCredentials;
import com.google.firebase.FirebaseApp;
import com.google.firebase.FirebaseOptions;
import com.google.firebase.auth.FirebaseAuth;
import java.io.ByteArrayInputStream;
import java.io.FileInputStream;
import java.io.IOException;
import java.io.InputStream;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.Optional;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Configuration;

/**
 * Initializes the Firebase Admin SDK from out-of-repo credentials:
 * {@code FIREBASE_CREDENTIALS_JSON} (inline JSON),
 * {@code FIREBASE_CREDENTIALS_PATH} (local/container file path), or
 * {@code FIREBASE_SERVICE_ACCOUNT_FILE} (Render Secret File path or filename under /etc/secrets).
 */
@Configuration
public class FirebaseConfig {

    private static final Logger log = LoggerFactory.getLogger(FirebaseConfig.class);

    @Bean
    public Optional<FirebaseAuth> firebaseAuth(
            @Value("${app.firebase.credentials-json:}") String credentialsJson,
            @Value("${app.firebase.credentials-path:}") String credentialsPath,
            @Value("${app.firebase.service-account-file:}") String serviceAccountFile,
            @Value("${app.firebase.project-id:}") String projectId
    ) {
        if (!FirebaseApp.getApps().isEmpty()) {
            return Optional.of(FirebaseAuth.getInstance(FirebaseApp.getApps().get(0)));
        }

        GoogleCredentials credentials = loadCredentials(credentialsJson, credentialsPath, serviceAccountFile);
        if (credentials == null) {
            log.info("Firebase Admin SDK credentials not configured; /api/auth/firebase will return 503 until configured.");
            return Optional.empty();
        }

        FirebaseOptions.Builder builder = FirebaseOptions.builder()
                .setCredentials(credentials);
        String resolvedProjectId = resolveProjectId(projectId, credentials);
        if (resolvedProjectId != null) {
            builder.setProjectId(resolvedProjectId);
        }

        FirebaseApp app = FirebaseApp.initializeApp(builder.build());
        log.info("Initialized FirebaseApp [{}] for project [{}].",
                app.getName(),
                resolvedProjectId != null ? resolvedProjectId : "default");
        return Optional.of(FirebaseAuth.getInstance(app));
    }

    public static GoogleCredentials loadCredentials(
            String credentialsJson,
            String credentialsPath,
            String serviceAccountFile
    ) {
        if (credentialsJson != null && !credentialsJson.isBlank()) {
            return parseCredentialsJson(credentialsJson, "FIREBASE_CREDENTIALS_JSON");
        }

        if (credentialsPath != null && !credentialsPath.isBlank()) {
            GoogleCredentials loaded = loadCredentialsFromFileOrJson(credentialsPath, "FIREBASE_CREDENTIALS_PATH");
            if (loaded != null) {
                return loaded;
            }
        }

        if (serviceAccountFile != null && !serviceAccountFile.isBlank()) {
            return loadCredentialsFromFileOrJson(serviceAccountFile, "FIREBASE_SERVICE_ACCOUNT_FILE");
        }

        return null;
    }

    private static GoogleCredentials loadCredentialsFromFileOrJson(String rawValue, String envName) {
        String trimmed = rawValue.trim();
        if (trimmed.startsWith("{")) {
            return parseCredentialsJson(trimmed, envName);
        }
        Path resolved = resolveExistingPath(trimmed);
        if (resolved == null) {
            log.warn("{} [{}] does not exist on disk; checked direct path, /etc/secrets/, and IOS-Backend/backend/.",
                    envName, trimmed);
            return null;
        }
        try (InputStream in = new FileInputStream(resolved.toFile())) {
            log.info("Loading Firebase Admin SDK credentials from {} ({}).", envName, resolved.getFileName());
            return GoogleCredentials.fromStream(in);
        } catch (IOException ex) {
            throw new IllegalStateException("Failed to read " + envName + ": " + resolved, ex);
        }
    }

    private static GoogleCredentials parseCredentialsJson(String rawJson, String sourceName) {
        try (InputStream in = new ByteArrayInputStream(rawJson.trim().getBytes(StandardCharsets.UTF_8))) {
            return GoogleCredentials.fromStream(in);
        } catch (IOException ex) {
            throw new IllegalStateException("Failed to parse " + sourceName + ".", ex);
        }
    }

    private static String resolveProjectId(String configuredProjectId, GoogleCredentials credentials) {
        if (configuredProjectId != null && !configuredProjectId.isBlank()) {
            return configuredProjectId.trim();
        }
        if (credentials instanceof ServiceAccountCredentials serviceAccount
                && serviceAccount.getProjectId() != null
                && !serviceAccount.getProjectId().isBlank()) {
            return serviceAccount.getProjectId().trim();
        }
        return null;
    }

    static Path resolveExistingPath(String rawPath) {
        if (rawPath == null || rawPath.isBlank()) {
            return null;
        }
        try {
            Path direct = Path.of(rawPath);
            if (Files.isRegularFile(direct)) {
                return direct;
            }
            Path fileNameOnly = direct.getFileName();
            if (fileNameOnly != null) {
                Path renderSecret = Path.of("/etc/secrets").resolve(fileNameOnly);
                if (Files.isRegularFile(renderSecret)) {
                    return renderSecret;
                }
            }
            if (!direct.isAbsolute()) {
                Path backendRelative = Path.of("IOS-Backend", "backend").resolve(direct);
                if (Files.isRegularFile(backendRelative)) {
                    return backendRelative;
                }
            }
        } catch (RuntimeException ex) {
            log.warn("Invalid Firebase credentials path [{}]: {}", rawPath, ex.getMessage());
        }
        return null;
    }
}
