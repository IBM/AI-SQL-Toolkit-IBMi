-- ## Google Gemini generation functions

-- #### **Function:** `gemini_generate_v1`

-- **Description:** Uses the native Google Gemini `generateContent` API to generate a
-- reply to the given prompt. The prompt is sent as a `user` role content part. The API key
-- is sent in the `x-goog-api-key` header (never in the URL). Only options that are
-- explicitly provided in `options` are sent to Gemini; everything else uses the Gemini defaults.
--
-- **Input parameters:**
-- - `PROMPT` (required): The input prompt for the LLM.
-- - `options` (optional): JSON object containing optional parameters. The OpenAI-style names
--   used by the other providers are mapped to the Gemini names shown in parentheses:
--   - `model_id`: The Gemini model to use (for example `gemini-3.6-flash`). It is placed in the
--     request URL. If not provided, uses the configured model.
--   - `max_tokens`: Maximum number of tokens to generate (`generationConfig.maxOutputTokens`).
--   - `temperature`: Sampling temperature (`generationConfig.temperature`).
--   - `top_p`: Nucleus sampling probability mass (`generationConfig.topP`).
--   - `top_k`: Number of highest probability tokens to consider (`generationConfig.topK`).
--   - `n`: Number of response candidates to generate (`generationConfig.candidateCount`).
--     Only the first candidate is returned.
--   - `stop`: A sequence where generation should stop (`generationConfig.stopSequences`).
--   - `seed`: Seed for deterministic sampling (`generationConfig.seed`).
--   - `presence_penalty`: Penalty for tokens based on presence (`generationConfig.presencePenalty`).
--   - `frequency_penalty`: Penalty for tokens based on frequency (`generationConfig.frequencyPenalty`).
--   - `response_mime_type`: The MIME type of the response, for example `application/json`
--     (`generationConfig.responseMimeType`).
--   - `response_schema`: A JSON object describing the response structure
--     (`generationConfig.responseSchema`). Use together with `response_mime_type`.
--   - `system_instruction`: A system instruction that steers the model (`systemInstruction`).
--   - `safety_settings`: A JSON array of `{"category": "...", "threshold": "..."}` objects
--     (`safetySettings`).
-- - `api_key_` (optional): API key for authentication. If not provided, uses the configured key.
-- - `base_url` (optional): Base URL for the Gemini API (must end before `/models/...`).
--   If not provided, uses the configured base URL, or `https://generativelanguage.googleapis.com/v1beta`.
--
-- **Return type:**
-- - `clob(2G) ccsid 1208`
--
-- **Return value:**
-- - The text of `candidates[0].content.parts[0].text` from the API response,
--   or the full JSON body if that path cannot be parsed (for example when the prompt
--   or the response was blocked by Gemini).

create or replace function aisqltkt.gemini_generate_v1(
  prompt varchar(32000) ccsid 1208,
  options varchar(32000) ccsid 1208 default '{}',
  api_key_  varchar(8000) ccsid 1208 default NULL,
  base_url varchar(1000) ccsid 1208 default NULL
)
  returns clob(2G) ccsid 1208
  modifies sql data
  not deterministic
  no external action
  set option usrprf = *user, dynusrprf = *user, commit = *none
