-- ============================================
-- Step 8: Create and Apply VPD Policies
-- ============================================
-- Run As: PP_VPD_ADMIN
-- Purpose: Create VPD policy functions in PASSPORT_APP schema and apply policies
-- Note: PP_VPD_ADMIN has CREATE ANY PROCEDURE and ADMINISTER RLS POLICY privileges
--       This implements Separation of Duties - VPD Admin manages VPD independently
-- ============================================
SET SERVEROUTPUT ON;
SET ECHO OFF;
SET FEEDBACK OFF;
WHENEVER SQLERROR CONTINUE;
-- XT SELECT Policy Function (can only see SUBMITTED and VERIFIED applications)
CREATE OR REPLACE FUNCTION PASSPORT_APP.xt_select_policy_func(
    schema_var IN VARCHAR2,
    table_var  IN VARCHAR2
) RETURN VARCHAR2
AS
    current_user_name VARCHAR2(128);
BEGIN
    current_user_name := SYS_CONTEXT('USERENV', 'SESSION_USER');
    IF current_user_name = 'XT_USER' THEN
        RETURN q'[status IN ('SUBMITTED')]';
    END IF;
    RETURN '1=1';
END;
/
-- XT Application Update Policy (created in PASSPORT_APP schema)
CREATE OR REPLACE FUNCTION PASSPORT_APP.xt_application_update_policy(
    schema_name IN VARCHAR2,
    table_name  IN VARCHAR2
) RETURN VARCHAR2
AS
    v_user VARCHAR2(100);
BEGIN
    v_user := SYS_CONTEXT('USERENV', 'SESSION_USER');
    IF v_user = 'XT_USER' THEN
        RETURN q'[status = 'SUBMITTED']';
    END IF;
    RETURN '1=1';
END;
/
-- XD SELECT Policy Function (XD can ONLY see VERIFIED - not APPROVED/REJECTED)
CREATE OR REPLACE FUNCTION PASSPORT_APP.xd_select_policy_func(
    schema_var IN VARCHAR2,
    table_var  IN VARCHAR2
) RETURN VARCHAR2
AS
    current_user_name VARCHAR2(128);
BEGIN
    current_user_name := SYS_CONTEXT('USERENV', 'SESSION_USER');
    IF current_user_name = 'XD_USER' THEN
        RETURN q'[status = 'VERIFIED']';
    END IF;
    RETURN '1=1';
END;
/
-- XD UPDATE Policy Function
CREATE OR REPLACE FUNCTION PASSPORT_APP.xd_update_policy_func(
    schema_var IN VARCHAR2,
    table_var  IN VARCHAR2
) RETURN VARCHAR2
AS
    current_user_name VARCHAR2(128);
BEGIN
    current_user_name := SYS_CONTEXT('USERENV', 'SESSION_USER');
    IF current_user_name = 'XD_USER' THEN
        RETURN q'[status = 'VERIFIED']';
    END IF;
    RETURN '1=1';
END;
/
-- LT SELECT Policy Function (only see APPROVED/REJECTED - NOT ARCHIVED for security)
CREATE OR REPLACE FUNCTION PASSPORT_APP.lt_select_policy_func(
    schema_var IN VARCHAR2,
    table_var  IN VARCHAR2
) RETURN VARCHAR2
AS
    current_user_name VARCHAR2(128);
BEGIN
    current_user_name := SYS_CONTEXT('USERENV', 'SESSION_USER');
    IF current_user_name = 'LT_USER' THEN
        RETURN q'[status IN ('APPROVED', 'REJECTED')]';
    END IF;
    RETURN '1=1';
END;
/
-- LT UPDATE Policy Function (can update APPROVED or REJECTED to ARCHIVED)
CREATE OR REPLACE FUNCTION PASSPORT_APP.lt_update_policy_func(
    schema_var IN VARCHAR2,
    table_var  IN VARCHAR2
) RETURN VARCHAR2
AS
    current_user_name VARCHAR2(128);
BEGIN
    current_user_name := SYS_CONTEXT('USERENV', 'SESSION_USER');
    IF current_user_name = 'LT_USER' THEN
        RETURN q'[status IN ('APPROVED', 'REJECTED')]';
    END IF;
    RETURN '1=1';
