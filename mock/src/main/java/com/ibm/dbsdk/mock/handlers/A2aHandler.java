package com.ibm.dbsdk.mock.handlers;

import java.io.IOException;
import java.time.Instant;
import java.util.Locale;
import java.util.Map;

import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.node.ArrayNode;
import com.fasterxml.jackson.databind.node.ObjectNode;
import com.ibm.dbsdk.mock.Directives;
import com.ibm.dbsdk.mock.HttpCall;
import com.ibm.dbsdk.mock.Json;
import com.ibm.dbsdk.mock.MockState;
import com.ibm.dbsdk.mock.TextGen;

/**
 * Emulates an A2A (Agent2Agent) v1.0 agent with the HTTP+JSON binding, under any base path, as used by {@code a2a_send_message_v1}, {@code a2a_send_message_json_v1}, {@code a2a_get_task_v1},
 * {@code a2a_cancel_task_v1} and {@code a2a_get_agent_card_v1}:
 * <ul>
 * <li>{@code GET  {base}/.well-known/agent-card.json}</li>
 * <li>{@code POST {base}/message:send}</li>
 * <li>{@code GET  {base}/tasks/{id}[?historyLength=N]}</li>
 * <li>{@code POST {base}/tasks/{id}:cancel}</li>
 * </ul>
 * The reply to a message is a completed task whose artifact holds {@code Mock a2a response from mock-agent: <text>}. The {@code [[mock:state=...]]} directive picks another outcome: {@code message}
 * (a direct message instead of a task), {@code working}, {@code input-required} or {@code failed}. A message sent with {@code returnImmediately} gets a working task, which completes the second
 * time it is fetched.
 */
public final class A2aHandler extends ServiceHandler {

    private static final String AGENT_NAME = "mock-agent";
    private static final String CANCEL_SUFFIX = ":cancel";
    private static final String CARD_SUFFIX = "/.well-known/agent-card.json";
    private static final String SEND_SUFFIX = "/message:send";
    private static final String TASKS_INFIX = "/tasks/";

    public A2aHandler(final MockState _state) {
        super(_state);
    }

    /**
     * Mark a task completed and give it its reply as an artifact.
     *
     * @param _task
     *            the task
     * @param _reply
     *            the reply text
     */
    private static void complete(final ObjectNode _task, final String _reply) {
        setStatus(_task, "TASK_STATE_COMPLETED", null);
        final ObjectNode artifact = _task.putArray("artifacts").addObject();
        artifact.put("artifactId", "artifact-" + randomHex(12));
        artifact.put("name", "response");
        artifact.putArray("parts").addObject().put("text", _reply);
    }

    /**
     * Send an AIP-193 error with an {@code ErrorInfo} detail, the error format of the A2A HTTP+JSON binding.
     *
     * @param _call
     *            the call to answer
     * @param _status
     *            the HTTP status
     * @param _reason
     *            the A2A error in UPPER_SNAKE_CASE without the "Error" suffix, for example {@code TASK_NOT_FOUND}
     * @param _message
     *            the error message
     * @throws IOException
     *             if the response cannot be written
     */
    private static void error(final HttpCall _call, final int _status, final String _reason, final String _message) throws IOException {
        final ObjectNode resp = Json.object();
        final ObjectNode e = resp.putObject("error");
        e.put("code", _status);
        e.put("status", grpcStatus(_status));
        e.put("message", _message);
        final ObjectNode detail = e.putArray("details").addObject();
        detail.put("@type", "type.googleapis.com/google.rpc.ErrorInfo");
        detail.put("reason", _reason);
        detail.put("domain", "a2a-protocol.org");
        _call.sendJson(_status, resp);
    }

    /**
     * @param _status
     *            an HTTP status
     * @return the matching status name of the AIP-193 error format
     */
    private static String grpcStatus(final int _status) {
        switch (_status) {
            case 400:
                return "INVALID_ARGUMENT";
            case 401:
                return "UNAUTHENTICATED";
            case 403:
                return "PERMISSION_DENIED";
            case 404:
                return "NOT_FOUND";
            case 409:
                return "FAILED_PRECONDITION";
            case 429:
                return "RESOURCE_EXHAUSTED";
            case 503:
                return "UNAVAILABLE";
            default:
                return _status >= 500 ? "INTERNAL" : "UNKNOWN";
        }
    }

