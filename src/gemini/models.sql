-- ## Gemini model list

-- #### **Function:** `gemini_getmodels_v1`

-- **Description:** Calls the Google Gemini API to list the available models. This is a table function, so
-- it is used as `select * from table(aisqltkt.gemini_getmodels_v1())`. The `model_id` values can be used
-- as the `model_id` option of `gemini_generate_v1`, or with `gemini_setmodelforme`/`gemini_setmodelforjob`.
-- Models that support text generation have `generateContent` in `supported_methods`.

-- **Input parameters:**
-- - `api_key_` (optional): API key for authentication. If not provided, uses the configured key.
-- - `base_url` (optional): Base URL for the Gemini API. If not provided, uses the configured base URL,
--   or `https://generativelanguage.googleapis.com/v1beta`.

-- **Return type:**
-- - Table with the following columns:
--    - `model_id`: The model ID, without the `models/` prefix.
--    - `display_name`: The display name of the model.
--    - `description`: A description of the model.
--    - `input_token_limit`: The maximum number of input tokens.
--    - `output_token_limit`: The maximum number of output tokens.
--    - `supported_methods`: A JSON array of the API methods the model supports, for example `["generateContent","countTokens"]`.

-- **Return value:**
-- - The list of available models. An HTTP error raises SQLSTATE `38002`.

-- **Example:** list the models that can generate text.
-- ```sql
-- select model_id, display_name, input_token_limit, output_token_limit
--   from table(aisqltkt.gemini_getmodels_v1())
--   where supported_methods like '%"generateContent"%'
--   order by model_id;
-- ```

create or replace function aisqltkt.gemini_getmodels_v1(
  api_key_ varchar(1000) ccsid 1208 default NULL,
  base_url varchar(1000) ccsid 1208 default NULL
)
  returns table (
    model_id varchar(256) ccsid 1208,
    display_name varchar(256) ccsid 1208,
    description varchar(2000) ccsid 1208,
    input_token_limit integer,
    output_token_limit integer,
    supported_methods varchar(500) ccsid 1208
  )
  modifies sql data
  not deterministic
  no external action
  set option usrprf = *user, dynusrprf = *user, commit = *none
begin
  declare api_key varchar(1000) ccsid 1208;
  declare http_options varchar(2000) ccsid 1208;
  declare fullUrl varchar(1500) ccsid 1208;
  declare response_header clob(32K) ccsid 1208;
  declare response_message clob(2M) ccsid 1208;
  declare response_code int default 500;
  declare error_text varchar(2000) ccsid 1208;

  -- Get API key for authentication
  set api_key = aisqltkt.gemini_getapikey(api_key_);

  -- Ask for as many models as one page can hold, so no paging is needed
  set fullUrl = aisqltkt.gemini_getbaseurl(nullif(trim(base_url), ''))
              concat '/models?pageSize=1000';

  -- The API key goes in the x-goog-api-key header, never in the URL
  set http_options = json_object(
    'ioTimeout': 2000000,
    'headers': json_object('x-goog-api-key': api_key absent on null)
  );

  select response_message, response_http_header
  into response_message, response_header
  from table(qsys2.http_get_verbose(fullUrl, http_options));

  set response_code = json_value(response_header, '$.HTTP_STATUS_CODE');
  if (response_code < 200 or response_code >= 300) then
    set error_text = 'An error has occured. Check the job log. HTTP response code was '
                     concat response_code concat ' from ' concat fullUrl;
    signal sqlstate '38002' set message_text = error_text;
  end if;

  return
    select
      case when m.name like 'models/%' then substr(m.name, 8) else m.name end,
      m.display_name,
      m.description,
      m.input_token_limit,
      m.output_token_limit,
      m.supported_methods
    from json_table(
           response_message,
           '$.models[*]'
           columns (
             name varchar(256) ccsid 1208 path '$.name',
             display_name varchar(256) ccsid 1208 path '$.displayName',
             description varchar(2000) ccsid 1208 path '$.description',
             input_token_limit integer path '$.inputTokenLimit',
             output_token_limit integer path '$.outputTokenLimit',
             supported_methods varchar(500) ccsid 1208 format json path '$.supportedGenerationMethods'
           )
         ) m;
end;
