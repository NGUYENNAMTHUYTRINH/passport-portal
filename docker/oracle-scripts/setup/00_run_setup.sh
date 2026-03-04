#!/bin/bash
# ============================================
# PASSPORT PORTAL - Database Setup Orchestrator
# ============================================
# This script runs on first container boot via Oracle's init mechanism
# Oracle image runs .sh scripts in /opt/oracle/scripts/setup/ on first start
#
# Execution Order (Separation of Duties):
#   1. SYS: Create security admins (PP_OLS_ADMIN, PP_VPD_ADMIN, PP_AUDIT_ADMIN)
#   2. SYS: Create database schema + sample data
#   3. SYS: Create business users (XT_USER, XD_USER, LT_USER, GS_USER)
#   4. SYS: Grant privileges (LBAC_DBA to PP_OLS_ADMIN, DBMS_RLS to PP_VPD_ADMIN)
#   5. SYS: Enable OLS
#   6. PP_OLS_ADMIN: Create PASSPORT_POLICY (INDEPENDENT)
#   7. LBACSYS: Grant FULL privileges to PP_OLS_ADMIN
#   8. PP_OLS_ADMIN: Configure OLS policy components (levels, labels, users) (INDEPENDENT)
#   9. PP_OLS_ADMIN: Seed OLS data labels (INDEPENDENT)
#   10. PP_VPD_ADMIN: Create VPD functions and apply policies (INDEPENDENT)
# ============================================

SCRIPTS_DIR=$(dirname "$0")
ORACLE_PWD=${ORACLE_PWD:-xuanquang}
DB_HOST="localhost"
DB_PORT="1521"
DB_SERVICE="FREEPDB1"

echo ""
echo "============================================"
echo "   PASSPORT PORTAL - DATABASE SETUP"
echo "============================================"
echo "Timestamp: $(date '+%Y-%m-%d %H:%M:%S')"
echo "============================================"
echo ""

# ============================================
# PRE-SETUP: Unlock LBACSYS from CDB root
# ============================================
echo "[PRE-SETUP] Unlocking LBACSYS account from CDB root..."

sqlplus -S / as sysdba <<EOF
-- Disable dictionary protection (required to unlock)
ALTER USER lbacsys DISABLE DICTIONARY PROTECTION CONTAINER=ALL;

-- Unlock account
ALTER USER lbacsys ACCOUNT UNLOCK CONTAINER=ALL;
ALTER USER lbacsys IDENTIFIED BY Lbacsys123 CONTAINER=ALL;

-- Verify
SELECT username, account_status FROM dba_users WHERE username = 'LBACSYS';

EXIT;
EOF

echo "    [DONE] LBACSYS unlocked"
echo ""

# Function to run SQL script with proper user
run_sql() {
    local step=$1
    local description=$2
    local connection=$3
    local script=$4
    
    echo ""
    echo "[$step] $description"
    echo "    Connection: $(echo $connection | sed 's/\/[^@]*@/\/***@/')"
    echo "    Script: $script"
    
    if [ -f "$script" ]; then
        sqlplus -S "$connection" @"$script"
        if [ $? -eq 0 ]; then
            echo "    [DONE] Completed"
        else
            echo "    [WARN] Completed with warnings"
        fi
    else
        echo "    [FAIL] Script not found: $script"
    fi
}

# ============================================
# SETUP STEPS
# ============================================

# Step 1: Create Security Admins (SYS)
run_sql "1/8" "Creating Security Admin Users (Separation of Duties)" \
    "sys/${ORACLE_PWD}@${DB_HOST}:${DB_PORT}/${DB_SERVICE} as sysdba" \
    "${SCRIPTS_DIR}/01_create_security_admins.sql"

# Step 2: Create Database Schema and Tables (SYS)
run_sql "2/8" "Creating PASSPORT_APP database schema and tables" \
    "sys/${ORACLE_PWD}@${DB_HOST}:${DB_PORT}/${DB_SERVICE} as sysdba" \
    "${SCRIPTS_DIR}/02_database_schema.sql"

# Step 3: Create XT_USER, XD_USER, LT_USER, GS_USER (SYS)
run_sql "3/8" "Creating business users (XT, XD, LT, GS)" \
    "sys/${ORACLE_PWD}@${DB_HOST}:${DB_PORT}/${DB_SERVICE} as sysdba" \
    "${SCRIPTS_DIR}/03_create_app_users.sql"

