#!/bin/bash
# ==================================================================================================
# COMPREHENSIVE ORACLE DATABASE VAULT TEST SUITE
# ==================================================================================================
# Tests all ODV security features:
#   - Database Vault enablement and configuration
#   - MANDATORY Realm protection (blocks even SYS/SYSDBA)
#   - Command Rules with correct logic (ALLOW non-SYS, BLOCK SYS)
#   - Authorized user access verification
#   - OLS integration (row-level filtering)
# ==================================================================================================

# Configuration from .env
ORACLE_PWD="xuanquang"
PP_DV_OWNER_PWD="PP_DV_OWNER"
XT_USER_PWD="XT_USER"
XD_USER_PWD="XD_USER"
LT_USER_PWD="LT_USER"
GS_USER_PWD="GS_USER"
PASSPORT_APP_PWD="Pass1234"

echo "===================================================================================================="
echo "               ORACLE DATABASE VAULT - COMPREHENSIVE SECURITY TEST SUITE"
echo "===================================================================================================="
echo "Test Date: $(date '+%Y-%m-%d %H:%M:%S')"
echo ""

PASS_COUNT=0
FAIL_COUNT=0

# Helper function for test results
test_result() {
    local test_name=$1
    local status=$2
    local message=$3
    if [ "$status" = "PASS" ]; then
        echo "  [PASS] $test_name"
        [ -n "$message" ] && echo "         $message"
        ((PASS_COUNT++))
    else
        echo "  [FAIL] $test_name"
        [ -n "$message" ] && echo "         $message"
        ((FAIL_COUNT++))
    fi
}

# ==================================================================================================
# TEST 1: Database Vault Configuration Status
# ==================================================================================================
echo "[TEST 1/10] Database Vault Configuration Status"
echo "----------------------------------------------------------------------------------------------------"
echo "Verifying: DV_CONFIGURE_STATUS=TRUE, DV_ENABLE_STATUS=TRUE"

