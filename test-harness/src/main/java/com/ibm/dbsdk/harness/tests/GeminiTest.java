package com.ibm.dbsdk.harness.tests;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertTrue;

import java.sql.SQLException;
import java.util.ArrayList;
import java.util.Arrays;
import java.util.Collections;
import java.util.Iterator;
import java.util.List;
import java.util.Map;

import org.junit.jupiter.api.BeforeAll;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Tag;
import org.junit.jupiter.api.Test;

import com.fasterxml.jackson.databind.JsonNode;
import com.ibm.dbsdk.harness.MockClient;

/**
 * {@code gemini_generate_v1} against the native Gemini {@code generateContent} API, and the Gemini configuration getters. Optional fields are sent only when they are given in {@code options}.
 * The persistent {@code gemini_set*forme} setters are covered by {@link ConfTest}.
 */
@DisplayName("Google Gemini (native generateContent)")
@Tag("gemini")
final class GeminiTest extends ToolkitTest {

    private static final String API_KEY = "harness-gemini-key";

    private static final String MODEL = "gemini-3.6-flash";

    /**
     * @param _body
     *            a JSON object
     * @return its field names, sorted
     */
    private static List<String> fieldNames(final JsonNode _body) {
        final List<String> names = new ArrayList<String>();
        final Iterator<String> it = _body.fieldNames();
        while (it.hasNext()) {
            names.add(it.next());
        }
        Collections.sort(names);
        return names;
    }

    private String baseUrl() {
        return mockBaseUrl() + "/v1beta";
    }

    /**
     * Point this job's Gemini settings at the mock server.
     *
     * @throws SQLException
     *             if a setter fails
     */
    @BeforeAll
    void configureJob() throws SQLException {
        call("gemini_setbaseurlforjob(" + STR + ")", baseUrl());
        call("gemini_setmodelforjob(" + STR + ")", MODEL);
        call("gemini_setapikeyforjob(" + STR + ")", API_KEY);
    }

    @Test
    @DisplayName("api_key argument is sent in the x-goog-api-key header")
    void apiKeyArgumentIsSentInHeader() throws Exception {
        clobValue("aisqltkt.gemini_generate_v1(" + STR + ", " + STR + ", " + STR + ")", "Hello", "{}", "explicit-key");
        final JsonNode request = lastRequest("gemini");
        assertEquals("****", MockClient.header(request, "x-goog-api-key"));
        assertFalse(request.path("path").asText().contains("explicit-key"), "the key must not be in the URL: " + request.path("path").asText());
    }

    /**
     * base_url replaces the job's base URL; /models/{model}:generateContent is appended to it. The job's base URL is pointed at an unusable host for the duration of the test, so the call
     * can only succeed through the argument.
     *
     * @throws Exception
     *             if the call or the mock inspection fails
     */
    @Test
    @DisplayName("base_url argument overrides the job's base URL")
    void baseUrlArgumentOverridesJobSetting() throws Exception {
        call("gemini_setbaseurlforjob(" + STR + ")", "http://invalid.invalid/v1beta");
        try {
            final String reply = clobValue("aisqltkt.gemini_generate_v1(" + STR + ", " + STR + ", " + STR + ", " + STR + ")", "Hi", "{}", null, baseUrl());
            assertEquals("Mock gemini response from " + MODEL + ": Hi", reply);
            assertEquals("/v1beta/models/" + MODEL + ":generateContent", lastRequest("gemini").path("path").asText());
        } finally {
            call("gemini_setbaseurlforjob(" + STR + ")", baseUrl());
        }
    }

    /**
     * An explicit argument to a getter takes precedence over the job setting.
     *
     * @throws SQLException
     *             if a call fails
     */
    @Test
    @DisplayName("getters prefer an explicit argument over the job setting")
    void explicitArgumentOverridesJobSetting() throws SQLException {
        assertEquals("explicit-key", value("aisqltkt.gemini_getapikey(" + STR + ")", "explicit-key"));
        assertEquals("explicit-model", value("aisqltkt.gemini_getmodel(" + STR + ")", "explicit-model"));
        assertEquals("http://explicit.example/v1beta", value("aisqltkt.gemini_getbaseurl(" + STR + ")", "http://explicit.example/v1beta"));
    }

    private String generate(final String _prompt, final String _options) throws SQLException {
        return clobValue("aisqltkt.gemini_generate_v1(" + STR + ", " + STR + ")", _prompt, _options);
    }