    /**
     * @param _state
     *            a task state name such as {@code TASK_STATE_COMPLETED}
     * @return true if the task can not change state any more
     */
    private static boolean isTerminal(final String _state) {
        return "TASK_STATE_COMPLETED".equals(_state) || "TASK_STATE_FAILED".equals(_state) || "TASK_STATE_CANCELED".equals(_state) || "TASK_STATE_REJECTED".equals(_state);
    }

    /**
     * @param _message
     *            a message; may be null
     * @return the text of its text parts joined with a line feed; empty if there are none
     */
    private static String messageText(final JsonNode _message) {
        final StringBuilder sb = new StringBuilder();
        if (null != _message && _message.path("parts").isArray()) {
            for (final JsonNode part : _message.path("parts")) {
                final String text = Json.text(part, "text");
                if (null != text) {
                    if (0 < sb.length()) {
                        sb.append('\n');
                    }
                    sb.append(text);
                }
            }
        }
        return sb.toString();
    }

    /**
     * Set the state of a task, with an optional message of the agent that explains it.
     *
     * @param _task
     *            the task
     * @param _state
     *            the new state name
     * @param _agentText
     *            the text of the status message, or null for no message
     */
    private static void setStatus(final ObjectNode _task, final String _state, final String _agentText) {
        final ObjectNode status = _task.putObject("status");
        status.put("state", _state);
        status.put("timestamp", Instant.now().toString());
        if (null != _agentText) {
            final ObjectNode msg = status.putObject("message");
            msg.put("messageId", "msg-" + randomHex(12));
            msg.put("role", "ROLE_AGENT");
            msg.putArray("parts").addObject().put("text", _agentText);
        }
    }

    /**
     * Copy a task for a response, keeping only the newest messages of its history.
     *
     * @param _task
     *            the stored task
     * @param _historyLength
     *            how many history messages to keep; null or zero for none
     * @return the copy
     */
    private static ObjectNode view(final ObjectNode _task, final Integer _historyLength) {
        final ObjectNode copy = _task.deepCopy();
        final JsonNode history = copy.remove("history");
        if (null != history && history.isArray() && null != _historyLength && 0 < _historyLength.intValue()) {
            final ArrayNode kept = copy.putArray("history");
            for (int i = Math.max(0, history.size() - _historyLength.intValue()); i < history.size(); i++) {
                kept.add(history.get(i));
            }
        }
        return copy;
    }

    /**
     * Handle {@code GET {base}/.well-known/agent-card.json}.
     *
     * @param _call
     *            the call to handle
     * @throws IOException
     *             if the response cannot be written
     */
    private void agentCard(final HttpCall _call) throws IOException {
        final String path = _call.getPath();
        final String prefix = path.substring(0, path.length() - CARD_SUFFIX.length());
        final String host = isBlank(_call.getHeader("Host")) ? "localhost" : _call.getHeader("Host");
        final ObjectNode card = Json.object();
        card.put("name", AGENT_NAME);
        card.put("description", "Mock A2A agent of the dbsdk mock server. It answers every message with a deterministic reply.");
        card.put("version", "1.0.0");
        final ObjectNode iface = card.putArray("supportedInterfaces").addObject();
        iface.put("url", "http://" + host + prefix);
        iface.put("protocolBinding", "HTTP+JSON");
        iface.put("protocolVersion", "1.0");
        final ObjectNode capabilities = card.putObject("capabilities");
        capabilities.put("streaming", false);
        capabilities.put("pushNotifications", false);
        card.putArray("defaultInputModes").add("text/plain");
        card.putArray("defaultOutputModes").add("text/plain");
        final ObjectNode skill = card.putArray("skills").addObject();
        skill.put("id", "echo");
        skill.put("name", "Echo");
        skill.put("description", "Replies with the text it was sent.");
        skill.putArray("tags").add("mock");
        if (null != m_config.getA2aApiKey()) {
            card.putObject("securitySchemes").putObject("bearer").putObject("httpAuthSecurityScheme").put("scheme", "Bearer");
        }
        _call.sendJson(200, card, "application/a2a+json");
    }

    /**
     * Handle {@code POST {base}/tasks/{id}:cancel}.
     *
     * @param _call
     *            the call to handle
     * @param _taskId
     *            the id from the path
     * @throws IOException
     *             if the response cannot be written
     */
    private void cancelTask(final HttpCall _call, final String _taskId) throws IOException {
        final Map<String, ObjectNode> tasks = m_state.getA2aTasks();
        synchronized (tasks) {
            final ObjectNode task = tasks.get(_taskId);
            if (null == task) {
                error(_call, 404, "TASK_NOT_FOUND", "The specified task ID does not exist or is not accessible");
                return;
            }
            if (isTerminal(task.path("status").path("state").asText())) {
                error(_call, 409, "TASK_NOT_CANCELABLE", "The task is already in a terminal state and can not be canceled");
                return;
            }
            m_state.getA2aPending().remove(_taskId);
            setStatus(task, "TASK_STATE_CANCELED", null);
            _call.sendJson(200, view(task, null), "application/a2a+json");
        }
    }

