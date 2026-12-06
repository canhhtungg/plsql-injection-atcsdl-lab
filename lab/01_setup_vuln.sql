-- ============================================================================
-- 01_setup_vuln.sql
-- Khoi tao luoc do du lieu va 4 kich ban lo hong PL/SQL Dynamic SQL tren LAB_PLSQL
-- Chi phuc vu hoc tap & nghien cuu an toan CSDL trong moi truong PDB cach ly.
-- Chay bang: sqlplus LAB_PDBADMIN/<pass>@localhost:1521/LAB_PLSQL @lab/01_setup_vuln.sql <ADMIN_PASS> <USER_PASS>
-- ============================================================================

SET SERVEROUTPUT ON
SET VERIFY OFF

DEFINE v_admin_pass = '&1'
DEFINE v_user_pass  = '&2'

-- 1. Don dep user cu neu da ton tai
DECLARE
  v_cnt NUMBER;
BEGIN
  FOR r IN (SELECT username FROM dba_users WHERE username IN ('LAB_ADMIN', 'LAB_USER')) LOOP
    EXECUTE IMMEDIATE 'DROP USER ' || r.username || ' CASCADE';
  END LOOP;
END;
/

-- 2. Tao 2 tai khoan mo phong:
--    LAB_ADMIN: chu so huu ung dung co dac quyen quan tri cao
--    LAB_USER : nguoi dung thuong dac quyen toi thieu
CREATE USER lab_admin IDENTIFIED BY "&&v_admin_pass"
  DEFAULT TABLESPACE users QUOTA UNLIMITED ON users;

CREATE USER lab_user IDENTIFIED BY "&&v_user_pass"
  DEFAULT TABLESPACE users QUOTA 10M ON users;

-- Cap quyen truc tiep cho LAB_ADMIN (quyen qua ROLE khong co hieu luc trong AUTHID DEFINER)
GRANT CREATE SESSION, CREATE TABLE, CREATE PROCEDURE, CREATE TRIGGER TO lab_admin;
GRANT GRANT ANY ROLE TO lab_admin;
GRANT SELECT ANY DICTIONARY TO lab_admin;

-- Cap quyen toi thieu cho LAB_USER
GRANT CREATE SESSION, CREATE PROCEDURE, CREATE TABLE TO lab_user;

-- 3. Tao bang du lieu mau thuoc so huu LAB_ADMIN
CREATE TABLE lab_admin.employees (
  emp_id     NUMBER PRIMARY KEY,
  full_name  VARCHAR2(100),
  dept       VARCHAR2(50),
  email      VARCHAR2(100)
);

CREATE TABLE lab_admin.secret_records (
  rec_id     NUMBER PRIMARY KEY,
  owner_name VARCHAR2(50),
  secret_val VARCHAR2(200)
);

CREATE TABLE lab_admin.audit_log (
  log_id     NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  log_time   TIMESTAMP DEFAULT SYSTIMESTAMP,
  log_msg    VARCHAR2(400)
);

CREATE TABLE lab_admin.user_profiles (
  profile_id   NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  display_name VARCHAR2(200),
  note         VARCHAR2(200)
);

INSERT INTO lab_admin.employees VALUES (1, 'Nguyen Thanh Tuan', 'SECURITY', 'tuan.nt@kma.edu.vn');
INSERT INTO lab_admin.employees VALUES (2, 'To Canh Tung',      'SECURITY', 'tung.tc@kma.edu.vn');
INSERT INTO lab_admin.employees VALUES (3, 'Dang Minh Son',     'NETWORK',  'son.dm@kma.edu.vn');
INSERT INTO lab_admin.employees VALUES (4, 'Thai Duc Thanh',    'DEVOPS',   'thanh.td@kma.edu.vn');
INSERT INTO lab_admin.employees VALUES (5, 'Tran Dai Thang',    'SECURITY', 'thang.td@kma.edu.vn');

INSERT INTO lab_admin.secret_records VALUES (1, 'SYS_BACKUP_KEY', 'ENC-KEY-2026-ALPHA-9981');
INSERT INTO lab_admin.secret_records VALUES (2, 'DB_MASTER_SALT', 'SALT-ORACLE-21C-7742');
INSERT INTO lab_admin.secret_records VALUES (3, 'FINANCE_SALARY', 'DIRECTOR: 120,000,000 VND');