END;
/
-- Apply policies
DECLARE
    v_result VARCHAR2(100);
BEGIN
-- Drop existing policies first
    BEGIN
        DBMS_RLS.DROP_POLICY('PASSPORT_APP', 'APPLICATIONS', 'XT_SELECT_POLICY');
        DBMS_OUTPUT.PUT_LINE(' Dropped existing XT_SELECT_POLICY');
    EXCEPTION
        WHEN OTHERS THEN NULL;
    END;
    BEGIN
        DBMS_RLS.DROP_POLICY('PASSPORT_APP', 'APPLICATIONS', 'XT_UPDATE_POLICY');
        DBMS_OUTPUT.PUT_LINE(' Dropped existing XT_UPDATE_POLICY');
    EXCEPTION
        WHEN OTHERS THEN NULL;
    END;
-- Add XT SELECT policy
    DBMS_RLS.ADD_POLICY(
        object_schema   => 'PASSPORT_APP',
        object_name     => 'APPLICATIONS',
        policy_name     => 'XT_SELECT_POLICY',
        function_schema => 'PASSPORT_APP',
        policy_function => 'xt_select_policy_func',
        statement_types => 'SELECT',
        update_check    => FALSE,
        enable          => TRUE
    );
    DBMS_OUTPUT.PUT_LINE(' Applied XT_SELECT_POLICY (XT can only see SUBMITTED/VERIFIED)');
-- Add XT UPDATE policy
    DBMS_RLS.ADD_POLICY(
        object_schema   => 'PASSPORT_APP',
        object_name     => 'APPLICATIONS',
        policy_name     => 'XT_UPDATE_POLICY',
        function_schema => 'PASSPORT_APP',
        policy_function => 'xt_application_update_policy',
        statement_types => 'UPDATE',
        update_check    => FALSE,
        enable          => TRUE
    );
    DBMS_OUTPUT.PUT_LINE(' Applied XT_UPDATE_POLICY (XT can only update SUBMITTED)');
EXCEPTION
    WHEN OTHERS THEN
        DBMS_OUTPUT.PUT_LINE(' XT_UPDATE_POLICY error: ' || SQLERRM);
        RAISE;
END;
/
BEGIN
    BEGIN
        DBMS_RLS.DROP_POLICY('PASSPORT_APP', 'APPLICATIONS', 'XD_SELECT_POLICY');
    EXCEPTION
        WHEN OTHERS THEN NULL;
    END;
    DBMS_RLS.ADD_POLICY(
        object_schema   => 'PASSPORT_APP',
        object_name     => 'APPLICATIONS',
        policy_name     => 'XD_SELECT_POLICY',
        function_schema => 'PASSPORT_APP',
        policy_function => 'xd_select_policy_func',
        statement_types => 'SELECT',
        update_check    => FALSE,
        enable          => TRUE,
        static_policy   => FALSE
    );
    DBMS_OUTPUT.PUT_LINE(' Applied XD_SELECT_POLICY (XD sees VERIFIED only)');
EXCEPTION
    WHEN OTHERS THEN
        DBMS_OUTPUT.PUT_LINE(' XD_SELECT_POLICY error: ' || SQLERRM);
        RAISE;
END;
/
BEGIN
    BEGIN
        DBMS_RLS.DROP_POLICY('PASSPORT_APP', 'APPLICATIONS', 'XD_UPDATE_POLICY');
    EXCEPTION
        WHEN OTHERS THEN NULL;
    END;
    DBMS_RLS.ADD_POLICY(
        object_schema   => 'PASSPORT_APP',
        object_name     => 'APPLICATIONS',
        policy_name     => 'XD_UPDATE_POLICY',
        function_schema => 'PASSPORT_APP',
        policy_function => 'xd_update_policy_func',
        statement_types => 'UPDATE',
        update_check    => FALSE,
        enable          => TRUE,
        static_policy   => FALSE
    );
    DBMS_OUTPUT.PUT_LINE('password123 Applied XD_UPDATE_POLICY (XD can only update VERIFIED)');
EXCEPTION
    WHEN OTHERS THEN
        DBMS_OUTPUT.PUT_LINE(' XD_UPDATE_POLICY error: ' || SQLERRM);
        RAISE;
