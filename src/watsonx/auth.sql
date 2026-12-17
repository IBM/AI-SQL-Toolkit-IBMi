
-- ## Authorization functions
--
-- Logging in is automatic: `wx_generate_v1` gets an access token when the job has none or the old one
-- has expired. Set the API key and project ID once (see the examples), then call `wx_generate_v1`.

-- #### **Function:** `wx_authenticate_v1`
--
-- **Description:** Gets a watsonx access token if the job does not already have a valid one. The token
-- is requested from the IAM base URL returned by `wx_GetIamBaseUrl` (by default
-- `https://iam.cloud.ibm.com`), using the API key returned by `wx_GetApiKey`.
-- Calling this function is optional, because `wx_generate_v1` does it as needed. It is useful to
-- check that the API key works.
--
-- **Return type:**
-- - `char(1) ccsid 1208`
--
-- **Return value:**
-- - `Y` when the job has a valid token.
--
-- **Errors:**
-- - SQLSTATE `38001` if no token could be obtained. The message says why: no API key is set, IAM
--   refused the key (with the HTTP status and IAM's message), or the reply was not understood.
--   The message never contains the API key.
create or replace function aisqltkt.wx_authenticate_v1()
  returns char(1) ccsid 1208
  modifies sql data
  not deterministic
  no external action
  set option usrprf = *user, dynusrprf = *user, commit = *none
begin
  declare api_key varchar(100) ccsid 1208;
  declare iam_body varchar(16000) ccsid 1208;
  declare iam_header varchar(10000) ccsid 1208;
  declare iam_status integer;
  declare iam_error varchar(1000) ccsid 1208;
  declare expiration_seconds integer;
  declare bearer_token varchar(8192) ccsid 1208;
  declare failure varchar(2000) ccsid 1208;

  -- We already have a token that has not expired
  if (aisqltkt.wx_JobBearerToken is not null
      and aisqltkt.wx_JobTokenExpires is not null
      and current timestamp <= aisqltkt.wx_JobTokenExpires) then
    return 'Y';
  end if;

  set api_key = aisqltkt.wx_GetApiKey();
  if (api_key is null) then
    signal sqlstate '38001' set message_text = 'No watsonx API key is set. Use wx_SetApiKeyForJob or wx_SetApiKeyForMe.';
  end if;

  --
  -- Acquire the Watsonx "Bearer" token, that allows us to ask Watsonx questions for a period of time
  --
  select x.response_message, x.response_http_header into iam_body, iam_header
    from table(QSYS2.HTTP_POST_VERBOSE(
      aisqltkt.wx_GetIamBaseUrl() concat '/identity/token',
      'grant_type=urn:ibm:params:oauth:grant-type:apikey&apikey=' concat api_key,
      json_object('headers': json_object('Content-Type': 'application/x-www-form-urlencoded', 'Accept': 'application/json'))
    )) x;
  set iam_status = json_value(iam_header, '$.HTTP_STATUS_CODE');

  if (iam_status <> 200 or iam_status is null) then
    set iam_error = json_value(iam_body, '$.errorMessage');
    -- SIGNAL accepts only a variable or a constant as the message, so build the text first
    set failure = 'watsonx login failed: IAM returned HTTP '
      concat coalesce(trim(char(iam_status)), '?') concat coalesce(': ' concat iam_error, '');
    signal sqlstate '38001' set message_text = failure;
  end if;

  select "expires_in", "access_token" into expiration_seconds, bearer_token
    from json_table(iam_body, 'lax $'
    columns(
      "expires_in" integer,
      "access_token" varchar(8192) ccsid 1208
    ));

  if (expiration_seconds is null or bearer_token is null) then
    signal sqlstate '38001' set message_text = 'watsonx login failed: unexpected response from IAM.';
  end if;

  call aisqltkt.wx_setBearerTokenForJob(bearer_token, expiration_seconds);
  return 'Y';
end;
