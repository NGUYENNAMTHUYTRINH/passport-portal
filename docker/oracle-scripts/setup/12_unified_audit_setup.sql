-- ============================================
-- Step 12: Configure Oracle Unified Audit
-- ============================================
-- Run As: PP_AUDIT_ADMIN
-- Purpose: Create unified audit policies for XT, XD, LT users
-- ============================================
SET SERVEROUTPUT ON;
SET ECHO OFF;
SET FEEDBACK OFF;
WHENEVER SQLERROR CONTINUE;

-- ============================================
-- 1. Verify Unified Audit is Enabled
-- ============================================
DECLARE
    v_audit_mode VARCHAR2(100);
BEGIN
    SELECT VALUE INTO v_audit_mode 
    FROM V$OPTION 
    WHERE PARAMETER = 'Unified Auditing';
    
    DBMS_OUTPUT.PUT_LINE('Unified Auditing Status: ' || v_audit_mode);
    
    IF v_audit_mode != 'TRUE' THEN
        DBMS_OUTPUT.PUT_LINE('WARNING: Unified Auditing is not enabled!');
        DBMS_OUTPUT.PUT_LINE('This database may be using traditional auditing.');
    END IF;
EXCEPTION
    WHEN NO_DATA_FOUND THEN
        DBMS_OUTPUT.PUT_LINE('INFO: Running on Oracle 12c+ with Unified Audit');
END;
/

-- ============================================
-- 2. Create Audit Policy for XT_USER (Verification)
-- ============================================
-- Monitors: SELECT on Applications/ResidentData, UPDATE on Applications
DECLARE
    v_count NUMBER;
BEGIN
    -- Check if policy exists
    SELECT COUNT(*) INTO v_count
    FROM AUDIT_UNIFIED_POLICIES
    WHERE POLICY_NAME = 'PP_XT_AUDIT_POLICY';
    
    -- Drop if exists
    IF v_count > 0 THEN
        EXECUTE IMMEDIATE 'DROP AUDIT POLICY PP_XT_AUDIT_POLICY';
        DBMS_OUTPUT.PUT_LINE(' Dropped existing PP_XT_AUDIT_POLICY');
    END IF;
END;
/

CREATE AUDIT POLICY PP_XT_AUDIT_POLICY
ACTIONS 
    SELECT ON PASSPORT_APP.APPLICATIONS,
    UPDATE ON PASSPORT_APP.APPLICATIONS,
    SELECT ON PASSPORT_APP.RESIDENTDATA,
    INSERT ON PASSPORT_APP.AUDITLOG
WHEN 'SYS_CONTEXT(''USERENV'', ''SESSION_USER'') = ''XT_USER'''
EVALUATE PER SESSION;

-- Enable policy for XT_USER
AUDIT POLICY PP_XT_AUDIT_POLICY BY XT_USER;

PROMPT  ✓ Created and enabled PP_XT_AUDIT_POLICY for XT_USER

-- ============================================
-- 3. Create Audit Policy for XD_USER (Approval)
-- ============================================
-- Monitors: SELECT/UPDATE on Applications
-- CRITICAL: Also captures unauthorized ResidentData access attempts
DECLARE
    v_count NUMBER;
BEGIN
    SELECT COUNT(*) INTO v_count
    FROM AUDIT_UNIFIED_POLICIES
    WHERE POLICY_NAME = 'PP_XD_AUDIT_POLICY';
    
    IF v_count > 0 THEN
        EXECUTE IMMEDIATE 'DROP AUDIT POLICY PP_XD_AUDIT_POLICY';
        DBMS_OUTPUT.PUT_LINE(' Dropped existing PP_XD_AUDIT_POLICY');
    END IF;
END;
/

CREATE AUDIT POLICY PP_XD_AUDIT_POLICY
ACTIONS 
    SELECT ON PASSPORT_APP.APPLICATIONS,
    UPDATE ON PASSPORT_APP.APPLICATIONS,
    INSERT ON PASSPORT_APP.AUDITLOG,
    -- Capture unauthorized access attempts
    SELECT ON PASSPORT_APP.RESIDENTDATA
WHEN 'SYS_CONTEXT(''USERENV'', ''SESSION_USER'') = ''XD_USER'''
EVALUATE PER SESSION;

AUDIT POLICY PP_XD_AUDIT_POLICY BY XD_USER;

PROMPT  ✓ Created and enabled PP_XD_AUDIT_POLICY for XD_USER

-- ============================================
-- 4. Create Audit Policy for LT_USER (Storage)
-- ============================================
-- Monitors: SELECT/UPDATE on Applications (approved records only)
-- CRITICAL: Captures unauthorized personal info access
DECLARE
    v_count NUMBER;
BEGIN
    SELECT COUNT(*) INTO v_count
    FROM AUDIT_UNIFIED_POLICIES
    WHERE POLICY_NAME = 'PP_LT_AUDIT_POLICY';
    
    IF v_count > 0 THEN
        EXECUTE IMMEDIATE 'DROP AUDIT POLICY PP_LT_AUDIT_POLICY';
        DBMS_OUTPUT.PUT_LINE(' Dropped existing PP_LT_AUDIT_POLICY');
    END IF;
END;
/

