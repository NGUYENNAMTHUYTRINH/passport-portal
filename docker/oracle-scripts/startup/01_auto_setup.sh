#!/bin/bash
# ============================================
# Startup Script: Auto Setup Trigger
# ============================================
# Runs on EVERY container boot
# Checks if setup is needed and triggers it
# ============================================

# Wait for database to be ready
sleep 5

# Check if PASSPORT_APP user exists
USER_EXISTS=$(sqlplus -s sys/${ORACLE_PWD}@localhost:1521/FREEPDB1 as sysdba <<EOF
SET HEADING OFF;
SET FEEDBACK OFF;
SET PAGESIZE 0;
SELECT COUNT(*) FROM dba_users WHERE username = 'PASSPORT_APP';
EXIT;
EOF
)

# Trim whitespace
USER_EXISTS=$(echo $USER_EXISTS | tr -d '[:space:]')

if [ "$USER_EXISTS" = "0" ]; then
    echo ""
    echo "============================================"
    echo "   AUTO-SETUP TRIGGERED"
    echo "============================================"
    echo "PASSPORT_APP user not found, running setup..."
    echo ""
    
    # Run setup script
    bash /opt/oracle/scripts/setup/00_run_setup.sh
    
    echo ""
    echo "============================================"
    echo "   AUTO-SETUP COMPLETED"
    echo "============================================"
    echo ""
else
    echo "[$(date '+%Y-%m-%d %H:%M:%S')] Auto-Setup Check: PASSPORT_APP exists, checking for script changes..."
    
    # Still check if setup scripts changed
    if [ -x /opt/oracle/scripts/setup/99_auto_rerun.sh ]; then
        /opt/oracle/scripts/setup/99_auto_rerun.sh
    fi
fi
