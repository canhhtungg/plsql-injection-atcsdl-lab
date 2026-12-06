-- ============================================================================
-- 05_benchmark_parse.sql
-- Thuc nghiem dinh luong chi phi Hard Parse (Dynamic Concatenation)
-- so voi Soft Parse / Cursor Caching (Bind Variable & Static SQL) tren Oracle 21c
-- Chay bang: sqlplus LAB_PDBADMIN/<pass>@localhost:1521/LAB_PLSQL @lab/05_benchmark_parse.sql
-- ============================================================================

SET SERVEROUTPUT ON
SET DEFINE OFF
SET LINESIZE 160 PAGESIZE 50

ALTER SYSTEM FLUSH SHARED_POOL;

DECLARE
  v_t0     PLS_INTEGER;
  v_t1     PLS_INTEGER;
  v_cnt    NUMBER;
  v_iters  CONSTANT PLS_INTEGER := 1000;
BEGIN
  -- Phuong an 1: Dynamic SQL ghep chuoi truc tiep (1000 Hard Parses)
  v_t0 := DBMS_UTILITY.GET_CPU_TIME;
  DECLARE
    ts_start TIMESTAMP := SYSTIMESTAMP;
    ts_end   TIMESTAMP;
    elap_ms  NUMBER;
  BEGIN
    FOR i IN 1..v_iters LOOP
      EXECUTE IMMEDIATE
        'SELECT /* BENCH_CONCAT_LAB */ COUNT(*) FROM lab_admin.employees WHERE emp_id = ' || i
        INTO v_cnt;
    END LOOP;
    ts_end := SYSTIMESTAMP;
    v_t1 := DBMS_UTILITY.GET_CPU_TIME;
    elap_ms := EXTRACT(SECOND FROM (ts_end - ts_start)) * 1000
             + EXTRACT(MINUTE FROM (ts_end - ts_start)) * 60000;
    DBMS_OUTPUT.PUT_LINE('1_DYNAMIC_CONCAT | Elapsed(ms)=' || ROUND(elap_ms, 2) || ' | CPU(cs)=' || (v_t1 - v_t0));
  END;

  -- Phuong an 2: Dynamic SQL dung Bind Variable (EXECUTE IMMEDIATE ... USING)
  v_t0 := DBMS_UTILITY.GET_CPU_TIME;
  DECLARE
    ts_start TIMESTAMP := SYSTIMESTAMP;
    ts_end   TIMESTAMP;
    elap_ms  NUMBER;
  BEGIN
    FOR i IN 1..v_iters LOOP
      EXECUTE IMMEDIATE
        'SELECT /* BENCH_BIND_LAB */ COUNT(*) FROM lab_admin.employees WHERE emp_id = :b1'
        INTO v_cnt USING i;
    END LOOP;
    ts_end := SYSTIMESTAMP;
    v_t1 := DBMS_UTILITY.GET_CPU_TIME;
    elap_ms := EXTRACT(SECOND FROM (ts_end - ts_start)) * 1000
             + EXTRACT(MINUTE FROM (ts_end - ts_start)) * 60000;
    DBMS_OUTPUT.PUT_LINE('2_DYNAMIC_BIND   | Elapsed(ms)=' || ROUND(elap_ms, 2) || ' | CPU(cs)=' || (v_t1 - v_t0));
  END;

  -- Phuong an 3: Static SQL (Auto-binding + PL/SQL Session Cursor Cache)
  v_t0 := DBMS_UTILITY.GET_CPU_TIME;
  DECLARE
    ts_start TIMESTAMP := SYSTIMESTAMP;
    ts_end   TIMESTAMP;
    elap_ms  NUMBER;
  BEGIN
    FOR i IN 1..v_iters LOOP
      SELECT /* BENCH_STATIC_LAB */ COUNT(*) INTO v_cnt FROM lab_admin.employees WHERE emp_id = i;
    END LOOP;
    ts_end := SYSTIMESTAMP;
    v_t1 := DBMS_UTILITY.GET_CPU_TIME;
    elap_ms := EXTRACT(SECOND FROM (ts_end - ts_start)) * 1000
             + EXTRACT(MINUTE FROM (ts_end - ts_start)) * 60000;
    DBMS_OUTPUT.PUT_LINE('3_STATIC_SQL     | Elapsed(ms)=' || ROUND(elap_ms, 2) || ' | CPU(cs)=' || (v_t1 - v_t0));
  END;
END;
/

SELECT
  CASE
    WHEN UPPER(sql_text) LIKE '%BENCH_CONCAT_LAB%' THEN '1_DYNAMIC_CONCAT'
    WHEN UPPER(sql_text) LIKE '%BENCH_BIND_LAB%'   THEN '2_DYNAMIC_BIND'
    WHEN UPPER(sql_text) LIKE '%BENCH_STATIC_LAB%' THEN '3_STATIC_SQL'
  END AS mode_type,
  COUNT(DISTINCT sql_id) AS distinct_sql_ids,
  SUM(parse_calls) AS total_parse_calls,
  SUM(executions) AS total_executions,
  ROUND(SUM(sharable_mem)/1024, 2) AS sharable_mem_kb
FROM v$sql
WHERE UPPER(sql_text) LIKE '%BENCH_%_LAB%'
  AND UPPER(sql_text) NOT LIKE '%V$SQL%'
  AND UPPER(sql_text) NOT LIKE 'DECLARE%'
GROUP BY
  CASE
    WHEN UPPER(sql_text) LIKE '%BENCH_CONCAT_LAB%' THEN '1_DYNAMIC_CONCAT'
    WHEN UPPER(sql_text) LIKE '%BENCH_BIND_LAB%'   THEN '2_DYNAMIC_BIND'
    WHEN UPPER(sql_text) LIKE '%BENCH_STATIC_LAB%' THEN '3_STATIC_SQL'
  END
ORDER BY mode_type;

EXIT;
