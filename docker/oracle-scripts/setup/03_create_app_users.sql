-- ============================================
-- Step 3: Create Application Users (XT, XD, LT, GS)
-- ============================================
-- Run As: SYS as SYSDBA
-- Purpose: Create all business users with MAC clearance
-- ============================================
SET SERVEROUTPUT ON;
SET ECHO OFF;
SET FEEDBACK OFF;
WHENEVER SQLERROR EXIT SQL.SQLCODE;
-- ============================================
-- XT_USER (Verification Department)
-- ============================================
DECLARE
    user_count INTEGER;
BEGIN
    SELECT COUNT(*) INTO user_count FROM dba_users WHERE username = 'XT_USER';
    IF user_count > 0 THEN
        EXECUTE IMMEDIATE 'DROP USER XT_USER CASCADE';
    END IF;
END;
/
CREATE USER XT_USER IDENTIFIED BY "XT_USER"
    DEFAULT TABLESPACE USERS
    TEMPORARY TABLESPACE TEMP
    QUOTA 100M ON USERS;
GRANT CREATE SESSION TO XT_USER;
GRANT SELECT ON PASSPORT_APP.RESIDENTDATA TO XT_USER;
GRANT SELECT ON PASSPORT_APP.APPLICATIONS TO XT_USER;
GRANT UPDATE ON PASSPORT_APP.APPLICATIONS TO XT_USER;
GRANT INSERT ON PASSPORT_APP.AUDITLOG TO XT_USER;
GRANT SELECT ON PASSPORT_APP.ROLES TO XT_USER;
GRANT SELECT ON PASSPORT_APP.USERS TO XT_USER;
-- ============================================
-- XD_USER (Approval Department)
-- ============================================
DECLARE
    user_count INTEGER;
BEGIN
    SELECT COUNT(*) INTO user_count FROM dba_users WHERE username = 'XD_USER';
    IF user_count > 0 THEN
        EXECUTE IMMEDIATE 'DROP USER XD_USER CASCADE';
    END IF;
END;
/
CREATE USER XD_USER IDENTIFIED BY "XD_USER"
    DEFAULT TABLESPACE USERS
    TEMPORARY TABLESPACE TEMP
    QUOTA 100M ON USERS;
GRANT CREATE SESSION TO XD_USER;
GRANT SELECT ON PASSPORT_APP.APPLICATIONS TO XD_USER;
GRANT UPDATE ON PASSPORT_APP.APPLICATIONS TO XD_USER;
GRANT INSERT ON PASSPORT_APP.AUDITLOG TO XD_USER;
GRANT SELECT ON PASSPORT_APP.ROLES TO XD_USER;
GRANT SELECT ON PASSPORT_APP.USERS TO XD_USER;
-- XD does NOT have access to RESIDENTDATA (per DeCK.md requirement)
-- ============================================
-- LT_USER (Storage Department)
-- ============================================
DECLARE
    user_count INTEGER;
BEGIN
    SELECT COUNT(*) INTO user_count FROM dba_users WHERE username = 'LT_USER';
    IF user_count > 0 THEN
        EXECUTE IMMEDIATE 'DROP USER LT_USER CASCADE';
    END IF;
END;
/
CREATE USER LT_USER IDENTIFIED BY "LT_USER"
    DEFAULT TABLESPACE USERS
    TEMPORARY TABLESPACE TEMP
    QUOTA 100M ON USERS;
GRANT CREATE SESSION TO LT_USER;
-- LT can SELECT and UPDATE Applications (VPD policies control what they see/modify)
-- LT CANNOT see rejection_reason (excluded from queries for security)
GRANT SELECT ON PASSPORT_APP.APPLICATIONS TO LT_USER;
GRANT UPDATE (archived_at) ON PASSPORT_APP.APPLICATIONS TO LT_USER;
GRANT INSERT ON PASSPORT_APP.AUDITLOG TO LT_USER;
GRANT SELECT ON PASSPORT_APP.ROLES TO LT_USER;
GRANT SELECT ON PASSPORT_APP.USERS TO LT_USER;
-- LT does NOT have:
--   - Access to RESIDENTDATA
--   - UPDATE grant on other columns (only archived_at)
-- ============================================
-- GS_USER (Supervision Department)
-- ============================================
DECLARE
    user_count INTEGER;