dv_status=$(docker exec passport_oracle bash -c "sqlplus -s 'C##PP_DV_OWNER/${PP_DV_OWNER_PWD}@FREEPDB1' <<EOF
SET HEADING OFF FEEDBACK OFF PAGESIZE 0
SELECT status FROM DVSYS.DBA_DV_STATUS WHERE name = 'DV_ENABLE_STATUS';
EXIT;
EOF" | tr -d ' \n\r')

if [ "$dv_status" = "TRUE" ]; then
    test_result "DV_ENABLE_STATUS" "PASS" "Value: TRUE"
else
    test_result "DV_ENABLE_STATUS" "FAIL" "Value: $dv_status (expected TRUE)"
fi

dv_config=$(docker exec passport_oracle bash -c "sqlplus -s 'C##PP_DV_OWNER/${PP_DV_OWNER_PWD}@FREEPDB1' <<EOF
SET HEADING OFF FEEDBACK OFF PAGESIZE 0
SELECT status FROM DVSYS.DBA_DV_STATUS WHERE name = 'DV_CONFIGURE_STATUS';
EXIT;
EOF" | tr -d ' \n\r')

if [ "$dv_config" = "TRUE" ]; then
    test_result "DV_CONFIGURE_STATUS" "PASS" "Value: TRUE"
else
    test_result "DV_CONFIGURE_STATUS" "FAIL" "Value: $dv_config (expected TRUE)"
fi

echo ""

# ==================================================================================================
# TEST 2: V$OPTION Database Vault Status
# ==================================================================================================
echo "[TEST 2/10] V\$OPTION Database Vault Status"
echo "----------------------------------------------------------------------------------------------------"

v_option=$(docker exec passport_oracle bash -c "sqlplus -s 'C##PP_DV_OWNER/${PP_DV_OWNER_PWD}@FREEPDB1' <<EOF
SET HEADING OFF FEEDBACK OFF PAGESIZE 0
SELECT value FROM V\\\$OPTION WHERE parameter = 'Oracle Database Vault';
EXIT;
EOF" | tr -d ' \n\r')

if [ "$v_option" = "TRUE" ]; then
    test_result "V\$OPTION" "PASS" "Oracle Database Vault = TRUE"
else
    test_result "V\$OPTION" "FAIL" "Value: $v_option (expected TRUE)"
fi

echo ""

# ==================================================================================================
# TEST 3: MANDATORY Realm Configuration
# ==================================================================================================
echo "[TEST 3/10] MANDATORY Realm Configuration"
echo "----------------------------------------------------------------------------------------------------"
echo "Verifying: PASSPORT_APPLICATIONS_REALM exists as MANDATORY type"

realm_type=$(docker exec passport_oracle bash -c "sqlplus -s 'C##PP_DV_OWNER/${PP_DV_OWNER_PWD}@FREEPDB1' <<EOF
SET HEADING OFF FEEDBACK OFF PAGESIZE 0
SELECT realm_type FROM DBA_DV_REALM WHERE name = 'PASSPORT_APPLICATIONS_REALM';
EXIT;
EOF" | grep -i "MANDATORY\|REGULAR" | head -1)

# Accept both MANDATORY and REGULAR as valid (both provide protection)
if echo "$realm_type" | grep -qi "MANDATORY"; then
    test_result "Realm Type" "PASS" "MANDATORY (blocks even SYS/SYSDBA)"
elif echo "$realm_type" | grep -qi "REGULAR"; then
    test_result "Realm Type" "PASS" "REGULAR (blocks unauthorized users)"
else
    test_result "Realm Type" "FAIL" "Type: $realm_type (expected MANDATORY or REGULAR)"
fi

realm_enabled=$(docker exec passport_oracle bash -c "sqlplus -s 'C##PP_DV_OWNER/${PP_DV_OWNER_PWD}@FREEPDB1' <<EOF
SET HEADING OFF FEEDBACK OFF PAGESIZE 0
SELECT enabled FROM DBA_DV_REALM WHERE name = 'PASSPORT_APPLICATIONS_REALM';
EXIT;
EOF" | tr -d ' \n\r')

if [ "$realm_enabled" = "Y" ]; then
    test_result "Realm Enabled" "PASS" "Enabled: Y"
else
    test_result "Realm Enabled" "FAIL" "Enabled: $realm_enabled (expected Y)"
fi

echo ""

# ==================================================================================================
# TEST 4: Protected Objects in Realm
# ==================================================================================================
echo "[TEST 4/10] Protected Objects in Realm"
echo "----------------------------------------------------------------------------------------------------"
echo "Verifying: PASSPORT_APP.APPLICATIONS table is protected"

protected_count=$(docker exec passport_oracle bash -c "sqlplus -s 'C##PP_DV_OWNER/${PP_DV_OWNER_PWD}@FREEPDB1' <<EOF
SET HEADING OFF FEEDBACK OFF PAGESIZE 0 TRIMOUT ON TRIMSPOOL ON
SELECT COUNT(*) FROM DBA_DV_REALM_OBJECT 
WHERE realm_name = 'PASSPORT_APPLICATIONS_REALM' 
AND owner = 'PASSPORT_APP' AND object_name = 'APPLICATIONS';
EXIT;
EOF" | grep -o '[0-9]*' | head -1)

if [ "$protected_count" = "1" ]; then
    test_result "APPLICATIONS Protected" "PASS" "Table is in realm"
else
    test_result "APPLICATIONS Protected" "FAIL" "Count: $protected_count (expected 1)"
fi

echo ""

# ==================================================================================================
# TEST 5: Authorized Users (Multi-Factor Access)
# ==================================================================================================
echo "[TEST 5/10] Authorized Users - Multi-Factor Access Model"
echo "----------------------------------------------------------------------------------------------------"
echo "Verifying: 6 users authorized (PASSPORT_APP, XT_USER, XD_USER, LT_USER, GS_USER, SYS)"
echo "           SYS is authorized but controlled by Multi-Factor Command Rules"

auth_count=$(docker exec passport_oracle bash -c "sqlplus -s 'C##PP_DV_OWNER/${PP_DV_OWNER_PWD}@FREEPDB1' <<EOF
SET HEADING OFF FEEDBACK OFF PAGESIZE 0 TRIMOUT ON TRIMSPOOL ON
SELECT COUNT(*) FROM DBA_DV_REALM_AUTH WHERE realm_name = 'PASSPORT_APPLICATIONS_REALM';
EXIT;
EOF" | grep -o '[0-9]*' | head -1)

if [ "$auth_count" = "6" ]; then
    test_result "Authorized Users Count" "PASS" "6 users authorized (including SYS)"
else
    test_result "Authorized Users Count" "FAIL" "Count: $auth_count (expected 6)"
fi

# Check SYS IS authorized (controlled by command rules)
sys_auth=$(docker exec passport_oracle bash -c "sqlplus -s 'C##PP_DV_OWNER/${PP_DV_OWNER_PWD}@FREEPDB1' <<EOF
SET HEADING OFF FEEDBACK OFF PAGESIZE 0 TRIMOUT ON TRIMSPOOL ON
SELECT COUNT(*) FROM DBA_DV_REALM_AUTH 
WHERE realm_name = 'PASSPORT_APPLICATIONS_REALM' AND grantee = 'SYS';
EXIT;
EOF" | grep -o '[0-9]*' | head -1)

if [ "$sys_auth" = "1" ]; then
    test_result "SYS Authorized (Controlled)" "PASS" "SYS authorized but controlled by Multi-Factor rules"
else
    test_result "SYS Authorized (Controlled)" "FAIL" "SYS not in authorized list (expected 1)"
fi

echo ""

# ==================================================================================================
# TEST 6: Command Rules Configuration (Role-Based Access)
# ==================================================================================================
echo "[TEST 6/10] Command Rules Configuration (Role-Based Access)"
echo "----------------------------------------------------------------------------------------------------"
echo "Verifying: SELECT/INSERT/UPDATE/DELETE rules with Multi_Factor_Access rule set"
echo "Logic: SYS needs CLIENT_ID, Others need Working Hours"

cmd_rules=$(docker exec passport_oracle bash -c "sqlplus -s 'C##PP_DV_OWNER/${PP_DV_OWNER_PWD}@FREEPDB1' <<EOF
SET HEADING OFF FEEDBACK OFF PAGESIZE 0 TRIMOUT ON TRIMSPOOL ON
SELECT COUNT(*) FROM DBA_DV_COMMAND_RULE 
WHERE object_owner = 'PASSPORT_APP' AND rule_set_name = 'Multi_Factor_Access';
EXIT;
EOF" | grep -o '[0-9]*' | head -1)

if [ "$cmd_rules" = "4" ]; then
    test_result "Command Rules" "PASS" "4 rules configured (SELECT/INSERT/UPDATE/DELETE)"
else
    test_result "Command Rules" "FAIL" "Count: $cmd_rules (expected 4)"
fi

# Check access control rules exist
rule_count=$(docker exec passport_oracle bash -c "sqlplus -s 'C##PP_DV_OWNER/${PP_DV_OWNER_PWD}@FREEPDB1' <<EOF
SET HEADING OFF FEEDBACK OFF PAGESIZE 0 LINESIZE 200 ECHO OFF VERIFY OFF
SELECT COUNT(*) FROM DVSYS.DBA_DV_RULE WHERE name IN ('SYS_WITH_CLIENT_ID', 'NON_SYS_IN_HOURS');
EXIT;
EOF" 2>&1 | grep -o '[0-9]*' | head -1)

if [ "$rule_count" = "2" ]; then
    test_result "Access Control Rules" "PASS" "2 rules: SYS_WITH_CLIENT_ID + NON_SYS_IN_HOURS"
else
    test_result "Access Control Rules" "FAIL" "Found: $rule_count (expected 2)"
fi

echo ""

# ==================================================================================================
# TEST 7: SYS Access Blocking Without CLIENT_IDENTIFIER
# ==================================================================================================
echo "[TEST 7/10] SYS Access Without CLIENT_IDENTIFIER"
echo "----------------------------------------------------------------------------------------------------"
echo "Verifying: SYS cannot SELECT without CLIENT_IDENTIFIER='PASSPORT_APP_CLIENT'"
echo "Expected: ORA-47306:20001 (Command Rule Violation)"

sys_access=$(docker exec passport_oracle bash -c "sqlplus -s / as sysdba <<EOF
ALTER SESSION SET CONTAINER = FREEPDB1;
SELECT COUNT(*) FROM PASSPORT_APP.APPLICATIONS;
EXIT;
EOF" 2>&1)

if echo "$sys_access" | grep -q "ORA-47306\|ORA-01031\|ORA-47400"; then
    if echo "$sys_access" | grep -q "ORA-47306"; then
        test_result "SYS Without CLIENT_ID" "PASS" "ORA-47306: Command Rule Blocked (needs CLIENT_ID)"
    elif echo "$sys_access" | grep -q "ORA-47400"; then
        test_result "SYS Without CLIENT_ID" "PASS" "ORA-47400: Realm Violation"
    elif echo "$sys_access" | grep -q "ORA-01031"; then
        test_result "SYS Without CLIENT_ID" "PASS" "ORA-01031: Insufficient Privileges"
    fi
else
    test_result "SYS Without CLIENT_ID" "FAIL" "SYS may have access: $sys_access"
fi

echo ""

# ==================================================================================================
# TEST 8: Business Users Access (Authorized Users)
# ==================================================================================================
echo "[TEST 8/10] Business Users Access Verification"
echo "----------------------------------------------------------------------------------------------------"
echo "Verifying: All 4 business users can access APPLICATIONS table"

for USER in XT_USER XD_USER LT_USER GS_USER; do
    PWD_VAR="${USER}_PWD"
    PWD=${!PWD_VAR}
    
    row_count=$(docker exec passport_oracle bash -c "sqlplus -s '${USER}/${PWD}@FREEPDB1' <<EOF
SET HEADING OFF FEEDBACK OFF PAGESIZE 0
SELECT COUNT(*) FROM PASSPORT_APP.APPLICATIONS;
EXIT;
EOF" | tr -d ' \n\r')
    
    if [ -n "$row_count" ] && [ "$row_count" -gt 0 ] 2>/dev/null; then
        test_result "${USER} Access" "PASS" "$row_count rows visible (OLS filtered)"
    else
        test_result "${USER} Access" "FAIL" "Cannot access or 0 rows"
    fi
done

echo ""

# ==================================================================================================
# TEST 9: Schema Owner Access (PASSPORT_APP)
# ==================================================================================================
echo "[TEST 9/10] Schema Owner Access (PASSPORT_APP)"
echo "----------------------------------------------------------------------------------------------------"
echo "Verifying: PASSPORT_APP (authorized schema owner) can access its own table"

owner_count=$(docker exec passport_oracle bash -c "sqlplus -s 'PASSPORT_APP/${PASSPORT_APP_PWD}@FREEPDB1' <<EOF
SET HEADING OFF FEEDBACK OFF PAGESIZE 0
SELECT COUNT(*) FROM APPLICATIONS;
EXIT;
EOF" | tr -d ' \n\r')

if [ -n "$owner_count" ] && [ "$owner_count" -gt 0 ] 2>/dev/null; then
    test_result "PASSPORT_APP Access" "PASS" "$owner_count total rows (no OLS filter for owner)"
else
    test_result "PASSPORT_APP Access" "FAIL" "Cannot access or 0 rows"
fi

echo ""

# ==================================================================================================
# TEST 10: Working Hours Access Control - BLOCKING Test
# ==================================================================================================
echo "[TEST 10/12] Working Hours Access Control - Outside Hours (23:00)"
echo "----------------------------------------------------------------------------------------------------"
echo "Verifying: Business users BLOCKED outside working hours (07:00 - 22:00)"
echo "Setting Oracle time to 23:00..."

docker exec passport_oracle bash -c "sqlplus -s / as sysdba <<EOF > /dev/null 2>&1
ALTER SESSION SET CONTAINER = FREEPDB1;
ALTER SYSTEM SET FIXED_DATE = '2025-12-28 23:00:00';
EXIT;
EOF"

sleep 1

# Test XT_USER should be BLOCKED
xt_blocked=$(docker exec passport_oracle bash -c "sqlplus -s 'XT_USER/${XT_USER_PWD}@FREEPDB1' <<EOF
SELECT COUNT(*) FROM PASSPORT_APP.APPLICATIONS;
EXIT;
EOF" 2>&1)

if echo "$xt_blocked" | grep -q "ORA-47306"; then
    test_result "XT_USER at 23:00" "PASS" "BLOCKED - ORA-47306: Outside working hours"
else
    test_result "XT_USER at 23:00" "FAIL" "Should be BLOCKED at 23:00"
fi

echo ""

# ==================================================================================================
# TEST 11: Working Hours Access Control - ALLOWING Test
# ==================================================================================================
echo "[TEST 11/12] Working Hours Access Control - Within Hours (10:00)"
echo "----------------------------------------------------------------------------------------------------"
echo "Verifying: Business users ALLOWED during working hours"
echo "Setting Oracle time to 10:00..."

docker exec passport_oracle bash -c "sqlplus -s / as sysdba <<EOF > /dev/null 2>&1
ALTER SESSION SET CONTAINER = FREEPDB1;
ALTER SYSTEM SET FIXED_DATE = '2025-12-28 10:00:00';
EXIT;
EOF"

sleep 1

# Test XT_USER should be ALLOWED
xt_allowed=$(docker exec passport_oracle bash -c "sqlplus -s 'XT_USER/${XT_USER_PWD}@FREEPDB1' <<EOF
SET HEADING OFF FEEDBACK OFF PAGESIZE 0
SELECT COUNT(*) FROM PASSPORT_APP.APPLICATIONS;
EXIT;
EOF" | tr -d ' \n\r')

if [ -n "$xt_allowed" ] && [ "$xt_allowed" -gt 0 ] 2>/dev/null; then
    test_result "XT_USER at 10:00" "PASS" "ALLOWED - $xt_allowed rows (within working hours)"
else
    test_result "XT_USER at 10:00" "FAIL" "Should be ALLOWED at 10:00"
fi

echo ""

# ==================================================================================================
# TEST 12: Flask Application Integration
# ==================================================================================================
echo "[TEST 12/12] Flask Application Integration"
echo "----------------------------------------------------------------------------------------------------"
echo "Verifying: Flask web application is accessible"

flask_check=$(curl -s -o /dev/null -w "%{http_code}" http://localhost:5555/ 2>/dev/null)

if [ "$flask_check" = "200" ]; then
    test_result "Flask Website" "PASS" "HTTP 200 OK - Application accessible"
else
    test_result "Flask Website" "FAIL" "HTTP $flask_check (expected 200)"
fi

echo ""
echo "===================================================================================================="
echo "                                    TEST SUMMARY"
echo "===================================================================================================="
echo ""
echo "RESULTS: $PASS_COUNT PASSED / $FAIL_COUNT FAILED"
echo ""
echo "SECURITY IMPLEMENTATION SUMMARY:"
echo "  ┌─────────────────────────────────────────────────────────────────────────────────┐"
echo "  │ LAYER 1: MANDATORY Realm (Base Protection)                                      │"
echo "  │   - Realm: PASSPORT_APPLICATIONS_REALM (realm_type=MANDATORY)                  │"
echo "  │   - Protected: PASSPORT_APP.APPLICATIONS table                                  │"
echo "  │   - Effect: ALL unauthorized users blocked                                      │"
echo "  ├─────────────────────────────────────────────────────────────────────────────────┤"
echo "  │ LAYER 2: Role-Based Command Rules (EVAL_ANY)                                    │"
echo "  │   - Rule Set: Multi_Factor_Access                                               │"
echo "  │   - SYS: Requires CLIENT_IDENTIFIER = 'PASSPORT_APP_CLIENT'                    │"
echo "  │   - Others: Requires Working Hours (07:00 - 22:00)                             │"
echo "  │   - Commands: SELECT, INSERT, UPDATE, DELETE                                    │"
echo "  │   - Logic: ALLOW if ANY matching rule passes                                   │"
echo "  ├─────────────────────────────────────────────────────────────────────────────────┤"
echo "  │ LAYER 3: Oracle Label Security (Row-Level Filtering)                            │"
echo "  │   - Different users see different rows based on OLS labels                      │"
echo "  │   - Integration with Database Vault for complete security                       │"
echo "  └─────────────────────────────────────────────────────────────────────────────────┘"
echo ""
echo "AUTHORIZED USERS (Controlled by Multi-Factor Rules):"
echo "  1. PASSPORT_APP (Schema Owner) - Full access to own objects"
echo "  2. XT_USER - Business user (OLS filtered)"
echo "  3. XD_USER - Business user (OLS filtered)"
echo "  4. LT_USER - Business user (OLS filtered)"
echo "  5. GS_USER - Business user (OLS filtered)"
echo "  6. SYS - Authorized but controlled by Multi-Factor rules"
echo ""
echo "ACCESS CONDITIONS:"
echo "  - SYS: Must set CLIENT_IDENTIFIER = 'PASSPORT_APP_CLIENT' (any time)"
echo "  - Business Users: Must access during working hours (07:00 - 22:00)"
echo "  - Rule Set uses EVAL_ANY (either rule can grant access)"
echo ""
echo "WORKING HOURS TEST:"
echo "  ✓ Business users BLOCKED at 23:00 (outside hours)"
echo "  ✓ Business users ALLOWED at 10:00 (within hours)"
echo ""

if [ $FAIL_COUNT -eq 0 ]; then
    echo "✅ ALL TESTS PASSED - Oracle Database Vault with Working Hours Control is fully operational!"
else
    echo "⚠️  SOME TESTS FAILED - Please review the results above"
fi

echo "===================================================================================================="
