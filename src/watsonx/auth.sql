
-- ## Authorization functions
--
-- Logging in is automatic: `wx_generate_v1` gets an access token when it needs one, and gets a new one
-- when the old one has expired or IBM Cloud rejects it. The functions below are only needed to
-- check the API key in advance, or to get a token explicitly.

-- #### **Procedure:** `wx_EnsureToken`
--
-- **Description:** Makes sure the current job has a valid watsonx access token. If it has none, or
-- it is about to expire, a new one is requested from the IAM base URL returned by `wx_GetIamBaseUrl`
-- (by default `https://iam.cloud.ibm.com`), using the API key returned by `wx_GetApiKey`.
--
-- **Errors:**
-- - SQLSTATE `38001` if no token could be obtained: no API key is set, IAM refused the key, or IAM
--   could not be reached or sent a response that was not understood. The message says which. No
--   token is kept, and the message never contains the API key.
create or replace procedure aisqltkt.wx_EnsureToken()
  modifies sql data
  program type sub
  set option usrprf = *user, dynusrprf = *user, commit = *none
begin
  declare api_key varchar(100) ccsid 1208;
  declare iam_url varchar(1000) ccsid 1208;
  declare iam_body varchar(16000) ccsid 1208;
  declare iam_header varchar(10000) ccsid 1208;
  declare iam_status integer;
  declare iam_error varchar(1000) ccsid 1208;
  declare reply_received char(1) default 'N';
  declare expiration_seconds integer;
  declare bearer_token varchar(8192) ccsid 1208;
  declare failure varchar(2000) ccsid 1208;

  if (aisqltkt.wx_ShouldGetNewToken() = 'Y') then
    set api_key = aisqltkt.wx_GetApiKey();
    set iam_url = aisqltkt.wx_GetIamBaseUrl() concat '/identity/token';

    if (api_key is null) then
      set failure = 'No watsonx API key is set. Use wx_SetApiKeyForJob or wx_SetApiKeyForMe.';
    else
      begin
        -- Any SQL error below means we could not call IAM, or could not make sense of its reply
        declare exit handler for sqlexception
        begin
          if (reply_received = 'N') then
            set failure = 'watsonx authentication failed: could not call IAM at ' concat iam_url concat '.';
          else
            set failure = 'watsonx authentication failed: unexpected response from IAM.';
          end if;
        end;

        -- Acquire the Watsonx "Bearer" token, that allows us to ask Watsonx questions for a period of time
        select x.response_message, x.response_http_header into iam_body, iam_header
          from table(QSYS2.HTTP_POST_VERBOSE(
            iam_url,
            'grant_type=urn:ibm:params:oauth:grant-type:apikey&apikey=' concat api_key,
            json_object('headers': json_object('Content-Type': 'application/x-www-form-urlencoded', 'Accept': 'application/json'))
          )) x;
        set reply_received = 'Y';
        set iam_status = json_value(iam_header, '$.HTTP_STATUS_CODE');

        if (iam_status = 200) then
          select "expires_in", "access_token" into expiration_seconds, bearer_token
            from json_table(iam_body, 'lax $'
            columns(
              "expires_in" integer,
              "access_token" varchar(8192) ccsid 1208
            ));
          if (expiration_seconds is null or bearer_token is null) then
            set failure = 'watsonx authentication failed: unexpected response from IAM.';
          end if;
        else
          set iam_error = json_value(iam_body, '$.errorMessage');
          set failure = 'watsonx authentication failed: IAM returned HTTP ' concat coalesce(trim(char(iam_status)), '?')
            concat coalesce(': ' concat iam_error, '');
        end if;
      end;
    end if;

    if (failure is null) then
      call aisqltkt.wx_SetBearerTokenForJob(bearer_token, expiration_seconds);
    else
      call aisqltkt.wx_logoutJob();
      signal sqlstate '38001' set message_text = failure;
    end if;
  end if;
end;

-- #### **Function:** `wx_authenticate_v1`
--
-- **Description:** Gets a watsonx access token if the job does not already have a valid one (see
-- `wx_EnsureToken`). Calling this function is optional, because `wx_generate_v1` does it as needed.
-- It is useful to check that the API key works, and unlike `wx_EnsureToken` it reports a
-- failure as `N` instead of an error.
--
-- **Return type:**
-- - `char(1) ccsid 1208`
--
-- **Return value:**
-- - Either `Y` or `N`, depending on whether the job now has a valid token.
create or replace function aisqltkt.wx_authenticate_v1()
  returns char(1) ccsid 1208
  modifies sql data
  not deterministic
  no external action
  set option usrprf = *user, dynusrprf = *user, commit = *none
begin
  declare successful char(1) ccsid 1208 default 'Y';
  declare continue handler for sqlstate '38001' set successful = 'N';

  call aisqltkt.wx_EnsureToken();

  return successful;
end;
