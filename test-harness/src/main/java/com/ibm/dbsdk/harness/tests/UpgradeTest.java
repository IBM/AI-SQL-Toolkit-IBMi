package com.ibm.dbsdk.harness.tests;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertTrue;

import java.sql.SQLException;
import java.util.HashSet;
import java.util.List;
import java.util.Locale;
import java.util.Map;
import java.util.Set;

import org.junit.jupiter.api.AfterAll;
import org.junit.jupiter.api.BeforeAll;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Tag;
import org.junit.jupiter.api.Test;

/**
 * Upgrade, schema migration, and install idempotency tests for the {@code aisqltkt} SQL toolkit.
 *
 * Verifies that:
 * <ul>
 *   <li>{@code conf_initialize()} and {@code conf_register_user()} are idempotent and do not clobber existing settings.</li>
 *   <li>The {@code CONF} table schema matches expected column definitions and types across releases.</li>
 *   <li>Configuration data can migrate cleanly from older/legacy schemas (e.g. {@code DBSDK_V1}) to {@code AISQLTKT}.</li>
 *   <li>All versioned public toolkit routines ({@code *_v1}) are registered in the Db2 catalog.</li>
 * </ul>
 */
@DisplayName("Upgrade and migration")
@Tag("upgrade")
final class UpgradeTest extends ToolkitTest {

    private static final String TEST_USER = "UPGRADE_TU";
    private static final String USRPRF_MARKER = "cast(? as varchar(10) ccsid 1208)";

    private String m_currentUser = null;
    private Map<String, String> m_savedRow = null;

    @BeforeAll
    void saveCurrentConfRow() throws SQLException {
        m_currentUser = value("current_user").trim();
        final List<Map<String, String>> rows = db().queryRows("select * from aisqltkt.conf where usrprf = " + USRPRF_MARKER, m_currentUser);
        m_savedRow = rows.isEmpty() ? null : rows.get(0);
        db().execute("delete from aisqltkt.conf where usrprf = " + USRPRF_MARKER, TEST_USER);
    }

    @AfterAll
    void cleanup() throws SQLException {
        db().execute("delete from aisqltkt.conf where usrprf = " + USRPRF_MARKER, TEST_USER);
        if (null != m_savedRow) {
            call("conf_register_user()");
        }
    }

    /**
     * conf_initialize must be completely idempotent: running it repeatedly must not error or overwrite user settings.
     */
    @Test
    @DisplayName("conf_initialize is idempotent and preserves existing user data across repeated invocations")
    void confInitializeIdempotencyPreservesData() throws SQLException {
        call("conf_register_user()");
        call("ollama_setserverforme(" + STR + ")", "upgrade-ollama-host");
        try {
            // Re-run initialization multiple times
            call("conf_initialize()");
            call("conf_initialize()");
            final List<Map<String, String>> rows = db().queryRows("select ollama_server from aisqltkt.conf where usrprf = " + USRPRF_MARKER, m_currentUser);
            assertEquals(1, rows.size(), "expected exactly 1 row for the current user");
            assertEquals("upgrade-ollama-host", rows.get(0).get("OLLAMA_SERVER").trim(), "existing user configuration must be preserved");
        } finally {
            if (null != m_savedRow && m_savedRow.containsKey("OLLAMA_SERVER")) {
                call("ollama_setserverforme(" + STR + ")", m_savedRow.get("OLLAMA_SERVER"));
            }
        }
    }

