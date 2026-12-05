package com.dailymoodjournal.config;

import java.lang.reflect.InvocationTargetException;
import java.lang.reflect.Proxy;
import java.sql.Connection;
import java.sql.Date;
import java.sql.PreparedStatement;
import java.sql.ResultSet;
import java.sql.SQLException;
import java.sql.Statement;
import java.sql.Timestamp;
import java.time.Instant;
import java.time.LocalDate;
import java.time.LocalDateTime;
import java.time.OffsetDateTime;
import java.util.Locale;
import javax.sql.DataSource;
import org.springframework.beans.BeansException;
import org.springframework.beans.factory.config.BeanPostProcessor;
import org.springframework.context.annotation.Configuration;
import org.springframework.jdbc.datasource.DelegatingDataSource;

/**
 * Adapts DBeaver's stateless HTTP {@code LibSqlDriver} to Spring/Hibernate:
 * <ul>
 *   <li>Handles transaction lifecycle methods ({@code setAutoCommit}, {@code commit}, {@code rollback}, {@code setReadOnly})
 *       that throw {@code SQLFeatureNotSupportedException} in {@code AbstractJdbcConnection}.</li>
 *   <li>Bridges {@code PreparedStatement.executeUpdate()} to {@code executeLargeUpdate()} and normalizes
 *       Turso's {@code rows_written} B-tree write count (which includes index writes) to {@code 1} for
 *       single-row primary-key mutations so Hibernate's row-count check succeeds.</li>
 *   <li>Parses SQLite/Turso timestamp and date strings (including microsecond fractions) in {@code ResultSet}.</li>
 * </ul>
 */
@Configuration
public class LibSqlDataSourceConfig implements BeanPostProcessor {

    private static final String LIBSQL_CONNECTION_CLASS = "com.dbeaver.jdbc.driver.libsql.LibSqlConnection";

    @Override
    public Object postProcessAfterInitialization(Object bean, String beanName) throws BeansException {
        if (!(bean instanceof DataSource dataSource)) {
            return bean;
        }
        return new DelegatingDataSource(dataSource) {
            @Override
            public Connection getConnection() throws SQLException {
                return wrapIfLibSql(super.getConnection());
            }

            @Override
            public Connection getConnection(String username, String password) throws SQLException {
                return wrapIfLibSql(super.getConnection(username, password));
            }
        };
    }

    private static Connection wrapIfLibSql(Connection connection) throws SQLException {
        if (connection == null) {
            return null;
        }
        boolean isLibSql = connection.getClass().getName().equals(LIBSQL_CONNECTION_CLASS);
        if (!isLibSql) {
            try {
                isLibSql = connection.isWrapperFor(Class.forName(LIBSQL_CONNECTION_CLASS));
            } catch (ClassNotFoundException | SQLException ignored) {
                return connection;
            }
        }
        if (!isLibSql) {
            return connection;
        }

        final boolean[] autoCommit = { true };
        final boolean[] readOnly = { false };

        return (Connection) Proxy.newProxyInstance(
                Connection.class.getClassLoader(),
                new Class<?>[] { Connection.class },
                (proxy, method, args) -> {
                    switch (method.getName()) {
                        case "setAutoCommit" -> {
                            autoCommit[0] = (Boolean) args[0];
                            return null;
                        }
                        case "getAutoCommit" -> {
                            return autoCommit[0];
                        }
                        case "commit", "rollback", "setTransactionIsolation" -> {
                            return null;
                        }
                        case "setReadOnly" -> {
                            readOnly[0] = (Boolean) args[0];
                            return null;
                        }
                        case "isReadOnly" -> {
                            return readOnly[0];
                        }
                        default -> {
                            try {
                                Object result = method.invoke(connection, args);
                                String sql = (args != null && args.length > 0 && args[0] instanceof String s) ? s : null;
                                if (result instanceof PreparedStatement ps) {
                                    return wrapStatement(ps, PreparedStatement.class, sql);
                                }
                                if (result instanceof Statement st) {
                                    return wrapStatement(st, Statement.class, sql);
                                }
                                return result;
                            } catch (InvocationTargetException ex) {
                                throw ex.getCause();
                            }
                        }
                    }
                }
        );
    }

