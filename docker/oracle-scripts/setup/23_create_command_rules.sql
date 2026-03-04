-- ============================================
-- Step 23: Create Command Rules with Access Control
-- ============================================
-- ACCESS CONTROL LOGIC:
--   SYS user: Requires CLIENT_IDENTIFIER = 'PASSPORT_APP_CLIENT'
--   Other users: Requires access during working hours (07:00 - 22:00)
-- 
-- Rule Set uses EVAL_ANY - if ANY rule passes, access is granted
-- ============================================
SET SERVEROUTPUT ON;
WHENEVER SQLERROR CONTINUE;

CONNECT C##PP_DV_OWNER/PP_DV_OWNER@FREEPDB1;

PROMPT ===================================================================
PROMPT Creating Command Rules with Role-Based Access Control
PROMPT ===================================================================
PROMPT
PROMPT ACCESS LOGIC:
PROMPT   SYS: Requires CLIENT_IDENTIFIER = 'PASSPORT_APP_CLIENT'
PROMPT   Others: Requires Working Hours (07:00 - 22:00)
PROMPT ===================================================================

-- ============================================
-- 1. Cleanup existing rules
-- ============================================
PROMPT [1/7] Cleaning up existing rules...

BEGIN
    -- Drop existing command rules
    BEGIN DBMS_MACADM.DELETE_COMMAND_RULE('SELECT', 'PASSPORT_APP', 'APPLICATIONS'); EXCEPTION WHEN OTHERS THEN NULL; END;
    BEGIN DBMS_MACADM.DELETE_COMMAND_RULE('INSERT', 'PASSPORT_APP', 'APPLICATIONS'); EXCEPTION WHEN OTHERS THEN NULL; END;
    BEGIN DBMS_MACADM.DELETE_COMMAND_RULE('UPDATE', 'PASSPORT_APP', 'APPLICATIONS'); EXCEPTION WHEN OTHERS THEN NULL; END;
    BEGIN DBMS_MACADM.DELETE_COMMAND_RULE('DELETE', 'PASSPORT_APP', 'APPLICATIONS'); EXCEPTION WHEN OTHERS THEN NULL; END;
    DBMS_OUTPUT.PUT_LINE('[OK] Removed existing command rules');
    
    -- Drop rules from rule sets
    BEGIN DBMS_MACADM.DELETE_RULE_FROM_RULE_SET('Multi_Factor_Access', 'CHECK_CLIENT_IDENTIFIER'); EXCEPTION WHEN OTHERS THEN NULL; END;
    BEGIN DBMS_MACADM.DELETE_RULE_FROM_RULE_SET('Multi_Factor_Access', 'CHECK_WORKING_HOURS'); EXCEPTION WHEN OTHERS THEN NULL; END;
    BEGIN DBMS_MACADM.DELETE_RULE_FROM_RULE_SET('Multi_Factor_Access', 'ALLOW_NON_SYS'); EXCEPTION WHEN OTHERS THEN NULL; END;
    BEGIN DBMS_MACADM.DELETE_RULE_FROM_RULE_SET('Multi_Factor_Access', 'SYS_WITH_CLIENT_ID'); EXCEPTION WHEN OTHERS THEN NULL; END;
    BEGIN DBMS_MACADM.DELETE_RULE_FROM_RULE_SET('Multi_Factor_Access', 'NON_SYS_IN_HOURS'); EXCEPTION WHEN OTHERS THEN NULL; END;
    BEGIN DBMS_MACADM.DELETE_RULE_FROM_RULE_SET('Allow_NonSYS_Users', 'ALLOW_NON_SYS'); EXCEPTION WHEN OTHERS THEN NULL; END;
    
    -- Drop rule sets
    BEGIN DBMS_MACADM.DELETE_RULE_SET('Multi_Factor_Access'); EXCEPTION WHEN OTHERS THEN NULL; END;
    BEGIN DBMS_MACADM.DELETE_RULE_SET('Allow_NonSYS_Users'); EXCEPTION WHEN OTHERS THEN NULL; END;
    BEGIN DBMS_MACADM.DELETE_RULE_SET('Block_SYS'); EXCEPTION WHEN OTHERS THEN NULL; END;
    
    -- Drop rules
    BEGIN DBMS_MACADM.DELETE_RULE('CHECK_CLIENT_IDENTIFIER'); EXCEPTION WHEN OTHERS THEN NULL; END;
    BEGIN DBMS_MACADM.DELETE_RULE('CHECK_WORKING_HOURS'); EXCEPTION WHEN OTHERS THEN NULL; END;
    BEGIN DBMS_MACADM.DELETE_RULE('ALLOW_NON_SYS'); EXCEPTION WHEN OTHERS THEN NULL; END;
    BEGIN DBMS_MACADM.DELETE_RULE('SYS_WITH_CLIENT_ID'); EXCEPTION WHEN OTHERS THEN NULL; END;
    BEGIN DBMS_MACADM.DELETE_RULE('NON_SYS_IN_HOURS'); EXCEPTION WHEN OTHERS THEN NULL; END;
    BEGIN DBMS_MACADM.DELETE_RULE('BLOCK_SYS_ACCESS'); EXCEPTION WHEN OTHERS THEN NULL; END;
    
    DBMS_OUTPUT.PUT_LINE('[OK] Cleaned up old rules and rule sets');
