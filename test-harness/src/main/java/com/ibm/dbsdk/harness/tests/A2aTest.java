package com.ibm.dbsdk.harness.tests;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertTrue;

import java.sql.SQLException;

import org.junit.jupiter.api.BeforeAll;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Tag;
import org.junit.jupiter.api.Test;

import com.fasterxml.jackson.databind.JsonNode;
import com.ibm.dbsdk.harness.MockClient;

/** The {@code a2a_*_v1} functions, with the A2A base URL pointed at the mock server's A2A agent. */
@DisplayName("A2A")
@Tag("a2a")
final class A2aTest extends ToolkitTest {

    private static final String SEND_JSON = "aisqltkt.a2a_send_message_json_v1(" + STR + ", " + STR + ")";

    private String m_baseUrl = null;

    /**
     * Point this job's A2A base URL at the mock.
     *
     * @throws SQLException
     *             if a call fails
     */
    @BeforeAll
    void configureJob() throws SQLException {
        m_baseUrl = mockBaseUrl() + "/a2a";
        call("a2a_setbaseurlforjob(" + STR + ")", m_baseUrl);
    }

    private JsonNode cancel(final String _taskId) throws SQLException {
        return json(clobValue("aisqltkt.a2a_cancel_task_v1(" + STR + ")", _taskId));
    }

    private JsonNode getTask(final String _taskId) throws SQLException {
        return json(clobValue("aisqltkt.a2a_get_task_v1(" + STR + ")", _taskId));
    }

    private JsonNode sendJson(final String _prompt, final String _options) throws SQLException {
        return json(clobValue(SEND_JSON, _prompt, _options));
    }

    private static String state(final JsonNode _task) {
        return _task.path("status").path("state").asText();
    }

    @Test
    @DisplayName("get_agent_card returns the Agent Card")
    void agentCard() throws SQLException {
        final JsonNode card = json(clobValue("aisqltkt.a2a_get_agent_card_v1()"));
        assertEquals("mock-agent", card.path("name").asText());
        assertEquals("HTTP+JSON", card.path("supportedInterfaces").path(0).path("protocolBinding").asText());
    }

    @Test
    @DisplayName("an API key argument is sent as a bearer token")
    void apiKeyIsSentAsBearerToken() throws Exception {
        value("aisqltkt.a2a_send_message_v1(" + STR + ", '{}', " + STR + ")", "hello", "harness-a2a-key");
        assertEquals("Bearer ****", MockClient.header(lastRequest("a2a"), "Authorization"));
    }

    @Test
    @DisplayName("cancel_task cancels a working task and refuses a finished one")
    void cancelTask() throws SQLException {
        final String working = sendJson("slow [[mock:state=working]]", "{}").path("task").path("id").asText();
        assertEquals("TASK_STATE_CANCELED", state(cancel(working)));

        final String finished = sendJson("done", "{}").path("task").path("id").asText();
        final SQLException e = assertSqlState("38002", () -> cancel(finished));
        assertTrue(e.getMessage().contains("terminal state"), "message should carry the agent's error: " + e.getMessage());
    }

    @Test
    @DisplayName("a send with no base URL signals SQLSTATE 38002")
    void missingBaseUrlSignals() throws SQLException {
        call("a2a_setbaseurlforjob(" + STR + ")", (Object) null);
        try {
            final SQLException e = assertSqlState("38002", () -> value("aisqltkt.a2a_send_message_v1(" + STR + ")", "hello"));
            assertTrue(e.getMessage().contains("base URL"), e.getMessage());
        } finally {
            call("a2a_setbaseurlforjob(" + STR + ")", m_baseUrl);
        }
    }

    @Test
    @DisplayName("getbaseurl prefers an explicit argument over the job setting")
    void explicitArgumentOverridesJobSetting() throws SQLException {
        assertEquals("https://example.invalid/agent", value("aisqltkt.a2a_getbaseurl(" + STR + ")", "https://example.invalid/agent/"));
        assertEquals(m_baseUrl, value("aisqltkt.a2a_getbaseurl()"));
    }

