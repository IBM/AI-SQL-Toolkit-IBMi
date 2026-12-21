-- ## A2A (Agent2Agent protocol) utility functions
--
-- The functions in this module let SQL call remote agents that speak the
-- [A2A protocol](https://a2a-protocol.org) (the HTTP+JSON/REST binding). Note that IBM's Agent
-- Communication Protocol (ACP) has been merged into A2A, so A2A agents are what ACP agents became.

-- #### **Function:** `a2a_getbaseurl`
--
-- **Description:** Gets the base URL of the A2A agent that the `a2a_*_v1` functions call. This is the
-- `url` of the agent's `HTTP+JSON` interface in its Agent Card. The value used is the first one that
-- is set: the function argument, then the job setting (`a2a_setbaseurlforjob`), then the user profile
-- setting (`a2a_setbaseurlforme`).
--
-- **Input parameters:**
-- - `BASEURL` (optional): A base URL to return instead of the configured one.
--
-- **Return type:**
-- - `varchar(1000) ccsid 1208`
--
-- **Return value:**
-- - The base URL without a trailing `/`. Signals SQLSTATE `38002` if no base URL is configured.
create or replace function aisqltkt.a2a_getbaseurl(baseurl varchar(1000) ccsid 1208 default NULL)
  returns varchar(1000) ccsid 1208
  reads sql data
begin
  declare returnval varchar(1000) ccsid 1208;
  set returnval = baseurl;
  if (returnval is null or trim(returnval) = '') then
    set returnval = aisqltkt.a2a_baseurl;
  end if;
  if (returnval is null or trim(returnval) = '') then
    set returnval = (select a2a_baseurl from aisqltkt.conf where USRPRF = CURRENT_USER);
  end if;
  if (returnval is null or trim(returnval) = '') then
    signal sqlstate '38002' set message_text = 'No A2A base URL is configured. Use a2a_setbaseurlforjob or a2a_setbaseurlforme, or pass base_url.';
  end if;
  return rtrim(trim(returnval), '/');
end;

-- #### **Procedure:** `a2a_setbaseurlforjob`
--
-- **Description:** Sets the A2A agent base URL to be used for the current job.
--
-- **Input parameters:**
-- - `BASEURL` (required): The agent's base URL, e.g. `https://agent.example.com/a2a`. NULL clears the
--   job setting, so the user profile setting applies.
create or replace procedure aisqltkt.a2a_setbaseurlforjob(baseurl varchar(1000) ccsid 1208 default NULL)
  modifies SQL DATA
begin
  set aisqltkt.a2a_baseurl = baseurl;
end;

-- #### **Procedure:** `a2a_setbaseurlforme`
--
-- **Description:** Sets the A2A agent base URL to be used for the current user profile (persists
-- across jobs).
--
-- **Input parameters:**
-- - `BASEURL` (required): The agent's base URL, e.g. `https://agent.example.com/a2a`. NULL clears the
--   user profile setting.
create or replace procedure aisqltkt.a2a_setbaseurlforme(baseurl varchar(1000) ccsid 1208 default NULL)
  MODIFIES SQL DATA
  set option usrprf = *user, dynusrprf = *user, commit = *none
begin
  MERGE INTO aisqltkt.conf tt USING (
    SELECT CURRENT_USER AS usrprf, baseurl AS a2a_baseurl
      FROM sysibm.sysdummy1
  ) live
  ON tt.usrprf = live.usrprf
  WHEN NOT MATCHED THEN INSERT (usrprf, a2a_baseurl) VALUES (live.usrprf,
      live.a2a_baseurl)
  WHEN MATCHED THEN UPDATE SET a2a_baseurl = live.a2a_baseurl;
end;

-- #### **Function:** `a2a_getapikey`
--
-- **Description:** Gets the API key or bearer token that is sent to the A2A agent as
-- `Authorization: Bearer <key>`. The value used is the first one that is set: the function argument,
-- then the job setting (`a2a_setapikeyforjob`), then the user profile setting
-- (`a2a_setapikeyforme`). Agents that need no authentication don't need a key.
--
-- **Input parameters:**
-- - `API_KEY` (optional): A key to return instead of the configured one.
--
-- **Return type:**
-- - `varchar(8000) ccsid 1208`
--
-- **Return value:**
-- - The API key, or NULL if none is set.
create or replace function aisqltkt.a2a_getapikey(api_key varchar(8000) ccsid 1208 default NULL)
  returns varchar(8000) ccsid 1208
  reads sql data
begin
  declare returnval varchar(8000) ccsid 1208;
  set returnval = api_key;
  if (returnval is null) then
    set returnval = aisqltkt.a2a_apikey;
  end if;
  if (returnval is null) then
    set returnval = (select a2a_apikey from aisqltkt.conf where USRPRF = CURRENT_USER);
  end if;
  return returnval;
end;

-- #### **Procedure:** `a2a_setapikeyforjob`
--
-- **Description:** Sets the A2A API key or bearer token to be used for the current job.
--
-- **Input parameters:**
-- - `API_KEY` (required): The key. NULL clears the job setting, so the user profile setting applies.
create or replace procedure aisqltkt.a2a_setapikeyforjob(api_key varchar(8000) ccsid 1208 default NULL)
  modifies SQL DATA
begin
  set aisqltkt.a2a_apikey = api_key;
end;

-- #### **Procedure:** `a2a_setapikeyforme`
--
-- **Description:** Sets the A2A API key or bearer token to be used for the current user profile
-- (persists across jobs).
--
-- **Input parameters:**
-- - `API_KEY` (required): The key. NULL clears the user profile setting.
create or replace procedure aisqltkt.a2a_setapikeyforme(api_key varchar(8000) ccsid 1208 default NULL)
  MODIFIES SQL DATA
  set option usrprf = *user, dynusrprf = *user, commit = *none
begin
  MERGE INTO aisqltkt.conf tt USING (
    SELECT CURRENT_USER AS usrprf, api_key AS a2a_apikey
      FROM sysibm.sysdummy1
  ) live
  ON tt.usrprf = live.usrprf
  WHEN NOT MATCHED THEN INSERT (usrprf, a2a_apikey) VALUES (live.usrprf,
      live.a2a_apikey)
  WHEN MATCHED THEN UPDATE SET a2a_apikey = live.a2a_apikey;
end;

-- #### **Function:** `a2a_getversion`
--
-- **Description:** Gets the A2A protocol version that is sent to the agent in the `A2A-Version`
-- header. The value used is the first one that is set: the function argument, then the job setting
-- (`a2a_setversionforjob`), then the user profile setting (`a2a_setversionforme`), then the default.
--
-- **Input parameters:**
-- - `VERSION` (optional): A version to return instead of the configured one.
--
-- **Return type:**
-- - `varchar(16) ccsid 1208`
--
-- **Return value:**
-- - The protocol version. Defaults to `1.0`.
create or replace function aisqltkt.a2a_getversion(version varchar(16) ccsid 1208 default NULL)
  returns varchar(16) ccsid 1208
  reads sql data
begin
  declare returnval varchar(16) ccsid 1208;
  set returnval = version;
  if (returnval is null or trim(returnval) = '') then
    set returnval = aisqltkt.a2a_version;
  end if;
  if (returnval is null or trim(returnval) = '') then
    set returnval = (select a2a_version from aisqltkt.conf where USRPRF = CURRENT_USER);
  end if;
  if (returnval is null or trim(returnval) = '') then
    set returnval = '1.0';
  end if;
  return trim(returnval);
end;

-- #### **Procedure:** `a2a_setversionforjob`
--
-- **Description:** Sets the A2A protocol version to be used for the current job.
--
-- **Input parameters:**
-- - `VERSION` (required): The version, e.g. `1.0`. NULL clears the job setting, so the user profile
--   setting or the default applies.
create or replace procedure aisqltkt.a2a_setversionforjob(version varchar(16) ccsid 1208 default NULL)
  modifies SQL DATA
begin
  set aisqltkt.a2a_version = version;
end;

-- #### **Procedure:** `a2a_setversionforme`
--
-- **Description:** Sets the A2A protocol version to be used for the current user profile (persists
-- across jobs).
--
-- **Input parameters:**
-- - `VERSION` (required): The version, e.g. `1.0`. NULL clears the user profile setting, so the
--   default applies.
create or replace procedure aisqltkt.a2a_setversionforme(version varchar(16) ccsid 1208 default NULL)
  MODIFIES SQL DATA
  set option usrprf = *user, dynusrprf = *user, commit = *none
begin
  MERGE INTO aisqltkt.conf tt USING (
    SELECT CURRENT_USER AS usrprf, version AS a2a_version
      FROM sysibm.sysdummy1
  ) live
  ON tt.usrprf = live.usrprf
  WHEN NOT MATCHED THEN INSERT (usrprf, a2a_version) VALUES (live.usrprf,
      live.a2a_version)
  WHEN MATCHED THEN UPDATE SET a2a_version = live.a2a_version;
end;

-- #### **Function:** `a2a_response_text_v1`
--
-- **Description:** Extracts the reply text from an A2A response document, as returned by
-- `a2a_send_message_json_v1`, `a2a_get_task_v1` or `a2a_cancel_task_v1`. It returns the text parts of
-- the first of these that has any: the task's artifacts, the task's status message, or a direct
-- message. The text parts are joined with a line feed.
--
-- **Input parameters:**
-- - `RESP` (required): The JSON response from the agent.
--
-- **Return type:**
-- - `clob(2G) ccsid 1208`
--
-- **Return value:**
-- - The reply text, or NULL if the response has no text parts.
create or replace function aisqltkt.a2a_response_text_v1(resp clob(2G) ccsid 1208)
  returns clob(2G) ccsid 1208
  deterministic
  no external action
  not fenced
  set option usrprf = *user, dynusrprf = *user, commit = *none
begin
  declare result clob(2G) ccsid 1208 default NULL;
  declare nl varchar(1) ccsid 1208 default '
';

  if (resp is null or trim(resp) = '') then
    return null;
  end if;

  -- the artifacts of a task, either wrapped in a SendMessage response or as a bare task
  for p as
    select txt from json_table(resp, 'lax $.task.artifacts[*].parts[*]'
      columns(txt clob(2G) ccsid 1208 path 'lax $.text')) as jt
  do
    if (p.txt is not null) then
      set result = case when result is null then p.txt else result concat nl concat p.txt end;
    end if;
  end for;
  if (result is not null) then return result; end if;

  for p as
    select txt from json_table(resp, 'lax $.artifacts[*].parts[*]'
      columns(txt clob(2G) ccsid 1208 path 'lax $.text')) as jt
  do
    if (p.txt is not null) then
      set result = case when result is null then p.txt else result concat nl concat p.txt end;
    end if;
  end for;
  if (result is not null) then return result; end if;

  -- the status message of a task, which is where an agent asks for more input or explains a failure
  for p as
    select txt from json_table(resp, 'lax $.task.status.message.parts[*]'
      columns(txt clob(2G) ccsid 1208 path 'lax $.text')) as jt
  do
    if (p.txt is not null) then
      set result = case when result is null then p.txt else result concat nl concat p.txt end;
    end if;
  end for;
  if (result is not null) then return result; end if;

  for p as
    select txt from json_table(resp, 'lax $.status.message.parts[*]'
      columns(txt clob(2G) ccsid 1208 path 'lax $.text')) as jt
  do
    if (p.txt is not null) then
      set result = case when result is null then p.txt else result concat nl concat p.txt end;
    end if;
  end for;
  if (result is not null) then return result; end if;

  -- a direct message from the agent
  for p as
    select txt from json_table(resp, 'lax $.message.parts[*]'
      columns(txt clob(2G) ccsid 1208 path 'lax $.text')) as jt
  do
    if (p.txt is not null) then
      set result = case when result is null then p.txt else result concat nl concat p.txt end;
    end if;
  end for;

  return result;
end;

-- #### **Function:** `a2a_request`
--
-- **Description:** Internal helper that the other `a2a_*_v1` functions use to call the agent. It sends
-- the request with the `A2A-Version` header and, if there is an API key, a bearer `Authorization`
-- header. A response other than HTTP 2xx is raised as SQLSTATE `38002`, with the error message that
-- the agent gave.
--
-- **Input parameters:**
-- - `HTTP_METHOD` (required): `GET` or `POST`.
-- - `URL` (required): The complete URL to call.
-- - `REQ_BODY` (optional): The request body for a `POST`.
-- - `API_KEY_` (optional): An API key to use instead of the configured one.
--
-- **Return type:**
-- - `clob(2G) ccsid 1208`
--
-- **Return value:**
-- - The body of the agent's response.
create or replace function aisqltkt.a2a_request(
  http_method varchar(8) ccsid 1208,
  url varchar(32000) ccsid 1208,
  req_body clob(2G) ccsid 1208 default NULL,
  api_key_ varchar(8000) ccsid 1208 default NULL
)
  returns clob(2G) ccsid 1208
  modifies sql data
  not deterministic
  no external action
  set option usrprf = *user, dynusrprf = *user, commit = *none
begin
  declare response_header clob(32K) ccsid 1208;
  declare response_message clob(2G) ccsid 1208;
  declare response_code int default 500;
  declare api_key varchar(8000) ccsid 1208;
  declare version varchar(16) ccsid 1208;
  declare http_options varchar(32400) ccsid 1208;
  declare agent_error varchar(1000) ccsid 1208;

  set api_key = aisqltkt.a2a_getapikey(api_key_);
  set version = aisqltkt.a2a_getversion();

  if (api_key is not null and trim(api_key) <> '') then
    set http_options = json_object(
      'ioTimeout': 2000000,
      'headers': json_object(
        'Content-Type': 'application/json',
        'A2A-Version': version,
        'Authorization': 'Bearer ' concat api_key
      )
    );
  else
    set http_options = json_object(
      'ioTimeout': 2000000,
      'headers': json_object(
        'Content-Type': 'application/json',
        'A2A-Version': version
      )
    );
  end if;

  if (upper(http_method) = 'GET') then
    select response_message, response_http_header
      into response_message, response_header
      from table(qsys2.http_get_verbose(url, http_options));
  else
    select response_message, response_http_header
      into response_message, response_header
      from table(qsys2.http_post_verbose(url, req_body, http_options));
  end if;

  set response_code = json_value(response_header, '$.HTTP_STATUS_CODE');

  if (response_code >= 200 and response_code < 300) then
    return response_message;
  end if;

  -- AIP-193 error documents carry the reason in error.message
  set agent_error = json_value(response_message, 'lax $.error.message');
  signal sqlstate '38002' set message_text = 'A2A agent returned HTTP ' concat response_code
    concat coalesce(': ' concat agent_error, ' from ' concat url);
  return null;
end;
