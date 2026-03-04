-- ============================================
-- Step 21: Enable Oracle Database Vault (Part 1)
-- ============================================
-- This script handles the CDB ROOT configuration
-- Full setup is orchestrated by 00_run_setup.sh
-- ============================================
SET SERVEROUTPUT ON;
SET ECHO ON;
WHENEVER SQLERROR CONTINUE;

-- Script runs as SYS connected to FREEPDB1
-- First switch to CDB ROOT for DV setup
ALTER SESSION SET CONTAINER = CDB$ROOT;

PROMPT
PROMPT ============================================
PROMPT Step 1: Creating C##PP_DV_OWNER in CDB ROOT
PROMPT ============================================
SHOW CON_NAME;

-- Drop existing user if exists
DECLARE
    v_count NUMBER;
BEGIN
    SELECT COUNT(*) INTO v_count FROM dba_users WHERE username = 'C##PP_DV_OWNER';
    IF v_count > 0 THEN
        EXECUTE IMMEDIATE 'DROP USER C##PP_DV_OWNER CASCADE';
        DBMS_OUTPUT.PUT_LINE('Dropped existing C##PP_DV_OWNER');
    END IF;
END;
/

-- Create common user
CREATE USER C##PP_DV_OWNER IDENTIFIED BY "PP_DV_OWNER"
    DEFAULT TABLESPACE USERS
    TEMPORARY TABLESPACE TEMP
    QUOTA 100M ON USERS
    CONTAINER=ALL;

GRANT CREATE SESSION TO C##PP_DV_OWNER CONTAINER=ALL;
GRANT SELECT ANY DICTIONARY TO C##PP_DV_OWNER CONTAINER=ALL;
GRANT SYSDBA TO C##PP_DV_OWNER CONTAINER=ALL;

PROMPT [DONE] Created C##PP_DV_OWNER

PROMPT
PROMPT ============================================
PROMPT Step 2: Configure Database Vault on CDB ROOT
PROMPT ============================================

BEGIN
    DVSYS.CONFIGURE_DV(
        dvowner_uname   => 'C##PP_DV_OWNER',
        dvacctmgr_uname => 'C##PP_DV_OWNER'
    );
    DBMS_OUTPUT.PUT_LINE('[OK] Database Vault CONFIGURED on CDB ROOT');
EXCEPTION
    WHEN OTHERS THEN
        IF SQLCODE = -47500 THEN
            DBMS_OUTPUT.PUT_LINE('[OK] DV already configured on CDB ROOT');
        ELSE
            DBMS_OUTPUT.PUT_LINE('[ERROR] Configure CDB: ' || SQLERRM);
            RAISE;
        END IF;
END;
/

PROMPT
PROMPT ============================================
PROMPT Step 3: Enable Database Vault on CDB ROOT
PROMPT ============================================

-- CRITICAL: Must connect as DV_OWNER (granted by CONFIGURE_DV) to enable DV
-- SYS cannot enable DV - needs DV_OWNER role
CONNECT C##PP_DV_OWNER/"PP_DV_OWNER"@localhost:1521/FREE;
SHOW CON_NAME;

BEGIN
    DVSYS.DBMS_MACADM.ENABLE_DV;
    DBMS_OUTPUT.PUT_LINE('[OK] Database Vault ENABLED on CDB ROOT');
EXCEPTION
    WHEN OTHERS THEN
        IF SQLCODE = -47302 THEN
            DBMS_OUTPUT.PUT_LINE('[OK] DV already enabled on CDB ROOT');
        ELSE
            DBMS_OUTPUT.PUT_LINE('[ERROR] Enable CDB: SQLCODE=' || SQLCODE || ' ' || SQLERRM);
            RAISE;
        END IF;
END;
/

PROMPT
PROMPT ============================================
PROMPT CDB ROOT Setup Complete - Restart Required
PROMPT ============================================

EXIT;