
-- ## Ollama main functionality

-- #### **Function:** `ollama_generate_v1`

-- **Description:** Uses ollama to generate a reply to the given prompt
--
-- **Input parameters:**
-- - `PROMPT` (required): The input prompt for the LLM.
-- - `model_id` (optional): The ollama identifier of the model to use for generation.
--
-- **Return type:**
-- - `clob(2G) ccsid 1208`
--
-- **Return value:**
-- - The generated reply.
--
-- **Note:** the job log records only the first 800 characters of the Ollama response body
-- (or of its error body). The full generated reply is still returned to the caller.

create or replace function aisqltkt.ollama_generate_v1(prompt varchar(1000) ccsid 1208, model_id varchar(1000) ccsid 1208 default NULL)
  RETURNS clob(2G) ccsid 1208
  modifies sql data
  not deterministic
  no external action
  set option usrprf = *user, dynusrprf = *user, commit = *none
begin
  declare fullUrl varchar(32500) ccsid 1208 default NULL;
  declare apierr  varchar(32500) CCSID 1208 default NULL;
  declare response_header CLOB(2G) CCSID 1208;
  declare response_message CLOB(2G) CCSID 1208;
  declare response_code int default 500;
  declare payload CLOB(2G) CCSID 1208;
  
  declare http_options varchar(32400) ccsid 1208 default '{"ioTimeout":2000000}';
  set fullUrl = aisqltkt.ollama_getprotocol() concat '://' concat aisqltkt.ollama_getserver() concat ':' concat aisqltkt.ollama_getport() concat '/api/generate';
  set payload = '' concat json_object('model': aisqltkt.ollama_getmodel(model_id), 'prompt': prompt, 'stream': false);
  
  select RESPONSE_MESSAGE, RESPONSE_HTTP_HEADER
  into response_message, response_header
  from table(QSYS2.HTTP_POST_VERBOSE(
                        fullUrl,
                        payload,
                        http_options));
  -- lprintf takes varchar(1000) ccsid 37 (the limit is 1000 characters): log only the first 800 characters of the
  -- body. Use SUBSTRING, not SUBSTR: SUBSTRING counts characters, SUBSTR counts bytes and can cut a UTF-8 character.
  call systools.lprintf('r: ' concat substring(response_message, 1, 800));
  set response_code = json_value(response_header, '$.HTTP_STATUS_CODE');
   
  if (response_code >= 200 and response_code < 300) then
    return JSON_VALUE(response_message,'$.response' returning CLOB(2G) ccsid 1208);
  end if;
  
  call systools.lprintf('Ollama generation request returned error: ' concat substring(response_message, 1, 800));
  signal sqlstate '38002' set message_text = 'Add error has occured. Check the job log.';
  return null;
end;