package com.dailymoodjournal.config;

import java.sql.Connection;
import java.sql.DatabaseMetaData;
import java.sql.ResultSet;
import java.sql.SQLException;
import java.sql.Statement;
import java.util.ArrayList;
import java.util.Arrays;
import java.util.List;
import javax.sql.DataSource;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.beans.factory.InitializingBean;
import org.springframework.beans.factory.config.BeanDefinition;
import org.springframework.beans.factory.config.BeanFactoryPostProcessor;
import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Configuration;

/**
 * Ensures pre-existing PostgreSQL tables (created prior to V2/V3 columns)
 * receive backward-compatible columns with safe defaults before Hibernate initializes.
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
                boolean hasJournalTable = tableExists(meta, "journal_entries");
                boolean hasReflectionTable = tableExists(meta, "reflection_responses");

                if (!hasJournalTable && !hasReflectionTable) {
                    return;
                }

                try (Statement stmt = connection.createStatement()) {
                    if (hasJournalTable) {
                        executeDdl(stmt, "ALTER TABLE journal_entries ADD COLUMN IF NOT EXISTS is_pinned BOOLEAN NOT NULL DEFAULT FALSE");
                        executeDdl(stmt, "ALTER TABLE journal_entries ADD COLUMN IF NOT EXISTS is_favorite BOOLEAN NOT NULL DEFAULT FALSE");
                        executeDdl(stmt, "ALTER TABLE journal_entries ADD COLUMN IF NOT EXISTS prompt_category VARCHAR(40)");
                        executeDdl(stmt, "ALTER TABLE journal_entries ADD COLUMN IF NOT EXISTS prompt_question VARCHAR(500)");
                        executeDdl(stmt, "ALTER TABLE journal_entries ADD COLUMN IF NOT EXISTS emotion_tags VARCHAR(500)");
                        executeDdl(stmt, "ALTER TABLE journal_entries ADD COLUMN IF NOT EXISTS owner_user_id VARCHAR(36)");
                        executeDdl(stmt, "CREATE INDEX IF NOT EXISTS idx_favorite ON journal_entries (is_favorite)");
                        executeDdl(stmt, "CREATE INDEX IF NOT EXISTS idx_journal_owner_user ON journal_entries (owner_user_id)");
                    }

                    if (hasReflectionTable) {
                        executeDdl(stmt, "ALTER TABLE reflection_responses ADD COLUMN IF NOT EXISTS owner_user_id VARCHAR(36)");
                        executeDdl(stmt, "CREATE INDEX IF NOT EXISTS idx_reflection_owner_user ON reflection_responses (owner_user_id)");
                    }
                }

                if (!connection.getAutoCommit()) {
                    connection.commit();
                }
            }
        };
    }

    private static boolean tableExists(DatabaseMetaData meta, String tableName) throws SQLException {
        for (String candidate : List.of(tableName, tableName.toUpperCase())) {
            try (ResultSet rs = meta.getTables(null, null, candidate, new String[]{"TABLE"})) {
                if (rs.next()) {
                    return true;
                }
            }
        }
        return false;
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
