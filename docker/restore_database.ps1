# ============================================
# Restore Oracle Database (Windows PowerShell)
# ============================================
# Usage: .\restore_database.ps1 -BackupPrefix passport_backup_20250114_123456
# ============================================

param(
    [Parameter(Mandatory=$true)]
    [string]$BackupPrefix
)

$ORACLE_PWD = if ($env:ORACLE_PWD) { $env:ORACLE_PWD } else { "xuanquang" }

if (-not (Test-Path "${BackupPrefix}.dmp")) {
    Write-Host "Error: Backup file ${BackupPrefix}.dmp not found" -ForegroundColor Red
    exit 1
}

Write-Host "============================================" -ForegroundColor Cyan
Write-Host "  PASSPORT PORTAL - DATABASE RESTORE" -ForegroundColor Cyan
Write-Host "============================================" -ForegroundColor Cyan
Write-Host "Backup file: ${BackupPrefix}.dmp"
Write-Host "Timestamp: $(Get-Date -Format 'yyyy-MM-dd HH:mm:ss')"
Write-Host "============================================`n" -ForegroundColor Cyan

# Check container
$containerStatus = docker ps --filter "name=passport_oracle" --format "{{.Status}}"
if (-not $containerStatus) {
    Write-Host "Error: Container 'passport_oracle' is not running" -ForegroundColor Red
    Write-Host "Start it with: docker compose up -d" -ForegroundColor Yellow
    exit 1
}

Write-Host "[1/3] Copying backup files to container..." -ForegroundColor Yellow
docker cp "${BackupPrefix}.dmp" passport_oracle:/opt/oracle/admin/FREE/dpdump/
docker cp "${BackupPrefix}_users.sql" passport_oracle:/tmp/

Write-Host "`n[2/3] Importing schema data..." -ForegroundColor Yellow
docker exec passport_oracle bash -c @"
impdp system/${ORACLE_PWD}@localhost:1521/FREEPDB1 \
    SCHEMAS=PASSPORT_APP \
    DIRECTORY=DATA_PUMP_DIR \
    DUMPFILE=$(Split-Path -Leaf ${BackupPrefix}.dmp) \
    LOGFILE=passport_restore.log \
    TABLE_EXISTS_ACTION=REPLACE
"@

Write-Host "`n[3/3] Re-applying security policies..." -ForegroundColor Yellow
docker exec passport_oracle bash /opt/oracle/scripts/setup/00_run_setup.sh

Write-Host "`n============================================" -ForegroundColor Green
Write-Host "  RESTORE COMPLETE!" -ForegroundColor Green
Write-Host "============================================" -ForegroundColor Green
Write-Host "Database restored from: $BackupPrefix" -ForegroundColor White
Write-Host "============================================`n" -ForegroundColor Green

Write-Host "Verify with:" -ForegroundColor Cyan
Write-Host "  docker exec passport_oracle sqlplus XT_USER/XT_USER@localhost:1521/FREEPDB1"
Write-Host "  SQL> SELECT COUNT(*) FROM Applications;"
Write-Host "============================================`n"