    private static boolean isSingleRowMutation(String sql) {
        if (sql == null) {
            return false;
        }
        String normalized = sql.trim().toLowerCase(Locale.ROOT);
        if (normalized.startsWith("insert into ")) {
            return true;
        }
        return (normalized.startsWith("update ") || normalized.startsWith("delete from "))
                && normalized.contains(" where id=?");
    }

    @SuppressWarnings("unchecked")
    private static <T extends Statement> T wrapStatement(T statement, Class<T> iface, String preparedSql) {
        final boolean singleRowMutation = isSingleRowMutation(preparedSql);
        return (T) Proxy.newProxyInstance(
                iface.getClassLoader(),
                new Class<?>[] { iface },
                (proxy, method, args) -> {
                    try {
                        if ("executeUpdate".equals(method.getName())) {
                            if (args == null || args.length == 0) {
                                long written = ((PreparedStatement) statement).executeLargeUpdate();
                                if (singleRowMutation && written > 0) {
                                    return 1;
                                }
                                return (int) written;
                            }
                            if (args.length == 1 && args[0] instanceof String sql) {
                                long written = statement.executeLargeUpdate(sql);
                                if (isSingleRowMutation(sql) && written > 0) {
                                    return 1;
                                }
                                return (int) written;
                            }
                        }
                        Object result = method.invoke(statement, args);
                        if (result instanceof ResultSet rs) {
                            return wrapResultSet(rs);
                        }
                        return result;
                    } catch (InvocationTargetException ex) {
                        throw ex.getCause();
                    }
                }
        );
    }

    private static ResultSet wrapResultSet(ResultSet rs) {
        return (ResultSet) Proxy.newProxyInstance(
                ResultSet.class.getClassLoader(),
                new Class<?>[] { ResultSet.class },
                (proxy, method, args) -> {
                    try {
                        if ("getTimestamp".equals(method.getName()) && args != null && args.length >= 1) {
                            String raw = (args[0] instanceof Integer idx)
                                    ? rs.getString(idx)
                                    : rs.getString((String) args[0]);
                            return parseTimestamp(raw);
                        }
                        if ("getDate".equals(method.getName()) && args != null && args.length >= 1) {
                            String raw = (args[0] instanceof Integer idx)
                                    ? rs.getString(idx)
                                    : rs.getString((String) args[0]);
                            return parseDate(raw);
                        }
                        return method.invoke(rs, args);
                    } catch (InvocationTargetException ex) {
                        throw ex.getCause();
                    }
                }
        );
    }

    private static Timestamp parseTimestamp(String raw) throws SQLException {
        if (raw == null || raw.isBlank()) {
            return null;
        }
        String trimmed = raw.trim();
        if (trimmed.chars().allMatch(Character::isDigit)) {
            return new Timestamp(Long.parseLong(trimmed));
        }
        try {
            return Timestamp.valueOf(trimmed);
        } catch (IllegalArgumentException ignored) {
            try {
                return Timestamp.from(Instant.parse(trimmed));
            } catch (Exception ignored2) {
                try {
                    return Timestamp.from(OffsetDateTime.parse(trimmed).toInstant());
                } catch (Exception ignored3) {
                    try {
                        return Timestamp.valueOf(LocalDateTime.parse(trimmed));
                    } catch (Exception ex) {
                        throw new SQLException("Unable to parse timestamp: " + raw, ex);
                    }
                }
            }
        }
    }

    private static Date parseDate(String raw) throws SQLException {
        if (raw == null || raw.isBlank()) {
            return null;
        }
        String trimmed = raw.trim();
        if (trimmed.chars().allMatch(Character::isDigit)) {
            return new Date(Long.parseLong(trimmed));
        }
        try {
            String datePart = trimmed.length() >= 10 ? trimmed.substring(0, 10) : trimmed;
            return Date.valueOf(LocalDate.parse(datePart));
        } catch (Exception ex) {
            throw new SQLException("Unable to parse date: " + raw, ex);
        }
    }
}
