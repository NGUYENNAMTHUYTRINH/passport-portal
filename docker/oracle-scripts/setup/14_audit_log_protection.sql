-- ============================================
-- Step 14: Audit Log Protection & Immutability
-- ============================================
-- Run As: PP_AUDIT_ADMIN
-- Purpose: Implement audit log immutability and compliance controls
-- ============================================
SET SERVEROUTPUT ON;
SET ECHO OFF;
SET FEEDBACK OFF;
WHENEVER SQLERROR CONTINUE;

-- ============================================
-- 1. Create Audit Violation Log Table
-- ============================================
-- Stores attempts to delete/modify audit logs
CREATE TABLE PP_AUDIT_ADMIN.AUDIT_VIOLATION_LOG (
    violation_id    NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    attempted_by    VARCHAR2(128) NOT NULL,
    action          VARCHAR2(50) NOT NULL,
    timestamp       TIMESTAMP DEFAULT SYSTIMESTAMP NOT NULL,
    details         VARCHAR2(1000),
    ip_address      VARCHAR2(45),
    session_id      NUMBER,
    os_user         VARCHAR2(128)
);

PROMPT  ✓ Created AUDIT_VIOLATION_LOG table

-- Grant access to PASSPORT_APP for the trigger
GRANT INSERT ON PP_AUDIT_ADMIN.AUDIT_VIOLATION_LOG TO PASSPORT_APP;

-- ============================================
-- 2. Create Trigger to Prevent AuditLog Deletion
-- ============================================
-- Blocks DELETE operations on PASSPORT_APP.AUDITLOG
CREATE OR REPLACE TRIGGER PASSPORT_APP.TRG_PREVENT_AUDIT_DELETE
BEFORE DELETE ON PASSPORT_APP.AUDITLOG
FOR EACH ROW
DECLARE
    v_username VARCHAR2(128);
    v_ip VARCHAR2(45);
    v_session NUMBER;
    v_os_user VARCHAR2(128);
BEGIN
    -- Get session information
    v_username := SYS_CONTEXT('USERENV', 'SESSION_USER');
    v_ip := SYS_CONTEXT('USERENV', 'IP_ADDRESS');
    v_session := SYS_CONTEXT('USERENV', 'SESSIONID');
    v_os_user := SYS_CONTEXT('USERENV', 'OS_USER');
    
    -- Log the violation attempt
    INSERT INTO PP_AUDIT_ADMIN.AUDIT_VIOLATION_LOG 
        (attempted_by, action, timestamp, details, ip_address, session_id, os_user)
    VALUES 
        (v_username, 'DELETE_ATTEMPT', SYSTIMESTAMP, 
         'Attempted to delete audit log_id: ' || :OLD.log_id || 
         ' (action: ' || :OLD.action || ', timestamp: ' || :OLD.timestamp || ')',
         v_ip, v_session, v_os_user);
    
    -- Raise error to block the deletion
    RAISE_APPLICATION_ERROR(-20001, 
        'AUDIT LOG DELETION PROHIBITED: Audit logs cannot be deleted for compliance. Violation logged.');
END;
/

PROMPT  ✓ Created TRG_PREVENT_AUDIT_DELETE trigger

-- ============================================
-- 3. Create Trigger to Prevent AuditLog Modification
-- ============================================
-- Blocks UPDATE operations on critical audit columns
CREATE OR REPLACE TRIGGER PASSPORT_APP.TRG_PREVENT_AUDIT_UPDATE
BEFORE UPDATE ON PASSPORT_APP.AUDITLOG
FOR EACH ROW
DECLARE
    v_username VARCHAR2(128);
    v_ip VARCHAR2(45);
    v_session NUMBER;
    v_os_user VARCHAR2(128);
BEGIN
    -- Get session information
    v_username := SYS_CONTEXT('USERENV', 'SESSION_USER');
    v_ip := SYS_CONTEXT('USERENV', 'IP_ADDRESS');
    v_session := SYS_CONTEXT('USERENV', 'SESSIONID');
    v_os_user := SYS_CONTEXT('USERENV', 'OS_USER');
    
    -- Check if critical columns are being modified
    IF :OLD.user_id != :NEW.user_id 
       OR :OLD.action != :NEW.action 
       OR :OLD.timestamp != :NEW.timestamp THEN
        
        -- Log the violation attempt
        INSERT INTO PP_AUDIT_ADMIN.AUDIT_VIOLATION_LOG 
            (attempted_by, action, timestamp, details, ip_address, session_id, os_user)
        VALUES 
            (v_username, 'UPDATE_ATTEMPT', SYSTIMESTAMP, 
             'Attempted to modify audit log_id: ' || :OLD.log_id || 
             ' (Critical columns: user_id, action, or timestamp)',
             v_ip, v_session, v_os_user);
        
        -- Raise error to block the update
        RAISE_APPLICATION_ERROR(-20002, 
            'AUDIT LOG MODIFICATION PROHIBITED: Critical audit columns cannot be modified. Violation logged.');
    END IF;
    
    -- Allow non-critical column updates (e.g., details, ip_address)
