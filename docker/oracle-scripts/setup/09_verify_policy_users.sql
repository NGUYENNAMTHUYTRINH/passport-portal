-- ============================================
-- Step 9: Verify Policy User Configuration
-- ============================================
-- Run As: SYS as SYSDBA
-- Purpose: Validate that PP_OLS_ADMIN, PP_VPD_ADMIN, PP_AUDIT_ADMIN are properly configured
-- ============================================

SET SERVEROUTPUT ON;
SET ECHO OFF;
SET FEEDBACK OFF;
SET LINESIZE 200;
WHENEVER SQLERROR CONTINUE;

PROMPT ============================================
PROMPT   POLICY USER VERIFICATION REPORT
PROMPT ============================================
PROMPT

-- Check LBACSYS account status
PROMPT [1/7] LBACSYS Account Status
PROMPT ----------------------------------------
SELECT username, account_status, lock_date, created
FROM dba_users
WHERE username = 'LBACSYS';

PROMPT

-- Check Security Admin Users exist
PROMPT [2/7] Security Admin Users
PROMPT ----------------------------------------
SELECT username, account_status, created, default_tablespace
FROM dba_users
WHERE username IN ('PP_OLS_ADMIN', 'PP_VPD_ADMIN', 'PP_AUDIT_ADMIN')
ORDER BY username;

PROMPT

-- Check PP_OLS_ADMIN privileges
PROMPT [3/7] PP_OLS_ADMIN Privileges
PROMPT ----------------------------------------
SELECT grantee, privilege
FROM dba_sys_privs
WHERE grantee = 'PP_OLS_ADMIN'
ORDER BY privilege;

PROMPT

-- Check PP_OLS_ADMIN role grants
PROMPT [4/7] PP_OLS_ADMIN Roles
PROMPT ----------------------------------------
SELECT grantee, granted_role, admin_option
FROM dba_role_privs
WHERE grantee = 'PP_OLS_ADMIN'
ORDER BY granted_role;

PROMPT

-- Check PP_OLS_ADMIN package execute grants
PROMPT [5/7] PP_OLS_ADMIN Package Grants
PROMPT ----------------------------------------
SELECT grantee, owner, table_name, privilege
FROM dba_tab_privs
WHERE grantee = 'PP_OLS_ADMIN'
  AND owner = 'LBACSYS'
  AND table_name LIKE 'SA_%'
ORDER BY table_name;

PROMPT

-- Check PP_VPD_ADMIN privileges
PROMPT [6/7] PP_VPD_ADMIN Privileges
PROMPT ----------------------------------------
SELECT grantee, privilege
FROM dba_sys_privs
WHERE grantee = 'PP_VPD_ADMIN'
ORDER BY privilege;

PROMPT

-- Check PP_VPD_ADMIN package grants (DBMS_RLS)
PROMPT [7/7] PP_VPD_ADMIN Package Grants
PROMPT ----------------------------------------
SELECT grantee, owner, table_name, privilege
FROM dba_tab_privs
WHERE grantee = 'PP_VPD_ADMIN'
  AND table_name IN ('DBMS_RLS', 'DBMS_SESSION')
ORDER BY table_name;

PROMPT
PROMPT ============================================
PROMPT   VERIFICATION SUMMARY
PROMPT ============================================

DECLARE
    v_lbacsys_unlocked BOOLEAN := FALSE;
    v_ols_admin_exists BOOLEAN := FALSE;
    v_vpd_admin_exists BOOLEAN := FALSE;
    v_ols_admin_has_lbac_dba BOOLEAN := FALSE;
    v_ols_admin_has_packages NUMBER := 0;
    v_vpd_admin_has_rls BOOLEAN := FALSE;
    v_status VARCHAR2(10);
    v_count NUMBER;