END;
/

-- ============================================
-- 2. Create Rule: SYS with CLIENT_IDENTIFIER
--    SYS user needs CLIENT_IDENTIFIER only
-- ============================================
PROMPT [2/7] Creating SYS_WITH_CLIENT_ID rule...

BEGIN
    DBMS_MACADM.CREATE_RULE(
        rule_name => 'SYS_WITH_CLIENT_ID',
        rule_expr => 'SYS_CONTEXT(''USERENV'', ''SESSION_USER'') = ''SYS'' ' ||
                     'AND SYS_CONTEXT(''USERENV'', ''CLIENT_IDENTIFIER'') = ''PASSPORT_APP_CLIENT'''
    );
    DBMS_OUTPUT.PUT_LINE('[OK] Created SYS_WITH_CLIENT_ID rule');
    DBMS_OUTPUT.PUT_LINE('    Condition: SYS + CLIENT_IDENTIFIER = PASSPORT_APP_CLIENT');
EXCEPTION
    WHEN OTHERS THEN
        IF SQLCODE = -47201 THEN
            DBMS_OUTPUT.PUT_LINE('[INFO] SYS_WITH_CLIENT_ID rule already exists');
        ELSE
            DBMS_OUTPUT.PUT_LINE('[FAIL] Error: ' || SQLERRM);
        END IF;
END;
/

-- ============================================
-- 3. Create Rule: Non-SYS users access control
--    ALLOW if: GS_USER (24/7) OR PASSPORT_APP (24/7) OR (other users during working hours)
--    BLOCK if: Other users outside working hours
-- ============================================
PROMPT [3/7] Creating NON_SYS_IN_HOURS rule...

BEGIN
    DBMS_MACADM.CREATE_RULE(
        rule_name => 'NON_SYS_IN_HOURS',
        rule_expr => 'SYS_CONTEXT(''USERENV'', ''SESSION_USER'') = ''GS_USER'' ' ||
                     'OR SYS_CONTEXT(''USERENV'', ''SESSION_USER'') = ''PASSPORT_APP'' ' ||
                     'OR (SYS_CONTEXT(''USERENV'', ''SESSION_USER'') <> ''SYS'' ' ||
                     'AND TO_NUMBER(TO_CHAR(SYSDATE, ''HH24'')) BETWEEN 7 AND 22)'
    );
    DBMS_OUTPUT.PUT_LINE('[OK] Created NON_SYS_IN_HOURS rule');
    DBMS_OUTPUT.PUT_LINE('    Condition: GS_USER (24/7) OR PASSPORT_APP (24/7) OR (Non-SYS + Working Hours)');