END;
/
BEGIN
    BEGIN
        DBMS_RLS.DROP_POLICY('PASSPORT_APP', 'APPLICATIONS', 'LT_SELECT_POLICY');
    EXCEPTION
        WHEN OTHERS THEN NULL;
    END;
    DBMS_RLS.ADD_POLICY(
        object_schema   => 'PASSPORT_APP',
        object_name     => 'APPLICATIONS',
        policy_name     => 'LT_SELECT_POLICY',
        function_schema => 'PASSPORT_APP',
        policy_function => 'lt_select_policy_func',
        statement_types => 'SELECT',
        update_check    => FALSE,
        enable          => TRUE,
        static_policy   => FALSE
    );
    DBMS_OUTPUT.PUT_LINE(' Applied LT_SELECT_POLICY (LT sees APPROVED, REJECTED only)');
EXCEPTION
    WHEN OTHERS THEN
        DBMS_OUTPUT.PUT_LINE(' LT_SELECT_POLICY error: ' || SQLERRM);
        RAISE;
END;
/
BEGIN
    BEGIN
        DBMS_RLS.DROP_POLICY('PASSPORT_APP', 'APPLICATIONS', 'LT_UPDATE_POLICY');
    EXCEPTION
        WHEN OTHERS THEN NULL;
    END;
    DBMS_RLS.ADD_POLICY(
        object_schema   => 'PASSPORT_APP',
        object_name     => 'APPLICATIONS',
        policy_name     => 'LT_UPDATE_POLICY',
        function_schema => 'PASSPORT_APP',
        policy_function => 'lt_update_policy_func',
        statement_types => 'UPDATE',
        update_check    => FALSE,
        enable          => TRUE,
        static_policy   => FALSE
    );
    DBMS_OUTPUT.PUT_LINE(' Applied LT_UPDATE_POLICY (LT can update APPROVED or REJECTED to ARCHIVED)');
EXCEPTION
    WHEN OTHERS THEN
        DBMS_OUTPUT.PUT_LINE(' LT_UPDATE_POLICY error: ' || SQLERRM);
        RAISE;
END;
/

-- ============================================
-- DELETE Policy Function - BLOCK ALL DELETES
-- Only PASSPORT_APP service account can delete (for maintenance)
-- ============================================
CREATE OR REPLACE FUNCTION PASSPORT_APP.applications_delete_policy_func(
    schema_var IN VARCHAR2,
    table_var  IN VARCHAR2
) RETURN VARCHAR2
AS
    current_user_name VARCHAR2(128);
BEGIN
    current_user_name := SYS_CONTEXT('USERENV', 'SESSION_USER');
    -- Only allow PASSPORT_APP service account to delete
    IF current_user_name = 'PASSPORT_APP' THEN
        RETURN '1=1';
    END IF;
    -- Block all other users from deleting
    RETURN '1=0';
END;
/

-- Apply DELETE policy
BEGIN
    BEGIN
        DBMS_RLS.DROP_POLICY('PASSPORT_APP', 'APPLICATIONS', 'APPLICATIONS_DELETE_POLICY');
    EXCEPTION
        WHEN OTHERS THEN NULL;
    END;
    DBMS_RLS.ADD_POLICY(
        object_schema   => 'PASSPORT_APP',
        object_name     => 'APPLICATIONS',
        policy_name     => 'APPLICATIONS_DELETE_POLICY',
        function_schema => 'PASSPORT_APP',
        policy_function => 'applications_delete_policy_func',
        statement_types => 'DELETE',
        update_check    => FALSE,
        enable          => TRUE,
        static_policy   => FALSE
    );
    DBMS_OUTPUT.PUT_LINE(' Applied APPLICATIONS_DELETE_POLICY (Only service account can delete)');
EXCEPTION
    WHEN OTHERS THEN
        DBMS_OUTPUT.PUT_LINE(' APPLICATIONS_DELETE_POLICY error: ' || SQLERRM);
        RAISE;
END;
/

-- ============================================
-- Trigger to BLOCK UPDATE on non-status fields
-- Users can ONLY update status-related fields
-- ============================================
CREATE OR REPLACE TRIGGER PASSPORT_APP.trg_applications_update_control
BEFORE UPDATE ON PASSPORT_APP.APPLICATIONS
FOR EACH ROW
DECLARE
    v_user VARCHAR2(100) := SYS_CONTEXT('USERENV', 'SESSION_USER');
