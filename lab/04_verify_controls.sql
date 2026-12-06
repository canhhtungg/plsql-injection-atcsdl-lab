-- ============================================================================
-- 04_verify_controls.sql
-- Script kiem chung toan bo ban va an toan sau khi chay 03_patch_secure.sql
-- Chay bang: sqlplus LAB_USER/<pass>@localhost:1521/LAB_PLSQL @lab/04_verify_controls.sql
-- ============================================================================

SET SERVEROUTPUT ON
SET DEFINE OFF
SET ECHO ON

PROMPT === 1. Kiem chung Bind Variable: goi hop le ===
EXEC lab_admin.search_emp_secure('SECURITY', 'FULL_NAME');

PROMPT === 2. Kiem chung Bind Variable: dau vao chua ky tu nhay don & logic OR ===
EXEC lab_admin.search_emp_secure('SECURITY'' OR ''1''=''1', 'FULL_NAME');

PROMPT === 3. Kiem chung DBMS_ASSERT.SIMPLE_SQL_NAME & Whitelist cho cot dong ===
BEGIN
  lab_admin.search_emp_secure('SECURITY', 'FULL_NAME; DROP TABLE employees');
EXCEPTION
  WHEN OTHERS THEN
    DBMS_OUTPUT.PUT_LINE('Da chan thanh cong: ' || SQLERRM);
END;
/

PROMPT === 4. Kiem chung Static SQL trong thu tuc ghi nhat ky ===
EXEC lab_admin.log_activity_secure('Du lieu chua ky tu nhay '' an toan');

PROMPT === 5. Kiem chung DBMS_SQL.BIND_VARIABLE + AUTHID CURRENT_USER ===
EXEC lab_admin.count_emp_by_dept_secure('SECURITY');

PROMPT === 6. Kiem chung Static SQL trong Database Trigger ===
INSERT INTO lab_admin.user_profiles(display_name, note)
VALUES ('Nguyen'' Van A', 'Safe trigger verification');
COMMIT;

EXIT;