# Step 4: Grant LBACSYS and PP_VPD_ADMIN privileges (SYS)
run_sql "4/8" "Granting OLS privileges to LBACSYS and PP_VPD_ADMIN" \
    "sys/${ORACLE_PWD}@${DB_HOST}:${DB_PORT}/${DB_SERVICE} as sysdba" \
    "${SCRIPTS_DIR}/04_grant_lbacsys_privs.sql"

# Step 5: Enable OLS - Grant privileges (SYS)
run_sql "5/8" "Enabling OLS - Granting privileges to PP_OLS_ADMIN" \
    "sys/${ORACLE_PWD}@${DB_HOST}:${DB_PORT}/${DB_SERVICE} as sysdba" \
    "${SCRIPTS_DIR}/05_enable_ols.sql"

# Step 6: Create OLS Policy (PP_OLS_ADMIN - creates policy only)
run_sql "6/10" "Creating OLS Policy (as PP_OLS_ADMIN)" \
    "PP_OLS_ADMIN/PP_OLS_ADMIN@${DB_HOST}:${DB_PORT}/${DB_SERVICE}" \
    "${SCRIPTS_DIR}/06_ols_policy_create.sql"

# Step 7: Grant FULL to PP_OLS_ADMIN (LBACSYS - avoids INHERIT PRIVILEGES issue)
# Note: LBACSYS owns SA packages and can grant without Oracle 23c INHERIT issues
run_sql "7/10" "Granting FULL privileges to PP_OLS_ADMIN (as LBACSYS)" \
    "lbacsys/Lbacsys123@${DB_HOST}:${DB_PORT}/${DB_SERVICE}" \
    "${SCRIPTS_DIR}/07_grant_ols_full.sql"

# Step 8: Configure OLS Components (PP_OLS_ADMIN - now has FULL privileges)
run_sql "8/10" "Configuring OLS policy components (as PP_OLS_ADMIN)" \
    "PP_OLS_ADMIN/PP_OLS_ADMIN@${DB_HOST}:${DB_PORT}/${DB_SERVICE}" \
    "${SCRIPTS_DIR}/08_ols_configure.sql"

# Step 9: Seed OLS Labels (PP_OLS_ADMIN - owns OLS data lifecycle)
run_sql "9/10" "Seeding OLS labels on existing data (as PP_OLS_ADMIN)" \
    "PP_OLS_ADMIN/PP_OLS_ADMIN@${DB_HOST}:${DB_PORT}/${DB_SERVICE}" \
    "${SCRIPTS_DIR}/09_seed_ols_data.sql"

# Step 10: Create and Apply VPD Policies for Applications (PP_VPD_ADMIN)
run_sql "10/17" "Creating VPD functions and applying policies (as PP_VPD_ADMIN)" \
    "PP_VPD_ADMIN/PP_VPD_ADMIN@${DB_HOST}:${DB_PORT}/${DB_SERVICE}" \
    "${SCRIPTS_DIR}/10_vpd_policies.sql"

# Step 11: Apply VPD Policy to ResidentData (PP_VPD_ADMIN - defense in depth)
run_sql "11/17" "Applying VPD policy to ResidentData (as PP_VPD_ADMIN)" \
    "PP_VPD_ADMIN/PP_VPD_ADMIN@${DB_HOST}:${DB_PORT}/${DB_SERVICE}" \
    "${SCRIPTS_DIR}/11_vpd_residentdata.sql"

# Step 12: Configure Unified Audit Policies (PP_AUDIT_ADMIN)
run_sql "12/17" "Configuring Unified Audit policies (as PP_AUDIT_ADMIN)" \
    "PP_AUDIT_ADMIN/PP_AUDIT_ADMIN@${DB_HOST}:${DB_PORT}/${DB_SERVICE}" \
    "${SCRIPTS_DIR}/12_unified_audit_setup.sql"

# Step 13: Create GS Monitoring Views (Moved to SYS for privilege reasons)
run_sql "13/17" "Creating GS monitoring views (as SYSDBA)" \
    "sys/${ORACLE_PWD}@${DB_HOST}:${DB_PORT}/${DB_SERVICE} as sysdba" \
    "${SCRIPTS_DIR}/13_gs_monitoring_views.sql"

# Step 14: Implement Audit Log Protection (PP_AUDIT_ADMIN)
run_sql "14/17" "Implementing audit log protection (as PP_AUDIT_ADMIN)" \
    "PP_AUDIT_ADMIN/PP_AUDIT_ADMIN@${DB_HOST}:${DB_PORT}/${DB_SERVICE}" \
    "${SCRIPTS_DIR}/14_audit_log_protection.sql"

