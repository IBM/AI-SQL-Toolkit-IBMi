-- ## Google Gemini utility functions

create or replace function aisqltkt.gemini_getapikey(api_key varchar(8000) ccsid 1208 default NULL) 
  returns varchar(8000) ccsid 1208
  modifies sql data
begin
  declare returnval varchar(8000) ccsid 1208;
  call aisqltkt.conf_initialize();
  set returnval = api_key;
  if (returnval is not null) then return returnval;end if;
  set returnval = aisqltkt.gemini_apikey;
  if (returnval is not null) then return returnval;end if;
  set returnval = (select gemini_apikey from aisqltkt.conf where USRPRF = CURRENT_USER);
  return returnval;
end;

-- ### procedure: `gemini_setapikeyforjob`

-- **Description:** sets the Gemini API key to be used for this job

-- **Input parameters:**
-- - `API_KEY` (required): The Gemini API key for authentication.
create or replace procedure aisqltkt.gemini_setapikeyforjob(api_key varchar(8000) ccsid 1208 default NULL) 
  modifies SQL DATA
begin
  set aisqltkt.gemini_apikey = api_key;
end;

-- ### procedure: `gemini_setapikeyforme`

-- **Description:** sets the Gemini API key to be used for this user profile (persists across jobs)

-- **Input parameters:**
-- - `API_KEY` (required): The Gemini API key for authentication.
create or replace procedure aisqltkt.gemini_setapikeyforme(api_key varchar(8000) ccsid 1208 default NULL)
  MODIFIES SQL DATA
  set option usrprf = *user, dynusrprf = *user, commit = *none
begin
  MERGE INTO aisqltkt.conf tt USING (
    SELECT CURRENT_USER AS usrprf, api_key AS gemini_apikey
      FROM sysibm.sysdummy1
  ) live
  ON tt.usrprf = live.usrprf
  WHEN NOT MATCHED THEN INSERT (usrprf, gemini_apikey) VALUES (live.usrprf,
      live.gemini_apikey)
  WHEN MATCHED THEN UPDATE SET gemini_apikey = live.gemini_apikey;
end;

create or replace function aisqltkt.gemini_getmodel(model varchar(1000) ccsid 1208 default NULL) 
  returns varchar(1000) ccsid 1208
  modifies sql data
begin
  declare returnval varchar(1000) ccsid 1208;
  call aisqltkt.conf_initialize();
  set returnval = model;
  if (returnval is not null) then return returnval;end if;
  set returnval = aisqltkt.gemini_model;
  if (returnval is not null) then return returnval;end if;
  set returnval = (select gemini_model from aisqltkt.conf where USRPRF = CURRENT_USER);
  return returnval;
end;

-- ### procedure: `gemini_setmodelforjob`

-- **Description:** sets the Gemini model to be used for this job

-- **Input parameters:**
-- - `MODEL` (required): The Gemini model identifier to use (for example `gemini-3.6-flash`).
create or replace procedure aisqltkt.gemini_setmodelforjob(model varchar(1000) ccsid 1208 default NULL) 
  modifies SQL DATA
begin
  set aisqltkt.gemini_model = model;
end;

-- ### procedure: `gemini_setmodelforme`

-- **Description:** sets the Gemini model to be used for this user profile (persists across jobs)

-- **Input parameters:**
-- - `MODEL` (required): The Gemini model identifier to use (for example `gemini-3.6-flash`).
create or replace procedure aisqltkt.gemini_setmodelforme(model varchar(1000) ccsid 1208 default NULL)
  MODIFIES SQL DATA
  set option usrprf = *user, dynusrprf = *user, commit = *none
begin
  MERGE INTO aisqltkt.conf tt USING (
    SELECT CURRENT_USER AS usrprf, model AS gemini_model
      FROM sysibm.sysdummy1
  ) live
  ON tt.usrprf = live.usrprf
  WHEN NOT MATCHED THEN INSERT (usrprf, gemini_model) VALUES (live.usrprf,
      live.gemini_model)
  WHEN MATCHED THEN UPDATE SET gemini_model = live.gemini_model;
end;

create or replace function aisqltkt.gemini_getbaseurl(base_url varchar(1000) ccsid 1208 default NULL) 
  returns varchar(1000) ccsid 1208
  modifies sql data
begin
  declare returnval varchar(1000) ccsid 1208;
  call aisqltkt.conf_initialize();
  set returnval = base_url;
  if (returnval is not null) then return returnval;end if;
  set returnval = aisqltkt.gemini_baseurl;
  if (returnval is not null) then return returnval;end if;
  set returnval = (select gemini_baseurl from aisqltkt.conf where USRPRF = CURRENT_USER);
  if (returnval is not null) then return returnval;end if;
  return 'https://generativelanguage.googleapis.com/v1beta';
end;

-- ### procedure: `gemini_setbaseurlforjob`

-- **Description:** sets the Gemini base URL to be used for this job. If no base URL is set, `https://generativelanguage.googleapis.com/v1beta` is used.

-- **Input parameters:**
-- - `BASE_URL` (required): The base URL of the Gemini API, without the `/models/...` part (for example `https://generativelanguage.googleapis.com/v1beta`).
create or replace procedure aisqltkt.gemini_setbaseurlforjob(base_url varchar(1000) ccsid 1208 default NULL) 
  modifies SQL DATA
begin
  set aisqltkt.gemini_baseurl = base_url;
end;

-- ### procedure: `gemini_setbaseurlforme`

-- **Description:** sets the Gemini base URL to be used for this user profile (persists across jobs). If no base URL is set, `https://generativelanguage.googleapis.com/v1beta` is used.

-- **Input parameters:**
-- - `BASE_URL` (required): The base URL of the Gemini API, without the `/models/...` part (for example `https://generativelanguage.googleapis.com/v1beta`).
create or replace procedure aisqltkt.gemini_setbaseurlforme(base_url varchar(1000) ccsid 1208 default NULL)
  MODIFIES SQL DATA
  set option usrprf = *user, dynusrprf = *user, commit = *none
begin
  MERGE INTO aisqltkt.conf tt USING (
    SELECT CURRENT_USER AS usrprf, base_url AS gemini_baseurl
      FROM sysibm.sysdummy1
  ) live
  ON tt.usrprf = live.usrprf
  WHEN NOT MATCHED THEN INSERT (usrprf, gemini_baseurl) VALUES (live.usrprf,
      live.gemini_baseurl)
  WHEN MATCHED THEN UPDATE SET gemini_baseurl = live.gemini_baseurl;
end;
