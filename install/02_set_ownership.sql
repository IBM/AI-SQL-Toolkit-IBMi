-- ============================================================================
-- Step 2: make AISQLTKT own the toolkit objects (run AFTER the build)
-- ============================================================================
-- STATUS: not yet tested on a live system. Review before use.
--
-- Run as a user with *ALLOBJ authority, after step 1 and after the build:
--
--   RUNSQLSTM SRCSTMF('install/02_set_ownership.sql') COMMIT(*NONE) NAMING(*SQL)
--
-- Why: the build creates every object owned by whoever ran it. The admin
-- procedures in src/admin/sql run as their owner, and the row access rule in
-- src/conf_rcac.sql only lets the profile AISQLTKT see all rows of CONF. If a
-- person owns these procedures they see only their own row, and the admin
-- screens do not work. If a person who can sign on owns CONF, that person
-- owns the API keys. So the owner must be the locked-down AISQLTKT profile.
--
-- Run it again after EVERY rebuild. CREATE OR REPLACE can make the building
-- user the owner again. Objects that are already owned by AISQLTKT are skipped.
--
-- Choose what happens to the previous owner's authority below:
--   *REVOKE  the previous owner loses all access (default, least privilege)
--   *SAME    the previous owner keeps their authority (use this if the next
--            rebuild is done by a user who does not have *ALLOBJ)
--
-- Known gap: SQL global variables (src/conf_rcac.sql) are not changed here.
-- They hold no secrets, only settings.
-- ============================================================================

begin
  declare v_curownaut varchar(10) default '*REVOKE';
  declare v_count integer default 0;

  select count(*)
    into v_count
    from qsys2.user_info
    where authorization_name = 'AISQLTKT'
      and status = '*DISABLED'
      and no_password_indicator = 'YES';

  if v_count = 0 then
    signal sqlstate '75002'
      set message_text = 'Profile AISQLTKT is missing or can sign on. Run install/01_create_owner_profile.sql first.';
  end if;

  -- Library first, so that the new owner can hold objects in it.
  call qsys2.qcmdexc('QSYS/CHGOBJOWN OBJ(QSYS/AISQLTKT) OBJTYPE(*LIB) NEWOWN(AISQLTKT) CUROWNAUT(' concat v_curownaut concat ')');

  -- Then every table, program and service program that is not yet owned by AISQLTKT.
  -- Name and type are both needed: a program and a service program can share a name.
  -- Of the *FILE objects only the real tables are changed (CONF). The SYSxxx
  -- catalog files that the database creates in every schema are left alone.
  for r as
    select trim(objname) as objname, trim(objtype) as objtype
      from table(qsys2.object_statistics('AISQLTKT', '*FILE *PGM *SRVPGM'))
      where objowner <> 'AISQLTKT'
        and (objtype <> '*FILE'
             or trim(objname) in (select system_table_name
                                    from qsys2.systables
                                    where table_schema = 'AISQLTKT'
                                      and table_type in ('T', 'P')))
  do
    call qsys2.qcmdexc('QSYS/CHGOBJOWN OBJ(AISQLTKT/' concat r.objname concat ') OBJTYPE(' concat r.objtype concat ') NEWOWN(AISQLTKT) CUROWNAUT(' concat v_curownaut concat ')');
  end for;
end;

-- Check (read only). Every row should show OBJOWNER = AISQLTKT. No rows
-- here means nothing is left that is owned by someone else.
select objname, objtype, objowner
  from table(qsys2.object_statistics('AISQLTKT', '*FILE *PGM *SRVPGM'))
  where objowner <> 'AISQLTKT'
    and (objtype <> '*FILE'
         or trim(objname) in (select system_table_name
                                from qsys2.systables
                                where table_schema = 'AISQLTKT'
                                  and table_type in ('T', 'P')));
