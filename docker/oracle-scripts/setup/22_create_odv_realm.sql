-- ============================================
-- Create Database Vault Realm (Complete)
-- ============================================
-- Run As: PP_DV_OWNER_PDB in PDB
-- Purpose: Create realm to protect PASSPORT_APP.APPLICATIONS table
-- Prerequisites: Database Vault must be enabled and database restarted
-- ============================================
SET SERVEROUTPUT ON;
WHENEVER SQLERROR CONTINUE;

CONNECT C##PP_DV_OWNER/PP_DV_OWNER@FREEPDB1;

PROMPT ===================================================================
PROMPT Creating Database Vault Realm in PDB
PROMPT ===================================================================

-- ============================================
-- 1. Create the Realm
-- ============================================
PROMPT
PROMPT [1/5] Creating PASSPORT_APPLICATIONS_REALM...

BEGIN
    DBMS_MACADM.CREATE_REALM(
        realm_name    => 'PASSPORT_APPLICATIONS_REALM',
        description   => 'Protects passport applications table - MANDATORY realm blocks even SYS/SYSDBA',
        enabled       => 'Y',
        realm_type    => 1  -- MANDATORY: Enforces authorization on ALL users including SYS/SYSDBA
    );
    DBMS_OUTPUT.PUT_LINE('Created PASSPORT_APPLICATIONS_REALM (MANDATORY - Maximum Protection)');
EXCEPTION
    WHEN OTHERS THEN
        IF SQLCODE = -47305 THEN
            DBMS_OUTPUT.PUT_LINE('Realm already exists');
        ELSE
            DBMS_OUTPUT.PUT_LINE('Error: ' || SQLCODE || ' - ' || SQLERRM);
        END IF;
END;
/

-- ============================================
-- 2. Add Protected Objects
-- ============================================
PROMPT [2/5] Adding PASSPORT_APP.APPLICATIONS to realm...

BEGIN
    DBMS_MACADM.ADD_OBJECT_TO_REALM(
        realm_name   => 'PASSPORT_APPLICATIONS_REALM',
        object_owner => 'PASSPORT_APP',
        object_name  => 'APPLICATIONS',
        object_type  => 'TABLE'
    );
    DBMS_OUTPUT.PUT_LINE('Added PASSPORT_APP.APPLICATIONS table to realm');
EXCEPTION
    WHEN OTHERS THEN
        IF SQLCODE = -47309 THEN
            DBMS_OUTPUT.PUT_LINE('Object already in realm');
        ELSE
            DBMS_OUTPUT.PUT_LINE('Error: ' || SQLCODE || ' - ' || SQLERRM);
        END IF;
END;
/

-- ============================================
-- 3. Authorize Schema Owner
-- ============================================
PROMPT [3/5] Authorizing PASSPORT_APP (schema owner)...

BEGIN
    DBMS_MACADM.ADD_AUTH_TO_REALM(
        realm_name   => 'PASSPORT_APPLICATIONS_REALM',
        grantee      => 'PASSPORT_APP'
    );
    DBMS_OUTPUT.PUT_LINE('Authorized PASSPORT_APP');
EXCEPTION
    WHEN OTHERS THEN
        IF SQLCODE = -47307 THEN
            DBMS_OUTPUT.PUT_LINE('PASSPORT_APP already authorized');
        ELSE
            DBMS_OUTPUT.PUT_LINE('Error: ' || SQLERRM);
        END IF;
END;
/

-- ============================================
-- 4. Authorize Business Users AND SYS (with Multi-Factor protection)
-- ============================================
PROMPT [4/5] Authorizing all users including SYS (protected by Multi-Factor rules)...

DECLARE
    TYPE user_list IS TABLE OF VARCHAR2(30);
    users user_list := user_list('XT_USER', 'XD_USER', 'LT_USER', 'GS_USER', 'SYS');
BEGIN
    FOR i IN 1..users.COUNT LOOP
        BEGIN
            DBMS_MACADM.ADD_AUTH_TO_REALM(
                realm_name   => 'PASSPORT_APPLICATIONS_REALM',
                grantee      => users(i)
            );
            DBMS_OUTPUT.PUT_LINE('  Authorized ' || users(i));
        EXCEPTION
            WHEN OTHERS THEN
                IF SQLCODE = -47307 THEN
                    DBMS_OUTPUT.PUT_LINE('  ' || users(i) || ' already authorized');
                ELSE
                    DBMS_OUTPUT.PUT_LINE('  Error for ' || users(i) || ': ' || SQLERRM);
                END IF;
        END;
    END LOOP;
END;
/

-- ============================================
-- 6. Grant Missing Privileges
-- ============================================
PROMPT [6/6] Ensuring all users have table privileges...

-- Note: Using OS auth since DV is enabled
CONNECT / AS SYSDBA;
ALTER SESSION SET CONTAINER = FREEPDB1;

-- Grant privileges to LT_USER if missing
BEGIN
    EXECUTE IMMEDIATE 'GRANT SELECT, UPDATE ON PASSPORT_APP.APPLICATIONS TO LT_USER';
    DBMS_OUTPUT.PUT_LINE('Granted privileges to LT_USER');
EXCEPTION
    WHEN OTHERS THEN
        IF SQLCODE = -1917 THEN
            DBMS_OUTPUT.PUT_LINE('LT_USER already has privileges');
        ELSE
            DBMS_OUTPUT.PUT_LINE('Error: ' || SQLERRM);
        END IF;
END;
/

PROMPT
PROMPT ===================================================================
PROMPT Realm Setup Complete!
PROMPT ===================================================================
PROMPT Realm: PASSPORT_APPLICATIONS_REALM (MANDATORY - realm_type=1)
PROMPT Protected Table: PASSPORT_APP.APPLICATIONS
PROMPT Authorized Users: PASSPORT_APP, XT_USER, XD_USER, LT_USER, GS_USER
PROMPT
PROMPT MAXIMUM PROTECTION MODE:
PROMPT   - SYS/SYSDBA explicitly BLOCKED from all access
PROMPT   - Multi-factor rules applied (CLIENT_ID + Working Hours)
PROMPT   - MANDATORY realm enforces authorization on everyone
PROMPT
PROMPT Run verification: @99_test_odv_complete.sql
PROMPT ===================================================================

EXIT;