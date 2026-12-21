package com.ibm.dbsdk.mock.handlers;

import java.io.IOException;

import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.node.ArrayNode;
import com.fasterxml.jackson.databind.node.ObjectNode;
import com.ibm.dbsdk.mock.Directives;
import com.ibm.dbsdk.mock.HttpCall;
import com.ibm.dbsdk.mock.Json;
import com.ibm.dbsdk.mock.MockState;
import com.ibm.dbsdk.mock.TextGen;

/**
 * Emulates the native Google Gemini API used by {@code gemini_generate_v1}:
 * <ul>
 * <li>{@code POST /v1beta/models/{model}:generateContent}</li>
 * <li>{@code GET /v1beta/models} (model list, used by {@code gemini_getmodels_v1})</li>
 * </ul>
 * The API key is expected in the {@code x-goog-api-key} header and is only enforced when {@code --gemini-api-key} is configured.
 */
public final class GeminiHandler extends ServiceHandler {

    private static final String s_actionSuffix = ":generateContent";

    private static final String s_modelsPath = "/v1beta/models";

    private static final String s_modelsPrefix = "/v1beta/models/";

    public GeminiHandler(final MockState _state) {
        super(_state);
    }

    /**
     * Collect all the text parts of a {@code contents} array (or of a single content object such as a system instruction), so directives can be found anywhere in the request.
     *
     * @param _node
     *            a {@code contents} array or a single content object; may be null
     * @return the text, parts separated by newlines
     */
    private static String allText(final JsonNode _node) {
        final StringBuilder sb = new StringBuilder();
        if (null == _node) {
            return sb.toString();
        }
        if (_node.isArray()) {
            for (final JsonNode content : _node) {
                sb.append(allText(content));
            }
            return sb.toString();
        }
        final JsonNode parts = _node.get("parts");
        if (null != parts && parts.isArray()) {
            for (final JsonNode part : parts) {
                final String text = Json.text(part, "text");
                if (null != text) {
                    sb.append(text).append('\n');
                }
            }
        }
        return sb.toString();
    }

    /**
     * Send a Gemini-style error ({@code {"error": {code, message, status}}}).
     *
     * @param _call
     *            the call to answer
     * @param _status
     *            the HTTP status
     * @param _message
     *            the error message
     * @throws IOException
     *             if the response cannot be written
     */
    private static void error(final HttpCall _call, final int _status, final String _message) throws IOException {
        final ObjectNode err = Json.object();
        final ObjectNode e = err.putObject("error");
        e.put("code", _status);
        e.put("message", _message);
        e.put("status", statusName(_status));
        _call.sendJson(_status, err);
    }

    /**
     * Find the text the reply should answer: the last content with the role {@code user} (or without a role), or the last content of any role if there is none.
     *
     * @param _contents
     *            the non-empty {@code contents} array
     * @return the text of that content
     */
    private static String lastUserText(final JsonNode _contents) {
        JsonNode last = null;
        for (final JsonNode content : _contents) {
            final String role = Json.text(content, "role");
            if (null == role || "user".equals(role)) {
                last = content;
            }
        }
        return allText(null == last ? _contents.get(_contents.size() - 1) : last).trim();
    }

    /**
     * @param _status
     *            the HTTP status
     * @return the Google API status name for the HTTP status
     */
    private static String statusName(final int _status) {
        if (400 == _status) {
            return "INVALID_ARGUMENT";
        }
        if (401 == _status) {
            return "UNAUTHENTICATED";
        }
        if (403 == _status) {
            return "PERMISSION_DENIED";
        }
        if (404 == _status) {
            return "NOT_FOUND";
        }
        if (429 == _status) {
            return "RESOURCE_EXHAUSTED";
        }
        if (503 == _status) {
            return "UNAVAILABLE";
        }
        return "INTERNAL";
    }

