-- ============================================
-- Startup Script: Auto Setup Trigger
-- ============================================
-- Run As: SYS as SYSDBA (runs on EVERY boot)
-- Purpose: Check if setup is needed and trigger it
-- ============================================

SET SERVEROUTPUT ON;
SET ECHO OFF;
SET FEEDBACK OFF;

WHENEVER SQLERROR CONTINUE;

-- Check if PASSPORT_APP user exists
DECLARE
    v_user_exists NUMBER := 0;
    v_setup_needed BOOLEAN := FALSE;
BEGIN
    -- Check if PASSPORT_APP user exists
    SELECT COUNT(*) INTO v_user_exists
    FROM dba_users
    WHERE username = 'PASSPORT_APP';
    
    IF v_user_exists = 0 THEN
        v_setup_needed := TRUE;
        DBMS_OUTPUT.PUT_LINE('');
        DBMS_OUTPUT.PUT_LINE('============================================');
        DBMS_OUTPUT.PUT_LINE('   PASSPORT_APP NOT FOUND');
        DBMS_OUTPUT.PUT_LINE('   Triggering automatic setup...');
        DBMS_OUTPUT.PUT_LINE('============================================');
    ELSE
        DBMS_OUTPUT.PUT_LINE('[Auto-Setup] PASSPORT_APP exists, setup already completed');
    END IF;
    
    -- If setup needed, trigger the setup script
    IF v_setup_needed THEN
        DBMS_OUTPUT.PUT_LINE('[Auto-Setup] Executing setup scripts...');
        -- Note: This will be handled by shell script
    END IF;
END;
/

EXIT;
