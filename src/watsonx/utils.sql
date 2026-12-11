
-- ## Utility functions

-- ### API key, project and region
--
-- The watsonx functions need an IBM Cloud API key and a watsonx.ai project ID, and use a region
-- (default `us-south`). Each value used is the first one that is set: the function argument, then
-- the job setting (`...ForJob`), then the user profile setting (`...ForMe`, which is also what the
-- `CFGWX` admin menu saves), then the default. An empty value counts as not set.
--
-- Once the API key and project ID are set, `wx_generate_v1` can be called straight away: it gets and
-- renews its own access token as needed.

-- #### **Function:** `wx_GetApiKey`
--
-- **Description:** Gets the watsonx API key that `wx_authenticate_v1` uses to get an access token.
--
-- **Input parameters:**
-- - `APIKEY` (optional): An API key to return instead of the configured one.
--
-- **Return type:**
-- - `varchar(100) ccsid 1208`
--
-- **Return value:**
-- - The API key, or NULL if none is set. There is no default.
create or replace function aisqltkt.wx_GetApiKey(apikey varchar(100) ccsid 1208 default NULL)
  returns varchar(100) ccsid 1208
  reads sql data
begin
  declare returnval varchar(100) ccsid 1208;
  set returnval = nullif(trim(apikey), '');
  if (returnval is null) then
    set returnval = nullif(trim(aisqltkt.wx_apikey), '');
  end if;
  if (returnval is null) then
    set returnval = (select nullif(trim(watsonx_apikey), '') from aisqltkt.conf where USRPRF = CURRENT_USER);
  end if;
  return returnval;
end;

-- #### **Procedure:** `wx_SetApiKeyForJob`
--
-- **Description:** Sets the watsonx API key to be used for the current job. Any access token the
-- job already has is discarded, so the next request uses the new key.
--
-- **Input parameters:**
-- - `APIKEY` (required): The API key. NULL clears the job setting, so the user profile setting
--   applies.
create or replace procedure aisqltkt.wx_SetApiKeyForJob(apikey varchar(100))
  program type sub
  set option usrprf = *user, dynusrprf = *user, commit = *none
begin
  set aisqltkt.wx_apikey = apikey;
  set aisqltkt.wx_JobBearerToken = null;
  set aisqltkt.wx_JobTokenExpires = null;
end;

-- #### **Procedure:** `wx_SetApiKeyForMe`
--
-- **Description:** Sets the watsonx API key to be used for the current user profile (persists
-- across jobs).
--
-- **Input parameters:**
-- - `APIKEY` (required): The API key. NULL clears the user profile setting.
create or replace procedure aisqltkt.wx_SetApiKeyForMe(apikey varchar(100) ccsid 1208 default NULL)
  modifies sql data
  set option usrprf = *user, dynusrprf = *user, commit = *none
begin
  MERGE INTO aisqltkt.conf tt USING (
    SELECT CURRENT_USER AS usrprf, apikey AS watsonx_apikey
      FROM sysibm.sysdummy1
  ) live
  ON tt.usrprf = live.usrprf
  WHEN NOT MATCHED THEN INSERT (usrprf, watsonx_apikey) VALUES (live.usrprf,
      live.watsonx_apikey)
  WHEN MATCHED THEN UPDATE SET watsonx_apikey = live.watsonx_apikey;
end;

-- #### **Function:** `wx_GetProjectId`
--
-- **Description:** Gets the watsonx.ai project ID that `wx_generate_v1` sends with each request.
--
-- **Input parameters:**
-- - `PROJECTID` (optional): A project ID to return instead of the configured one.
--
-- **Return type:**
-- - `varchar(100) ccsid 1208`
--
-- **Return value:**
-- - The project ID, or NULL if none is set. There is no default.
create or replace function aisqltkt.wx_GetProjectId(projectid varchar(100) ccsid 1208 default NULL)
  returns varchar(100) ccsid 1208
  reads sql data
begin
  declare returnval varchar(100) ccsid 1208;
  set returnval = nullif(trim(projectid), '');
  if (returnval is null) then
    set returnval = nullif(trim(aisqltkt.wx_projectid), '');
  end if;
  if (returnval is null) then
    set returnval = (select nullif(trim(watsonx_projectid), '') from aisqltkt.conf where USRPRF = CURRENT_USER);
  end if;
  return returnval;
end;

-- #### **Procedure:** `wx_SetProjectIdForJob`
--
-- **Description:** Sets the watsonx project ID to be used for the current job.
--
-- **Input parameters:**
-- - `PROJECTID` (required): The project ID. NULL clears the job setting, so the user profile
--   setting applies.
create or replace procedure aisqltkt.wx_SetProjectIdForJob(projectid varchar(100))
  program type sub
  set option usrprf = *user, dynusrprf = *user, commit = *none
