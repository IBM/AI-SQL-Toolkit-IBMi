-- ============================================================================
-- Step 3b: give ADMINISTRATORS the admin procedures
-- ============================================================================
-- STATUS: not yet tested on a live system. Review before use.
--
-- 1. Edit v_grantee below: a small group of trusted administrators.
-- 2. Run as the AISQLTKT owner or a user with *ALLOBJ / *SECADM:
--
--   RUNSQLSTM SRCSTMF('install/03b_grant_admins.sql') COMMIT(*NONE) NAMING(*SQL)
--
-- These procedures (src/admin/sql) run with the authority of their owner,
-- AISQLTKT, which row access control lets see every row of CONF. So anyone
-- with EXECUTE on them can read or change ALL users' API keys. Keep this
-- group small, and review it when people change roles.
--
-- Administrators do not need any access to the CONF table itself.
-- This script does not grant anything to PUBLIC and refuses it.
-- ============================================================================

begin
  declare v_grantee varchar(10) default 'AISQLADMIN';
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

  for r as
    select specific_name, routine_type
      from qsys2.sysroutines
      where routine_schema = 'AISQLTKT'
        and routine_name in ('CONF_GET_USER', 'CONF_LIST_USERS',
                             'CONF_UPDATE_WATSONX', 'CONF_UPDATE_OLLAMA',
                             'CONF_UPDATE_OPENAI', 'CONF_UPDATE_KAFKA',
                             'CONF_UPDATE_SLACK', 'CONF_UPDATE_TWILIO')
  do
    execute immediate 'grant execute on specific ' concat r.routine_type concat ' aisqltkt.' concat r.specific_name concat ' to ' concat v_grantee;
  end for;
end;