BEGIN
 - Check LBACSYS unlocked
    SELECT COUNT(*) INTO v_count
    FROM dba_users
    WHERE username = 'LBACSYS' AND account_status = 'OPEN';
    v_lbacsys_unlocked := (v_count > 0);

 - Check PP_OLS_ADMIN exists
    SELECT COUNT(*) INTO v_count
    FROM dba_users
    WHERE username = 'PP_OLS_ADMIN';
    v_ols_admin_exists := (v_count > 0);

 - Check PP_VPD_ADMIN exists
    SELECT COUNT(*) INTO v_count
    FROM dba_users
    WHERE username = 'PP_VPD_ADMIN';
    v_vpd_admin_exists := (v_count > 0);

 - Check PP_OLS_ADMIN has LBAC_DBA
    SELECT COUNT(*) INTO v_count
    FROM dba_role_privs
    WHERE grantee = 'PP_OLS_ADMIN' AND granted_role = 'LBAC_DBA';
    v_ols_admin_has_lbac_dba := (v_count > 0);

 - Check PP_OLS_ADMIN has SA_* package grants
    SELECT COUNT(*) INTO v_ols_admin_has_packages
    FROM dba_tab_privs
    WHERE grantee = 'PP_OLS_ADMIN'
      AND owner = 'LBACSYS'
      AND table_name LIKE 'SA_%'
      AND privilege = 'EXECUTE';

 - Check PP_VPD_ADMIN has DBMS_RLS grant
    SELECT COUNT(*) INTO v_count
    FROM dba_tab_privs
    WHERE grantee = 'PP_VPD_ADMIN'
      AND table_name = 'DBMS_RLS'
      AND privilege = 'EXECUTE';
    v_vpd_admin_has_rls := (v_count > 0);

    DBMS_OUTPUT.PUT_LINE('');
    DBMS_OUTPUT.PUT_LINE('Criterion                               Status');
    DBMS_OUTPUT.PUT_LINE('--------------------------------------- --------');
    
    DBMS_OUTPUT.PUT_LINE('LBACSYS Unlocked                        ' || CASE WHEN v_lbacsys_unlocked THEN '? PASS' ELSE '? FAIL' END);
    DBMS_OUTPUT.PUT_LINE('PP_OLS_ADMIN User Exists                ' || CASE WHEN v_ols_admin_exists THEN '? PASS' ELSE '? FAIL' END);
    DBMS_OUTPUT.PUT_LINE('PP_VPD_ADMIN User Exists                ' || CASE WHEN v_vpd_admin_exists THEN '? PASS' ELSE '? FAIL' END);
    DBMS_OUTPUT.PUT_LINE('PP_OLS_ADMIN has LBAC_DBA               ' || CASE WHEN v_ols_admin_has_lbac_dba THEN '? PASS' ELSE '? FAIL' END);
    DBMS_OUTPUT.PUT_LINE('PP_OLS_ADMIN has SA_* packages          ' || CASE WHEN v_ols_admin_has_packages >= 5 THEN '? PASS (' || v_ols_admin_has_packages || ')' ELSE '? FAIL (' || v_ols_admin_has_packages || ')' END);
    DBMS_OUTPUT.PUT_LINE('PP_VPD_ADMIN has DBMS_RLS               ' || CASE WHEN v_vpd_admin_has_rls THEN '? PASS' ELSE '? FAIL' END);

    DBMS_OUTPUT.PUT_LINE('');
    
    IF v_lbacsys_unlocked AND v_ols_admin_exists AND v_vpd_admin_exists AND 
       v_ols_admin_has_lbac_dba AND v_ols_admin_has_packages >= 5 AND v_vpd_admin_has_rls THEN
        DBMS_OUTPUT.PUT_LINE('Overall Status: ALL CHECKS PASSED');
    ELSE
        DBMS_OUTPUT.PUT_LINE('Overall Status: SOME CHECKS FAILED');
    END IF;
    
    DBMS_OUTPUT.PUT_LINE('');
END;
/

PROMPT ============================================

EXIT;