CREATE AUDIT POLICY PP_LT_AUDIT_POLICY
ACTIONS 
    SELECT ON PASSPORT_APP.APPLICATIONS,
    UPDATE ON PASSPORT_APP.APPLICATIONS,
    INSERT ON PASSPORT_APP.AUDITLOG,
    -- Monitor any attempts to access ResidentData
    SELECT ON PASSPORT_APP.RESIDENTDATA
WHEN 'SYS_CONTEXT(''USERENV'', ''SESSION_USER'') = ''LT_USER'''
EVALUATE PER SESSION;

AUDIT POLICY PP_LT_AUDIT_POLICY BY LT_USER;

PROMPT  ✓ Created and enabled PP_LT_AUDIT_POLICY for LT_USER

-- ============================================
-- 5. Create Comprehensive DML Audit Policy
-- ============================================
-- Captures ALL DML operations on sensitive tables
DECLARE
    v_count NUMBER;
BEGIN
    SELECT COUNT(*) INTO v_count
    FROM AUDIT_UNIFIED_POLICIES
    WHERE POLICY_NAME = 'PP_ALL_DML_POLICY';
    
    IF v_count > 0 THEN
        EXECUTE IMMEDIATE 'DROP AUDIT POLICY PP_ALL_DML_POLICY';
        DBMS_OUTPUT.PUT_LINE(' Dropped existing PP_ALL_DML_POLICY');
    END IF;
END;
/

CREATE AUDIT POLICY PP_ALL_DML_POLICY
ACTIONS 
    ALL ON PASSPORT_APP.APPLICATIONS,
    ALL ON PASSPORT_APP.RESIDENTDATA,
    ALL ON PASSPORT_APP.AUDITLOG
WHEN 'SYS_CONTEXT(''USERENV'', ''SESSION_USER'') IN (''XT_USER'', ''XD_USER'', ''LT_USER'')'
EVALUATE PER STATEMENT;

-- Enable for all business users
AUDIT POLICY PP_ALL_DML_POLICY BY XT_USER, XD_USER, LT_USER;

PROMPT  ✓ Created and enabled PP_ALL_DML_POLICY for all business users

-- ============================================
-- 6. Audit PP_AUDIT_ADMIN Activities
-- ============================================
-- Monitor audit admin's own activities for compliance
DECLARE
    v_count NUMBER;
BEGIN
    SELECT COUNT(*) INTO v_count
    FROM AUDIT_UNIFIED_POLICIES
    WHERE POLICY_NAME = 'PP_AUDIT_ADMIN_POLICY';
    
    IF v_count > 0 THEN
        EXECUTE IMMEDIATE 'DROP AUDIT POLICY PP_AUDIT_ADMIN_POLICY';
        DBMS_OUTPUT.PUT_LINE(' Dropped existing PP_AUDIT_ADMIN_POLICY');
    END IF;
END;
/

CREATE AUDIT POLICY PP_AUDIT_ADMIN_POLICY
ACTIONS 
    CREATE AUDIT POLICY,
    ALTER AUDIT POLICY,
    DROP AUDIT POLICY,
    AUDIT,
    NOAUDIT
WHEN 'SYS_CONTEXT(''USERENV'', ''SESSION_USER'') = ''PP_AUDIT_ADMIN'''
EVALUATE PER SESSION;

AUDIT POLICY PP_AUDIT_ADMIN_POLICY BY PP_AUDIT_ADMIN;

PROMPT  ✓ Created and enabled PP_AUDIT_ADMIN_POLICY for audit admin

-- ============================================
-- 7. Audit PASSPORT_APP Service Account
-- ============================================
-- Critical: Since all connections come via PASSPORT_APP, we must audit it.
-- Identity is distinguished by CLIENT_IDENTIFIER in views.
CREATE AUDIT POLICY PP_PASSPORT_APP_ACTIVITY
ACTIONS 
    ALL ON PASSPORT_APP.APPLICATIONS,
    ALL ON PASSPORT_APP.RESIDENTDATA,
    ALL ON PASSPORT_APP.AUDITLOG;

AUDIT POLICY PP_PASSPORT_APP_ACTIVITY BY PASSPORT_APP;

PROMPT  ✓ Created and enabled PP_PASSPORT_APP_ACTIVITY

-- ============================================
-- 7. Verification Summary
-- ============================================
PROMPT
PROMPT ============================================
PROMPT   UNIFIED AUDIT CONFIGURATION SUMMARY
PROMPT ============================================

-- Show all created policies
PROMPT
PROMPT Created Audit Policies:
SELECT policy_name, enabled_option, user_name
FROM AUDIT_UNIFIED_POLICIES
WHERE policy_name LIKE 'PP_%'
ORDER BY policy_name;

-- Show enabled policies per user
PROMPT
PROMPT Enabled Policies by User:
SELECT user_name, policy_name, enabled_opt, success, failure
FROM AUDIT_UNIFIED_ENABLED_POLICIES
WHERE user_name IN ('XT_USER', 'XD_USER', 'LT_USER', 'PP_AUDIT_ADMIN')
ORDER BY user_name, policy_name;

PROMPT
PROMPT ============================================
PROMPT   AUDIT SETUP COMPLETE
PROMPT ============================================
PROMPT   - XT_USER: Monitors verification activities
PROMPT   - XD_USER: Monitors approval + unauthorized access
PROMPT   - LT_USER: Monitors storage + unauthorized access
PROMPT   - PP_AUDIT_ADMIN: Self-monitoring for compliance
PROMPT   - All DML operations are tracked
PROMPT ============================================

COMMIT;
EXIT;
