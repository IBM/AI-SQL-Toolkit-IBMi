-- ============================================================================
-- Step 4: tighten authority on the AISQLTKT library
-- ============================================================================
-- STATUS: not yet tested on a live system. Review before use.
--
-- Run as a user with *ALLOBJ authority, after the build and steps 2 and 3:
--
--   RUNSQLSTM SRCSTMF('install/04_secure_library.sql') COMMIT(*NONE) NAMING(*SQL)
--
-- Why: a newly created library gets *PUBLIC *CHANGE from the QCRTAUT system
-- value. That lets any user add objects to AISQLTKT, which is a way to plant
-- a look-alike function or procedure that the toolkit might call. *USE is
-- enough for users to call the toolkit (it includes *EXECUTE on the library).
--
-- What this does:
-- - *PUBLIC gets *USE on the library (was *CHANGE)
-- - CRTAUT(*EXCLUDE): objects created later under system naming (*SYS) get
--   *PUBLIC *EXCLUDE. Objects created with SQL naming already do.
--
-- After this, only users with *ALLOBJ (or the owner) can rebuild the toolkit.
-- ============================================================================

call qsys2.qcmdexc('QSYS/GRTOBJAUT OBJ(QSYS/AISQLTKT) OBJTYPE(*LIB) USER(*PUBLIC) AUT(*USE)');
call qsys2.qcmdexc('QSYS/CHGLIB LIB(AISQLTKT) CRTAUT(*EXCLUDE)');

-- Check (read only). Expect OBJECT_AUTHORITY = *USE for *PUBLIC.
select authorization_name, object_authority
  from qsys2.object_privileges
  where system_object_schema = 'QSYS'
    and object_type = '*LIB'
    and system_object_name = 'AISQLTKT'
    and authorization_name = '*PUBLIC';
