-- ============================================
-- Step 7: Seed OLS Labels for Existing Data
-- ============================================
-- Run As: PP_OLS_ADMIN
-- Purpose: Apply initial OLS labels to PASSPORT_APP tables after policy creation
-- Note: PP_OLS_ADMIN has UPDATE privileges and EXECUTE on CHAR_TO_LABEL
--
-- Label Strategy:
-- UC (1000): APPROVED/REJECTED/ARCHIVED - LT_USER can read for archive
-- C:PI (2000): SUBMITTED - XT_USER can read/write (personal info access)
-- S:PI,AD (3000): VERIFIED - XD_USER can read (approval data + personal info)
-- TS:PI,AD,AU (4000): Audit logs - GS_USER only
-- ============================================
SET SERVEROUTPUT ON;
SET ECHO OFF;
SET FEEDBACK OFF;
WHENEVER SQLERROR CONTINUE;
-- Check if OLS policy exists before attempting to seed
DECLARE
    v_policy_count NUMBER := 0;
BEGIN
    SELECT COUNT(*) INTO v_policy_count
    FROM ALL_SA_POLICIES
    WHERE policy_name = 'PASSPORT_POLICY';
    IF v_policy_count = 0 THEN
        DBMS_OUTPUT.PUT_LINE(' PASSPORT_POLICY not found, skipping OLS data labeling');
        DBMS_OUTPUT.PUT_LINE(' This is expected if OLS is not available in this Oracle edition');
        RETURN;
    END IF;
EXCEPTION
    WHEN OTHERS THEN
        DBMS_OUTPUT.PUT_LINE(' Error checking OLS policy: ' || SQLERRM);
        DBMS_OUTPUT.PUT_LINE(' Skipping OLS data labeling');
        RETURN;
END;
/

-- Label SUBMITTED applications with C:PI (for XT_USER)
BEGIN
    UPDATE PASSPORT_APP.Applications 
    SET OLS_LABEL = CHAR_TO_LABEL('PASSPORT_POLICY', 'C:PI')
    WHERE status = 'SUBMITTED' AND (OLS_LABEL IS NULL OR OLS_LABEL != CHAR_TO_LABEL('PASSPORT_POLICY', 'C:PI'));
    DBMS_OUTPUT.PUT_LINE(' Labeled SUBMITTED Applications with C:PI (for XT_USER)');
EXCEPTION
    WHEN OTHERS THEN
        DBMS_OUTPUT.PUT_LINE(' Error labeling SUBMITTED: ' || SQLERRM);
END;
/

-- Label VERIFIED applications with S:PI,AD (for XD_USER)
BEGIN
    UPDATE PASSPORT_APP.Applications 
    SET OLS_LABEL = CHAR_TO_LABEL('PASSPORT_POLICY', 'S:PI,AD')
    WHERE status = 'VERIFIED' AND (OLS_LABEL IS NULL OR OLS_LABEL != CHAR_TO_LABEL('PASSPORT_POLICY', 'S:PI,AD'));
    DBMS_OUTPUT.PUT_LINE(' Labeled VERIFIED Applications with S:PI,AD (for XD_USER)');
EXCEPTION
    WHEN OTHERS THEN
        DBMS_OUTPUT.PUT_LINE(' Error labeling VERIFIED: ' || SQLERRM);
END;
/

-- Label APPROVED/REJECTED/ARCHIVED applications with UC (for LT_USER archive)
BEGIN
    UPDATE PASSPORT_APP.Applications 
    SET OLS_LABEL = CHAR_TO_LABEL('PASSPORT_POLICY', 'UC')
    WHERE status IN ('APPROVED', 'REJECTED', 'ARCHIVED') AND (OLS_LABEL IS NULL OR OLS_LABEL != CHAR_TO_LABEL('PASSPORT_POLICY', 'UC'));
    DBMS_OUTPUT.PUT_LINE(' Labeled APPROVED/REJECTED/ARCHIVED Applications with UC (for LT_USER)');
EXCEPTION
    WHEN OTHERS THEN
        DBMS_OUTPUT.PUT_LINE(' Error labeling APPROVED/REJECTED/ARCHIVED: ' || SQLERRM);
END;
/

-- Label ResidentData with C:PI (personal info)
BEGIN
    UPDATE PASSPORT_APP.ResidentData 
    SET OLS_LABEL = CHAR_TO_LABEL('PASSPORT_POLICY', 'C:PI')
    WHERE OLS_LABEL IS NULL;
    DBMS_OUTPUT.PUT_LINE(' Labeled ResidentData with C:PI');
EXCEPTION
    WHEN OTHERS THEN
        DBMS_OUTPUT.PUT_LINE(' Error labeling ResidentData: ' || SQLERRM);
END;
/

-- Label AuditLog with TS:PI,AD,AU (top secret with all compartments)
BEGIN
    UPDATE PASSPORT_APP.AuditLog 
    SET OLS_LABEL = CHAR_TO_LABEL('PASSPORT_POLICY', 'TS:PI,AD,AU')
    WHERE OLS_LABEL IS NULL;
    DBMS_OUTPUT.PUT_LINE(' Labeled AuditLog with TS:PI,AD,AU');
EXCEPTION
    WHEN OTHERS THEN
        DBMS_OUTPUT.PUT_LINE(' Error labeling AuditLog: ' || SQLERRM);
END;
/
COMMIT;
EXIT;
