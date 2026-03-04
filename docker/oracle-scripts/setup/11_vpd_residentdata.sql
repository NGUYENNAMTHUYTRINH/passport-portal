-- ============================================
-- Step 11: Create VPD Policy for ResidentData
-- ============================================
-- Run As: PP_VPD_ADMIN
-- Purpose: Block XD_USER and LT_USER from accessing ResidentData
-- Note: Defense in Depth - even though OLS labels changed, VPD provides additional layer
-- ============================================
SET SERVEROUTPUT ON;
SET ECHO OFF;
SET FEEDBACK OFF;
WHENEVER SQLERROR CONTINUE;

-- Create VPD policy function to block XD_USER and LT_USER
CREATE OR REPLACE FUNCTION PASSPORT_APP.resident_access_policy(
    schema_var IN VARCHAR2,
    table_var  IN VARCHAR2
) RETURN VARCHAR2
AS
    current_user VARCHAR2(128);
BEGIN
    current_user := SYS_CONTEXT('USERENV', 'SESSION_USER');
    
    -- Block XD_USER and LT_USER completely
    IF current_user IN ('XD_USER', 'LT_USER') THEN
        RETURN '1=0';  -- No rows visible
    END IF;
    
    -- XT_USER, GS_USER, PASSPORT_APP get full access
    RETURN '1=1';
END;
/

-- Apply VPD policy to ResidentData table
DECLARE
    v_policy_exists NUMBER;
BEGIN
    -- Check if policy already exists
    SELECT COUNT(*) INTO v_policy_exists
    FROM ALL_POLICIES
    WHERE object_owner = 'PASSPORT_APP'
      AND object_name = 'RESIDENTDATA'
      AND policy_name = 'RESIDENT_ACCESS_POLICY';
    
    -- Drop if exists
    IF v_policy_exists > 0 THEN
        DBMS_RLS.DROP_POLICY(
            object_schema => 'PASSPORT_APP',
            object_name   => 'RESIDENTDATA',
            policy_name   => 'RESIDENT_ACCESS_POLICY'
        );
        DBMS_OUTPUT.PUT_LINE(' Dropped existing RESIDENT_ACCESS_POLICY');
    END IF;
    
    -- Add new policy
    DBMS_RLS.ADD_POLICY(
        object_schema   => 'PASSPORT_APP',
        object_name     => 'RESIDENTDATA',
        policy_name     => 'RESIDENT_ACCESS_POLICY',
        function_schema => 'PASSPORT_APP',
        policy_function => 'resident_access_policy',
        statement_types => 'SELECT',
        update_check    => FALSE,
        enable          => TRUE,
        static_policy   => FALSE
    );
    DBMS_OUTPUT.PUT_LINE(' Applied RESIDENT_ACCESS_POLICY to ResidentData');
    DBMS_OUTPUT.PUT_LINE('   - Blocks XD_USER and LT_USER from viewing ResidentData');
    DBMS_OUTPUT.PUT_LINE('   - Allows XT_USER, GS_USER, PASSPORT_APP full access');
EXCEPTION
    WHEN OTHERS THEN
        DBMS_OUTPUT.PUT_LINE(' RESIDENT_ACCESS_POLICY error: ' || SQLERRM);
        RAISE;
END;
/

-- Verify policy is applied
DECLARE
    v_count NUMBER;
BEGIN
    SELECT COUNT(*) INTO v_count
    FROM ALL_POLICIES
    WHERE object_owner = 'PASSPORT_APP'
      AND object_name = 'RESIDENTDATA'
      AND policy_name = 'RESIDENT_ACCESS_POLICY'
      AND enable = 'YES';
    
    IF v_count > 0 THEN
        DBMS_OUTPUT.PUT_LINE('RESIDENT_ACCESS_POLICY is ENABLED');
    ELSE
        DBMS_OUTPUT.PUT_LINE('WARNING: Policy not found or not enabled!');
    END IF;
END;
/

COMMIT;
EXIT;