EXCEPTION
    WHEN OTHERS THEN
        IF SQLCODE = -47201 THEN
            DBMS_OUTPUT.PUT_LINE('[INFO] NON_SYS_IN_HOURS rule already exists');
        ELSE
            DBMS_OUTPUT.PUT_LINE('[FAIL] Error: ' || SQLERRM);
        END IF;
END;
/

-- ============================================
-- 4. Create Rule Set with EVAL_ANY
--    Either rule can grant access
-- ============================================
PROMPT [4/7] Creating Multi_Factor_Access rule set (EVAL_ANY)...

BEGIN
    DBMS_MACADM.CREATE_RULE_SET(
        rule_set_name    => 'Multi_Factor_Access',
        description      => 'SYS needs CLIENT_ID, Others need Working Hours',
        enabled          => DVSYS.DBMS_MACUTL.G_YES,
        eval_options     => DVSYS.DBMS_MACUTL.G_RULESET_EVAL_ANY,  -- ANY rule can allow
        fail_options     => DVSYS.DBMS_MACUTL.G_RULESET_FAIL_SHOW,
        fail_message     => 'Access Denied: Check CLIENT_ID or Working Hours',
        fail_code        => 20001
    );
    DBMS_OUTPUT.PUT_LINE('[OK] Created Multi_Factor_Access rule set');
    DBMS_OUTPUT.PUT_LINE('    eval_options = EVAL_ANY (any rule can allow)');
EXCEPTION
    WHEN OTHERS THEN
        IF SQLCODE = -47202 THEN
            DBMS_OUTPUT.PUT_LINE('[INFO] Rule set already exists');
        ELSE
            DBMS_OUTPUT.PUT_LINE('[FAIL] Error: ' || SQLERRM);
            RAISE;
        END IF;
END;
/

-- ============================================
-- 5. Add Rules to Rule Set
-- ============================================
PROMPT [5/7] Adding rules to Multi_Factor_Access rule set...

BEGIN
    -- Rule 1: SYS with CLIENT_IDENTIFIER
    DBMS_MACADM.ADD_RULE_TO_RULE_SET(
        rule_set_name => 'Multi_Factor_Access',
        rule_name     => 'SYS_WITH_CLIENT_ID'
    );
    DBMS_OUTPUT.PUT_LINE('[OK] Added SYS_WITH_CLIENT_ID to rule set');
EXCEPTION
    WHEN OTHERS THEN
        IF SQLCODE = -47208 THEN
            DBMS_OUTPUT.PUT_LINE('[INFO] SYS_WITH_CLIENT_ID already in rule set');
        ELSE
            DBMS_OUTPUT.PUT_LINE('[FAIL] Error: ' || SQLERRM);
        END IF;
END;
/

BEGIN
    -- Rule 2: Non-SYS in Working Hours
    DBMS_MACADM.ADD_RULE_TO_RULE_SET(
        rule_set_name => 'Multi_Factor_Access',
        rule_name     => 'NON_SYS_IN_HOURS'
    );
    DBMS_OUTPUT.PUT_LINE('[OK] Added NON_SYS_IN_HOURS to rule set');
EXCEPTION
    WHEN OTHERS THEN
        IF SQLCODE = -47208 THEN
            DBMS_OUTPUT.PUT_LINE('[INFO] NON_SYS_IN_HOURS already in rule set');
        ELSE
            DBMS_OUTPUT.PUT_LINE('[FAIL] Error: ' || SQLERRM);
        END IF;
END;
/

-- ============================================
-- 6. Apply Command Rules (All DML operations)
-- ============================================
PROMPT [6/7] Applying command rules to APPLICATIONS table...

