#!/bin/bash
# ============================================
# Restore Oracle Database from SQL backup
# ============================================
# Usage: ./restore_database.sh [backup_file_prefix]
# Example: ./restore_database.sh passport_backup_20250114_123456
# ============================================

set -e

BACKUP_PREFIX=${1}
ORACLE_PWD=${ORACLE_PWD:-xuanquang}

if [ -z "$BACKUP_PREFIX" ]; then
    echo "Error: Backup file prefix required"
    echo "Usage: ./restore_database.sh <backup_prefix>"
    echo "Example: ./restore_database.sh passport_backup_20250114_123456"
    exit 1
fi

if [ ! -f "${BACKUP_PREFIX}.dmp" ]; then
    echo "Error: Backup file ${BACKUP_PREFIX}.dmp not found"
    exit 1
fi

echo "============================================"
echo "  PASSPORT PORTAL - DATABASE RESTORE"
echo "============================================"
echo "Backup file: ${BACKUP_PREFIX}.dmp"
echo "Timestamp: $(date '+%Y-%m-%d %H:%M:%S')"
echo "============================================"
echo

# Copy backup files to container
docker cp ${BACKUP_PREFIX}.dmp passport_oracle:/opt/oracle/admin/FREE/dpdump/
docker cp ${BACKUP_PREFIX}_users.sql passport_oracle:/tmp/

# Step 1: Create users first
echo "[1/3] Creating security admin users..."
docker exec passport_oracle sqlplus sys/${ORACLE_PWD}@localhost:1521/FREEPDB1 as sysdba @/tmp/${BACKUP_PREFIX}_users.sql

# Step 2: Import schema data
echo "[2/3] Importing schema data..."
docker exec passport_oracle bash -c "
impdp system/${ORACLE_PWD}@localhost:1521/FREEPDB1 \
    SCHEMAS=PASSPORT_APP \
    DIRECTORY=DATA_PUMP_DIR \
    DUMPFILE=$(basename ${BACKUP_PREFIX}.dmp) \
    LOGFILE=passport_restore.log \
    TABLE_EXISTS_ACTION=REPLACE
"

# Step 3: Re-apply OLS/VPD policies (from setup scripts)
echo "[3/3] Re-applying security policies..."
docker exec passport_oracle bash /opt/oracle/scripts/setup/00_run_setup.sh

echo
echo "============================================"
echo "  RESTORE COMPLETE!"
echo "============================================"
echo "Database restored from: ${BACKUP_PREFIX}"
echo "============================================"
echo
echo "Verify with:"
echo "  docker exec passport_oracle sqlplus XT_USER/XT_USER@localhost:1521/FREEPDB1"
echo "  SQL> SELECT COUNT(*) FROM Applications;"
echo "============================================"
