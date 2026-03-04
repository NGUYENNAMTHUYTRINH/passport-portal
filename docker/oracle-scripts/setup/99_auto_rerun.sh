#!/bin/bash
# ============================================
# Auto-Run Setup if Scripts Changed
# ============================================
# This script runs on every container startup
# It detects if setup scripts have been modified since last run
# and re-runs setup if changes detected
# ============================================

SCRIPTS_DIR="/opt/oracle/scripts/setup"
MARKER_FILE="/tmp/setup_marker.txt"
ORACLE_PWD=${ORACLE_PWD:-dangkhoa}
DB_SERVICE="FREEPDB1"

# Function to get setup scripts hash
get_scripts_hash() {
    find "$SCRIPTS_DIR" -type f -name "*.sql" -o -name "*.sh" 2>/dev/null | sort | xargs ls -l | md5sum | awk '{print $1}'
}

# Function to check if setup is needed
needs_setup() {
    if [ ! -f "$MARKER_FILE" ]; then
        echo "1"  # First time
        return 0
    fi
    
    local current_hash=$(get_scripts_hash)
    local saved_hash=$(cat "$MARKER_FILE" 2>/dev/null)
    
    if [ "$current_hash" != "$saved_hash" ]; then
        echo "1"  # Scripts changed
        return 0
    fi
    
    echo "0"  # No changes
    return 1
}

# Check if setup is needed
if [ "$(needs_setup)" = "1" ]; then
    echo ""
    echo "========================================"
    echo "Setup scripts detected as new/changed"
    echo "Re-running schema and data setup..."
    echo "========================================"
    echo ""
    
    # Re-run only the schema/data script to pick up changes
    # This uses MERGE statements so it's safe to re-run
    sqlplus -s sys/${ORACLE_PWD}@localhost:1521/$DB_SERVICE as sysdba << EOSQL
    SET ECHO ON
    SET FEEDBACK ON
    @"$SCRIPTS_DIR/02_database_schema.sql"
    EXIT;
EOSQL
    
    # Save current hash
    get_scripts_hash > "$MARKER_FILE"
    
    echo ""
    echo "========================================"
    echo "Setup completed and marker saved"
    echo "========================================"
    echo ""
else
    echo "[$(date '+%Y-%m-%d %H:%M:%S')] Setup scripts unchanged, skipping setup"
fi

exit 0
