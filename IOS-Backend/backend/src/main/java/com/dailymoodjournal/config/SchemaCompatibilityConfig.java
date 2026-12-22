package com.dailymoodjournal.config;

import java.sql.Connection;
import java.sql.DatabaseMetaData;
import java.sql.PreparedStatement;
import java.sql.ResultSet;
import java.sql.SQLException;
import java.sql.Statement;
import java.util.ArrayList;
import java.util.Arrays;
import java.util.HashMap;
import java.util.List;
import java.util.Map;
import javax.sql.DataSource;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.beans.factory.InitializingBean;
import org.springframework.beans.factory.config.BeanDefinition;
import org.springframework.beans.factory.config.BeanFactoryPostProcessor;
import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Configuration;

/**
 * Ensures pre-existing PostgreSQL/H2 tables (created prior to V2/V3/V5 columns)
 * receive backward-compatible columns with safe defaults before Hibernate initializes,
 * using a single batched metadata query so already-migrated databases add near-zero startup latency.
 */
@Configuration
public class SchemaCompatibilityConfig {

    private static final Logger log = LoggerFactory.getLogger(SchemaCompatibilityConfig.class);

    @Bean
    public static BeanFactoryPostProcessor entityManagerFactoryDependsOnSchemaCompatibility() {
        return beanFactory -> {
            if (beanFactory.containsBeanDefinition("entityManagerFactory")) {
                BeanDefinition emf = beanFactory.getBeanDefinition("entityManagerFactory");
                String[] existing = emf.getDependsOn();
                List<String> dependsOn = existing == null
                        ? new ArrayList<>()
                        : new ArrayList<>(Arrays.asList(existing));
                if (!dependsOn.contains("schemaCompatibilityInitializer")) {
                    dependsOn.add("schemaCompatibilityInitializer");
                    emf.setDependsOn(dependsOn.toArray(String[]::new));
                }
            }
        };
    }

    @Bean
    public InitializingBean schemaCompatibilityInitializer(DataSource dataSource) {
        return () -> {
            try (Connection connection = dataSource.getConnection()) {
                DatabaseMetaData meta = connection.getMetaData();
                String productName = meta.getDatabaseProductName() != null
                        ? meta.getDatabaseProductName().toLowerCase()
                        : "";
                boolean isH2 = productName.contains("h2");
                String activeSchema = resolveSchemaName(connection, isH2);

                Map<String, Map<String, Boolean>> columnsByTable = loadColumns(connection, activeSchema);
                if (columnsByTable.isEmpty()) {
                    return;
                }

                List<String> ddlStatements = collectMissingDdl(columnsByTable, isH2);
                if (ddlStatements.isEmpty()) {
                    return;
                }

                try (Statement stmt = connection.createStatement()) {
                    for (String sql : ddlStatements) {
                        executeDdl(stmt, sql);
                    }
                }

                if (!connection.getAutoCommit()) {
                    connection.commit();
                }
            }
        };
    }

    private static String resolveSchemaName(Connection connection, boolean isH2) throws SQLException {
        String schema = connection.getSchema();
        if (schema != null && !schema.isBlank()) {
            return schema.trim().toLowerCase();
        }
        return isH2 ? "public" : "public";
    }

    private static Map<String, Map<String, Boolean>> loadColumns(
            Connection connection,
            String activeSchema
    ) throws SQLException {
        String sql = """
                SELECT LOWER(table_name), LOWER(column_name), UPPER(is_nullable)
                FROM information_schema.columns
                WHERE LOWER(table_schema) = ?
                  AND LOWER(table_name) IN ('journal_entries', 'reflection_responses', 'app_users')
                """;
        Map<String, Map<String, Boolean>> result = new HashMap<>();
        try (PreparedStatement ps = connection.prepareStatement(sql)) {
            ps.setString(1, activeSchema);
            try (ResultSet rs = ps.executeQuery()) {
                while (rs.next()) {
                    String table = rs.getString(1);
                    String column = rs.getString(2);
                    boolean nullable = "YES".equalsIgnoreCase(rs.getString(3));
                    result.computeIfAbsent(table, k -> new HashMap<>()).put(column, nullable);
                }
            }
        }
        return result;
    }