    /**
     * Handle {@code POST /v1beta/models/{model}:generateContent}.
     *
     * @param _call
     *            the call to handle
     * @param _model
     *            the model taken from the URL path
     * @throws IOException
     *             if the response cannot be written
     */
    private void generateContent(final HttpCall _call, final String _model) throws IOException {
        if (!isAuthorized(_call)) {
            return;
        }
        final JsonNode body = _call.getJson();
        if (null == body || !body.isObject()) {
            error(_call, 400, "Invalid JSON payload received.");
            return;
        }
        final JsonNode contents = body.get("contents");
        if (null == contents || !contents.isArray() || 0 == contents.size()) {
            error(_call, 400, "* GenerateContentRequest.contents: contents is not specified");
            return;
        }
        for (final JsonNode content : contents) {
            final JsonNode parts = content.get("parts");
            if (null == parts || !parts.isArray() || 0 == parts.size()) {
                error(_call, 400, "* GenerateContentRequest.contents: parts is not specified");
                return;
            }
        }
        final Directives directives = Directives.parse(allText(contents), allText(body.get("systemInstruction")));
        directives.applyDelay();
        if (directives.isErrorRequested()) {
            error(_call, directives.getStatus().intValue(), "Mock error requested via directive (" + reason(directives.getStatus().intValue()) + ").");
            return;
        }

        final String prompt = lastUserText(contents);
        final JsonNode generationConfig = body.get("generationConfig");
        final TextGen.Result result = TextGen.generate("gemini", _model, prompt, directives, Json.integer(generationConfig, "maxOutputTokens"));
        final int promptTokens = TextGen.countTokens(allText(contents));

        final ObjectNode resp = Json.object();
        if (directives.isMalformed()) {
            // Like a blocked prompt: no candidates
            resp.putObject("promptFeedback").put("blockReason", "OTHER");
        } else {
            Integer candidates = Json.integer(generationConfig, "candidateCount");
            if (null == candidates || candidates.intValue() < 1) {
                candidates = Integer.valueOf(1);
            }
            final ArrayNode arr = resp.putArray("candidates");
            for (int i = 0; i < candidates.intValue(); i++) {
                final ObjectNode c = arr.addObject();
                final ObjectNode content = c.putObject("content");
                content.put("role", "model");
                content.putArray("parts").addObject().put("text", result.getText());
                c.put("finishReason", result.isTruncated() ? "MAX_TOKENS" : "STOP");
                c.put("index", i);
            }
        }
        final ObjectNode usage = resp.putObject("usageMetadata");
        usage.put("promptTokenCount", promptTokens);
        if (!directives.isMalformed()) {
            usage.put("candidatesTokenCount", result.getTokens());
        }
        usage.put("totalTokenCount", promptTokens + (directives.isMalformed() ? 0 : result.getTokens()));
        resp.put("modelVersion", _model);
        resp.put("responseId", randomHex(22));
        _call.sendJson(200, resp);
    }

    @Override
    public String getServiceName() {
        return "gemini";
    }

    /**
     * Route a Gemini request by path.
     *
     * @param _call
     *            the call to handle
     * @throws IOException
     *             if the response cannot be written
     */
    @Override
    public void handle(final HttpCall _call) throws IOException {
        final String path = _call.getPath();
        if (s_modelsPath.equals(path)) {
            if (!"GET".equals(_call.getMethod())) {
                error(_call, 405, "Method not allowed. Use GET.");
                return;
            }
            listModels(_call);
            return;
        }
        if (!path.startsWith(s_modelsPrefix) || !path.endsWith(s_actionSuffix) || path.length() <= s_modelsPrefix.length() + s_actionSuffix.length()) {
            error(_call, 404, "Requested entity was not found.");
            return;
        }
        if (!"POST".equals(_call.getMethod())) {
            error(_call, 405, "Method not allowed. Use POST.");
            return;
        }
        generateContent(_call, path.substring(s_modelsPrefix.length(), path.length() - s_actionSuffix.length()));
    }

    /**
     * Handle {@code GET /v1beta/models}: a fixed list of models, like Gemini's model list ({@code name} has the {@code models/} prefix).
     *
     * @param _call
     *            the call to handle
     * @throws IOException
     *             if the response cannot be written
     */
    private void listModels(final HttpCall _call) throws IOException {
        if (!isAuthorized(_call)) {
            return;
        }
        final ObjectNode resp = Json.object();
        final ArrayNode models = resp.putArray("models");
        addModel(models, "gemini-3.6-flash", "Gemini 3.6 Flash", "Mock fast model", 1048576, 65536, "generateContent", "countTokens");
        addModel(models, "gemini-3.8-flash", "Gemini 3.8 Flash", "Mock newer fast model", 1048576, 65536, "generateContent", "countTokens");
        addModel(models, "gemini-embedding-001", "Gemini Embedding 001", "Mock embedding model", 2048, 1, "embedContent");
        _call.sendJson(200, resp);
    }

    private static void addModel(final ArrayNode _models, final String _id, final String _displayName, final String _description, final int _inputLimit, final int _outputLimit,
        final String... _methods) {
        final ObjectNode m = _models.addObject();
        m.put("name", "models/" + _id);
        m.put("version", "001");
        m.put("displayName", _displayName);
        m.put("description", _description);
        m.put("inputTokenLimit", _inputLimit);
        m.put("outputTokenLimit", _outputLimit);
        final ArrayNode methods = m.putArray("supportedGenerationMethods");
        for (final String method : _methods) {
            methods.add(method);
        }
    }

    /**
     * Enforce {@code --gemini-api-key} when it is configured, sending Gemini's errors otherwise.
     *
     * @param _call
     *            the call to check
     * @return true if the call may proceed
     * @throws IOException
     *             if an error response cannot be written
     */
    private boolean isAuthorized(final HttpCall _call) throws IOException {
        final String required = m_config.getGeminiApiKey();
        if (null == required) {
            return true;
        }
        final String key = _call.getHeader("x-goog-api-key");
        if (required.equals(key)) {
            return true;
        }
        if (isBlank(key)) {
            error(_call, 403, "Method doesn't allow unregistered callers (callers without established identity). Please use API Key or other form of API consumer identity to call this API.");
        } else {
            error(_call, 400, "API key not valid. Please pass a valid API key.");
        }
        return false;
    }
}
