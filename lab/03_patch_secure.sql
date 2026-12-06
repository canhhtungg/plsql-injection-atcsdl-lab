-- ============================================================================
-- 03_patch_secure.sql
-- Ap dung ban va bao mat chuan Oracle cho toan bo 4 kich ban + vi du DBMS_ASSERT
-- Chay bang: sqlplus LAB_PDBADMIN/<pass>@localhost:1521/LAB_PLSQL @lab/03_patch_secure.sql
-- ============================================================================

SET SERVEROUTPUT ON
SET DEFINE OFF

-- ============================================================================
-- BAN VA 1: Su dung Bind Variable (USING) + Whitelist/DBMS_ASSERT cho cot dong
-- ============================================================================
CREATE OR REPLACE PROCEDURE lab_admin.search_emp_secure (
  p_dept     IN VARCHAR2,
  p_sort_col IN VARCHAR2 DEFAULT 'FULL_NAME'
) AUTHID DEFINER AS
  TYPE t_refcur IS REF CURSOR;
  v_cur      t_refcur;
  v_name     VARCHAR2(200);
  v_safe_col VARCHAR2(128);
  v_sql      VARCHAR2(1000);
BEGIN
  -- 1) Kiem tra ten cot sap xep bang Whitelist + DBMS_ASSERT.SIMPLE_SQL_NAME
  v_safe_col := DBMS_ASSERT.SIMPLE_SQL_NAME(UPPER(p_sort_col));
  IF v_safe_col NOT IN ('FULL_NAME', 'EMP_ID', 'EMAIL') THEN
    RAISE_APPLICATION_ERROR(-20001, 'Ten cot sap xep khong hop le.');
  END IF;

  -- 2) Su dung Bind Variable (:b_dept) cho gia tri du lieu, tuyet doi khong noi chuoi
  v_sql := 'SELECT full_name FROM lab_admin.employees WHERE dept = :b_dept ORDER BY ' || v_safe_col;
  OPEN v_cur FOR v_sql USING p_dept;
  LOOP
    FETCH v_cur INTO v_name;
    EXIT WHEN v_cur%NOTFOUND;
    DBMS_OUTPUT.PUT_LINE('Ket qua an toan: ' || v_name);
  END LOOP;
  CLOSE v_cur;
END;
/

-- ============================================================================
-- BAN VA 2: Loai bo Anonymous Block dong, su dung Static SQL
-- ============================================================================
CREATE OR REPLACE PROCEDURE lab_admin.log_activity_secure (
  p_msg IN VARCHAR2
) AUTHID DEFINER AS
BEGIN
  -- Static SQL tu dong rang buoc bien (auto-bind), mien nhiem SQL Injection
  INSERT INTO lab_admin.audit_log(log_msg) VALUES (p_msg);
  COMMIT;
  DBMS_OUTPUT.PUT_LINE('Da ghi nhat ky an toan bang Static SQL.');
END;
/

-- ============================================================================
-- BAN VA 3: Thay the DBMS_SQL.PARSE tu do bang DBMS_SQL.BIND_VARIABLE + AUTHID CURRENT_USER
-- ============================================================================
CREATE OR REPLACE PROCEDURE lab_admin.count_emp_by_dept_secure (
  p_dept IN VARCHAR2
) AUTHID CURRENT_USER AS
  v_cur   INTEGER;
  v_cnt   NUMBER;
  v_rows  INTEGER;
BEGIN
  v_cur := DBMS_SQL.OPEN_CURSOR;
  -- Cau lenh SQL co dinh, gia tri truyen qua BIND_VARIABLE
  DBMS_SQL.PARSE(v_cur, 'SELECT COUNT(*) FROM lab_admin.employees WHERE dept = :b_dept', DBMS_SQL.NATIVE);
  DBMS_SQL.BIND_VARIABLE(v_cur, ':b_dept', p_dept);
  DBMS_SQL.DEFINE_COLUMN(v_cur, 1, v_cnt);
  v_rows := DBMS_SQL.EXECUTE_AND_FETCH(v_cur);
  DBMS_SQL.COLUMN_VALUE(v_cur, 1, v_cnt);
  DBMS_SQL.CLOSE_CURSOR(v_cur);
  DBMS_OUTPUT.PUT_LINE('So nhan vien phong ' || p_dept || ': ' || v_cnt);
EXCEPTION
  WHEN OTHERS THEN
    IF DBMS_SQL.IS_OPEN(v_cur) THEN
      DBMS_SQL.CLOSE_CURSOR(v_cur);
    END IF;
    RAISE;
END;
/

-- ============================================================================
-- BAN VA 4: Thay Trigger loi bang Static SQL trong Trigger
-- ============================================================================
ALTER TRIGGER lab_admin.trg_profile_audit_vuln DISABLE;

CREATE OR REPLACE TRIGGER lab_admin.trg_profile_audit_secure
AFTER INSERT ON lab_admin.user_profiles
FOR EACH ROW
BEGIN
  -- Static SQL xu ly :NEW.display_name nhu du lieu thuan tuy
  INSERT INTO lab_admin.audit_log(log_msg)
  VALUES ('Profile added safely: ' || :NEW.display_name);
END;
/

-- Cap quyen cho LAB_USER su dung cac phien ban an toan
GRANT EXECUTE ON lab_admin.search_emp_secure        TO lab_user;
GRANT EXECUTE ON lab_admin.log_activity_secure      TO lab_user;
GRANT EXECUTE ON lab_admin.count_emp_by_dept_secure TO lab_user;
GRANT SELECT  ON lab_admin.employees                TO lab_user;

-- Thu hoi quyen tren cac thu tuc co lo hong (hoac drop trong moi truong san xuat)
REVOKE EXECUTE ON lab_admin.search_emp_vuln     FROM lab_user;
REVOKE EXECUTE ON lab_admin.log_activity_vuln   FROM lab_user;
REVOKE EXECUTE ON lab_admin.validate_query_vuln FROM lab_user;

-- Hardening chuan Oracle 12c+/21c (CIS Benchmark): thu hoi INHERIT PRIVILEGES tu PUBLIC
REVOKE INHERIT PRIVILEGES ON USER lab_admin FROM PUBLIC;

PROMPT === HOAN TAT AP DUNG BAN VA AN TOAN ===
EXIT;