BEGIN
    -- Allow PASSPORT_APP service account to update anything
    IF v_user = 'PASSPORT_APP' THEN
        RETURN;
    END IF;
    
    -- XT_USER: Only allow status change (SUBMITTED->VERIFIED) and verified_at, verified_by
    IF v_user = 'XT_USER' THEN
        IF NVL(:OLD.full_name, 'NULL') != NVL(:NEW.full_name, 'NULL') OR 
           NVL(:OLD.address, 'NULL') != NVL(:NEW.address, 'NULL') OR 
           NVL(:OLD.phone, 'NULL') != NVL(:NEW.phone, 'NULL') OR 
           NVL(:OLD.email, 'NULL') != NVL(:NEW.email, 'NULL') OR
           NVL(:OLD.gender, 'NULL') != NVL(:NEW.gender, 'NULL') OR
           NVL(:OLD.id_number, 'NULL') != NVL(:NEW.id_number, 'NULL') THEN
            RAISE_APPLICATION_ERROR(-20001, 'XT_USER cannot modify application data fields. Only status updates allowed.');
        END IF;
    END IF;
    
    -- XD_USER: Only allow status change (VERIFIED->APPROVED/REJECTED), rejection_reason, approved_by, approved_at
    IF v_user = 'XD_USER' THEN
        IF NVL(:OLD.full_name, 'NULL') != NVL(:NEW.full_name, 'NULL') OR 
           NVL(:OLD.address, 'NULL') != NVL(:NEW.address, 'NULL') OR 
           NVL(:OLD.phone, 'NULL') != NVL(:NEW.phone, 'NULL') OR 
           NVL(:OLD.email, 'NULL') != NVL(:NEW.email, 'NULL') OR
           NVL(:OLD.gender, 'NULL') != NVL(:NEW.gender, 'NULL') OR
           NVL(:OLD.id_number, 'NULL') != NVL(:NEW.id_number, 'NULL') THEN
            RAISE_APPLICATION_ERROR(-20002, 'XD_USER cannot modify application data fields. Only status updates allowed.');
        END IF;
    END IF;
    
    -- LT_USER: Only allow status change (APPROVED/REJECTED->ARCHIVED), archived_at
    IF v_user = 'LT_USER' THEN
        IF NVL(:OLD.full_name, 'NULL') != NVL(:NEW.full_name, 'NULL') OR 
           NVL(:OLD.address, 'NULL') != NVL(:NEW.address, 'NULL') OR 
           NVL(:OLD.phone, 'NULL') != NVL(:NEW.phone, 'NULL') OR 
           NVL(:OLD.email, 'NULL') != NVL(:NEW.email, 'NULL') OR
           NVL(:OLD.gender, 'NULL') != NVL(:NEW.gender, 'NULL') OR
           NVL(:OLD.id_number, 'NULL') != NVL(:NEW.id_number, 'NULL') THEN
            RAISE_APPLICATION_ERROR(-20003, 'LT_USER cannot modify application data fields. Only status updates allowed.');
        END IF;
    END IF;
    
    -- GS_USER: READ-ONLY - cannot update anything
    IF v_user = 'GS_USER' THEN
        RAISE_APPLICATION_ERROR(-20004, 'GS_USER is read-only and cannot modify any data.');
    END IF;
END;
/

BEGIN
    DBMS_OUTPUT.PUT_LINE('VPD Policies Applied:');
    FOR rec IN (
        SELECT object_name, policy_name, function, sel, upd, del, enable
        FROM ALL_POLICIES 
        WHERE object_owner = 'PASSPORT_APP'
        ORDER BY policy_name
    ) LOOP
        DBMS_OUTPUT.PUT_LINE('   ' || rec.policy_name || ' on ' || rec.object_name || ' -> ' || rec.function);
    END LOOP;
EXCEPTION
    WHEN OTHERS THEN
        DBMS_OUTPUT.PUT_LINE(' Unable to query policy metadata: ' || SQLERRM);
END;
/
COMMIT;
EXIT;
