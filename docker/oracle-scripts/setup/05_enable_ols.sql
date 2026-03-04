-- ============================================
-- Step 5: Enable OLS in FREEPDB1
-- ============================================
-- Run As: SYS as SYSDBA
-- Purpose: Enable Oracle Label Security in the PDB and grant packages to PP_OLS_ADMIN
-- ============================================
SET SERVEROUTPUT ON;
SET ECHO OFF;
SET FEEDBACK OFF;
WHENEVER SQLERROR CONTINUE;
-- Unlock LBACSYS and disable dictionary protection (needs CDB$ROOT)
DECLARE
    v_is_cdb   VARCHAR2(3);
    v_con_id   NUMBER;
    v_done     BOOLEAN := FALSE;
BEGIN
    SELECT cdb INTO v_is_cdb FROM v$database;
    SELECT sys_context('USERENV', 'CON_ID') INTO v_con_id FROM dual;
    IF v_is_cdb = 'YES' AND v_con_id = 1 THEN
        BEGIN
            EXECUTE IMMEDIATE 'ALTER USER lbacsys DISABLE DICTIONARY PROTECTION CONTAINER = ALL';
            v_done := TRUE;
            DBMS_OUTPUT.PUT_LINE(' Disabled dictionary protection for LBACSYS (CONTAINER=ALL)');
        EXCEPTION
            WHEN OTHERS THEN
                DBMS_OUTPUT.PUT_LINE(' Could not disable dictionary protection (CONTAINER=ALL): ' || SQLERRM);
        END;
        IF NOT v_done THEN
            BEGIN
                EXECUTE IMMEDIATE 'ALTER USER lbacsys DISABLE DICTIONARY PROTECTION';
                v_done := TRUE;
                DBMS_OUTPUT.PUT_LINE(' Disabled dictionary protection for LBACSYS in current container');
            EXCEPTION
                WHEN OTHERS THEN
                    DBMS_OUTPUT.PUT_LINE(' Could not disable dictionary protection in this container: ' || SQLERRM);
            END;
        END IF;
    ELSE
        DBMS_OUTPUT.PUT_LINE(' Skipping dictionary protection change (not in CDB$ROOT)');
    END IF;
END;
/
DECLARE
    v_is_cdb   VARCHAR2(3);
    v_con_id   NUMBER;
BEGIN
    SELECT cdb INTO v_is_cdb FROM v$database;
    SELECT sys_context('USERENV', 'CON_ID') INTO v_con_id FROM dual;
    IF v_is_cdb = 'YES' AND v_con_id = 1 THEN
        BEGIN
            EXECUTE IMMEDIATE 'ALTER USER lbacsys ACCOUNT UNLOCK CONTAINER = ALL';
            EXECUTE IMMEDIATE 'ALTER USER lbacsys IDENTIFIED BY Lbacsys123 CONTAINER = ALL';
            DBMS_OUTPUT.PUT_LINE(' Unlocked LBACSYS account (CONTAINER=ALL)');
        EXCEPTION
            WHEN OTHERS THEN
                DBMS_OUTPUT.PUT_LINE(' Could not unlock LBACSYS (CONTAINER=ALL): ' || SQLERRM);
        END;
    ELSE
        BEGIN
            EXECUTE IMMEDIATE 'ALTER USER lbacsys ACCOUNT UNLOCK';
            EXECUTE IMMEDIATE 'ALTER USER lbacsys IDENTIFIED BY Lbacsys123';
            DBMS_OUTPUT.PUT_LINE(' Unlocked LBACSYS account');
    EXCEPTION
        WHEN OTHERS THEN
            DBMS_OUTPUT.PUT_LINE(' Unable to unlock LBACSYS account: ' || SQLERRM);
        END;
    END IF;