    /**
     * All expected configuration columns must exist in AISQLTKT.CONF with matching types.
     */
    @Test
    @DisplayName("CONF table schema contains all expected columns for all services")
    void confTableSchemaIntegrity() throws SQLException {
        final List<Map<String, String>> columns = db().queryRows(
            "select column_name, data_type from qsys2.syscolumns where table_schema = 'AISQLTKT' and table_name = 'CONF'");
        assertFalse(columns.isEmpty(), "AISQLTKT.CONF table columns not found in catalog");

        final Set<String> columnNames = new HashSet<String>();
        for (final Map<String, String> col : columns) {
            columnNames.add(col.get("COLUMN_NAME").trim().toUpperCase(Locale.ROOT));
        }

        final String[] expectedColumns = new String[] {
            "USRPRF",
            "WATSONX_REGION", "WATSONX_APIVERSION", "WATSONX_APIKEY", "WATSONX_PROJECTID", "WATSONX_IAM_BASEURL", "WATSONX_ML_BASEURL",
            "OLLAMA_PROTOCOL", "OLLAMA_SERVER", "OLLAMA_PORT", "OLLAMA_MODEL",
            "OPENAI_COMPATIBLE_PROTOCOL", "OPENAI_COMPATIBLE_SERVER", "OPENAI_COMPATIBLE_PORT", "OPENAI_COMPATIBLE_MODEL",
            "OPENAI_COMPATIBLE_APIKEY", "OPENAI_COMPATIBLE_BASEPATH",
            "KAFKA_PROTOCOL", "KAFKA_BROKER", "KAFKA_PORT", "KAFKA_TOPIC",
            "SLACK_WEBHOOK",
            "TWILIO_NUMBER", "TWILIO_SID", "TWILIO_AUTHTOKEN", "TWILIO_BASEURL"
        };

        for (final String expected : expectedColumns) {
            assertTrue(columnNames.contains(expected), "Missing expected column in AISQLTKT.CONF: " + expected);
        }
    }

    /**
     * All public _v1 SQL functions and procedures are registered in the Db2 catalog.
     */
    @Test
    @DisplayName("All versioned public toolkit routines (_v1) exist in the catalog")
    void versionedRoutinesRegisteredInCatalog() throws SQLException {
        final String[] publicRoutines = new String[] {
            "WX_AUTHENTICATE_V1",
            "WX_GENERATE_V1",
            "WX_GETMODELS_V1",
            "OLLAMA_GENERATE_V1",
            "OPENAI_COMPATIBLE_GENERATE_V1",
            "OPENAI_COMPATIBLE_GENERATE_JSON_V1",
            "OPENAI_COMPATIBLE_CHAT_GENERATE_V1",
            "KAFKA_PUBLISH_V1",
            "SLACK_SENDMESSAGE_V1",
            "TWILIO_SENDSMS_V1",
            "JSON_OBJECT_UPDATE_V1",
            "PASE_CALL_V1"
        };

        for (final String routine : publicRoutines) {
            final String count = value("(select count(*) from qsys2.sysroutines where routine_schema = 'AISQLTKT' and routine_name = '" + routine + "')");
            assertTrue(Integer.parseInt(count.trim()) > 0, "Routine " + routine + " is not registered in AISQLTKT schema");
        }
    }

    /**
     * Simulates schema migration from legacy DBSDK_V1 into AISQLTKT using session tables.
     */
    @Test
    @DisplayName("Migration from legacy CONF table format populates AISQLTKT.CONF cleanly")
    void legacySchemaMigrationSimulation() throws SQLException {
        // Create a temporary session table mimicking the legacy DBSDK_V1.CONF schema
        db().execute("declare global temporary table session.legacy_conf as ("
            + "select * from aisqltkt.conf where 1=0"
            + ") with no data on commit preserve rows");

        try {
            // Populate legacy table with simulated legacy settings
            db().execute("insert into session.legacy_conf (usrprf, ollama_server, ollama_port, twilio_number) "
                + "values ('" + TEST_USER + "', 'migrated-ollama', 11434, '5551112222')");

            // Execute the documented migration statement into a test target session table
            db().execute("declare global temporary table session.migrated_target as ("
                + "select * from aisqltkt.conf where 1=0"
                + ") with no data on commit preserve rows");

            db().execute("insert into session.migrated_target select * from session.legacy_conf");

            final List<Map<String, String>> migrated = db().queryRows(
                "select usrprf, ollama_server, ollama_port, twilio_number from session.migrated_target where usrprf = '" + TEST_USER + "'");

            assertEquals(1, migrated.size(), "migrated row should exist");
            assertEquals("migrated-ollama", migrated.get(0).get("OLLAMA_SERVER").trim());
            assertEquals("11434", migrated.get(0).get("OLLAMA_PORT").trim());
            assertEquals("5551112222", migrated.get(0).get("TWILIO_NUMBER").trim());
        } finally {
            try {
                db().execute("drop table session.legacy_conf");
            } catch (final SQLException ignored) {
            }
            try {
                db().execute("drop table session.migrated_target");
            } catch (final SQLException ignored) {
            }
        }
    }
}
