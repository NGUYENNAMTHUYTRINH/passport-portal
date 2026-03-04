-- ============================================
-- Step 21b: Enable Database Vault on FREEPDB1
-- ============================================
-- Flow: CONFIGURE(SYS) -> ENABLE(DV_OWNER) -> CLOSE/OPEN PDB -> Verify
-- Based on Oracle Docs: https://docs.oracle.com/en/database/oracle/oracle-database/23/dvadm/
-- NOTE: After DV enabled on CDB, must use OS auth (/ as sysdba) not password
-- ============================================
SET SERVEROUTPUT ON;
SET ECHO ON;
SET DEFINE ON;
-- Use CONTINUE first for non-critical errors, switch to EXIT for critical sections
WHENEVER SQLERROR CONTINUE;

PROMPT
PROMPT ============================================
PROMPT Step 4a: Connect SYS to CDB using OS auth
PROMPT ============================================

-- After DV is enabled on CDB, use OS authentication
CONNECT / AS SYSDBA;
SHOW CON_NAME;

-- Ensure PDB is open (ignore ORA-65019 if already open)
ALTER PLUGGABLE DATABASE FREEPDB1 OPEN;

PROMPT
PROMPT ============================================
PROMPT Step 4b: Configure DV in FREEPDB1 (as SYS)
PROMPT ============================================

ALTER SESSION SET CONTAINER = FREEPDB1;
SHOW CON_NAME;

-- Now use EXIT for critical DV operations
WHENEVER SQLERROR EXIT SQL.SQLCODE;

BEGIN
    DVSYS.CONFIGURE_DV(
        dvowner_uname   => 'C##PP_DV_OWNER',
        dvacctmgr_uname => 'C##PP_DV_OWNER'
    );
    DBMS_OUTPUT.PUT_LINE('[OK] CONFIGURE_DV on FREEPDB1 completed');
EXCEPTION
    WHEN OTHERS THEN
        DBMS_OUTPUT.PUT_LINE('SQLCODE=' || SQLCODE || ' ERR=' || SQLERRM);
        IF SQLCODE = -47500 THEN
            DBMS_OUTPUT.PUT_LINE('[OK] DV already configured on FREEPDB1');
        ELSE
            RAISE;
        END IF;
END;
/

PROMPT
PROMPT ============================================
PROMPT Step 4c: Enable DV in FREEPDB1 (as DV_OWNER)
PROMPT ============================================

-- CRITICAL: Must connect as DV_OWNER to enable DV in PDB
CONNECT C##PP_DV_OWNER/"PP_DV_OWNER"@localhost:1521/FREEPDB1;
SHOW CON_NAME;

EXEC DBMS_MACADM.ENABLE_DV;

PROMPT [OK] ENABLE_DV executed by DV_OWNER

PROMPT
PROMPT ============================================
PROMPT Step 4d: Close/Open PDB to activate DV
PROMPT ============================================

-- Must close/open PDB after enabling DV (use OS auth)
CONNECT / AS SYSDBA;
SHOW CON_NAME;

ALTER PLUGGABLE DATABASE FREEPDB1 CLOSE IMMEDIATE;
ALTER PLUGGABLE DATABASE FREEPDB1 OPEN;

PROMPT [OK] PDB FREEPDB1 closed and reopened

PROMPT
PROMPT ============================================
PROMPT Step 4e: Verify DV Status in FREEPDB1
PROMPT ============================================

-- Switch to PDB to verify (already connected as SYSDBA)
ALTER SESSION SET CONTAINER = FREEPDB1;
SHOW CON_NAME;

COLUMN NAME FORMAT A25
COLUMN STATUS FORMAT A15
SELECT * FROM DVSYS.DBA_DV_STATUS;

COLUMN PARAMETER FORMAT A30
COLUMN VALUE FORMAT A10
SELECT PARAMETER, VALUE FROM V$OPTION WHERE PARAMETER = 'Oracle Database Vault';

PROMPT
PROMPT ============================================
PROMPT FREEPDB1 Database Vault Setup Complete!
PROMPT ============================================

EXIT;