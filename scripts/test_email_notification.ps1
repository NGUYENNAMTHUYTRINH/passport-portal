# ============================================
# Test Email Notification System
# ============================================
# This script tests the email notification feature

Write-Host "`n================================" -ForegroundColor Cyan
Write-Host "Email Notification Test" -ForegroundColor Cyan
Write-Host "================================`n" -ForegroundColor Cyan

# Check if SMTP is configured
Write-Host "Step 1: Checking SMTP Configuration..." -ForegroundColor Yellow
$smtpEmail = docker exec passport_flask sh -c 'echo $SMTP_EMAIL'
$smtpServer = docker exec passport_flask sh -c 'echo $SMTP_SERVER'

if ([string]::IsNullOrWhiteSpace($smtpEmail) -or $smtpEmail -eq '$SMTP_EMAIL') {
    Write-Host "[X] SMTP_EMAIL not configured!" -ForegroundColor Red
    Write-Host "`nPlease configure email in docker/.env file:" -ForegroundColor Yellow
    Write-Host "  SMTP_EMAIL=your-email@gmail.com" -ForegroundColor White
    Write-Host "  SMTP_PASSWORD=your-app-password" -ForegroundColor White
    Write-Host "`nSee docs/EMAIL_SETUP_QUICK_START.md for instructions`n" -ForegroundColor Cyan
    exit 1
}

Write-Host "[OK] SMTP_EMAIL: $smtpEmail" -ForegroundColor Green
Write-Host "[OK] SMTP_SERVER: $smtpServer" -ForegroundColor Green

# Test SMTP Connection
Write-Host "`nStep 2: Testing SMTP Connection..." -ForegroundColor Yellow
$testScript = @"
import smtplib
import os
try:
    server = smtplib.SMTP('smtp.gmail.com', 587)
    server.starttls()
    server.login(os.getenv('SMTP_EMAIL'), os.getenv('SMTP_PASSWORD'))
    print('SUCCESS')
    server.quit()
except Exception as e:
    print(f'ERROR: {e}')
"@

$result = $testScript | docker exec -i passport_flask python
if ($result -match "SUCCESS") {
    Write-Host "[OK] SMTP connection successful!" -ForegroundColor Green
} else {
    Write-Host "[X] SMTP connection failed: $result" -ForegroundColor Red
    Write-Host "`nPlease check your Gmail App Password" -ForegroundColor Yellow
    Write-Host "Generate new one at: https://myaccount.google.com/apppasswords`n" -ForegroundColor Cyan
    exit 1
}

# Login as LT user
Write-Host "`nStep 3: Logging in as LT user..." -ForegroundColor Yellow
$loginResponse = Invoke-WebRequest -Uri "http://localhost:5555/api/auth/login" `
    -Method POST `
    -Headers @{"Content-Type"="application/json"} `
    -Body '{"username":"lt_user","password":"password123"}' `
    -UseBasicParsing | ConvertFrom-Json

$token = $loginResponse.token
Write-Host "[OK] Login successful" -ForegroundColor Green

# Get an application to archive
Write-Host "`nStep 4: Finding applications to archive..." -ForegroundColor Yellow
$approvedApps = Invoke-WebRequest -Uri "http://localhost:5555/api/applications?status=APPROVED" `
    -Method GET `
    -Headers @{"Authorization"="Bearer $token"} `
    -UseBasicParsing | ConvertFrom-Json

if ($approvedApps.applications.Count -eq 0) {
    Write-Host "[X] No approved applications found to archive" -ForegroundColor Red
    Write-Host "`nPlease approve an application first`n" -ForegroundColor Yellow
    exit 1
}

$testApp = $approvedApps.applications[0]
Write-Host "[OK] Found application #$($testApp.app_id)" -ForegroundColor Green

# Archive and send email
Write-Host "`nStep 5: Archiving application and sending email..." -ForegroundColor Yellow
Write-Host "   Application ID: #$($testApp.app_id)" -ForegroundColor White
Write-Host "   Status: $($testApp.status)" -ForegroundColor White

$archiveResponse = Invoke-WebRequest -Uri "http://localhost:5555/api/applications/$($testApp.app_id)/archive" `
    -Method PUT `
    -Headers @{"Authorization"="Bearer $token"} `
    -UseBasicParsing | ConvertFrom-Json

Write-Host "`n================================" -ForegroundColor Cyan
Write-Host "RESULTS" -ForegroundColor Cyan
Write-Host "================================" -ForegroundColor Cyan
Write-Host "Archive Status: $($archiveResponse.message)" -ForegroundColor White
Write-Host "Application Status: $($archiveResponse.status)" -ForegroundColor White
Write-Host "Email Sent: $($archiveResponse.email_sent)" -ForegroundColor $(if ($archiveResponse.email_sent) { "Green" } else { "Red" })
Write-Host "Email Message: $($archiveResponse.email_message)" -ForegroundColor White

if ($archiveResponse.email_sent) {
    Write-Host "`n[OK] Email notification sent successfully!" -ForegroundColor Green
    Write-Host "`nCheck the applicant email inbox for the notification`n" -ForegroundColor Cyan
} else {
    Write-Host "`n[X] Email notification failed!" -ForegroundColor Red
    Write-Host "   Reason: $($archiveResponse.email_message)" -ForegroundColor Yellow
    Write-Host "`nCheck logs: docker logs passport_flask | grep -i email`n" -ForegroundColor Cyan
}

Write-Host "================================`n" -ForegroundColor Cyan
