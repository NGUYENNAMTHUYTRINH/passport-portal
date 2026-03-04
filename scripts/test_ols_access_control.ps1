# ============================================
# OLS Access Control Test Script
# ============================================
# This script tests Oracle Label Security enforcement

Write-Host "=" * 60
Write-Host "OLS ACCESS CONTROL TEST"
Write-Host "=" * 60

# Test 1: Check OLS Status
Write-Host "`n[Test 1] Checking OLS Status..."
$sql = @"
SELECT name, status FROM dba_ols_status;
EXIT;
"@
$result = $sql | docker exec -i passport_oracle sqlplus -S sys/xuanquang@localhost:1521/FREEPDB1 as sysdba
Write-Host $result

# Test 2: Check OLS Policy on tables
Write-Host "`n[Test 2] Checking OLS Policies on Tables..."
$sql = @"
SELECT table_name, policy_name, status FROM dba_sa_table_policies WHERE schema_name = 'PASSPORT_APP';
EXIT;
"@
$result = $sql | docker exec -i passport_oracle sqlplus -S sys/xuanquang@localhost:1521/FREEPDB1 as sysdba
Write-Host $result

# Test 3: XT_USER Access (C:PI - has PERSONAL_INFO)
Write-Host "`n[Test 3] XT_USER (C:PI) - Can see SUBMITTED apps (C:PI label)..."
$sql = @"
SELECT 'XT_USER' AS USER_NAME, status, COUNT(*) AS CNT FROM PASSPORT_APP.APPLICATIONS GROUP BY status ORDER BY status;
EXIT;
"@
$result = $sql | docker exec -i passport_oracle sqlplus -S xt_user/XT_USER@localhost:1521/FREEPDB1
Write-Host $result

# Test 4: LT_USER Access (C:PI,AD - has both PI and AD)
Write-Host "`n[Test 4] LT_USER (C:PI,AD) - Can see APPROVED/REJECTED (UC label)..."
$sql = @"
SELECT 'LT_USER' AS USER_NAME, status, COUNT(*) AS CNT FROM PASSPORT_APP.APPLICATIONS GROUP BY status ORDER BY status;
EXIT;
"@
$result = $sql | docker exec -i passport_oracle sqlplus -S lt_user/LT_USER@localhost:1521/FREEPDB1
Write-Host $result

# Test 5: XD_USER Access (S:AD - SECRET + APPROVAL_DATA)
Write-Host "`n[Test 5] XD_USER (S:AD) - Can see UC/lower labels..."
$sql = @"
SELECT 'XD_USER' AS USER_NAME, status, COUNT(*) AS CNT FROM PASSPORT_APP.APPLICATIONS GROUP BY status ORDER BY status;
EXIT;
"@
$result = $sql | docker exec -i passport_oracle sqlplus -S xd_user/XD_USER@localhost:1521/FREEPDB1
Write-Host $result

# Test 6: GS_USER Access (TS:PI,AD,AU - TOP SECRET + ALL)
Write-Host "`n[Test 6] GS_USER (TS:PI,AD,AU) - Can see ALL APPLICATIONS..."
$sql = @"
SELECT 'GS_USER' AS USER_NAME, status, COUNT(*) AS CNT FROM PASSPORT_APP.APPLICATIONS GROUP BY status ORDER BY status;
EXIT;
"@
$result = $sql | docker exec -i passport_oracle sqlplus -S gs_user/GS_USER@localhost:1521/FREEPDB1
Write-Host $result

# Test 7: XT_USER RESIDENTDATA Access
Write-Host "`n[Test 7] XT_USER (C:PI) - Can see RESIDENTDATA (C:PI label)..."
$sql = @"
SELECT 'XT_USER' AS USER_NAME, COUNT(*) AS RD_COUNT FROM PASSPORT_APP.RESIDENTDATA;
EXIT;
"@
$result = $sql | docker exec -i passport_oracle sqlplus -S xt_user/XT_USER@localhost:1521/FREEPDB1
Write-Host $result

# Test 8: Verify CHAR_TO_LABEL function
Write-Host "`n[Test 8] Testing CHAR_TO_LABEL function..."
$sql = @"
SET SERVEROUTPUT ON;
DECLARE
    v_label NUMBER;
BEGIN
    v_label := CHAR_TO_LABEL('PASSPORT_POLICY', 'C:PI');
    DBMS_OUTPUT.PUT_LINE('C:PI label value: ' || v_label);
    v_label := CHAR_TO_LABEL('PASSPORT_POLICY', 'UC');
    DBMS_OUTPUT.PUT_LINE('UC label value: ' || v_label);
    v_label := CHAR_TO_LABEL('PASSPORT_POLICY', 'S:PI,AD');
    DBMS_OUTPUT.PUT_LINE('S:PI,AD label value: ' || v_label);
END;
/
EXIT;
"@
$result = $sql | docker exec -i passport_oracle sqlplus -S passport_app/Pass1234@localhost:1521/FREEPDB1
Write-Host $result

# Test 9: Show label distribution
Write-Host "`n[Test 9] Label Distribution in APPLICATIONS..."
$sql = @"
SELECT status, OLS_LABEL, COUNT(*) as CNT FROM PASSPORT_APP.APPLICATIONS GROUP BY status, OLS_LABEL ORDER BY status;
EXIT;
"@
$result = $sql | docker exec -i passport_oracle sqlplus -S passport_app/Pass1234@localhost:1521/FREEPDB1
Write-Host $result

Write-Host "`n" + ("=" * 60)
Write-Host "OLS TEST COMPLETE"
Write-Host "=" * 60