    @Override
    public String getServiceName() {
        return "a2a";
    }

    /**
     * Handle {@code GET {base}/tasks/{id}}. A working task is completed after it has been returned once, so a client sees it working and then completed.
     *
     * @param _call
     *            the call to handle
     * @param _taskId
     *            the id from the path
     * @throws IOException
     *             if the response cannot be written
     */
    private void getTask(final HttpCall _call, final String _taskId) throws IOException {
        Integer historyLength = null;
        final String historyText = _call.getQuery().get("historyLength");
        if (!isBlank(historyText)) {
            try {
                historyLength = Integer.valueOf(historyText.trim());
            } catch (final NumberFormatException _e) {
                error(_call, 400, "INVALID_ARGUMENT", "historyLength must be an integer");
                return;
            }
        }
        final Map<String, ObjectNode> tasks = m_state.getA2aTasks();
        synchronized (tasks) {
            final ObjectNode task = tasks.get(_taskId);
            if (null == task) {
                error(_call, 404, "TASK_NOT_FOUND", "The specified task ID does not exist or is not accessible");
                return;
            }
            final ObjectNode snapshot = view(task, historyLength);
            final String pending = m_state.getA2aPending().remove(_taskId);
            if (null != pending) {
                complete(task, pending);
            }
            _call.sendJson(200, snapshot, "application/a2a+json");
        }
    }

    /**
     * Route an A2A request by path suffix and method.
     *
     * @param _call
     *            the call to handle
     * @throws IOException
     *             if the response cannot be written
     */
    @Override
    public void handle(final HttpCall _call) throws IOException {
        final String path = _call.getPath();
        if (path.endsWith(CARD_SUFFIX)) {
            // The Agent Card is public; everything else needs the key when one is configured
            if ("GET".equals(_call.getMethod())) {
                agentCard(_call);
            } else {
                error(_call, 405, "UNSUPPORTED_OPERATION", "Use GET for the Agent Card");
            }
            return;
        }
        if (!isAuthorized(_call) || !isVersionSupported(_call)) {
            return;
        }
        if (path.endsWith(SEND_SUFFIX)) {
            if ("POST".equals(_call.getMethod())) {
                sendMessage(_call);
            } else {
                error(_call, 405, "UNSUPPORTED_OPERATION", "Use POST to send a message");
            }
            return;
        }
        final String rest = path.substring(path.lastIndexOf(TASKS_INFIX) + TASKS_INFIX.length());
        if (rest.endsWith(CANCEL_SUFFIX)) {
            if ("POST".equals(_call.getMethod())) {
                cancelTask(_call, rest.substring(0, rest.length() - CANCEL_SUFFIX.length()));
            } else {
                error(_call, 405, "UNSUPPORTED_OPERATION", "Use POST to cancel a task");
            }
        } else if (!"GET".equals(_call.getMethod())) {
            error(_call, 405, "UNSUPPORTED_OPERATION", "Use GET to get a task");
        } else if (rest.isEmpty() || rest.contains("/")) {
            error(_call, 404, "TASK_NOT_FOUND", "No task id in the path");
        } else {
            getTask(_call, rest);
        }
    }

    /**
     * Enforce {@code --a2a-api-key} when it is configured.
     *
     * @param _call
     *            the call to check
     * @return true if the call may proceed
     * @throws IOException
     *             if an error response cannot be written
     */
    private boolean isAuthorized(final HttpCall _call) throws IOException {
        final String required = m_config.getA2aApiKey();
        if (null == required || required.equals(_call.getBearerToken())) {
            return true;
        }
        error(_call, 401, "UNAUTHENTICATED", isBlank(_call.getBearerToken()) ? "Missing bearer token" : "Invalid bearer token");
        return false;
    }

    /**
     * Require an {@code A2A-Version} header for version 1.x. Like a real v1.0 agent, a request without the header is treated as version 0.3 and refused.
     *
     * @param _call
     *            the call to check
     * @return true if the call may proceed
     * @throws IOException
     *             if an error response cannot be written
     */
    private boolean isVersionSupported(final HttpCall _call) throws IOException {
        final String version = _call.getHeader("A2A-Version");
        if (null != version && version.trim().toLowerCase(Locale.ROOT).matches("1(\\.\\d+)?")) {
            return true;
        }
        error(_call, 400, "VERSION_NOT_SUPPORTED", "The A2A version " + (isBlank(version) ? "0.3 (no A2A-Version header)" : version.trim()) + " is not supported. Supported: 1.0");
        return false;
    }