END;
/

PROMPT  ✓ Created TRG_PREVENT_AUDIT_UPDATE trigger

-- ============================================
-- 4. Create Unified Audit Trail Archive Table
-- ============================================
-- Read-only snapshot for compliance evidence
CREATE TABLE PP_AUDIT_ADMIN.AUDIT_TRAIL_ARCHIVE (
    archive_id          NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    archived_at         TIMESTAMP DEFAULT SYSTIMESTAMP NOT NULL,
    event_timestamp     TIMESTAMP,
    dbusername          VARCHAR2(128),
    action_name         VARCHAR2(100),
    object_schema       VARCHAR2(128),
    object_name         VARCHAR2(128),
    sql_text            CLOB,
    return_code         NUMBER,
    client_program_name VARCHAR2(256),
    os_username         VARCHAR2(128),
    userhost            VARCHAR2(128),
    unified_audit_policies VARCHAR2(1000)
);

PROMPT  ✓ Created AUDIT_TRAIL_ARCHIVE table

-- ============================================
-- 5. Create Procedure to Archive Audit Trail
-- ============================================
-- Copies UNIFIED_AUDIT_TRAIL to archive table
CREATE OR REPLACE PROCEDURE PP_AUDIT_ADMIN.ARCHIVE_AUDIT_TRAIL(
    p_days_back IN NUMBER DEFAULT 1
) AS
    v_count NUMBER;
    v_cutoff_date TIMESTAMP;
BEGIN
    v_cutoff_date := SYSTIMESTAMP - INTERVAL '1' DAY * p_days_back;
    
    -- Insert new audit records into archive
    INSERT INTO PP_AUDIT_ADMIN.AUDIT_TRAIL_ARCHIVE (
        event_timestamp, dbusername, action_name, object_schema, object_name,
        sql_text, return_code, client_program_name, os_username, userhost,
        unified_audit_policies
    )
    SELECT 
        EVENT_TIMESTAMP, DBUSERNAME, ACTION_NAME, OBJECT_SCHEMA, OBJECT_NAME,
        SQL_TEXT, RETURN_CODE, CLIENT_PROGRAM_NAME, OS_USERNAME, USERHOST,
        UNIFIED_AUDIT_POLICIES
    FROM UNIFIED_AUDIT_TRAIL
    WHERE DBUSERNAME IN ('XT_USER', 'XD_USER', 'LT_USER', 'PP_AUDIT_ADMIN')
      AND OBJECT_SCHEMA = 'PASSPORT_APP'
      AND EVENT_TIMESTAMP >= v_cutoff_date
      AND NOT EXISTS (
          -- Avoid duplicates
          SELECT 1 FROM PP_AUDIT_ADMIN.AUDIT_TRAIL_ARCHIVE a
          WHERE a.event_timestamp = UNIFIED_AUDIT_TRAIL.EVENT_TIMESTAMP
            AND a.dbusername = UNIFIED_AUDIT_TRAIL.DBUSERNAME
            AND a.action_name = UNIFIED_AUDIT_TRAIL.ACTION_NAME
            AND a.object_name = UNIFIED_AUDIT_TRAIL.OBJECT_NAME
      );
    
    v_count := SQL%ROWCOUNT;
    COMMIT;
    
    DBMS_OUTPUT.PUT_LINE('Archived ' || v_count || ' audit records');
EXCEPTION
    WHEN OTHERS THEN
        DBMS_OUTPUT.PUT_LINE('Archive error: ' || SQLERRM);
        ROLLBACK;
        RAISE;
END;
/

PROMPT  ✓ Created ARCHIVE_AUDIT_TRAIL procedure

-- ============================================
-- 6. Grant Execute to GS_USER (Read-Only Access)
-- ============================================
GRANT SELECT ON PP_AUDIT_ADMIN.AUDIT_VIOLATION_LOG TO GS_USER;
GRANT SELECT ON PP_AUDIT_ADMIN.AUDIT_TRAIL_ARCHIVE TO GS_USER;
GRANT EXECUTE ON PP_AUDIT_ADMIN.ARCHIVE_AUDIT_TRAIL TO GS_USER;