END;
/
-- Grant INHERIT PRIVILEGES for LBACSYS definer-rights packages
BEGIN
    EXECUTE IMMEDIATE 'GRANT INHERIT PRIVILEGES ON USER LBACSYS TO SYS CONTAINER = ALL';
    EXECUTE IMMEDIATE 'GRANT INHERIT PRIVILEGES ON USER LBACSYS TO PP_OLS_ADMIN CONTAINER = ALL';
EXCEPTION
    WHEN OTHERS THEN
        DBMS_OUTPUT.PUT_LINE(' INHERIT PRIVILEGES grant warning: ' || SQLERRM);
END;
/
-- Check if OLS components are installed
DECLARE
    v_ols_installed NUMBER := 0;
BEGIN
    SELECT COUNT(*) INTO v_ols_installed
    FROM dba_users
    WHERE username = 'LBACSYS' AND account_status IN ('OPEN', 'LOCKED');
    IF v_ols_installed = 0 THEN
        DBMS_OUTPUT.PUT_LINE(' LBACSYS user not found, installing OLS components...');
        EXECUTE IMMEDIATE '@@?/rdbms/admin/catols.sql';
        DBMS_OUTPUT.PUT_LINE(' OLS components installed');
    ELSE
        DBMS_OUTPUT.PUT_LINE(' OLS components already present');
    END IF;
EXCEPTION
    WHEN OTHERS THEN
        DBMS_OUTPUT.PUT_LINE(' OLS installation check error: ' || SQLERRM);
        DBMS_OUTPUT.PUT_LINE(' Attempting to proceed with existing installation');
END;
/
-- Switch to PDB FREEPDB1 for OLS configuration if running in CDB$ROOT
DECLARE
    v_is_cdb   VARCHAR2(3);
    v_con_id   NUMBER;
BEGIN
    SELECT cdb INTO v_is_cdb FROM v$database;
    SELECT sys_context('USERENV', 'CON_ID') INTO v_con_id FROM dual;
    IF v_is_cdb = 'YES' AND v_con_id = 1 THEN
        EXECUTE IMMEDIATE 'ALTER SESSION SET CONTAINER = FREEPDB1';
        DBMS_OUTPUT.PUT_LINE(' Switched to PDB FREEPDB1 for OLS configuration');
    END IF;
END;
/
-- NOTE: OLS_LABEL columns will be created automatically by SA_POLICY_ADMIN.APPLY_TABLE_POLICY
-- in 06_ols_policy_setup.sql with correct HIDDEN property. Do NOT add them manually here.

-- ============================================
-- STEP 1: Configure OLS (must be done first)
-- ============================================
DECLARE
    v_configure_status VARCHAR2(5) := 'FALSE';
BEGIN
    -- Check if OLS is already configured
    BEGIN
        SELECT status INTO v_configure_status
        FROM dba_ols_status
        WHERE name = 'OLS_CONFIGURE_STATUS';
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            v_configure_status := 'FALSE';
    END;
    
    IF v_configure_status = 'TRUE' THEN
        DBMS_OUTPUT.PUT_LINE(' OLS already configured (OLS_CONFIGURE_STATUS=TRUE)');
    ELSE
        DBMS_OUTPUT.PUT_LINE(' Configuring OLS...');
        LBACSYS.CONFIGURE_OLS;
        DBMS_OUTPUT.PUT_LINE(' OLS configured successfully');
    END IF;
EXCEPTION
    WHEN OTHERS THEN
        DBMS_OUTPUT.PUT_LINE(' CONFIGURE_OLS error: ' || SQLERRM);
END;
/

-- ============================================
-- STEP 2: Enable OLS (after configure)
-- ============================================
DECLARE
    v_enable_status VARCHAR2(5) := 'FALSE';