    /**
     * Handle {@code POST {base}/message:send}.
     *
     * @param _call
     *            the call to handle
     * @throws IOException
     *             if the response cannot be written
     */
    private void sendMessage(final HttpCall _call) throws IOException {
        final JsonNode body = _call.getJson();
        final JsonNode message = null == body ? null : body.get("message");
        if (null == message || !message.isObject()) {
            error(_call, 400, "INVALID_ARGUMENT", "The request must contain a message object");
            return;
        }
        if (!"ROLE_USER".equals(Json.text(message, "role"))) {
            error(_call, 400, "INVALID_ARGUMENT", "message.role must be ROLE_USER");
            return;
        }
        if (isBlank(Json.text(message, "messageId"))) {
            error(_call, 400, "INVALID_ARGUMENT", "message.messageId is required");
            return;
        }
        final String prompt = messageText(message);
        final Directives directives = Directives.parse(prompt);
        directives.applyDelay();
        if (isBlank(Directives.strip(prompt))) {
            error(_call, 400, "INVALID_ARGUMENT", "The message needs a part with text");
            return;
        }
        if (directives.isErrorRequested()) {
            final int status = directives.getStatus().intValue();
            error(_call, status, 503 == status ? "UNAVAILABLE" : "INTERNAL", "Mock error requested via directive (" + reason(status) + ").");
            return;
        }
        if (directives.isMalformed()) {
            final ObjectNode resp = Json.object();
            resp.put("note", "malformed response requested via directive");
            _call.sendJson(200, resp, "application/a2a+json");
            return;
        }

        final String reply = TextGen.generate("a2a", AGENT_NAME, prompt, directives, null).getText();
        final String state = null == directives.getState() ? "" : directives.getState();
        if ("message".equals(state)) {
            final ObjectNode resp = Json.object();
            final ObjectNode msg = resp.putObject("message");
            msg.put("messageId", "msg-" + randomHex(12));
            msg.put("role", "ROLE_AGENT");
            msg.putArray("parts").addObject().put("text", reply);
            _call.sendJson(200, resp, "application/a2a+json");
            return;
        }

        final JsonNode configuration = body.get("configuration");
        final Integer historyLength = null == configuration ? null : Json.integer(configuration, "historyLength");
        final boolean returnImmediately = Json.isTrue(configuration, "returnImmediately");
        final Map<String, ObjectNode> tasks = m_state.getA2aTasks();
        synchronized (tasks) {
            final String taskId = Json.text(message, "taskId");
            final ObjectNode task;
            if (isBlank(taskId)) {
                task = Json.object();
                task.put("id", "task-" + randomHex(16));
                task.put("contextId", isBlank(Json.text(message, "contextId")) ? "ctx-" + randomHex(16) : Json.text(message, "contextId"));
                task.putArray("history");
                tasks.put(task.get("id").asText(), task);
            } else {
                task = tasks.get(taskId);
                if (null == task) {
                    error(_call, 404, "TASK_NOT_FOUND", "The specified task ID does not exist or is not accessible");
                    return;
                }
                if (isTerminal(task.path("status").path("state").asText())) {
                    error(_call, 400, "UNSUPPORTED_OPERATION", "The task is in a terminal state and can not accept messages");
                    return;
                }
            }
            ((ArrayNode) task.get("history")).add(message.deepCopy());
            task.remove("artifacts");

            if ("working".equals(state) || (returnImmediately && state.isEmpty())) {
                setStatus(task, "TASK_STATE_WORKING", null);
                m_state.getA2aPending().put(task.get("id").asText(), reply);
            } else if ("input-required".equals(state) || "input_required".equals(state)) {
                setStatus(task, "TASK_STATE_INPUT_REQUIRED", "Mock agent needs more input to answer: " + Directives.strip(prompt));
            } else if ("failed".equals(state)) {
                setStatus(task, "TASK_STATE_FAILED", "Mock agent failed the task as requested via directive.");
            } else {
                complete(task, reply);
            }
            final ObjectNode resp = Json.object();
            resp.set("task", view(task, historyLength));
            _call.sendJson(200, resp, "application/a2a+json");
        }
    }
}
