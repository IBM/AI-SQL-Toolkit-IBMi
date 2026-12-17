package com.ibm.dbsdk.harness.tests;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertNotNull;
import static org.junit.jupiter.api.Assertions.assertNull;
import static org.junit.jupiter.api.Assertions.assertThrows;
import static org.junit.jupiter.api.Assertions.assertTrue;

import java.sql.SQLException;
import java.util.List;
import java.util.Map;

import org.junit.jupiter.api.BeforeAll;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Tag;
import org.junit.jupiter.api.Test;

import com.fasterxml.jackson.databind.JsonNode;
import com.ibm.dbsdk.harness.MockClient;

/**
 * watsonx authentication, generation and model listing, with the IAM and watsonx.ai base URLs pointed at the mock server.
 */
@DisplayName("watsonx (service calls)")
@Tag("watsonx")
final class WatsonxServiceTest extends ToolkitTest {

    private static final String API_KEY = "harness-api-key";

    private static final String DEFAULT_MODEL = "meta-llama/llama-3-3-70b-instruct";

    /**
     * Point this job's IAM and watsonx.ai base URLs at the mock, and configure region, API version, key and project.
     *
     * @throws SQLException
     *             if a call fails
     */
    @BeforeAll
    void configureJob() throws SQLException {
        call("wx_SetIamBaseUrlForJob(" + STR + ")", mockBaseUrl());
        call("wx_SetMlBaseUrlForJob(" + STR + ")", mockBaseUrl());
        db().execute("set aisqltkt.wx_region = 'us-south'");
        db().execute("set aisqltkt.wx_apiVersion = '2023-07-07'");
        call("wx_SetApiKeyForJob(" + STR + ")", API_KEY);
        call("wx_SetProjectIdForJob(" + STR + ")", "harness-project");
        call("wx_logoutJob()");
    }

    private String authenticate() throws SQLException {
        return value("aisqltkt.wx_authenticate_v1()");
    }

    /**
     * authenticate gets a token from IAM, after which no new token is needed.
     *
     * @throws Exception
     *             if the call or the mock inspection fails
     */
    @Test
    @DisplayName("authenticate returns Y and stores a token")
    void authenticateSucceeds() throws Exception {
        call("wx_logoutJob()");
        assertEquals("Y", authenticate());
        assertNotNull(value("aisqltkt.wx_JobBearerToken"));
        final Map<String, String> form = MockClient.formFields(lastRequest("watsonx"));
        assertEquals("urn:ibm:params:oauth:grant-type:apikey", form.get("grant_type"));
    }

    /**
     * An invalid key must not authenticate: authenticate and generate signal 38001 with the HTTP status and message from IAM but without the key, and no token is stored (from the former
     * test/a.sql).
     *
     * @throws SQLException
     *             if a call fails
     */
    @Test
    @DisplayName("an invalid API key signals 38001 with IAM's reason from authenticate and generate, with no token stored")
    void badApiKeyIsNotAuthenticated() throws SQLException {
        call("wx_SetApiKeyForJob(" + STR + ")", "-BAD");
        try {
            final SQLException authenticateError = assertSqlState("38001", () -> authenticate());
            assertTrue(authenticateError.getMessage().contains("HTTP 400"), authenticateError.getMessage());
            assertTrue(authenticateError.getMessage().contains("could not be found"), "IAM's reason should be shown: " + authenticateError.getMessage());
            assertFalse(authenticateError.getMessage().contains("-BAD"), "the message must not contain the API key: " + authenticateError.getMessage());
            assertNull(value("aisqltkt.wx_JobBearerToken"), "a failed authentication must not store a token");
            final SQLException generateError = assertSqlState("38001", () -> value("aisqltkt.wx_generate_v1(" + STR + ")", "Hello world"));
            assertTrue(generateError.getMessage().contains("HTTP 400"), generateError.getMessage());
            assertFalse(generateError.getMessage().contains("-BAD"), "the message must not contain the API key: " + generateError.getMessage());
            assertNull(value("aisqltkt.wx_JobBearerToken"), "a failed generate must not store a token");
        } finally {
            call("wx_SetApiKeyForJob(" + STR + ")", API_KEY);
        }
    }