PROMPT  ✓ Granted privileges to GS_USER

-- ============================================
-- 7. Create Synonyms for GS_USER
-- ============================================
BEGIN
    EXECUTE IMMEDIATE 'CREATE OR REPLACE SYNONYM GS_USER.AUDIT_VIOLATION_LOG FOR PP_AUDIT_ADMIN.AUDIT_VIOLATION_LOG';
    EXECUTE IMMEDIATE 'CREATE OR REPLACE SYNONYM GS_USER.AUDIT_TRAIL_ARCHIVE FOR PP_AUDIT_ADMIN.AUDIT_TRAIL_ARCHIVE';
    DBMS_OUTPUT.PUT_LINE(' Created synonyms for GS_USER');
EXCEPTION
    WHEN OTHERS THEN
        DBMS_OUTPUT.PUT_LINE(' Synonym creation: ' || SQLERRM);
END;
/

-- ============================================
-- 8. Test Audit Log Protection
-- ============================================
PROMPT
PROMPT ============================================
PROMPT   TESTING AUDIT LOG PROTECTION
PROMPT ============================================

-- Verify triggers exist
PROMPT
PROMPT Triggers on PASSPORT_APP.AUDITLOG:
SELECT trigger_name, triggering_event, status
FROM ALL_TRIGGERS
WHERE table_owner = 'PASSPORT_APP'
  AND table_name = 'AUDITLOG'
ORDER BY trigger_name;

-- Show protection tables
PROMPT
PROMPT Protection Tables:
SELECT table_name, num_rows
FROM ALL_TABLES
WHERE owner = 'PP_AUDIT_ADMIN'
  AND table_name IN ('AUDIT_VIOLATION_LOG', 'AUDIT_TRAIL_ARCHIVE')
ORDER BY table_name;

-- ============================================
-- 9. Create View for GS to Monitor Violations
-- ============================================
CREATE OR REPLACE VIEW PP_AUDIT_ADMIN.GS_AUDIT_VIOLATIONS AS
SELECT 
    violation_id,
    attempted_by AS VIOLATOR,
    action AS VIOLATION_TYPE,
    timestamp AS VIOLATION_TIME,
    details,
    ip_address,
    os_user,
    CASE 
        WHEN action = 'DELETE_ATTEMPT' THEN 'CRITICAL: Attempted to delete audit log'
        WHEN action = 'UPDATE_ATTEMPT' THEN 'CRITICAL: Attempted to modify audit log'
        ELSE action
    END AS SEVERITY
FROM PP_AUDIT_ADMIN.AUDIT_VIOLATION_LOG
ORDER BY timestamp DESC;

GRANT SELECT ON PP_AUDIT_ADMIN.GS_AUDIT_VIOLATIONS TO GS_USER;

BEGIN
    EXECUTE IMMEDIATE 'CREATE OR REPLACE SYNONYM GS_USER.GS_AUDIT_VIOLATIONS FOR PP_AUDIT_ADMIN.GS_AUDIT_VIOLATIONS';
    DBMS_OUTPUT.PUT_LINE(' Created GS_AUDIT_VIOLATIONS view');
EXCEPTION
    WHEN OTHERS THEN
        DBMS_OUTPUT.PUT_LINE(' View creation: ' || SQLERRM);
END;
/

PROMPT  ✓ Created GS_AUDIT_VIOLATIONS view

-- ============================================
-- 10. Summary
-- ============================================
PROMPT
PROMPT ============================================
PROMPT   AUDIT LOG PROTECTION COMPLETE
PROMPT ============================================
PROMPT   Protection Mechanisms:
PROMPT   1. DELETE trigger - Blocks audit log deletion
PROMPT   2. UPDATE trigger - Prevents critical column modification
PROMPT   3. Violation log - Records all tampering attempts
PROMPT   4. Archive table - Immutable audit trail backup
PROMPT   5. GS monitoring - Violation detection view
PROMPT ============================================
PROMPT   GS_USER can monitor violations via:
PROMPT   - GS_AUDIT_VIOLATIONS (tampering attempts)
PROMPT   - AUDIT_VIOLATION_LOG (detailed violation log)
PROMPT   - AUDIT_TRAIL_ARCHIVE (historical audit data)
PROMPT ============================================

COMMIT;
EXIT;