    @Test
    @DisplayName("an input-required task is continued with its task id and context id")
    void inputRequiredIsContinued() throws Exception {
        final JsonNode first = sendJson("book a flight [[mock:state=input-required]]", "{}").path("task");
        assertEquals("TASK_STATE_INPUT_REQUIRED", state(first));
        final String taskId = first.path("id").asText();
        final String contextId = first.path("contextId").asText();
        assertFalse(taskId.isEmpty() || contextId.isEmpty(), first.toString());

        final JsonNode second = sendJson("to Paris", "{\"task_id\":\"" + taskId + "\",\"context_id\":\"" + contextId + "\"}").path("task");
        assertEquals("TASK_STATE_COMPLETED", state(second));
        assertEquals(taskId, second.path("id").asText());

        final JsonNode message = lastRequestJson("a2a").path("message");
        assertEquals(taskId, message.path("taskId").asText());
        assertEquals(contextId, message.path("contextId").asText());
    }

    @Test
    @DisplayName("return_immediately returns a working task that get_task then sees completed")
    void returnImmediatelyThenPoll() throws Exception {
        final JsonNode task = sendJson("long job", "{\"return_immediately\":true}").path("task");
        assertEquals("TASK_STATE_WORKING", state(task));
        assertTrue(lastRequestJson("a2a").path("configuration").path("returnImmediately").asBoolean(), "returnImmediately must be a JSON true");

        final String taskId = task.path("id").asText();
        assertEquals("TASK_STATE_WORKING", state(getTask(taskId)));
        final JsonNode done = getTask(taskId);
        assertEquals("TASK_STATE_COMPLETED", state(done));
        assertTrue(clobValue("aisqltkt.a2a_response_text_v1(" + STR + ")", done.toString()).contains("long job"));
    }

    @Test
    @DisplayName("send_json returns the task with its id, context id and state")
    void sendJsonReturnsTask() throws SQLException {
        final JsonNode task = sendJson("Hello from the test harness", "{}").path("task");
        assertEquals("TASK_STATE_COMPLETED", state(task));
        assertFalse(task.path("id").asText().isEmpty(), task.toString());
        assertFalse(task.path("contextId").asText().isEmpty(), task.toString());
    }

    @Test
    @DisplayName("send_message returns the reply of a direct message")
    void sendMessageReturnsDirectMessageText() throws SQLException {
        final String reply = clobValue("aisqltkt.a2a_send_message_v1(" + STR + ")", "direct reply [[mock:state=message]]");
        assertTrue(reply.contains("direct reply"), reply);
        assertFalse(reply.startsWith("{"), "expected the text, not the JSON: " + reply);
    }

    @Test
    @DisplayName("send_message returns the reply text and posts the message")
    void sendMessageReturnsText() throws Exception {
        final String reply = clobValue("aisqltkt.a2a_send_message_v1(" + STR + ")", "Hello from the test harness");
        assertTrue(reply.contains("Hello from the test harness"), reply);
        assertFalse(reply.startsWith("{"), "expected the text, not the JSON: " + reply);

        final JsonNode request = lastRequest("a2a");
        assertTrue(request.path("path").asText().endsWith("/message:send"), request.path("path").asText());
        final JsonNode message = request.path("json").path("message");
        assertEquals("ROLE_USER", message.path("role").asText());
        assertFalse(message.path("messageId").asText().isEmpty(), message.toString());
        assertEquals("Hello from the test harness", message.path("parts").path(0).path("text").asText());
        assertTrue(message.path("contextId").isMissingNode(), "contextId should be left out: " + message);
        assertTrue(request.path("json").path("configuration").path("returnImmediately").isMissingNode(), "returnImmediately should be left out");
    }

    @Test
    @DisplayName("requests carry the A2A-Version header")
    void sendsVersionHeader() throws Exception {
        value("aisqltkt.a2a_send_message_v1(" + STR + ")", "hello");
        assertEquals("1.0", MockClient.header(lastRequest("a2a"), "A2A-Version"));
    }

    @Test
    @DisplayName("an agent error signals SQLSTATE 38002 with the agent's message")
    void errorSignalsAgentMessage() {
        final SQLException e = assertSqlState("38002", () -> value("aisqltkt.a2a_send_message_v1(" + STR + ")", "nope [[mock:status=503]]"));
        assertTrue(e.getMessage().contains("Mock error requested"), "message should carry the agent's error: " + e.getMessage());
    }

    @Test
    @DisplayName("get_task of an unknown task signals SQLSTATE 38002")
    void unknownTaskSignals() {
        assertSqlState("38002", () -> getTask("task-does-not-exist"));
    }

    @Test
    @DisplayName("a task id with a path separator is refused")
    void taskIdIsValidated() {
        assertSqlState("38002", () -> getTask("../x"));
    }
}