COMMIT;

-- ============================================================================
-- KICH BAN 1: Dynamic SELECT noi chuoi (AUTHID DEFINER mac dinh)
-- ============================================================================
CREATE OR REPLACE PROCEDURE lab_admin.search_emp_vuln (
  p_dept IN VARCHAR2
) AUTHID DEFINER AS
  TYPE t_refcur IS REF CURSOR;
  v_cur  t_refcur;
  v_name VARCHAR2(200);
  v_sql  VARCHAR2(1000);
BEGIN
  v_sql := 'SELECT full_name FROM lab_admin.employees WHERE dept = ''' || p_dept || '''';
  OPEN v_cur FOR v_sql;
  LOOP
    FETCH v_cur INTO v_name;
    EXIT WHEN v_cur%NOTFOUND;
    DBMS_OUTPUT.PUT_LINE('Ket qua: ' || v_name);
  END LOOP;
  CLOSE v_cur;
END;
/

-- ============================================================================
-- KICH BAN 2: Anonymous PL/SQL Block dong noi chuoi (AUTHID DEFINER)
-- ============================================================================
CREATE OR REPLACE PROCEDURE lab_admin.log_activity_vuln (
  p_msg IN VARCHAR2
) AUTHID DEFINER AS
  v_plsql VARCHAR2(1000);
BEGIN
  v_plsql := 'BEGIN ' ||
             'INSERT INTO lab_admin.audit_log(log_msg) VALUES (''' || p_msg || '''); ' ||
             'COMMIT; ' ||
             'END;';
  EXECUTE IMMEDIATE v_plsql;
  DBMS_OUTPUT.PUT_LINE('Da ghi nhat ky thanh cong.');
END;
/

-- ============================================================================
-- KICH BAN 3: Goi DBMS_SQL.PARSE trong thu tuc AUTHID DEFINER
-- ============================================================================
CREATE OR REPLACE PROCEDURE lab_admin.validate_query_vuln (
  p_stmt IN VARCHAR2
) AUTHID DEFINER AS
  v_cur INTEGER;
  v_res INTEGER;
BEGIN
  v_cur := DBMS_SQL.OPEN_CURSOR;
  DBMS_SQL.PARSE(v_cur, p_stmt, DBMS_SQL.NATIVE);
  v_res := DBMS_SQL.EXECUTE_AND_FETCH(v_cur);
  DBMS_SQL.CLOSE_CURSOR(v_cur);
  DBMS_OUTPUT.PUT_LINE('Truy van hop le, so dong: ' || v_res);
EXCEPTION
  WHEN OTHERS THEN
    IF DBMS_SQL.IS_OPEN(v_cur) THEN
      DBMS_SQL.CLOSE_CURSOR(v_cur);
    END IF;
    RAISE;
END;
/

-- ============================================================================
-- KICH BAN 4: Database Trigger noi chuoi (Second-Order Injection)
-- ============================================================================
CREATE OR REPLACE TRIGGER lab_admin.trg_profile_audit_vuln
AFTER INSERT ON lab_admin.user_profiles
FOR EACH ROW
DECLARE
  v_stmt VARCHAR2(1000);
BEGIN
  -- Lo hong: tin tuong du lieu :NEW.display_name va noi chuoi vao khoi dong
  v_stmt := 'BEGIN INSERT INTO lab_admin.audit_log(log_msg) VALUES (''Profile added: ' ||
            :NEW.display_name || '''); END;';
  EXECUTE IMMEDIATE v_stmt;
END;
/

-- Cap quyen su dung thu tuc va bang cong khai cho LAB_USER (khong cap quyen tren secret_records)
GRANT EXECUTE ON lab_admin.search_emp_vuln     TO lab_user;
GRANT EXECUTE ON lab_admin.log_activity_vuln   TO lab_user;
GRANT EXECUTE ON lab_admin.validate_query_vuln TO lab_user;
GRANT INSERT, SELECT ON lab_admin.user_profiles TO lab_user;

PROMPT === HOAN TAT KHOI TAO MOI TRUONG LAB LO HONG ===
EXIT;
