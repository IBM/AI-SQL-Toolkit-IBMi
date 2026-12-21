-- ## watsonx main functionality
-- ### Usage note regarding model gateway
-- IBM Cloud data platform now has a model gateway which should be generally preferred over the classic watsonx.ai approach enabled here.
-- For more information see https://dataplatform.cloud.ibm.com/docs/content/wsj/analyze-data/fm-model-gateway-overview.html?context=wx&audience=wdp&locale=en

-- #### **Function:** `wx_generate_v1`

-- **Description:** calls a large language model in [watsonx.ai](https://www.ibm.com/products/watsonx-ai) to generate a response based on the input message.
-- It logs in by itself (see `wx_authenticate_v1`), so there is no need to authenticate first. The API key
-- and project ID are the ones returned by `wx_GetApiKey` and `wx_GetProjectId`.

-- **Input parameters:**
-- - `TEXT` (required): The prompt text for the LLM.
-- - `MODEL_ID` (optional): The watsonx model ID to use (default: `meta-llama/llama-3-3-70b-instruct`).
-- - `PARAMETERS` (optional): Extra parameters to the watsonx generation APIs.
--
-- **Return type:**
-- - `varchar(10000) ccsid 1208`
--
-- **Return value:**
-- - The generated text
--
-- **Errors:**
-- - SQLSTATE `38001` if the job could not log in (see `wx_authenticate_v1`).
-- - SQLSTATE `38002` if watsonx.ai does not return generated text. The message has the HTTP status
--   and the error reported by watsonx.ai, and the response is written to the job log.
--   If watsonx.ai rejected the access token (HTTP 401), the token is discarded, so the next call logs in again.
create or replace function aisqltkt.wx_generate_v1(
  text varchar(1000) ccsid 1208,
  model_id varchar(128) ccsid 1208 default 'meta-llama/llama-3-3-70b-instruct',
  parameters varchar(1000) ccsid 1208 default null
)
  returns varchar(10000) ccsid 1208
  modifies sql data
  not deterministic
  no external action
  set option usrprf = *user, dynusrprf = *user, commit = *none
begin

  -- https://cloud.ibm.com/apidocs/watsonx-ai#text-generation
  declare response_header Varchar(10000) CCSID 1208;
  declare response_message Varchar(10000) CCSID 1208;
  declare watsonx_response Varchar(10000) CCSID 1208;
  declare error_message Varchar(1000) CCSID 1208;
  declare failure Varchar(2000) CCSID 1208;
  declare response_code int default 0;
  declare logged_in char(1) ccsid 1208;

  -- Signals 38001 with the reason if we cannot log in
  set logged_in = aisqltkt.wx_authenticate_v1();

  if parameters is null then
    set parameters = aisqltkt.parameters(max_new_tokens => 100, time_limit => 1000);
  end if;

  -- todo: support this url:
  -- aisqltkt.geturl('/' concat id_or_name concat '/text/generation'),

  select RESPONSE_MESSAGE, RESPONSE_HTTP_HEADER
  into response_message, response_header
  from table(HTTP_POST_VERBOSE(
    aisqltkt.geturl('/text/generation'),
    json_object('model_id': model_id, 'input': text, 'parameters': parameters format json, 'project_id': aisqltkt.wx_GetProjectId()),
    json_object('headers': json_object('Authorization': 'Bearer ' concat aisqltkt.wx_JobBearerToken, 'Content-Type': 'application/json', 'Accept': 'application/json'))
  )) x;

  set response_code = json_value(response_header, '$.HTTP_STATUS_CODE');

  if (response_code = 200) then
    set watsonx_response = json_value(response_message, '$.results[0].generated_text');

    if (watsonx_response is not null) then
      return watsonx_response;
    end if;
    set error_message = 'no generated text in the response';
  else
    set error_message = json_value(response_message, '$.errors[0].message');
  end if;

  -- A rejected token (revoked, or expired earlier than we thought) is dropped, so the next call logs in again.
  -- This is the same as wx_logoutJob. It is done inline because calling that procedure here makes the
  -- client see SQL0577 instead of the SIGNAL below.
  if (response_code = 401) then
    set aisqltkt.wx_JobBearerToken = null;
    set aisqltkt.wx_JobTokenExpires = null;
  end if;

  set failure = 'watsonx request failed (HTTP ' concat coalesce(trim(char(response_code)), '?') concat ')'
    concat coalesce(': ' concat error_message, '');
  -- Log before signalling: SIGNAL ends the function.
  -- The text is cut after converting to CCSID 37, because a byte cut of UTF-8 text can split a
  -- multi-byte character (SQL0191). lprintf takes at most 1000 bytes, and the job log keeps about 512.
  call systools.lprintf(cast(failure concat ' ' concat coalesce(response_message, '') as varchar(800) ccsid 37));
  signal sqlstate '38002' set message_text = failure;

  return '*ERROR';
end;