    private static List<String> collectMissingDdl(
            Map<String, Map<String, Boolean>> columnsByTable,
            boolean isH2
    ) {
        List<String> statements = new ArrayList<>();

        Map<String, Boolean> journalCols = columnsByTable.get("journal_entries");
        if (journalCols != null) {
            if (!journalCols.containsKey("is_pinned")) {
                statements.add("ALTER TABLE journal_entries ADD COLUMN IF NOT EXISTS is_pinned BOOLEAN NOT NULL DEFAULT FALSE");
            }
            if (!journalCols.containsKey("is_favorite")) {
                statements.add("ALTER TABLE journal_entries ADD COLUMN IF NOT EXISTS is_favorite BOOLEAN NOT NULL DEFAULT FALSE");
                statements.add("CREATE INDEX IF NOT EXISTS idx_favorite ON journal_entries (is_favorite)");
            }
            if (!journalCols.containsKey("prompt_category")) {
                statements.add("ALTER TABLE journal_entries ADD COLUMN IF NOT EXISTS prompt_category VARCHAR(40)");
            }
            if (!journalCols.containsKey("prompt_question")) {
                statements.add("ALTER TABLE journal_entries ADD COLUMN IF NOT EXISTS prompt_question VARCHAR(500)");
            }
            if (!journalCols.containsKey("emotion_tags")) {
                statements.add("ALTER TABLE journal_entries ADD COLUMN IF NOT EXISTS emotion_tags VARCHAR(500)");
            }
            if (!journalCols.containsKey("owner_user_id")) {
                statements.add("ALTER TABLE journal_entries ADD COLUMN IF NOT EXISTS owner_user_id VARCHAR(36)");
                statements.add("CREATE INDEX IF NOT EXISTS idx_journal_owner_user ON journal_entries (owner_user_id)");
            }
        }

        Map<String, Boolean> reflectionCols = columnsByTable.get("reflection_responses");
        if (reflectionCols != null && !reflectionCols.containsKey("owner_user_id")) {
            statements.add("ALTER TABLE reflection_responses ADD COLUMN IF NOT EXISTS owner_user_id VARCHAR(36)");
            statements.add("CREATE INDEX IF NOT EXISTS idx_reflection_owner_user ON reflection_responses (owner_user_id)");
        }

        Map<String, Boolean> userCols = columnsByTable.get("app_users");
        if (userCols != null) {
            if (!userCols.containsKey("firebase_uid")) {
                statements.add("ALTER TABLE app_users ADD COLUMN IF NOT EXISTS firebase_uid VARCHAR(128)");
                statements.add("CREATE UNIQUE INDEX IF NOT EXISTS uk_app_users_firebase_uid ON app_users (firebase_uid)");
            }
            if (!userCols.containsKey("email_verified")) {
                statements.add("ALTER TABLE app_users ADD COLUMN IF NOT EXISTS email_verified BOOLEAN NOT NULL DEFAULT FALSE");
            }
            if (!userCols.containsKey("phone_number")) {
                statements.add("ALTER TABLE app_users ADD COLUMN IF NOT EXISTS phone_number VARCHAR(32)");
                statements.add("CREATE INDEX IF NOT EXISTS idx_app_users_phone_number ON app_users (phone_number)");
            }
            if (!userCols.containsKey("profile_image_url")) {
                statements.add("ALTER TABLE app_users ADD COLUMN IF NOT EXISTS profile_image_url VARCHAR(512)");
            }
            if (!userCols.containsKey("token_version")) {
                statements.add("ALTER TABLE app_users ADD COLUMN IF NOT EXISTS token_version INTEGER NOT NULL DEFAULT 0");
            }
            if (Boolean.FALSE.equals(userCols.get("email"))) {
                statements.add(isH2
                        ? "ALTER TABLE app_users ALTER COLUMN email SET NULL"
                        : "ALTER TABLE app_users ALTER COLUMN email DROP NOT NULL");
            }
            if (Boolean.FALSE.equals(userCols.get("password_hash"))) {
                statements.add(isH2
                        ? "ALTER TABLE app_users ALTER COLUMN password_hash SET NULL"
                        : "ALTER TABLE app_users ALTER COLUMN password_hash DROP NOT NULL");
            }
        }

        return statements;
    }

    private static void executeDdl(Statement stmt, String sql) throws SQLException {
        try {
            stmt.execute(sql);
        } catch (SQLException ex) {
            log.warn("Schema compatibility DDL notice for [{}]: {}", sql, ex.getMessage());
            throw ex;
        }
    }
}