BEGIN
    -- Check if OLS is already enabled
    BEGIN
        SELECT status INTO v_enable_status
        FROM dba_ols_status
        WHERE name = 'OLS_ENABLE_STATUS';
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            v_enable_status := 'FALSE';
    END;
    
    IF v_enable_status = 'TRUE' THEN
        DBMS_OUTPUT.PUT_LINE(' OLS already enabled (OLS_ENABLE_STATUS=TRUE)');
    ELSE
        DBMS_OUTPUT.PUT_LINE(' Enabling OLS enforcement...');
        LBACSYS.OLS_ENFORCEMENT.ENABLE_OLS;
        DBMS_OUTPUT.PUT_LINE(' OLS enabled successfully');
    END IF;
EXCEPTION
    WHEN OTHERS THEN
        DBMS_OUTPUT.PUT_LINE(' OLS_ENFORCEMENT.ENABLE_OLS error: ' || SQLERRM);
        DBMS_OUTPUT.PUT_LINE(' Note: If Oracle Free edition, OLS may not be fully supported');
END;
/

-- ============================================
-- STEP 3: Verify OLS is enabled
-- ============================================
DECLARE
    v_ols_value VARCHAR2(10);
    v_config_status VARCHAR2(5);
    v_enable_status VARCHAR2(5);
BEGIN
    -- Check v$option
    SELECT value INTO v_ols_value
    FROM v$option
    WHERE parameter = 'Oracle Label Security';
    
    -- Check dba_ols_status
    SELECT status INTO v_config_status FROM dba_ols_status WHERE name = 'OLS_CONFIGURE_STATUS';
    SELECT status INTO v_enable_status FROM dba_ols_status WHERE name = 'OLS_ENABLE_STATUS';
    
    DBMS_OUTPUT.PUT_LINE('=== OLS Status ===');
    DBMS_OUTPUT.PUT_LINE(' v$option (Oracle Label Security): ' || v_ols_value);
    DBMS_OUTPUT.PUT_LINE(' OLS_CONFIGURE_STATUS: ' || v_config_status);
    DBMS_OUTPUT.PUT_LINE(' OLS_ENABLE_STATUS: ' || v_enable_status);
    
    IF v_ols_value = 'TRUE' AND v_enable_status = 'TRUE' THEN
        DBMS_OUTPUT.PUT_LINE(' OLS is fully enabled and ready!');
    ELSE
        DBMS_OUTPUT.PUT_LINE(' WARNING: OLS may not be fully enabled');
    END IF;
EXCEPTION
    WHEN OTHERS THEN
        DBMS_OUTPUT.PUT_LINE(' Error verifying OLS: ' || SQLERRM);
END;
/
-- Grant SA packages and roles to PP_OLS_ADMIN
BEGIN
    EXECUTE IMMEDIATE 'GRANT EXECUTE ON LBACSYS.SA_SYSDBA TO PP_OLS_ADMIN';
    EXECUTE IMMEDIATE 'GRANT EXECUTE ON LBACSYS.SA_COMPONENTS TO PP_OLS_ADMIN';
    EXECUTE IMMEDIATE 'GRANT EXECUTE ON LBACSYS.SA_LABEL_ADMIN TO PP_OLS_ADMIN';
    EXECUTE IMMEDIATE 'GRANT EXECUTE ON LBACSYS.SA_POLICY_ADMIN TO PP_OLS_ADMIN';
    EXECUTE IMMEDIATE 'GRANT EXECUTE ON LBACSYS.SA_USER_ADMIN TO PP_OLS_ADMIN';
    EXECUTE IMMEDIATE 'GRANT EXECUTE ON LBACSYS.SA_SESSION TO PP_OLS_ADMIN';
    EXECUTE IMMEDIATE 'GRANT LBAC_DBA TO PP_OLS_ADMIN';
    DBMS_OUTPUT.PUT_LINE(' Granted OLS packages and LBAC_DBA to PP_OLS_ADMIN');
EXCEPTION
    WHEN OTHERS THEN
        DBMS_OUTPUT.PUT_LINE(' Grant error: ' || SQLERRM);
        DBMS_OUTPUT.PUT_LINE(' Some OLS packages may not be available');
END;
/
COMMIT;
EXIT;