    /**
     * The prompt becomes one user content with one text part, the model is in the URL path, and only {@code contents} is in the body. The recorded API key is masked.
     *
     * @throws Exception
     *             if the call or the mock inspection fails
     */
    @Test
    @DisplayName("generate sends the prompt as a user content to /models/{model}:generateContent")
    void generateSendsUserContent() throws Exception {
        assertEquals("Mock gemini response from " + MODEL + ": Hello", generate("Hello", "{}"));
        final JsonNode request = lastRequest("gemini");
        assertEquals("/v1beta/models/" + MODEL + ":generateContent", request.path("path").asText());
        assertEquals("POST", request.path("method").asText());
        assertEquals("****", MockClient.header(request, "x-goog-api-key"));
        assertTrue(MockClient.header(request, "Content-Type").startsWith("application/json"), "Content-Type: " + MockClient.header(request, "Content-Type"));
        assertEquals(Arrays.asList("contents"), fieldNames(request.get("json")), "no optional fields may be sent when none are given");
        final JsonNode contents = request.path("json").path("contents");
        assertEquals(1, contents.size());
        assertEquals("user", contents.at("/0/role").asText());
        assertEquals(1, contents.at("/0/parts").size());
        assertEquals("Hello", contents.at("/0/parts/0/text").asText());
    }

    /**
     * gemini_getmodels_v1 sends a GET with the key in the x-goog-api-key header, and returns one row per model with the {@code models/} prefix removed.
     *
     * @throws Exception
     *             if the call or the mock inspection fails
     */
    @Test
    @DisplayName("gemini_getmodels_v1 lists the models as a table")
    void getModelsListsModels() throws Exception {
        final List<Map<String, String>> rows = db().queryRows("select * from table(aisqltkt.gemini_getmodels_v1()) x order by model_id");
        assertEquals(3, rows.size(), rows.toString());
        assertEquals("gemini-3.6-flash", rows.get(0).get("MODEL_ID").trim());
        assertEquals("Gemini 3.6 Flash", rows.get(0).get("DISPLAY_NAME").trim());
        assertEquals("1048576", rows.get(0).get("INPUT_TOKEN_LIMIT").trim());
        assertEquals("65536", rows.get(0).get("OUTPUT_TOKEN_LIMIT").trim());
        assertTrue(rows.get(0).get("SUPPORTED_METHODS").contains("\"generateContent\""), rows.get(0).toString());
        assertEquals("gemini-embedding-001", rows.get(2).get("MODEL_ID").trim());
        assertFalse(rows.get(2).get("SUPPORTED_METHODS").contains("generateContent"), rows.get(2).toString());
        final JsonNode request = lastRequest("gemini");
        assertEquals("GET", request.path("method").asText());
        assertEquals("/v1beta/models", request.path("path").asText());
        assertEquals("****", MockClient.header(request, "x-goog-api-key"));
    }

    @Test
    @DisplayName("generate returns the model's text unchanged")
    void generateReturnsTextUnchanged() throws SQLException {
        assertEquals("Line one. \"Quoted\" & <tagged> text!", generate("[[mock:reply=Line one. \"Quoted\" & <tagged> text!]]", "{}"));
    }

    @Test
    @DisplayName("generate preserves non-ASCII text (CCSID 1208)")
    void generateRoundTripsUnicode() throws SQLException {
        final String prompt = "Gr\u00fc\u00dfe, \u4e16\u754c \u2713";
        assertEquals("Mock gemini response from " + MODEL + ": " + prompt, generate(prompt, "{}"));
    }

    @Test
    @DisplayName("generate signals SQLSTATE 38002 on an HTTP error, without the API key in the message")
    void httpErrorSignals38002() {
        final SQLException e = assertSqlState("38002", () -> generate("slow down [[mock:status=429]]", "{}"));
        assertTrue(e.getMessage().contains("429"), "message should name the HTTP status: " + e.getMessage());
        assertFalse(e.getMessage().contains(API_KEY), "message must not contain the API key: " + e.getMessage());
    }

    /**
     * Gemini answers a blocked prompt with 200 and no candidates. The function then returns the whole response.
     *
     * @throws SQLException
     *             if the call fails
     */
    @Test
    @DisplayName("generate returns the full body when candidates[0].content.parts[0].text is missing")
    void malformedResponseReturnsFullBody() throws SQLException {
        final JsonNode reply = json(generate("x [[mock:malformed]]", "{}"));
        assertFalse(reply.has("candidates"));
        assertEquals("OTHER", reply.at("/promptFeedback/blockReason").asText());
        assertTrue(reply.has("usageMetadata"), reply.toString());
    }

    /**
     * max_tokens alone adds only generationConfig.maxOutputTokens, and the mock truncates the reply.
     *
     * @throws Exception
     *             if the call or the mock inspection fails
     */
    @Test
    @DisplayName("max_tokens alone adds only generationConfig.maxOutputTokens and limits the reply")
    void maxTokensAloneAddsOnlyMaxOutputTokens() throws Exception {
        assertEquals("Mock gemini response", generate("Hello", "{\"max_tokens\": 3}"));
        final JsonNode body = lastRequestJson("gemini");
        assertEquals(Arrays.asList("contents", "generationConfig"), fieldNames(body));
        assertEquals(Arrays.asList("maxOutputTokens"), fieldNames(body.get("generationConfig")));
        assertJsonNumber(3, body.get("generationConfig"), "maxOutputTokens");
    }

