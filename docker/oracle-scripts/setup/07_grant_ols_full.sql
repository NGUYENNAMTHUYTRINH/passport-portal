-- ============================================
-- Step 6.5: Grant FULL Privileges to PP_OLS_ADMIN
-- ============================================
-- Run As: LBACSYS
-- Purpose: Grant FULL privileges to PP_OLS_ADMIN on PASSPORT_POLICY
-- Note: LBACSYS owns SA packages and can grant without INHERIT PRIVILEGES issues
--       SYS would need INHERIT PRIVILEGES on LBACSYS (Oracle 23c requirement)
-- ============================================
SET SERVEROUTPUT ON;
SET ECHO OFF;
SET FEEDBACK OFF;
WHENEVER SQLERROR CONTINUE;
-- Grant FULL privileges to PP_OLS_ADMIN
BEGIN
    SA_USER_ADMIN.SET_USER_PRIVS(
        policy_name => 'PASSPORT_POLICY',
        user_name   => 'PP_OLS_ADMIN',
        privileges  => 'FULL'
    );
    DBMS_OUTPUT.PUT_LINE('Granted FULL privileges on PASSPORT_POLICY to PP_OLS_ADMIN');
EXCEPTION
    WHEN OTHERS THEN
        DBMS_OUTPUT.PUT_LINE('Error granting FULL to PP_OLS_ADMIN: ' || SQLERRM);
        RAISE;
END;
/
COMMIT;
EXIT;
