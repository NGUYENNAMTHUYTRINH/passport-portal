-- ============================================
-- Step 6: Create OLS Policy and Configuration
-- ============================================
-- Run As: PP_OLS_ADMIN
-- Purpose: Create PASSPORT_POLICY with full OLS configuration
-- Note: PP_OLS_ADMIN has LBAC_DBA role and can create/manage OLS policies
--       This implements Separation of Duties - OLS Admin manages OLS independently
-- ============================================
SET SERVEROUTPUT ON;
SET ECHO OFF;
SET FEEDBACK OFF;
WHENEVER SQLERROR CONTINUE;
-- Check if OLS is enabled
DECLARE
    v_ols_enabled VARCHAR2(5);
    v_can_proceed BOOLEAN := FALSE;
BEGIN
    SELECT value INTO v_ols_enabled
    FROM v$option
    WHERE parameter = 'Oracle Label Security';
    IF v_ols_enabled = 'TRUE' THEN
        v_can_proceed := TRUE;
        DBMS_OUTPUT.PUT_LINE(' OLS is enabled, proceeding with policy setup');
    ELSE
        DBMS_OUTPUT.PUT_LINE(' OLS is not enabled, skipping OLS policy setup');
        DBMS_OUTPUT.PUT_LINE(' Note: MAC/OLS tests will fail, but VPD tests should pass');
    END IF;
    IF NOT v_can_proceed THEN
        RETURN;
    END IF;
EXCEPTION
    WHEN NO_DATA_FOUND THEN
        DBMS_OUTPUT.PUT_LINE(' OLS option not found, skipping OLS policy setup');
        RETURN;
    WHEN OTHERS THEN
        DBMS_OUTPUT.PUT_LINE(' Error checking OLS status: ' || SQLERRM);
        RETURN;
END;
/
-- Drop existing policy if exists
BEGIN
    SA_SYSDBA.DROP_POLICY('PASSPORT_POLICY', TRUE);
    DBMS_OUTPUT.PUT_LINE(' Dropped existing PASSPORT_POLICY');
EXCEPTION
    WHEN OTHERS THEN
        IF SQLCODE IN (-12402, -12416) THEN -- policy does not exist
            DBMS_OUTPUT.PUT_LINE(' No existing policy to drop');
        ELSE
            DBMS_OUTPUT.PUT_LINE(' Drop error: ' || SQLERRM);
        END IF;
END;
/
-- Create policy
BEGIN
    SA_SYSDBA.CREATE_POLICY(
        policy_name     => 'PASSPORT_POLICY',
        column_name     => 'OLS_LABEL',
        default_options => 'NO_CONTROL'
    );
    DBMS_OUTPUT.PUT_LINE('   Created PASSPORT_POLICY');
END;
/
COMMIT;
EXIT;