BEGIN
    SELECT COUNT(*) INTO user_count FROM dba_users WHERE username = 'GS_USER';
    IF user_count > 0 THEN
        EXECUTE IMMEDIATE 'DROP USER GS_USER CASCADE';
    END IF;
END;
/
CREATE USER GS_USER IDENTIFIED BY "GS_USER"
    DEFAULT TABLESPACE USERS
    TEMPORARY TABLESPACE TEMP
    QUOTA 100M ON USERS;
GRANT CREATE SESSION TO GS_USER;
-- GS has read access to everything for supervision
GRANT SELECT ON PASSPORT_APP.RESIDENTDATA TO GS_USER;
GRANT SELECT ON PASSPORT_APP.APPLICATIONS TO GS_USER;
GRANT SELECT ON PASSPORT_APP.AUDITLOG TO GS_USER;
GRANT INSERT ON PASSPORT_APP.AUDITLOG TO GS_USER;
GRANT SELECT ON PASSPORT_APP.ROLES TO GS_USER;
GRANT SELECT ON PASSPORT_APP.USERS TO GS_USER;
-- GS is READ-ONLY for operational data (no UPDATE/DELETE)
-- ============================================
-- Create Synonyms for All Business Users
-- ============================================
-- Synonyms for XT_USER
BEGIN
    FOR t IN (SELECT table_name FROM dba_tables WHERE owner = 'PASSPORT_APP' AND table_name IN ('APPLICATIONS', 'RESIDENTDATA', 'AUDITLOG', 'ROLES', 'USERS')) LOOP
        EXECUTE IMMEDIATE 'CREATE OR REPLACE SYNONYM XT_USER.' || t.table_name || ' FOR PASSPORT_APP.' || t.table_name;
    END LOOP;
    DBMS_OUTPUT.PUT_LINE(' Created synonyms for XT_USER');
END;
/
-- Synonyms for XD_USER
BEGIN
    FOR t IN (SELECT table_name FROM dba_tables WHERE owner = 'PASSPORT_APP' AND table_name IN ('APPLICATIONS', 'AUDITLOG', 'ROLES', 'USERS')) LOOP
        EXECUTE IMMEDIATE 'CREATE OR REPLACE SYNONYM XD_USER.' || t.table_name || ' FOR PASSPORT_APP.' || t.table_name;
    END LOOP;
    DBMS_OUTPUT.PUT_LINE(' Created synonyms for XD_USER');
END;
/
-- Synonyms for LT_USER (direct table access)
BEGIN
    FOR t IN (SELECT table_name FROM dba_tables WHERE owner = 'PASSPORT_APP' AND table_name IN ('APPLICATIONS', 'AUDITLOG', 'ROLES', 'USERS')) LOOP
        EXECUTE IMMEDIATE 'CREATE OR REPLACE SYNONYM LT_USER.' || t.table_name || ' FOR PASSPORT_APP.' || t.table_name;
    END LOOP;
    DBMS_OUTPUT.PUT_LINE(' Created synonyms for LT_USER');
END;
/
-- Synonyms for GS_USER
BEGIN
    FOR t IN (SELECT table_name FROM dba_tables WHERE owner = 'PASSPORT_APP' AND table_name IN ('APPLICATIONS', 'RESIDENTDATA', 'AUDITLOG', 'ROLES', 'USERS')) LOOP
        EXECUTE IMMEDIATE 'CREATE OR REPLACE SYNONYM GS_USER.' || t.table_name || ' FOR PASSPORT_APP.' || t.table_name;
    END LOOP;
    DBMS_OUTPUT.PUT_LINE(' Created synonyms for GS_USER');
END;
/
COMMIT;
EXIT;