begin
  set aisqltkt.wx_projectid = projectid;
end;

-- #### **Procedure:** `wx_SetProjectIdForMe`
--
-- **Description:** Sets the watsonx project ID to be used for the current user profile (persists
-- across jobs).
--
-- **Input parameters:**
-- - `PROJECTID` (required): The project ID. NULL clears the user profile setting.
create or replace procedure aisqltkt.wx_SetProjectIdForMe(projectid varchar(100) ccsid 1208 default NULL)
  modifies sql data
  set option usrprf = *user, dynusrprf = *user, commit = *none
begin
  MERGE INTO aisqltkt.conf tt USING (
    SELECT CURRENT_USER AS usrprf, projectid AS watsonx_projectid
      FROM sysibm.sysdummy1
  ) live
  ON tt.usrprf = live.usrprf
  WHEN NOT MATCHED THEN INSERT (usrprf, watsonx_projectid) VALUES (live.usrprf,
      live.watsonx_projectid)
  WHEN MATCHED THEN UPDATE SET watsonx_projectid = live.watsonx_projectid;
end;

-- #### **Function:** `wx_GetRegion`
--
-- **Description:** Gets the IBM Cloud region of the watsonx.ai service, which `wx_GetMlBaseUrl`
-- uses to build the default service URL.
--
-- **Input parameters:**
-- - `REGION` (optional): A region to return instead of the configured one.
--
-- **Return type:**
-- - `varchar(16) ccsid 1208`
--
-- **Return value:**
-- - The region, e.g. `eu-de`. Defaults to `us-south`.
create or replace function aisqltkt.wx_GetRegion(region varchar(16) ccsid 1208 default NULL)
  returns varchar(16) ccsid 1208
  reads sql data
begin
  declare returnval varchar(16) ccsid 1208;
  set returnval = nullif(trim(region), '');
  if (returnval is null) then
    set returnval = nullif(trim(aisqltkt.wx_region), '');
  end if;
  if (returnval is null) then
    set returnval = (select nullif(trim(watsonx_region), '') from aisqltkt.conf where USRPRF = CURRENT_USER);
  end if;
  if (returnval is null) then
    set returnval = 'us-south';
  end if;
  return returnval;
end;

-- #### **Procedure:** `wx_SetRegionForJob`
--
-- **Description:** Sets the IBM Cloud region to be used for the current job.
--
-- **Input parameters:**
-- - `REGION` (required): The region, e.g. `eu-de`. NULL clears the job setting, so the user
--   profile setting or the default applies.
create or replace procedure aisqltkt.wx_SetRegionForJob(region varchar(16) ccsid 1208 default NULL)
  program type sub
  set option usrprf = *user, dynusrprf = *user, commit = *none
begin
  set aisqltkt.wx_region = region;
end;

-- #### **Procedure:** `wx_SetRegionForMe`
--
-- **Description:** Sets the IBM Cloud region to be used for the current user profile (persists
-- across jobs).
--
-- **Input parameters:**
-- - `REGION` (required): The region, e.g. `eu-de`. NULL clears the user profile setting, so the
--   default applies.
create or replace procedure aisqltkt.wx_SetRegionForMe(region varchar(16) ccsid 1208 default NULL)
  modifies sql data
  set option usrprf = *user, dynusrprf = *user, commit = *none
begin
  MERGE INTO aisqltkt.conf tt USING (
    SELECT CURRENT_USER AS usrprf, region AS watsonx_region
      FROM sysibm.sysdummy1
  ) live
  ON tt.usrprf = live.usrprf
  WHEN NOT MATCHED THEN INSERT (usrprf, watsonx_region) VALUES (live.usrprf,
      live.watsonx_region)
  WHEN MATCHED THEN UPDATE SET watsonx_region = live.watsonx_region;
end;

-- ### Service locations
--
-- By default the watsonx functions call IBM Cloud: `https://iam.cloud.ibm.com` for access tokens
-- and `https://<region>.ml.cloud.ibm.com` for everything else. Both can be changed, for example to
-- route requests through a proxy or to a mock server for testing. The value used is the first one
-- that is set: the function argument, then the job setting (`...ForJob`), then the user profile
-- setting (`...ForMe`), then the default.

