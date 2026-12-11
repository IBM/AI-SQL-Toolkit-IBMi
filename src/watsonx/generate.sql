-- ## watsonx main functionality
-- ### Usage note regarding model gateway
-- IBM Cloud data platform now has a model gateway which should be generally preferred over the classic watsonx.ai approach enabled here.
-- For more information see https://dataplatform.cloud.ibm.com/docs/content/wsj/analyze-data/fm-model-gateway-overview.html?context=wx&audience=wdp&locale=en

-- #### **Function:** `watsonx_generate_v1`

-- **Description:** calls a large language model in [watsonx.ai](https://www.ibm.com/products/watsonx-ai) to generate a response based on the input message.
-- It logs in by itself: the API key (`wx_GetApiKey`) is used to get an access token when the job
-- has none, and a new token is requested if the old one has expired or is rejected, so there is no need to
-- call `wx_authenticate_v1` first. The project ID is returned by `wx_GetProjectId`.

-- **Input parameters:**
-- - `TEXT` (required): The prompt text for the LLM.
-- - `MODEL_ID` (optional): The watsonx model ID to use (default: `meta-llama/llama-2-13b-chat`).
-- - `PARAMETERS` (optional): Extra parameters to the watsonx generation APIs.
--
-- **Return type:**
-- - `varchar(10000) ccsid 1208`
--
-- **Return value:**
-- - The generated text
--
-- **Errors:**
-- - SQLSTATE `38001` if no access token could be obtained, for example because no API key is set
--   or IAM rejects it (see `wx_EnsureToken`).
-- - SQLSTATE `38002` if watsonx.ai does not return generated text. The message has the HTTP status
--   and the error reported by watsonx.ai, and the response is written to the job log.
create or replace function aisqltkt.wx_generate_v1(
  text varchar(1000) ccsid 1208,
  model_id varchar(128) ccsid 1208 default 'meta-llama/llama-2-13b-chat',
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
  declare attempts int default 0;
  declare retry char(1) default 'Y';

  call aisqltkt.wx_EnsureToken();

  if parameters is null then
    set parameters = aisqltkt.parameters(max_new_tokens => 100, time_limit => 1000);
  end if;

  -- todo: support this url:
  -- aisqltkt.geturl('/' concat id_or_name concat '/text/generation'),

  -- If watsonx.ai rejects the token (401), get a new one and try once more
  while (retry = 'Y') do
    set retry = 'N';
    set attempts = attempts + 1;

    select RESPONSE_MESSAGE, RESPONSE_HTTP_HEADER
    into response_message, response_header
    from table(HTTP_POST_VERBOSE(
      aisqltkt.geturl('/text/generation'),
      json_object('model_id': model_id, 'input': text, 'parameters': parameters format json, 'project_id': aisqltkt.wx_GetProjectId()),
      json_object('headers': json_object('Authorization': 'Bearer ' concat aisqltkt.wx_JobBearerToken, 'Content-Type': 'application/json', 'Accept': 'application/json'))
    )) x;

    set response_code = json_value(response_header, '$.HTTP_STATUS_CODE');

    if (response_code = 401 and attempts = 1) then
      call aisqltkt.wx_logoutJob();
      call aisqltkt.wx_EnsureToken();
      set retry = 'Y';
    end if;
  end while;

  if (response_code = 200) then
    set watsonx_response = json_value(response_message, '$.results[0].generated_text');

    if (watsonx_response is not null) then
      return watsonx_response;
    end if;
    set error_message = 'no generated text in the response';
  else
    set error_message = json_value(response_message, '$.errors[0].message');
  end if;

  set failure = 'watsonx request failed (HTTP ' concat coalesce(trim(char(response_code)), '?') concat ')'
    concat coalesce(': ' concat error_message, '');
  call systools.lprintf(substr(failure concat ' ' concat coalesce(response_message, ''), 1, 500));
  signal sqlstate '38002' set message_text = failure;

  return '*ERROR';
end;