# Step 15: Grant SA_SESSION execute to PASSPORT_APP (LBACSYS)
run_sql "15/17" "Granting SA_SESSION execute to PASSPORT_APP (as LBACSYS)" \
    "LBACSYS/Lbacsys123@${DB_HOST}:${DB_PORT}/${DB_SERVICE}" \
    "${SCRIPTS_DIR}/15_grant_sa_session_to_passport_app.sql"

# # ============================================
# # DATABASE VAULT SETUP (Steps 21-22)
# # ============================================
# echo ""
# echo "============================================"
# echo "   ENABLING ORACLE DATABASE VAULT"
# echo "============================================"
# echo ""

# Step 21: Database Vault Setup - Part 1: CDB ROOT
echo ""
echo "[21a] Configuring and Enabling Database Vault on CDB ROOT"
echo "    Script: ${SCRIPTS_DIR}/20_enable_database_vault.sql"
echo ""

# Run CDB ROOT setup
sqlplus -S / as sysdba @"${SCRIPTS_DIR}/20_enable_database_vault.sql"
echo "    [DONE] CDB ROOT DV setup completed"
echo "    Restarting database..."

# Restart database after CDB enable
sqlplus -S / as sysdba <<EOF
SHUTDOWN IMMEDIATE;
STARTUP;
ALTER PLUGGABLE DATABASE ALL OPEN;
EXIT;
EOF

echo "    [DONE] Database restarted after CDB DV enable"
sleep 5

# Step 21b: Database Vault Setup - Part 2: FREEPDB1
echo ""
echo "[21b] Configuring and Enabling Database Vault on FREEPDB1"
echo "    Script: ${SCRIPTS_DIR}/21_enable_dv_pdb.sql"
echo "    Flow: CONFIGURE(SYS) -> ENABLE(DV_OWNER) -> CLOSE/OPEN PDB"
echo ""

# Run PDB setup - script handles its own CONNECTs
sqlplus -S /nolog @"${SCRIPTS_DIR}/21_enable_dv_pdb.sql"

if [ $? -eq 0 ]; then
    echo "    [DONE] FREEPDB1 DV setup completed successfully"
else
    echo "    [WARN] FREEPDB1 DV setup completed with warnings"
fi

# Note: Script 21b already does CLOSE/OPEN PDB, no need for full restart here
sleep 3

# Verify DV status
echo ""
echo "[21c] Verifying Database Vault Status"
sqlplus -S "sys/${ORACLE_PWD}@${DB_HOST}:${DB_PORT}/${DB_SERVICE} as sysdba" <<EOF
SET LINESIZE 100
SET PAGESIZE 50
PROMPT
PROMPT === FREEPDB1 DV Status ===
SELECT * FROM DVSYS.DBA_DV_STATUS;
SELECT VALUE AS DV_STATUS FROM V\$OPTION WHERE PARAMETER = 'Oracle Database Vault';
EXIT;
EOF

# Step 22: Create Database Vault Realm (run as DV_OWNER, not SYS)
echo ""
echo "[22/23] Creating Database Vault realm for APPLICATIONS table"
echo "    Connection: C##PP_DV_OWNER/***@${DB_SERVICE}"
echo "    Script: ${SCRIPTS_DIR}/22_create_odv_realm.sql"
sqlplus -s /nolog @"${SCRIPTS_DIR}/22_create_odv_realm.sql"
if [ $? -eq 0 ]; then
    echo "    [DONE] Completed"
else
    echo "    [FAIL] Error occurred"
fi

# Step 23: Create Command Rules (run as DV_OWNER, not SYS)
echo "[23/23] Creating command rules and security factors"
echo "    Connection: C##PP_DV_OWNER/***@${DB_SERVICE}"
echo "    Script: ${SCRIPTS_DIR}/23_create_command_rules.sql"
sqlplus -s /nolog @"${SCRIPTS_DIR}/23_create_command_rules.sql"
if [ $? -eq 0 ]; then
    echo "    [DONE] Completed"
else
    echo "    [FAIL] Error occurred"
fi

# echo ""
# echo "============================================"
# echo "   [SUCCESS] SETUP COMPLETE!"
# echo "============================================"
# echo "Database Vault: ENABLED"
# echo "Realm: PASSPORT_APPLICATIONS_REALM"
# echo "Protected: PASSPORT_APP.APPLICATIONS table"
# echo "Command Rules: DELETE/DROP protection enabled"
# echo ""
# echo "Run verification tests:"
# echo "  cd /opt/oracle/scripts/setup"
# echo "  bash test_odv_complete.sh"
# echo "============================================"
# echo ""