    @Test
    @DisplayName("model_id option overrides the job's model and is placed in the URL path")
    void modelIdOptionOverridesJobModel() throws Exception {
        assertEquals("Mock gemini response from gemini-3.8-flash: Hi", generate("Hi", "{\"model_id\": \"gemini-3.8-flash\"}"));
        final JsonNode request = lastRequest("gemini");
        assertEquals("/v1beta/models/gemini-3.8-flash:generateContent", request.path("path").asText());
        assertFalse(request.path("json").has("model"), "the model belongs in the URL, not in the body: " + request.path("json"));
        assertFalse(request.path("json").has("model_id"), request.path("json").toString());
    }

    /**
     * Every OpenAI-style option is mapped to its Gemini generationConfig field with the right JSON type.
     *
     * @throws Exception
     *             if the call or the mock inspection fails
     */
    @Test
    @DisplayName("sampling options are mapped to generationConfig fields")
    void samplingOptionsAreMapped() throws Exception {
        final String options = "{\"max_tokens\": 50, \"temperature\": 0.25, \"top_p\": 0.95, \"top_k\": 40, \"n\": 2, \"seed\": 7, \"presence_penalty\": 0.5, \"frequency_penalty\": -0.5,"
            + " \"stop\": \"zzz\", \"response_mime_type\": \"text/plain\"}";
        generate("Hello", options);
        final JsonNode body = lastRequestJson("gemini");
        assertEquals(Arrays.asList("contents", "generationConfig"), fieldNames(body));
        final JsonNode config = body.get("generationConfig");
        assertJsonNumber(50, config, "maxOutputTokens");
        assertJsonNumber(0.25, config, "temperature");
        assertJsonNumber(0.95, config, "topP");
        assertJsonNumber(40, config, "topK");
        assertJsonNumber(2, config, "candidateCount");
        assertJsonNumber(7, config, "seed");
        assertJsonNumber(0.5, config, "presencePenalty");
        assertJsonNumber(-0.5, config, "frequencyPenalty");
        assertTrue(config.path("stopSequences").isArray(), "stopSequences must be an array: " + config);
        assertEquals(1, config.path("stopSequences").size());
        assertEquals("zzz", config.at("/stopSequences/0").asText());
        assertEquals("text/plain", config.path("responseMimeType").asText());
        assertEquals(10, config.size(), "unexpected fields: " + config);
    }

    /**
     * A JSON response schema is passed through as a JSON object, not as a string.
     *
     * @throws Exception
     *             if the call or the mock inspection fails
     */
    @Test
    @DisplayName("response_mime_type and response_schema are mapped to generationConfig")
    void responseSchemaIsMapped() throws Exception {
        generate("List a colour", "{\"response_mime_type\": \"application/json\", \"response_schema\": {\"type\": \"OBJECT\", \"properties\": {\"colour\": {\"type\": \"STRING\"}}}}");
        final JsonNode config = lastRequestJson("gemini").path("generationConfig");
        assertEquals("application/json", config.path("responseMimeType").asText());
        assertTrue(config.path("responseSchema").isObject(), "responseSchema must be an object: " + config);
        assertEquals("OBJECT", config.at("/responseSchema/type").asText());
        assertEquals("STRING", config.at("/responseSchema/properties/colour/type").asText());
    }

    @Test
    @DisplayName("safety_settings is passed through as the top-level safetySettings array")
    void safetySettingsArePassedThrough() throws Exception {
        generate("Hello", "{\"safety_settings\": [{\"category\": \"HARM_CATEGORY_HARASSMENT\", \"threshold\": \"BLOCK_ONLY_HIGH\"}]}");
        final JsonNode body = lastRequestJson("gemini");
        assertEquals(Arrays.asList("contents", "safetySettings"), fieldNames(body));
        assertTrue(body.path("safetySettings").isArray(), body.toString());
        assertEquals("HARM_CATEGORY_HARASSMENT", body.at("/safetySettings/0/category").asText());
        assertEquals("BLOCK_ONLY_HIGH", body.at("/safetySettings/0/threshold").asText());
    }

    @Test
    @DisplayName("system_instruction is sent as systemInstruction.parts[0].text")
    void systemInstructionIsMapped() throws Exception {
        generate("Hello", "{\"system_instruction\": \"Answer in \\\"one\\\" word.\"}");
        final JsonNode body = lastRequestJson("gemini");
        assertEquals(Arrays.asList("contents", "systemInstruction"), fieldNames(body));
        assertEquals(1, body.at("/systemInstruction/parts").size());
        assertEquals("Answer in \"one\" word.", body.at("/systemInstruction/parts/0/text").asText());
    }

    /**
     * Values set with the *forjob procedures are returned by the getters.
     *
     * @throws SQLException
     *             if a call fails
     */
    @Test
    @DisplayName("*forjob settings are returned by the getters")
    void jobSettingsAreReturnedByGetters() throws SQLException {
        assertEquals(API_KEY, value("aisqltkt.gemini_getapikey()"));
        assertEquals(MODEL, value("aisqltkt.gemini_getmodel()"));
        assertEquals(baseUrl(), value("aisqltkt.gemini_getbaseurl()"));
    }
}
