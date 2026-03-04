-- ============================================
-- Step 8: Configure OLS Policy Components
-- ============================================
-- Run As: PP_OLS_ADMIN
-- Purpose: Create levels, compartments, labels, assign user labels, apply policy
-- Note: PP_OLS_ADMIN now has FULL privileges (granted by LBACSYS in step 7)
-- ============================================
SET SERVEROUTPUT ON;
SET ECHO OFF;
SET FEEDBACK OFF;
WHENEVER SQLERROR CONTINUE;
-- Create Security Levels (use proper level numbers: 1000, 2000, 3000, 4000)
BEGIN
    SA_COMPONENTS.CREATE_LEVEL('PASSPORT_POLICY', 1000, 'UC', 'UNCLASSIFIED');
    SA_COMPONENTS.CREATE_LEVEL('PASSPORT_POLICY', 2000, 'C', 'CONFIDENTIAL');
    SA_COMPONENTS.CREATE_LEVEL('PASSPORT_POLICY', 3000, 'S', 'SECRET');
    SA_COMPONENTS.CREATE_LEVEL('PASSPORT_POLICY', 4000, 'TS', 'TOP_SECRET');
    DBMS_OUTPUT.PUT_LINE('   Created security levels (UC, C, S, TS)');
END;
/
-- Create Compartments
BEGIN
    SA_COMPONENTS.CREATE_COMPARTMENT('PASSPORT_POLICY', 100, 'PI', 'PERSONAL_INFO');
    SA_COMPONENTS.CREATE_COMPARTMENT('PASSPORT_POLICY', 200, 'AD', 'APPROVAL_DATA');
    SA_COMPONENTS.CREATE_COMPARTMENT('PASSPORT_POLICY', 300, 'AU', 'AUDIT_DATA');
    DBMS_OUTPUT.PUT_LINE('   Created compartments (PI, AD, AU)');
END;
/
-- Create Data Labels (4 labels only - matching data classification)
-- Label tag convention:
--   1000 = UC (UNCLASSIFIED) - APPROVED/REJECTED apps
--   2000 = C:PI (CONFIDENTIAL + PERSONAL_INFO) - SUBMITTED apps, ResidentData
--   3000 = S:PI,AD (SECRET + PI + AD) - VERIFIED apps
--   4000 = TS:PI,AD,AU (TOP_SECRET + all) - AuditLog
BEGIN
    SA_LABEL_ADMIN.CREATE_LABEL('PASSPORT_POLICY', 1000, 'UC');
    SA_LABEL_ADMIN.CREATE_LABEL('PASSPORT_POLICY', 2000, 'C:PI');
    SA_LABEL_ADMIN.CREATE_LABEL('PASSPORT_POLICY', 3000, 'S:PI,AD');
    SA_LABEL_ADMIN.CREATE_LABEL('PASSPORT_POLICY', 4000, 'TS:PI,AD,AU');
    DBMS_OUTPUT.PUT_LINE('   Created 4 data labels (UC, C:PI, S:PI,AD, TS:PI,AD,AU)');
END;
/
-- Assign user labels
-- XT_USER: CONFIDENTIAL + PERSONAL_INFO
BEGIN
    SA_USER_ADMIN.SET_USER_LABELS(
        policy_name     => 'PASSPORT_POLICY',
        user_name       => 'XT_USER',
        max_read_label  => 'C:PI',
        max_write_label => 'C:PI',
        min_write_label => 'UC',
        def_label       => 'C:PI',
        row_label       => 'C:PI'
    );
    DBMS_OUTPUT.PUT_LINE('   Assigned XT_USER: CONFIDENTIAL + PERSONAL_INFO (C:PI)');
END;
/
-- XD_USER: SECRET + PERSONAL_INFO + APPROVAL_DATA
-- Can read: VERIFIED apps (S:PI,AD) and lower (SUBMITTED C:PI, UC)
-- XD_USER needs PI to see personal info when approving/rejecting applications
BEGIN
    SA_USER_ADMIN.SET_USER_LABELS(
        policy_name     => 'PASSPORT_POLICY',
        user_name       => 'XD_USER',
        max_read_label  => 'S:PI,AD',
        max_write_label => 'S:PI,AD',
        min_write_label => 'UC',
        def_label       => 'S:PI,AD',
        row_label       => 'S:PI,AD'
    );
    DBMS_OUTPUT.PUT_LINE('   Assigned XD_USER: SECRET + PI,AD (S:PI,AD)');
END;
/
-- Grant XD_USER WRITEDOWN and WRITEUP privileges
BEGIN
    SA_USER_ADMIN.SET_USER_PRIVS(
        policy_name => 'PASSPORT_POLICY',
        user_name   => 'XD_USER',
        privileges  => 'WRITEDOWN,WRITEUP'
    );
    DBMS_OUTPUT.PUT_LINE('   Granted XD_USER: WRITEDOWN,WRITEUP privileges');