    /**
     * If IAM cannot be reached, authenticate fails with an error and no token is stored.
     *
     * @throws SQLException
     *             if a call fails
     */
    @Test
    @DisplayName("an unreachable IAM raises an error and no token is stored")
    void unreachableIamRaisesError() throws SQLException {
        call("wx_logoutJob()");
        call("wx_SetIamBaseUrlForJob(" + STR + ")", "http://localhost:1");
        try {
            final SQLException e = assertThrows(SQLException.class, () -> authenticate());
            assertFalse(e.getMessage().contains(API_KEY), "the message must not contain the API key: " + e.getMessage());
            assertNull(value("aisqltkt.wx_JobBearerToken"));
        } finally {
            call("wx_SetIamBaseUrlForJob(" + STR + ")", mockBaseUrl());
        }
    }

    /**
     * A token that is still valid is reused, and one inside the 60-second safety margin is replaced.
     *
     * @throws SQLException
     *             if a call fails
     */
    @Test
    @DisplayName("authenticate reuses a valid token and replaces one that is about to expire")
    void authenticateRenewsExpiringToken() throws SQLException {
        call("wx_SetBearerTokenForJob(" + STR + ", " + INT + ")", "valid-token", Integer.valueOf(3600));
        assertEquals("Y", authenticate());
        assertEquals("valid-token", value("aisqltkt.wx_JobBearerToken"), "a valid token is kept");
        call("wx_SetBearerTokenForJob(" + STR + ", " + INT + ")", "short-token", Integer.valueOf(30));
        assertEquals("Y", authenticate());
        final String token = value("aisqltkt.wx_JobBearerToken");
        assertNotNull(token);
        assertFalse("short-token".equals(token), "a token expiring within the margin should have been replaced");
    }

    /**
     * generate needs no earlier call to authenticate: with no token it logs in first, so the mock sees the token request and then the generation request.
     *
     * @throws Exception
     *             if a call or the mock inspection fails
     */
    @Test
    @DisplayName("generate logs in by itself when the job has no token")
    void generateLogsInByItself() throws Exception {
        call("wx_logoutJob()");
        assertEquals("Mock watsonx response from " + DEFAULT_MODEL + ": Hello world", value("aisqltkt.wx_generate_v1(" + STR + ")", "Hello world"));
        assertNotNull(value("aisqltkt.wx_JobBearerToken"));
        final JsonNode requests = recentRequests("watsonx", 2);
        assertEquals(2, requests.size(), requests.toString());
        assertEquals("/identity/token", requests.get(0).path("path").asText());
        assertEquals("/ml/v1/text/generation", requests.get(1).path("path").asText());
        assertEquals(200, requests.get(1).path("response").path("status").asInt());
    }

    /**
     * A token that watsonx.ai rejects (revoked, or expired earlier than the job thought) makes that call fail with 38002 and is discarded, so the next call logs in again.
     *
     * @throws Exception
     *             if a call or the mock inspection fails
     */
    @Test
    @DisplayName("generate discards a token that watsonx.ai rejects, and the next call logs in again")
    void generateRecoversFromStaleToken() throws Exception {
        call("wx_SetBearerTokenForJob(" + STR + ", " + INT + ")", "stale-token", Integer.valueOf(3600));
        final SQLException e = assertSqlState("38002", () -> value("aisqltkt.wx_generate_v1(" + STR + ")", "Hello world"));
        assertTrue(e.getMessage().contains("HTTP 401"), e.getMessage());
        assertNull(value("aisqltkt.wx_JobBearerToken"), "the rejected token should have been discarded");
        assertEquals("Mock watsonx response from " + DEFAULT_MODEL + ": Hello world", value("aisqltkt.wx_generate_v1(" + STR + ")", "Hello world"));
        assertNotNull(value("aisqltkt.wx_JobBearerToken"));
        final JsonNode requests = recentRequests("watsonx", 3);
        assertEquals(3, requests.size(), requests.toString());
        assertEquals("/ml/v1/text/generation", requests.get(0).path("path").asText());
        assertEquals(401, requests.get(0).path("response").path("status").asInt());
        assertEquals("/identity/token", requests.get(1).path("path").asText());
        assertEquals("/ml/v1/text/generation", requests.get(2).path("path").asText());
        assertEquals(200, requests.get(2).path("response").path("status").asInt());
    }