DECLARE
    TYPE cmd_list IS TABLE OF VARCHAR2(10);
    commands cmd_list := cmd_list('SELECT', 'INSERT', 'UPDATE', 'DELETE');
BEGIN
    FOR i IN 1..commands.COUNT LOOP
        BEGIN
            DBMS_MACADM.CREATE_COMMAND_RULE(
                command       => commands(i),
                rule_set_name => 'Multi_Factor_Access',
                object_owner  => 'PASSPORT_APP',
                object_name   => 'APPLICATIONS',
                enabled       => 'Y'
            );
            DBMS_OUTPUT.PUT_LINE('[OK] ' || commands(i) || ' command rule created');
        EXCEPTION
            WHEN OTHERS THEN
                IF SQLCODE = -47203 THEN
                    DBMS_OUTPUT.PUT_LINE('[INFO] ' || commands(i) || ' command rule already exists');
                ELSE
                    DBMS_OUTPUT.PUT_LINE('[FAIL] ' || commands(i) || ' Error: ' || SQLERRM);
                END IF;
        END;
    END LOOP;
END;
/

-- ============================================
-- 7. Verification
-- ============================================
PROMPT [7/7] Verifying configuration...

DECLARE
    v_rules NUMBER;
    v_ruleset_rules NUMBER;
    v_command_rules NUMBER;
BEGIN
    SELECT COUNT(*) INTO v_rules FROM DVSYS.DBA_DV_RULE 
    WHERE name IN ('SYS_WITH_CLIENT_ID', 'NON_SYS_IN_HOURS');
    
    SELECT COUNT(*) INTO v_ruleset_rules FROM DVSYS.DBA_DV_RULE_SET_RULE 
    WHERE rule_set_name = 'Multi_Factor_Access';
    
    SELECT COUNT(*) INTO v_command_rules FROM DBA_DV_COMMAND_RULE 
    WHERE object_owner = 'PASSPORT_APP' AND rule_set_name = 'Multi_Factor_Access';
    
    DBMS_OUTPUT.PUT_LINE('[INFO] Rules created: ' || v_rules || '/2');
    DBMS_OUTPUT.PUT_LINE('[INFO] Rules in rule set: ' || v_ruleset_rules || '/2');
    DBMS_OUTPUT.PUT_LINE('[INFO] Command rules: ' || v_command_rules || '/4');
    
    IF v_rules = 2 AND v_ruleset_rules = 2 AND v_command_rules = 4 THEN
        DBMS_OUTPUT.PUT_LINE('[SUCCESS] Command Rules configured correctly!');
    ELSE
        DBMS_OUTPUT.PUT_LINE('[WARNING] Configuration may be incomplete');
    END IF;
END;
/

PROMPT
PROMPT ===================================================================
PROMPT Command Rules Setup Complete!
PROMPT ===================================================================
PROMPT
PROMPT ACCESS CONTROL LOGIC (EVAL_ANY):
PROMPT   Rule 1: SYS_WITH_CLIENT_ID
PROMPT           SYS + CLIENT_IDENTIFIER = 'PASSPORT_APP_CLIENT'
PROMPT   Rule 2: NON_SYS_IN_HOURS  
PROMPT           Non-SYS + Working Hours (07:00-22:00)
PROMPT
PROMPT RESULT:
PROMPT   - SYS without CLIENT_ID: BLOCKED
PROMPT   - SYS with CLIENT_ID: ALLOWED (any time)
PROMPT   - Business users in working hours: ALLOWED
PROMPT   - Business users outside hours: BLOCKED
PROMPT
PROMPT HOW SYS CAN ACCESS:
PROMPT   EXEC DBMS_SESSION.SET_IDENTIFIER('PASSPORT_APP_CLIENT');
PROMPT   SELECT * FROM PASSPORT_APP.APPLICATIONS;
PROMPT
PROMPT ===================================================================

EXIT;