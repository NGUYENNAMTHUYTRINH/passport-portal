# ============================================
# Backup Oracle Database (Windows PowerShell)
# ============================================
# Usage: .\backup_database.ps1 [-OutputFile passport_backup]
# ============================================

param(
    [string]$OutputFile = "passport_backup_$(Get-Date -Format 'yyyyMMdd_HHmmss')"
)

$ORACLE_PWD = if ($env:ORACLE_PWD) { $env:ORACLE_PWD } else { "xuanquang" }

Write-Host "============================================" -ForegroundColor Cyan
Write-Host "  PASSPORT PORTAL - DATABASE BACKUP" -ForegroundColor Cyan
Write-Host "============================================" -ForegroundColor Cyan
Write-Host "Output file: $OutputFile"
Write-Host "Timestamp: $(Get-Date -Format 'yyyy-MM-dd HH:mm:ss')"
Write-Host "============================================`n" -ForegroundColor Cyan

# Check if container is running
$containerStatus = docker ps --filter "name=passport_oracle" --format "{{.Status}}"
if (-not $containerStatus) {
    Write-Host "Error: Container 'passport_oracle' is not running" -ForegroundColor Red
    Write-Host "Start it with: docker compose up -d" -ForegroundColor Yellow
    exit 1
}

Write-Host "[1/3] Exporting schema with Data Pump..." -ForegroundColor Yellow
docker exec passport_oracle bash -c @"
expdp system/${ORACLE_PWD}@localhost:1521/FREEPDB1 \
    SCHEMAS=PASSPORT_APP \
    DIRECTORY=DATA_PUMP_DIR \
    DUMPFILE=passport_backup.dmp \
    LOGFILE=passport_backup.log \
    EXCLUDE=STATISTICS
"@

Write-Host "`n[2/3] Copying dump file from container..." -ForegroundColor Yellow
docker cp passport_oracle:/opt/oracle/admin/FREE/dpdump/passport_backup.dmp "${OutputFile}.dmp"
docker cp passport_oracle:/opt/oracle/admin/FREE/dpdump/passport_backup.log "${OutputFile}.log"

Write-Host "`n[3/3] Exporting user DDL..." -ForegroundColor Yellow
$userSQL = @"
SET PAGESIZE 0 FEEDBACK OFF VERIFY OFF HEADING OFF ECHO OFF LONG 90000
SELECT DBMS_METADATA.GET_DDL('USER', 'PP_OLS_ADMIN') FROM DUAL;
SELECT DBMS_METADATA.GET_DDL('USER', 'PP_VPD_ADMIN') FROM DUAL;
SELECT DBMS_METADATA.GET_DDL('USER', 'PP_AUDIT_ADMIN') FROM DUAL;
SELECT DBMS_METADATA.GET_DDL('USER', 'PP_AUDIT_VIEWER') FROM DUAL;
SELECT DBMS_METADATA.GET_DDL('USER', 'XT_USER') FROM DUAL;
SELECT DBMS_METADATA.GET_DDL('USER', 'XD_USER') FROM DUAL;
SELECT DBMS_METADATA.GET_DDL('USER', 'LT_USER') FROM DUAL;
SELECT DBMS_METADATA.GET_DDL('USER', 'GS_USER') FROM DUAL;
EXIT;
"@

$userSQL | docker exec -i passport_oracle sqlplus -S sys/${ORACLE_PWD}@localhost:1521/FREEPDB1 as sysdba | Out-File -FilePath "${OutputFile}_users.sql" -Encoding UTF8

Write-Host "`n============================================" -ForegroundColor Green
Write-Host "  BACKUP COMPLETE!" -ForegroundColor Green
Write-Host "============================================" -ForegroundColor Green
Write-Host "Files created:"
Write-Host "  - ${OutputFile}.dmp (Data Pump dump)" -ForegroundColor White
Write-Host "  - ${OutputFile}.log (Export log)" -ForegroundColor White
Write-Host "  - ${OutputFile}_users.sql (User DDL)" -ForegroundColor White
Write-Host "============================================`n" -ForegroundColor Green

Write-Host "To restore on another machine:" -ForegroundColor Cyan
Write-Host "  1. Copy these files to new server"
Write-Host "  2. Run: .\restore_database.ps1 -BackupPrefix $OutputFile"
Write-Host "============================================`n"
