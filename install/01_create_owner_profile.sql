-- ============================================================================
-- Step 1: create the AISQLTKT owner profile (run BEFORE building the toolkit)
-- ============================================================================
-- STATUS: not yet tested on a live system. Review before use.
--
-- Run once per system as a user with *SECADM and *ALLOBJ authority:
--
--   RUNSQLSTM SRCSTMF('install/01_create_owner_profile.sql') COMMIT(*NONE) NAMING(*SQL)
--
-- Why: AISQLTKT.CONF holds every user's API keys. The row access control rule
-- in src/conf_rcac.sql lets the profile named AISQLTKT see all rows. The
-- admin procedures in src/admin/sql run with the authority of their owner, so
-- they must be owned by a profile named in that rule, and that profile must
-- not be one a person can sign on with.
--
-- The profile created here:
-- - cannot sign on (PASSWORD(*NONE), STATUS(*DISABLED), INLMNU(*SIGNOFF))
-- - has no special authorities (SPCAUT(*NONE))
-- - is not usable by *PUBLIC (AUT(*EXCLUDE))
--
-- If the profile already exists it is NOT changed. It is checked, and the
-- script stops with an error if it is not locked down.
-- ============================================================================

begin
  declare v_count integer default 0;
  declare v_status varchar(10);
  declare v_nopwd varchar(3);
  declare v_spcaut varchar(200);

  select count(*)
    into v_count
    from qsys2.user_info
    where authorization_name = 'AISQLTKT';

  if v_count = 0 then
    call qsys2.qcmdexc('QSYS/CRTUSRPRF USRPRF(AISQLTKT) PASSWORD(*NONE) STATUS(*DISABLED) USRCLS(*USER) SPCAUT(*NONE) INLPGM(*NONE) INLMNU(*SIGNOFF) LMTCPB(*YES) TEXT(''AI SQL Toolkit object owner - no sign-on'') AUT(*EXCLUDE)');
  else
    select status, no_password_indicator, special_authorities
      into v_status, v_nopwd, v_spcaut
      from qsys2.user_info
      where authorization_name = 'AISQLTKT';

    if v_status <> '*DISABLED' or v_nopwd <> 'YES' or v_spcaut is not null then
      signal sqlstate '75001'
        set message_text = 'Profile AISQLTKT exists but is not locked down. It needs STATUS *DISABLED, no password and no special authorities. Fix it, then re-run.';
    end if;
  end if;
end;