END;
/
-- LT_USER: Can read UC (APPROVED/REJECTED) and C:PI (SUBMITTED)
-- LT archives APPROVED apps which have UC label
-- Uses WRITEDOWN privilege to write at UC level
BEGIN
    SA_USER_ADMIN.SET_USER_LABELS(
        policy_name     => 'PASSPORT_POLICY',
        user_name       => 'LT_USER',
        max_read_label  => 'C:PI',
        max_write_label => 'C:PI',
        min_write_label => 'UC',
        def_label       => 'UC',
        row_label       => 'UC'
    );
    DBMS_OUTPUT.PUT_LINE('   Assigned LT_USER: C:PI read/write, UC default (for archiving)');
END;
/
-- Grant LT_USER WRITEDOWN privilege for archiving
BEGIN
    SA_USER_ADMIN.SET_USER_PRIVS(
        policy_name => 'PASSPORT_POLICY',
        user_name   => 'LT_USER',
        privileges  => 'WRITEDOWN'
    );
    DBMS_OUTPUT.PUT_LINE('   Granted LT_USER: WRITEDOWN privilege');
END;
/
-- GS_USER: TOP_SECRET + ALL compartments (full access)
BEGIN
    SA_USER_ADMIN.SET_USER_LABELS(
        policy_name     => 'PASSPORT_POLICY',
        user_name       => 'GS_USER',
        max_read_label  => 'TS:PI,AD,AU',
        max_write_label => 'TS:PI,AD,AU',
        min_write_label => 'UC',
        def_label       => 'TS:PI,AD,AU',
        row_label       => 'TS:PI,AD,AU'
    );
    DBMS_OUTPUT.PUT_LINE('   Assigned GS_USER: TOP_SECRET + ALL (TS:PI,AD,AU)');
END;
/
-- PASSPORT_APP: WRITEUP + WRITEDOWN privileges
-- This allows setting OLS_LABEL explicitly in INSERT/UPDATE
-- while still being able to read/write all labels
BEGIN
    SA_USER_ADMIN.SET_USER_PRIVS(
        policy_name => 'PASSPORT_POLICY',
        user_name   => 'PASSPORT_APP',
        privileges  => 'READ,WRITEUP,WRITEDOWN'
    );
    -- Set max labels to allow access to all data
    SA_USER_ADMIN.SET_USER_LABELS(
        policy_name    => 'PASSPORT_POLICY',
        user_name      => 'PASSPORT_APP',
        max_read_label => 'TS:PI,AD,AU',
        max_write_label => 'TS:PI,AD,AU',
        min_write_label => 'UC',
        def_label => 'C:PI',
        row_label => 'C:PI'
    );
    DBMS_OUTPUT.PUT_LINE('   Assigned PASSPORT_APP: READ+WRITEUP+WRITEDOWN with full label range');
END;
/
-- Apply policy to tables
BEGIN
    SA_POLICY_ADMIN.APPLY_TABLE_POLICY(
        policy_name    => 'PASSPORT_POLICY',
        schema_name    => 'PASSPORT_APP',
        table_name     => 'APPLICATIONS',
        table_options  => 'READ_CONTROL,WRITE_CONTROL',
        label_function => NULL,
        predicate      => NULL
    );
    SA_POLICY_ADMIN.APPLY_TABLE_POLICY(
        policy_name    => 'PASSPORT_POLICY',
        schema_name    => 'PASSPORT_APP',
        table_name     => 'RESIDENTDATA',
        table_options  => 'READ_CONTROL',
        label_function => NULL,
        predicate      => NULL
    );
    SA_POLICY_ADMIN.APPLY_TABLE_POLICY(
        policy_name    => 'PASSPORT_POLICY',
        schema_name    => 'PASSPORT_APP',
        table_name     => 'AUDITLOG',
        table_options  => 'READ_CONTROL,LABEL_DEFAULT',
        label_function => NULL,
        predicate      => NULL
    );
    DBMS_OUTPUT.PUT_LINE('   Applied policy to APPLICATIONS, RESIDENTDATA, AUDITLOG (audit with LABEL_DEFAULT)');
END;
/
-- Enable policy
BEGIN
    SA_SYSDBA.ENABLE_POLICY('PASSPORT_POLICY');
    DBMS_OUTPUT.PUT_LINE('   Enabled PASSPORT_POLICY');
EXCEPTION 
    WHEN OTHERS THEN 
        DBMS_OUTPUT.PUT_LINE(' Policy enable warning: ' || SQLERRM);
END;
/

-- Cleanup any auto-generated labels (label_tag >= 1000000000)
-- Oracle auto-creates labels with high label_tags when SET_USER_LABELS references non-existent labels
DECLARE
    CURSOR c_auto_labels IS
        SELECT label_tag
        FROM dba_sa_labels
        WHERE policy_name = 'PASSPORT_POLICY'
        AND label_tag >= 1000000000;
BEGIN
    FOR r IN c_auto_labels LOOP
        BEGIN
            SA_LABEL_ADMIN.DROP_LABEL('PASSPORT_POLICY', r.label_tag);
            DBMS_OUTPUT.PUT_LINE('   Dropped auto-generated label with tag: ' || r.label_tag);
        EXCEPTION
            WHEN OTHERS THEN
                DBMS_OUTPUT.PUT_LINE('   Warning dropping label ' || r.label_tag || ': ' || SQLERRM);
        END;
    END LOOP;
END;
/

COMMIT;
EXIT;
