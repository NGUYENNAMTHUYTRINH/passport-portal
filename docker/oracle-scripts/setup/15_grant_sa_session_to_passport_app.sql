-- ============================================
-- Step 15: Grant SA_SESSION Execute to PASSPORT_APP
-- ============================================
-- Run As: LBACSYS (owner of SA_SESSION package)
-- Purpose: Allow PASSPORT_APP to call SA_SESSION.SET_LABEL for dynamic label changes
-- Context: PASSPORT_APP service account needs to set OLS session labels when
--          performing operations on behalf of users (e.g., approve/reject)
-- ============================================
SET SERVEROUTPUT ON;
SET ECHO OFF;
SET FEEDBACK OFF;
WHENEVER SQLERROR CONTINUE;

-- Grant EXECUTE on SA_SESSION to PASSPORT_APP
BEGIN
    EXECUTE IMMEDIATE 'GRANT EXECUTE ON LBACSYS.SA_SESSION TO PASSPORT_APP';
    DBMS_OUTPUT.PUT_LINE('✓ Granted EXECUTE on SA_SESSION to PASSPORT_APP');
EXCEPTION
    WHEN OTHERS THEN
        DBMS_OUTPUT.PUT_LINE('✗ Error granting SA_SESSION to PASSPORT_APP: ' || SQLERRM);
        RAISE;
END;
/

COMMIT;
EXIT;