begin
  declare fullUrl varchar(32500) ccsid 1208 default NULL;
  declare response_header clob(32K) ccsid 1208;
  declare response_message clob(2G) ccsid 1208;
  declare response_code int default 500;
  declare api_key varchar(8000) ccsid 1208;
  declare http_options varchar(32400) ccsid 1208;
  declare response_text clob(2G) ccsid 1208;
  declare req_body clob(64K) ccsid 1208;

  -- Extract parameters from options
  declare model_id varchar(1000) ccsid 1208;
  declare max_tokens integer;
  declare temperature decimal(4,2);
  declare top_p decimal(4,2);
  declare top_k integer;
  declare n integer;
  declare stop_token varchar(1000) ccsid 1208;
  declare seed integer;
  declare presence_penalty decimal(4,2);
  declare frequency_penalty decimal(4,2);
  declare response_mime_type varchar(100) ccsid 1208;
  declare response_schema varchar(8000) ccsid 1208;
  declare system_instruction varchar(8000) ccsid 1208;
  declare safety_settings varchar(8000) ccsid 1208;

  -- Intermediate JSON fragments
  declare gen_config varchar(8000) ccsid 1208;
  declare si_json varchar(8000) ccsid 1208;

  -- Get parameters from options JSON. Only the parameters the caller provides are non-null.
  set model_id           = json_value(options, '$.model_id');
  set max_tokens         = json_value(options, '$.max_tokens');
  set temperature        = json_value(options, '$.temperature' returning decimal(4,2));
  set top_p              = json_value(options, '$.top_p' returning decimal(4,2));
  set top_k              = json_value(options, '$.top_k');
  set n                  = json_value(options, '$.n');
  set stop_token         = json_value(options, '$.stop');
  set seed               = json_value(options, '$.seed');
  set presence_penalty   = json_value(options, '$.presence_penalty' returning decimal(4,2));
  set frequency_penalty  = json_value(options, '$.frequency_penalty' returning decimal(4,2));
  set response_mime_type = json_value(options, '$.response_mime_type');
  set response_schema    = json_query(options, '$.response_schema' returning varchar(8000) ccsid 1208);
  set system_instruction = json_value(options, '$.system_instruction' returning varchar(8000) ccsid 1208);
  set safety_settings    = json_query(options, '$.safety_settings' returning varchar(8000) ccsid 1208);

  -- Get API key for authentication
  if (api_key_ is null) then
    set api_key = aisqltkt.gemini_getapikey();
  else
    set api_key = api_key_;
  end if;

  -- Build the URL. The model is part of the URL path, not of the request body.
  set fullUrl = aisqltkt.gemini_getbaseurl(nullif(trim(base_url), ''))
              concat '/models/'
              concat coalesce(model_id, aisqltkt.gemini_getmodel())
              concat ':generateContent';

  -- Set HTTP options including headers. The API key goes in the x-goog-api-key header.
  if (api_key is not null and trim(api_key) <> '') then
    set http_options = json_object(
      'ioTimeout': 2000000,
      'headers': json_object(
        'Content-Type': 'application/json',
        'x-goog-api-key': api_key
      )
    );
  else
    set http_options = json_object(
      'ioTimeout': 2000000,
      'headers': json_object(
        'Content-Type': 'application/json'
      )
    );
  end if;

  -- Build the generationConfig object. Null values are dropped (absent on null),
  -- so only the options explicitly supplied by the caller are sent.
  set gen_config = json_object(
    'maxOutputTokens':  max_tokens,
    'temperature':      cast(temperature as decfloat),
    'topP':             cast(top_p as decfloat),
    'topK':             top_k,
    'candidateCount':   n,
    'stopSequences':    case when stop_token is not null then json_array(stop_token) end format json,
    'seed':             seed,
    'presencePenalty':  cast(presence_penalty as decfloat),
    'frequencyPenalty': cast(frequency_penalty as decfloat),
    'responseMimeType': response_mime_type,
    'responseSchema':   response_schema format json
    absent on null
  );

  -- Build the systemInstruction object
  if (system_instruction is not null) then
    set si_json = json_object(
      'parts': json_array(json_object('text': system_instruction))
    );
  end if;

  -- Build the generateContent request body.
  -- The prompt is sent as a single user-role content with one text part.
  -- generationConfig, systemInstruction and safetySettings are only included
  -- when something was supplied in options.
  set req_body = json_object(
    'contents':          json_array(
                           json_object(
                             'role': 'user',
                             'parts': json_array(json_object('text': prompt))
                           )
                         ),
    'generationConfig':  nullif(gen_config, '{}') format json,
    'systemInstruction': si_json format json,
    'safetySettings':    safety_settings format json
    absent on null
  );

  -- Make the API call
  select response_message, response_http_header
  into response_message, response_header
  from table(qsys2.http_post_verbose(
               fullUrl,
               req_body,
               http_options));

  -- Get HTTP status code
  set response_code = json_value(response_header, '$.HTTP_STATUS_CODE');

  -- Process the response
  if (response_code >= 200 and response_code < 300) then
    -- Extract the text from candidates[0].content.parts[0].text (generateContent schema)
    set response_text = json_value(response_message,
                          '$.candidates[0].content.parts[0].text'
                          returning clob(2G) ccsid 1208);

    -- If parse fails (blocked prompt, no candidates, no text), return the entire JSON response
    if (response_text is null) then
      call systools.lprintf('gemini_generate_v1: content parse failed, returning full response');
      return response_message;
    end if;

    return response_text;
  end if;

  set response_text = 'An error has occured. Check the job log. HTTP response code was '
                      concat response_code concat ' from ' concat fullUrl;
  signal sqlstate '38002' set message_text = response_text;
  return null;
end;