    /**
     * generate sends model, input, parameters and project to /text/generation and returns results[0].generated_text.
     *
     * @throws Exception
     *             if the call or the mock inspection fails
     */
    @Test
    @DisplayName("generate returns results[0].generated_text")
    void generateReturnsGeneratedText() throws Exception {
        assertEquals("Y", authenticate());
        assertEquals("Mock watsonx response from " + DEFAULT_MODEL + ": Hello world", value("aisqltkt.wx_generate_v1(" + STR + ")", "Hello world"));
        final JsonNode request = lastRequest("watsonx");
        assertEquals("/ml/v1/text/generation", request.path("path").asText());
        assertTrue(request.path("uri").asText().contains("version=2023-07-07"), request.path("uri").asText());
        final JsonNode body = request.get("json");
        assertEquals(DEFAULT_MODEL, body.path("model_id").asText());
        assertEquals("harness-project", body.path("project_id").asText());
        assertNumber(100, body.path("parameters"), "max_new_tokens");
    }

    /**
     * The model_id and parameters arguments are forwarded; max_new_tokens limits the reply.
     *
     * @throws Exception
     *             if the call or the mock inspection fails
     */
    @Test
    @DisplayName("generate uses the model_id and parameters arguments")
    void generateUsesModelAndParameters() throws Exception {
        assertEquals("Y", authenticate());
        final String reply = value("aisqltkt.wx_generate_v1(" + STR + ", model_id => " + STR + ", parameters => aisqltkt.parameters(max_new_tokens => 3))", "Hi there", "ibm/granite-3-8b-instruct");
        assertEquals("Mock watsonx response", reply);
        assertEquals("ibm/granite-3-8b-instruct", lastRequestJson("watsonx").path("model_id").asText());
    }

    /**
     * Naming the default model explicitly gives the same result as omitting it (from the former test/a.sql).
     *
     * @throws Exception
     *             if the call or the mock inspection fails
     */
    @Test
    @DisplayName("generate accepts the default model as an explicit model_id")
    void generateWithExplicitDefaultModel() throws Exception {
        assertEquals("Y", authenticate());
        assertEquals("Mock watsonx response from " + DEFAULT_MODEL + ": Hello world", value("aisqltkt.wx_generate_v1(" + STR + ", model_id => " + STR + ")", "Hello world", DEFAULT_MODEL));
        assertEquals(DEFAULT_MODEL, lastRequestJson("watsonx").path("model_id").asText());
    }

    /**

     * With wx_apiVersion unset, generate should still work: GetUrl falls back to the default version.
     *
     * @throws SQLException
     *             if a call fails
     */
    @Test
    @DisplayName("generate works without setting wx_apiVersion")
    void generateWorksWithDefaultApiVersion() throws SQLException {
        assertEquals("Y", authenticate());
        db().execute("set aisqltkt.wx_apiVersion = NULL");
        try {
            assertTrue(value("aisqltkt.wx_generate_v1(" + STR + ")", "Hello").startsWith("Mock watsonx response"));
        } finally {
            db().execute("set aisqltkt.wx_apiVersion = '2023-07-07'");
        }
    }

    /**
     * wx_getmodels returns a result set of model_id, label, provider and short_description.
     *
     * @throws SQLException
     *             if the call fails
     */
    @Test
    @DisplayName("getmodels returns the model list as a result set")
    void getModelsReturnsResultSet() throws SQLException {
        final List<Map<String, String>> rows = db().callForRows("call aisqltkt.wx_getmodels_v1()");
        assertFalse(rows.isEmpty(), "no models returned");
        final Map<String, String> first = rows.get(0);
        for (final String column : new String[] { "MODEL_ID", "LABEL", "PROVIDER", "SHORT_DESCRIPTION" }) {
            assertTrue(first.containsKey(column), "missing column " + column + " in " + first.keySet());
        }
        boolean found = false;
        for (final Map<String, String> row : rows) {
            found = found || DEFAULT_MODEL.equals(row.get("MODEL_ID"));
        }
        assertTrue(found, "the default model should be listed");
    }

    /**
     * A failed generation signals 38002 with the HTTP status and watsonx.ai's own error text, and is not retried.
     *
     * @throws Exception
     *             if a call or the mock inspection fails
     */
    @Test
    @DisplayName("generate with an unknown model signals SQLSTATE 38002 with the HTTP status")
    void unknownModelSignals38002() throws Exception {
        assertEquals("Y", authenticate());
        final SQLException e = assertSqlState("38002", () -> value("aisqltkt.wx_generate_v1(" + STR + ", model_id => " + STR + ")", "Hi", "nobody/no-such-model"));
        assertTrue(e.getMessage().contains("HTTP 404"), e.getMessage());
        assertEquals(404, lastRequest("watsonx").path("response").path("status").asInt());
    }
}
