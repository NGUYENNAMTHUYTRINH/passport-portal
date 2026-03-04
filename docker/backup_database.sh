#!/bin/bash
# ============================================
# Backup Oracle Database to SQL file
# ============================================
# Usage: ./backup_database.sh [output_file]
# Output: SQL dump file with full database
# ============================================

set -e

BACKUP_FILE=${1:-"passport_backup_$(date +%Y%m%d_%H%M%S).sql"}
ORACLE_PWD=${ORACLE_PWD:-xuanquang}

echo "============================================"
echo "  PASSPORT PORTAL - DATABASE BACKUP"
echo "============================================"
echo "Output file: $BACKUP_FILE"
echo "Timestamp: $(date '+%Y-%m-%d %H:%M:%S')"
echo "============================================"
echo

# Export full database using expdp (Data Pump)
docker exec passport_oracle bash -c "
expdp system/${ORACLE_PWD}@localhost:1521/FREEPDB1 \
    SCHEMAS=PASSPORT_APP \
    DIRECTORY=DATA_PUMP_DIR \
    DUMPFILE=passport_backup.dmp \
    LOGFILE=passport_backup.log \
    EXCLUDE=STATISTICS
"

# Copy dump file from container to host
docker cp passport_oracle:/opt/oracle/admin/FREE/dpdump/passport_backup.dmp ./${BACKUP_FILE}.dmp
docker cp passport_oracle:/opt/oracle/admin/FREE/dpdump/passport_backup.log ./${BACKUP_FILE}.log

# Also backup security admin users (separate script)
docker exec passport_oracle sqlplus -S sys/${ORACLE_PWD}@localhost:1521/FREEPDB1 as sysdba <<EOF > ${BACKUP_FILE}_users.sql
SET PAGESIZE 0 FEEDBACK OFF VERIFY OFF HEADING OFF ECHO OFF LONG 90000

-- Export PP_OLS_ADMIN
SELECT DBMS_METADATA.GET_DDL('USER', 'PP_OLS_ADMIN') FROM DUAL;
SELECT DBMS_METADATA.GET_GRANTED_DDL('ROLE_GRANT', 'PP_OLS_ADMIN') FROM DUAL;
SELECT DBMS_METADATA.GET_GRANTED_DDL('SYSTEM_GRANT', 'PP_OLS_ADMIN') FROM DUAL;

-- Export PP_VPD_ADMIN
SELECT DBMS_METADATA.GET_DDL('USER', 'PP_VPD_ADMIN') FROM DUAL;
SELECT DBMS_METADATA.GET_GRANTED_DDL('ROLE_GRANT', 'PP_VPD_ADMIN') FROM DUAL;
SELECT DBMS_METADATA.GET_GRANTED_DDL('SYSTEM_GRANT', 'PP_VPD_ADMIN') FROM DUAL;

-- Export PP_AUDIT_ADMIN
SELECT DBMS_METADATA.GET_DDL('USER', 'PP_AUDIT_ADMIN') FROM DUAL;
SELECT DBMS_METADATA.GET_GRANTED_DDL('ROLE_GRANT', 'PP_AUDIT_ADMIN') FROM DUAL;

-- Export PP_AUDIT_VIEWER
SELECT DBMS_METADATA.GET_DDL('USER', 'PP_AUDIT_VIEWER') FROM DUAL;

-- Export business users
SELECT DBMS_METADATA.GET_DDL('USER', 'XT_USER') FROM DUAL;
SELECT DBMS_METADATA.GET_DDL('USER', 'XD_USER') FROM DUAL;
SELECT DBMS_METADATA.GET_DDL('USER', 'LT_USER') FROM DUAL;
SELECT DBMS_METADATA.GET_DDL('USER', 'GS_USER') FROM DUAL;

EXIT;
EOF

echo
echo "============================================"
echo "  BACKUP COMPLETE!"
echo "============================================"
echo "Files created:"
echo "  - ${BACKUP_FILE}.dmp (Data Pump dump)"
echo "  - ${BACKUP_FILE}.log (Export log)"
echo "  - ${BACKUP_FILE}_users.sql (User DDL)"
echo "============================================"
echo
echo "To restore on another machine:"
echo "  1. Copy these files to new server"
echo "  2. Run: ./restore_database.sh ${BACKUP_FILE}"
echo "============================================"