-- #### **Function:** `wx_GetIamBaseUrl`
--
-- **Description:** Gets the base URL of the IBM Cloud IAM service, which `wx_EnsureToken` (and so
-- `wx_authenticate_v1` and `wx_generate_v1`) calls to get an access token.
--
-- **Input parameters:**
-- - `BASEURL` (optional): A base URL to return instead of the configured one.
--
-- **Return type:**
-- - `varchar(1000) ccsid 1208`
--
-- **Return value:**
-- - The base URL without a trailing `/`. Defaults to `https://iam.cloud.ibm.com`.
create or replace function aisqltkt.wx_GetIamBaseUrl(baseurl varchar(1000) ccsid 1208 default NULL)
  returns varchar(1000) ccsid 1208
  reads sql data
begin
  declare returnval varchar(1000) ccsid 1208;
  set returnval = baseurl;
  if (returnval is null) then
    set returnval = aisqltkt.wx_iam_baseurl;
  end if;
  if (returnval is null) then
    set returnval = (select watsonx_iam_baseurl from aisqltkt.conf where USRPRF = CURRENT_USER);
  end if;
  if (returnval is null or trim(returnval) = '') then
    set returnval = 'https://iam.cloud.ibm.com';
  end if;
  return rtrim(trim(returnval), '/');
end;

-- #### **Procedure:** `wx_SetIamBaseUrlForJob`
--
-- **Description:** Sets the IBM Cloud IAM base URL to be used for the current job.
--
-- **Input parameters:**
-- - `BASEURL` (required): The base URL, e.g. `https://iam.cloud.ibm.com`. NULL clears the job
--   setting, so the user profile setting or the default applies.
create or replace procedure aisqltkt.wx_SetIamBaseUrlForJob(baseurl varchar(1000) ccsid 1208 default NULL)
  program type sub
  set option usrprf = *user, dynusrprf = *user, commit = *none
begin
  set aisqltkt.wx_iam_baseurl = baseurl;
end;

-- #### **Procedure:** `wx_SetIamBaseUrlForMe`
--
-- **Description:** Sets the IBM Cloud IAM base URL to be used for the current user profile
-- (persists across jobs).
--
-- **Input parameters:**
-- - `BASEURL` (required): The base URL, e.g. `https://iam.cloud.ibm.com`. NULL clears the user
--   profile setting, so the default applies.
create or replace procedure aisqltkt.wx_SetIamBaseUrlForMe(baseurl varchar(1000) ccsid 1208 default NULL)
  modifies sql data
  set option usrprf = *user, dynusrprf = *user, commit = *none
begin
  MERGE INTO aisqltkt.conf tt USING (
    SELECT CURRENT_USER AS usrprf, baseurl AS watsonx_iam_baseurl
      FROM sysibm.sysdummy1
  ) live
  ON tt.usrprf = live.usrprf
  WHEN NOT MATCHED THEN INSERT (usrprf, watsonx_iam_baseurl) VALUES (live.usrprf,
      live.watsonx_iam_baseurl)
  WHEN MATCHED THEN UPDATE SET watsonx_iam_baseurl = live.watsonx_iam_baseurl;
end;

-- #### **Function:** `wx_GetMlBaseUrl`
--
-- **Description:** Gets the base URL of the watsonx.ai service, which `wx_generate_v1` and
-- `wx_getmodels_v1` call. The `/ml/v1/...` path is added to it.
--
-- **Input parameters:**
-- - `BASEURL` (optional): A base URL to return instead of the configured one.
--
-- **Return type:**
-- - `varchar(1000) ccsid 1208`
--
-- **Return value:**
-- - The base URL without a trailing `/`. Defaults to `https://<region>.ml.cloud.ibm.com`, where
--   `<region>` is the value returned by `wx_GetRegion`.
create or replace function aisqltkt.wx_GetMlBaseUrl(baseurl varchar(1000) ccsid 1208 default NULL)
  returns varchar(1000) ccsid 1208
  reads sql data
begin
  declare returnval varchar(1000) ccsid 1208;
  set returnval = baseurl;
  if (returnval is null) then
    set returnval = aisqltkt.wx_ml_baseurl;
  end if;
  if (returnval is null) then
    set returnval = (select watsonx_ml_baseurl from aisqltkt.conf where USRPRF = CURRENT_USER);
  end if;
  if (returnval is null or trim(returnval) = '') then
    set returnval = 'https://' concat aisqltkt.wx_GetRegion() concat '.ml.cloud.ibm.com';
  end if;
  return rtrim(trim(returnval), '/');
end;

-- #### **Procedure:** `wx_SetMlBaseUrlForJob`
--
-- **Description:** Sets the watsonx.ai base URL to be used for the current job.
--
-- **Input parameters:**
-- - `BASEURL` (required): The base URL, e.g. `https://us-south.ml.cloud.ibm.com`. NULL clears the job
--   setting, so the user profile setting or the default applies.
create or replace procedure aisqltkt.wx_SetMlBaseUrlForJob(baseurl varchar(1000) ccsid 1208 default NULL)
  program type sub
  set option usrprf = *user, dynusrprf = *user, commit = *none
