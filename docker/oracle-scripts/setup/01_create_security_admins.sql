-- ============================================
-- Step 1: Create Security Admin Users
-- ============================================
-- Run As: SYS as SYSDBA
-- Purpose: Create security admin users following Separation of Duties principle
-- ============================================
SET SERVEROUTPUT ON;
SET ECHO OFF;
SET FEEDBACK OFF;
WHENEVER SQLERROR EXIT SQL.SQLCODE;
-- ============================================
-- 1. PP_OLS_ADMIN - OLS Security Officer
-- ============================================
DECLARE
    v_count NUMBER;
BEGIN
    SELECT COUNT(*) INTO v_count FROM dba_users WHERE username = 'PP_OLS_ADMIN';
    IF v_count > 0 THEN
        EXECUTE IMMEDIATE 'DROP USER PP_OLS_ADMIN CASCADE';
    END IF;
END;
/
CREATE USER PP_OLS_ADMIN IDENTIFIED BY "PP_OLS_ADMIN"
    DEFAULT TABLESPACE USERS
    QUOTA 100M ON USERS;
-- Grant OLS administration privileges
GRANT LBAC_DBA TO PP_OLS_ADMIN;
GRANT CREATE SESSION TO PP_OLS_ADMIN;
GRANT EXECUTE ON SA_SYSDBA TO PP_OLS_ADMIN;
GRANT EXECUTE ON SA_COMPONENTS TO PP_OLS_ADMIN;
GRANT EXECUTE ON SA_LABEL_ADMIN TO PP_OLS_ADMIN;
GRANT EXECUTE ON SA_POLICY_ADMIN TO PP_OLS_ADMIN;
GRANT EXECUTE ON SA_USER_ADMIN TO PP_OLS_ADMIN;
GRANT EXECUTE ON SA_SESSION TO PP_OLS_ADMIN;
-- ============================================
-- 2. PP_VPD_ADMIN - VPD/RLS Manager
-- ============================================
DECLARE
    v_count NUMBER;
BEGIN
    SELECT COUNT(*) INTO v_count FROM dba_users WHERE username = 'PP_VPD_ADMIN';
    IF v_count > 0 THEN
        EXECUTE IMMEDIATE 'DROP USER PP_VPD_ADMIN CASCADE';
    END IF;
END;
/
CREATE USER PP_VPD_ADMIN IDENTIFIED BY "PP_VPD_ADMIN"
    DEFAULT TABLESPACE USERS
    QUOTA 100M ON USERS;
-- Grant VPD administration privileges
GRANT CREATE SESSION TO PP_VPD_ADMIN;
GRANT CREATE PROCEDURE TO PP_VPD_ADMIN;
GRANT CREATE ANY CONTEXT TO PP_VPD_ADMIN;
GRANT EXECUTE ON DBMS_RLS TO PP_VPD_ADMIN;
GRANT EXECUTE ON DBMS_SESSION TO PP_VPD_ADMIN;
-- Allow access to PASSPORT_APP schema for VPD function creation
GRANT ALTER ANY TABLE TO PP_VPD_ADMIN;
GRANT SELECT ANY TABLE TO PP_VPD_ADMIN;
-- ============================================
-- 3. PP_AUDIT_ADMIN - Audit Policy Administrator
-- ============================================
DECLARE
    v_count NUMBER;
BEGIN
    SELECT COUNT(*) INTO v_count FROM dba_users WHERE username = 'PP_AUDIT_ADMIN';
    IF v_count > 0 THEN
        EXECUTE IMMEDIATE 'DROP USER PP_AUDIT_ADMIN CASCADE';
    END IF;
END;
/
CREATE USER PP_AUDIT_ADMIN IDENTIFIED BY "PP_AUDIT_ADMIN"
    DEFAULT TABLESPACE USERS
    QUOTA 100M ON USERS;
-- Grant audit administration privileges
GRANT CREATE SESSION TO PP_AUDIT_ADMIN;
GRANT AUDIT_ADMIN TO PP_AUDIT_ADMIN;
GRANT AUDIT SYSTEM TO PP_AUDIT_ADMIN;
GRANT CREATE VIEW TO PP_AUDIT_ADMIN;
GRANT CREATE ANY SYNONYM TO PP_AUDIT_ADMIN;

-- Critical: Grant access to Audit Trail with Grant Option so admin can create views for others
GRANT AUDIT_VIEWER TO PP_AUDIT_ADMIN WITH ADMIN OPTION;
GRANT SELECT ON AUDSYS.UNIFIED_AUDIT_TRAIL TO PP_AUDIT_ADMIN WITH GRANT OPTION;

COMMIT;
EXIT;
