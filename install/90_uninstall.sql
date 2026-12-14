-- ============================================================================
-- Uninstall: remove the AI SQL Toolkit from this system
-- ============================================================================
-- STATUS: not yet tested on a live system. Review before use.
--
-- THIS DELETES THE AISQLTKT LIBRARY, INCLUDING THE CONF TABLE. CONF HOLDS
-- EVERY USER'S API KEYS AND SETTINGS. THIS CANNOT BE UNDONE.
--
-- Before you run it:
-- 1. Make sure nobody is using the toolkit.
-- 2. If you may need the settings again, save them first. A saved copy
--    contains the API keys in plain text, so protect it:
--      SAVOBJ OBJ(CONF) LIB(AISQLTKT) DEV(*SAVF) SAVF(QGPL/AISQLTKTBK)
--    and delete the save file once it is no longer needed.
-- 3. Change the settings below, then run as a user with *ALLOBJ and *SECADM
--    authority who may manage row access control (function usage
--    QIBM_DB_SECADM):
--
--      RUNSQLSTM SRCSTMF('install/90_uninstall.sql') COMMIT(*NONE) NAMING(*SQL)
--
-- Both settings are 'NO' on purpose, so a stray run does nothing.
-- ============================================================================

begin
  -- Set to 'YES' to delete the AISQLTKT library and everything in it.
  declare v_confirm_drop_library varchar(3) default 'NO';
  -- Set to 'YES' to also delete the AISQLTKT owner profile (after the library is gone).
  declare v_confirm_drop_profile varchar(3) default 'NO';

  if v_confirm_drop_profile = 'YES' and v_confirm_drop_library <> 'YES' then
    signal sqlstate '75005'
      set message_text = 'Delete the library first. The profile cannot be removed while it still owns the toolkit objects.';
  end if;

  if v_confirm_drop_library = 'YES' then
    execute immediate 'drop schema aisqltkt cascade';
  end if;

  if v_confirm_drop_profile = 'YES' then
    -- Fails if the profile still owns other objects, which is the intended safety.
    call qsys2.qcmdexc('QSYS/DLTUSRPRF USRPRF(AISQLTKT) OWNOBJOPT(*NODLT)');
  end if;
end;

-- Check (read only). No rows means the library is gone.
select schema_name
  from qsys2.sysschemas
  where schema_name = 'AISQLTKT';