begin
  set aisqltkt.wx_ml_baseurl = baseurl;
end;

-- #### **Procedure:** `wx_SetMlBaseUrlForMe`
--
-- **Description:** Sets the watsonx.ai base URL to be used for the current user profile (persists
-- across jobs).
--
-- **Input parameters:**
-- - `BASEURL` (required): The base URL, e.g. `https://us-south.ml.cloud.ibm.com`. NULL clears the user
--   profile setting, so the default applies.
create or replace procedure aisqltkt.wx_SetMlBaseUrlForMe(baseurl varchar(1000) ccsid 1208 default NULL)
  modifies sql data
  set option usrprf = *user, dynusrprf = *user, commit = *none
begin
  MERGE INTO aisqltkt.conf tt USING (
    SELECT CURRENT_USER AS usrprf, baseurl AS watsonx_ml_baseurl
      FROM sysibm.sysdummy1
  ) live
  ON tt.usrprf = live.usrprf
  WHEN NOT MATCHED THEN INSERT (usrprf, watsonx_ml_baseurl) VALUES (live.usrprf,
      live.watsonx_ml_baseurl)
  WHEN MATCHED THEN UPDATE SET watsonx_ml_baseurl = live.watsonx_ml_baseurl;
end;

create or replace function aisqltkt.GetUrl(route varchar(1000))
  returns varchar(2048) ccsid 1208
  reads sql data
begin
  declare finalUrl varchar(2048) ccsid 1208;
  declare apiVersion varchar(10) ccsid 1208;

  set finalUrl = aisqltkt.wx_GetMlBaseUrl() concat '/ml/v1' concat route;

  set apiVersion = aisqltkt.wx_apiVersion;
  if (apiVersion is null) then
    set apiVersion = (select watsonx_apiVersion from aisqltkt.conf where USRPRF = CURRENT_USER);
  end if;
  if (apiVersion is null or trim(apiVersion) = '') then
    set apiVersion = '2023-07-07';
  end if;

  set finalUrl = finalUrl concat '?version=' concat apiVersion;

  return finalUrl;
end;

create or replace procedure aisqltkt.wx_SetBearerTokenForJob(bearer_token varchar(10000), expires integer)
  modifies sql data
  program type sub
  set option usrprf = *user, dynusrprf = *user, commit = *none
begin
  set aisqltkt.wx_JobBearerToken = bearer_token;
  -- We subtract 60 seconds from the expiration time to ensure we don't cut it too close
  set aisqltkt.wx_JobTokenExpires = current timestamp + expires seconds - 60 seconds;
end;

create or replace function aisqltkt.wx_ShouldGetNewToken() 
  returns char(1)
begin
  if (aisqltkt.wx_JobBearerToken is null) then
    return 'Y';
  end if;
  if (aisqltkt.wx_JobTokenExpires is null) then
    return 'Y';
  end if;
  if (current timestamp > aisqltkt.wx_JobTokenExpires) then
    return 'Y';
  end if;
  return 'N';
end;

-- #### **Function:** `watsonx_logoutJob`
-- 
-- **Description:** Log out from teh current job.
-- 
create or replace procedure aisqltkt.wx_logoutJob()
  program type sub
  modifies sql data
  set option usrprf = *user, dynusrprf = *user, commit = *none
begin
  set aisqltkt.wx_JobBearerToken = null;
  set aisqltkt.wx_JobTokenExpires = null;
end;

create or replace function aisqltkt.parameters(
  decoding_method varchar(20) default null,
  temperature numeric(1, 1) default null,
  time_limit integer default null,
  top_p numeric(1, 1) default null,
  top_k integer default null,
  random_seed integer default null,
  repetition_penalty numeric(1, 1) default null,
  truncate_input_tokens integer default null,
  min_new_tokens integer default null,
  max_new_tokens integer default null,
  typical_p numeric(1, 1) default null
) 
  returns varchar(1000) ccsid 1208
begin
  return json_object(
    'decoding_method': decoding_method,
    'temperature': temperature format json,
    'time_limit': time_limit format json,
    'top_p': top_p format json, 
    'top_k': top_k format json, 
    'random_seed': random_seed format json, 
    'repetition_penalty': repetition_penalty format json, 
    'truncate_input_tokens': truncate_input_tokens format json,
    'min_new_tokens': min_new_tokens format json, 
    'max_new_tokens': max_new_tokens format json, 
    'typical_p': typical_p format json
    ABSENT ON NULL
  );
end;