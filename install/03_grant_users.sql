-- ============================================================================
-- Step 3: give ordinary users access to the toolkit
-- ============================================================================
-- STATUS: not yet tested on a live system. Review before use.
--
-- 1. Edit v_grantee below: a group profile, or one user profile.
-- 2. Run as the AISQLTKT owner or a user with *ALLOBJ / *SECADM:
--
--   RUNSQLSTM SRCSTMF('install/03_grant_users.sql') COMMIT(*NONE) NAMING(*SQL)
--
-- Run it again after a rebuild: CREATE OR REPLACE can reset authority.
--
-- What is granted:
-- - SELECT, INSERT, UPDATE, DELETE on AISQLTKT.CONF. Row access control
--   (src/conf_rcac.sql) still limits each user to their OWN row.
-- - EXECUTE on every function and procedure EXCEPT the 8 admin procedures.
-- - READ and WRITE on the global variables (job settings such as wx_region).
--
-- What is NOT granted, on purpose:
-- - CONF_GET_USER, CONF_LIST_USERS and the CONF_UPDATE_* procedures. They
--   run with the owner's authority and can read or change EVERY user's API
--   keys. Give them only to administrators, with 03b_grant_admins.sql.
-- - Never grant to PUBLIC. This script refuses it.
-- ============================================================================

begin
  declare v_grantee varchar(10) default 'AISQLUSERS';
  declare v_count integer default 0;

  if upper(v_grantee) in ('PUBLIC', '*PUBLIC') then
    signal sqlstate '75003'
      set message_text = 'Granting to PUBLIC is not allowed. Use a group or user profile.';
  end if;

  select count(*)
    into v_count
    from qsys2.user_info
    where authorization_name = upper(v_grantee);

  if v_count = 0 then
    signal sqlstate '75004'
      set message_text = 'Grantee profile does not exist. Create it first, or edit v_grantee.';
  end if;

  execute immediate 'grant select, insert, update, delete on table aisqltkt.conf to ' concat v_grantee;

  for r as
    select specific_name, routine_type
      from qsys2.sysroutines
      where routine_schema = 'AISQLTKT'
        and routine_name not in ('CONF_GET_USER', 'CONF_LIST_USERS',
                                 'CONF_UPDATE_WATSONX', 'CONF_UPDATE_OLLAMA',
                                 'CONF_UPDATE_OPENAI', 'CONF_UPDATE_KAFKA',
                                 'CONF_UPDATE_SLACK', 'CONF_UPDATE_TWILIO')
  do
    execute immediate 'grant execute on specific ' concat r.routine_type concat ' aisqltkt.' concat r.specific_name concat ' to ' concat v_grantee;
  end for;

  for v as
    select variable_name
      from qsys2.sysvariables
      where variable_schema = 'AISQLTKT'
  do
    execute immediate 'grant read, write on variable aisqltkt.' concat v.variable_name concat ' to ' concat v_grantee;
  end for;
end;
