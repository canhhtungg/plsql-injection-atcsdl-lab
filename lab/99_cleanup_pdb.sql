-- ============================================================================
-- 99_cleanup_pdb.sql
-- Xoa hoan toan PDB LAB_PLSQL va datafiles khi hoan tat bao cao
-- Chay bang: sqlplus / as sysdba @lab/99_cleanup_pdb.sql
-- ============================================================================

SET ECHO ON
ALTER SESSION SET CONTAINER = CDB$ROOT;

ALTER PLUGGABLE DATABASE LAB_PLSQL CLOSE IMMEDIATE;
DROP PLUGGABLE DATABASE LAB_PLSQL INCLUDING DATAFILES;

SHOW PDBS;
EXIT;
