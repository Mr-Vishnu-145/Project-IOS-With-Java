package com.dailymoodjournal.config;

import com.google.auth.oauth2.GoogleCredentials;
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
 * {@code FIREBASE_CREDENTIALS_JSON} (inline JSON for cloud deployments such as Render)
 * or {@code FIREBASE_CREDENTIALS_PATH} (local service account JSON file).
 */
@Configuration
public class FirebaseConfig {

    private static final Logger log = LoggerFactory.getLogger(FirebaseConfig.class);

    @Bean
    public Optional<FirebaseAuth> firebaseAuth(
            @Value("${app.firebase.credentials-json:}") String credentialsJson,
            @Value("${app.firebase.credentials-path:}") String credentialsPath,
            @Value("${app.firebase.project-id:}") String projectId
    ) {
        if (!FirebaseApp.getApps().isEmpty()) {
            return Optional.of(FirebaseAuth.getInstance(FirebaseApp.getApps().get(0)));
        }

        GoogleCredentials credentials = loadCredentials(credentialsJson, credentialsPath);
        if (credentials == null) {
            log.info("Firebase Admin SDK credentials not configured; /api/auth/firebase will return 503 until configured.");
            return Optional.empty();
        }

        FirebaseOptions.Builder builder = FirebaseOptions.builder()
                .setCredentials(credentials);
        if (projectId != null && !projectId.isBlank()) {
            builder.setProjectId(projectId.trim());
        }

        FirebaseApp app = FirebaseApp.initializeApp(builder.build());
        log.info("Initialized FirebaseApp [{}].", app.getName());
        return Optional.of(FirebaseAuth.getInstance(app));
    }

    private static GoogleCredentials loadCredentials(String credentialsJson, String credentialsPath) {
        if (credentialsJson != null && !credentialsJson.isBlank()) {
            try (InputStream in = new ByteArrayInputStream(credentialsJson.trim().getBytes(StandardCharsets.UTF_8))) {
                return GoogleCredentials.fromStream(in);
            } catch (IOException ex) {
                throw new IllegalStateException("Failed to parse FIREBASE_CREDENTIALS_JSON.", ex);
            }
        }

        if (credentialsPath != null && !credentialsPath.isBlank()) {
            Path resolved = resolveExistingPath(credentialsPath.trim());
            if (resolved == null) {
                log.warn("FIREBASE_CREDENTIALS_PATH [{}] does not exist; Firebase verification disabled.", credentialsPath);
                return null;
            }
            try (InputStream in = new FileInputStream(resolved.toFile())) {
                return GoogleCredentials.fromStream(in);
            } catch (IOException ex) {
                throw new IllegalStateException("Failed to read FIREBASE_CREDENTIALS_PATH: " + resolved, ex);
            }
        }

        return null;
    }

    private static Path resolveExistingPath(String rawPath) {
        Path direct = Path.of(rawPath);
        if (Files.isRegularFile(direct)) {
            return direct;
        }
        Path backendRelative = Path.of("IOS-Backend", "backend", rawPath);
        if (Files.isRegularFile(backendRelative)) {
            return backendRelative;
        }
        return null;
    }
}
