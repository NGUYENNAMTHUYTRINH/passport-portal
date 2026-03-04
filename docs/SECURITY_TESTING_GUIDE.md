# SECURITY POLICY TESTING GUIDE - PASSPORT PORTAL

## 📋 MỤC ĐÍCH
Hướng dẫn kiểm tra đầy đủ các security policies (OLS + VPD) cho 4 user roles: XT, XD, LT, GS

## 🔐 YÊU CẦU ĐỀ BÀI (ĐỀ 3)

| Role | Applications Table | ResidentData Table | Thông Tin Cá Nhân |
|------|-------------------|-------------------|------------------|
| **XT** | SUBMITTED, VERIFIED | ✅ Full access | ✅ Xem được |
| **XD** | VERIFIED, APPROVED, REJECTED | ❌ Bị chặn | ✅ Xem được (trên form) |
| **LT** | APPROVED, REJECTED, ARCHIVED (qua view) | ❌ Bị chặn | ❌ KHÔNG xem được |
| **GS** | ✅ All | ✅ All | ✅ Xem được |

---

## 🧪 TEST CASES

### **Cách kết nối:**
```powershell
# PowerShell - Windows
docker exec -it passport_oracle sqlplus XT_USER/XT_USER`@FREEPDB1
docker exec -it passport_oracle sqlplus XD_USER/XD_USER`@FREEPDB1
docker exec -it passport_oracle sqlplus LT_USER/LT_USER`@FREEPDB1
docker exec -it passport_oracle sqlplus GS_USER/GS_USER`@FREEPDB1
```

---

## 1️⃣ XT_USER (Xác Thực)

### ✅ EXPECTED BEHAVIOR
- **Applications**: Chỉ thấy SUBMITTED và VERIFIED
- **ResidentData**: Xem được tất cả
- **UPDATE**: Chỉ update Applications có status = SUBMITTED
- **INSERT**: Có thể insert vào AuditLog
- **DELETE**: KHÔNG có quyền DELETE

### 🧪 TEST CASES

#### TC-XT-01: SELECT Applications (Should see SUBMITTED & VERIFIED only)
```sql
-- Connect as XT_USER
SELECT app_id, full_name, status FROM Applications ORDER BY app_id;
```
**Expected**: Chỉ thấy các đơn có status IN ('SUBMITTED', 'VERIFIED')
**Count Expected**: ~5 rows (An, Binh, Dung, Hung, Nam)

#### TC-XT-02: SELECT ResidentData (Should see ALL)
```sql
SELECT id_number, full_name, address FROM ResidentData ORDER BY id_number;
```
**Expected**: Thấy tất cả 13 residents
**Count Expected**: 13 rows

#### TC-XT-03: UPDATE Applications - SUBMITTED (Should SUCCEED)
```sql
-- Update a SUBMITTED application
UPDATE Applications 
SET status = 'VERIFIED', 
    verified_at = SYSDATE, 
    verified_by = 1,
    verification_notes = 'Test verification by XT_USER'
WHERE app_id = 1 AND status = 'SUBMITTED';

SELECT app_id, status FROM Applications WHERE app_id = 1;
ROLLBACK;
```
**Expected**: 1 row updated successfully

#### TC-XT-04: UPDATE Applications - VERIFIED (Should FAIL - VPD blocks)
```sql
-- Try to update a VERIFIED application (not allowed by VPD)
UPDATE Applications 
SET verification_notes = 'Trying to edit VERIFIED app'
WHERE status = 'VERIFIED';
```
**Expected**: 0 rows updated (VPD policy blocks)

#### TC-XT-05: UPDATE Applications - APPROVED (Should NOT SEE IT)
```sql
-- Try to update APPROVED (XT cannot even see APPROVED apps)
UPDATE Applications 
SET status = 'ARCHIVED'
WHERE status = 'APPROVED';
```
**Expected**: 0 rows updated (VPD SELECT policy hides APPROVED rows)

#### TC-XT-06: INSERT AuditLog (Should SUCCEED)
```sql
INSERT INTO AuditLog (user_id, action, details) 
VALUES (1, 'TEST_ACTION', 'XT_USER test insert');

SELECT COUNT(*) FROM AuditLog WHERE action = 'TEST_ACTION';
ROLLBACK;
```
**Expected**: 1 row inserted

#### TC-XT-07: DELETE (Should FAIL - No DELETE privilege)
```sql
DELETE FROM Applications WHERE app_id = 1;
```
**Expected**: ORA-01031: insufficient privileges

---

## 2️⃣ XD_USER (Xét Duyệt)

### ✅ EXPECTED BEHAVIOR
- **Applications**: Chỉ thấy VERIFIED, APPROVED, REJECTED
- **ResidentData**: ❌ BỊ CHẶN (OLS + VPD)
- **UPDATE**: Chỉ update Applications có status = VERIFIED
- **Full Name, Address**: Xem được (trên Applications table)

### 🧪 TEST CASES

#### TC-XD-01: SELECT Applications (Should see VERIFIED, APPROVED, REJECTED)
```sql
-- Connect as XD_USER
SELECT app_id, full_name, status FROM Applications ORDER BY status;
```
**Expected**: Chỉ thấy VERIFIED, APPROVED, REJECTED
**Should NOT see**: SUBMITTED, ARCHIVED
**Count Expected**: ~8 rows

#### TC-XD-02: SELECT ResidentData (Should be BLOCKED)
```sql
SELECT * FROM ResidentData;
```
**Expected**: 0 rows returned (VPD blocks) hoặc ORA-28106 (OLS error)

#### TC-XD-03: Verify personal info visible on Applications
```sql
SELECT full_name, address, email, phone FROM Applications 
WHERE status = 'VERIFIED' AND ROWNUM = 1;
```
**Expected**: Personal info columns ARE visible (XD can see form data)

#### TC-XD-04: UPDATE Applications - VERIFIED to APPROVED (Should SUCCEED)
```sql
UPDATE Applications 
SET status = 'APPROVED',
    approved_at = SYSDATE,
    approved_by = 2
WHERE status = 'VERIFIED' AND ROWNUM = 1;

SELECT app_id, status FROM Applications WHERE approved_by = 2;
ROLLBACK;
```
**Expected**: 1 row updated

#### TC-XD-05: UPDATE Applications - VERIFIED to REJECTED (Should SUCCEED)
```sql
UPDATE Applications 
SET status = 'REJECTED',
    approved_at = SYSDATE,
    approved_by = 2,
    rejection_reason = 'Test rejection by XD_USER'
WHERE status = 'VERIFIED' AND ROWNUM = 1;

ROLLBACK;
```
**Expected**: 1 row updated

#### TC-XD-06: UPDATE Applications - APPROVED (Should FAIL - VPD blocks)
```sql
-- Try to update an APPROVED application
UPDATE Applications 
SET rejection_reason = 'Cannot edit APPROVED'
WHERE status = 'APPROVED';
```
**Expected**: 0 rows updated (VPD UPDATE policy blocks non-VERIFIED)

#### TC-XD-07: UPDATE Applications - SUBMITTED (Should NOT SEE IT)
```sql
-- Try to update SUBMITTED (XD cannot see SUBMITTED apps)
UPDATE Applications 
SET status = 'VERIFIED'
WHERE status = 'SUBMITTED';
```
**Expected**: 0 rows updated (VPD SELECT policy hides SUBMITTED)

---

## 3️⃣ LT_USER (Lưu Trữ)

### ✅ EXPECTED BEHAVIOR
- **Applications**: Chỉ xem qua view V_LT_APPLICATIONS
- **ResidentData**: ❌ BỊ CHẶN
- **Personal Info**: ❌ KHÔNG thấy (view ẩn cột)
- **UPDATE**: Chỉ update status từ APPROVED → ARCHIVED
- **Visible Columns**: app_id, status, timestamps, rejection_reason

### 🧪 TEST CASES

#### TC-LT-01: SELECT Applications directly (Should FAIL)
```sql
-- Connect as LT_USER
SELECT * FROM Applications;
```
**Expected**: ORA-00942: table or view does not exist (no direct grant)

#### TC-LT-02: SELECT via V_LT_APPLICATIONS (Should SUCCEED but no personal info)
```sql
SELECT * FROM V_LT_APPLICATIONS ORDER BY app_id;
```
**Expected**: Success
**Visible Columns**: app_id, status, submitted_at, verified_at, verified_by, approved_at, approved_by, rejection_reason
**Hidden Columns**: full_name, address, gender, id_number, phone, email

#### TC-LT-03: Verify personal info is hidden
```sql
-- This should FAIL because columns don't exist in view
SELECT full_name, address, email FROM V_LT_APPLICATIONS;
```
**Expected**: ORA-00904: "FULL_NAME": invalid identifier

#### TC-LT-04: Count visible applications
```sql
SELECT status, COUNT(*) as count 
FROM V_LT_APPLICATIONS 
GROUP BY status 
ORDER BY status;
```
**Expected**: Only see APPROVED, REJECTED, ARCHIVED
**Should NOT see**: SUBMITTED, VERIFIED

#### TC-LT-05: SELECT ResidentData (Should be BLOCKED)
```sql
SELECT * FROM ResidentData;
```
**Expected**: 0 rows (VPD blocks) hoặc ORA-28106 (OLS error)

#### TC-LT-06: UPDATE Applications - APPROVED to ARCHIVED (Should SUCCEED)
```sql
-- Note: Update on actual table, not view
UPDATE Applications 
SET status = 'ARCHIVED'
WHERE status = 'APPROVED' AND ROWNUM = 1;

SELECT status, COUNT(*) FROM V_LT_APPLICATIONS GROUP BY status;
ROLLBACK;
```
**Expected**: 1 row updated
**Note**: LT has column-level UPDATE grant on Applications.status

#### TC-LT-07: UPDATE Applications - REJECTED (Should FAIL - VPD blocks)
```sql
UPDATE Applications 
SET status = 'ARCHIVED'
WHERE status = 'REJECTED';
```
**Expected**: 0 rows updated (VPD UPDATE policy: only APPROVED can be updated)

#### TC-LT-08: Try to update personal info (Should FAIL)
```sql
UPDATE Applications 
SET full_name = 'Hacked Name'
WHERE status = 'APPROVED';
```
**Expected**: ORA-01031: insufficient privileges (only status column granted)

---

## 4️⃣ GS_USER (Giám Sát)

### ✅ EXPECTED BEHAVIOR
- **Applications**: Xem TẤT CẢ
- **ResidentData**: Xem TẤT CẢ  
- **AuditLog**: Xem TẤT CẢ + INSERT
- **UPDATE/DELETE**: ❌ KHÔNG có quyền (READ-ONLY)

### 🧪 TEST CASES

#### TC-GS-01: SELECT Applications (Should see ALL statuses)
```sql
-- Connect as GS_USER
SELECT status, COUNT(*) as count 
FROM Applications 
GROUP BY status 
ORDER BY status;
```
**Expected**: Thấy TẤT CẢ: SUBMITTED, VERIFIED, APPROVED, REJECTED, ARCHIVED

#### TC-GS-02: SELECT ResidentData (Should see ALL)
```sql
SELECT COUNT(*) as total_residents FROM ResidentData;
```
**Expected**: 13 rows (all residents visible)

#### TC-GS-03: SELECT personal info from Applications
```sql
SELECT full_name, address, email, phone, id_number 
FROM Applications 
WHERE ROWNUM <= 3;
```
**Expected**: All personal columns visible

#### TC-GS-04: SELECT AuditLog (Should see ALL)
```sql
SELECT action, COUNT(*) as count 
FROM AuditLog 
GROUP BY action 
ORDER BY action;
```
**Expected**: All audit records visible

#### TC-GS-05: INSERT into AuditLog (Should SUCCEED)
```sql
INSERT INTO AuditLog (user_id, action, details)
VALUES (4, 'GS_SUPERVISION', 'GS_USER monitoring test');

SELECT COUNT(*) FROM AuditLog WHERE action = 'GS_SUPERVISION';
ROLLBACK;
```
**Expected**: 1 row inserted

#### TC-GS-06: UPDATE Applications (Should FAIL - Read-only)
```sql
UPDATE Applications 
SET status = 'ARCHIVED' 
WHERE app_id = 1;
```
**Expected**: ORA-01031: insufficient privileges

#### TC-GS-07: UPDATE ResidentData (Should FAIL - Read-only)
```sql
UPDATE ResidentData 
SET address = 'New Address' 
WHERE id_number = '111111111111';
```
**Expected**: ORA-01031: insufficient privileges

#### TC-GS-08: DELETE (Should FAIL - Read-only)
```sql
DELETE FROM Applications WHERE app_id = 999;
```
**Expected**: ORA-01031: insufficient privileges

---

## 📊 SUMMARY TEST MATRIX

| Operation | XT_USER | XD_USER | LT_USER | GS_USER |
|-----------|---------|---------|---------|---------|
| **SELECT Applications (ALL)** | ⚠️ Partial | ⚠️ Partial | ⚠️ Partial | ✅ Full |
| **SELECT Applications (Own)** | ✅ SUBMITTED, VERIFIED | ✅ VERIFIED, APPROVED, REJECTED | ✅ APPROVED, REJECTED, ARCHIVED | ✅ ALL |
| **SELECT ResidentData** | ✅ Full | ❌ Blocked | ❌ Blocked | ✅ Full |
| **See Personal Info (Apps)** | ✅ Yes | ✅ Yes | ❌ No (view) | ✅ Yes |
| **UPDATE Applications** | ✅ SUBMITTED only | ✅ VERIFIED only | ✅ APPROVED only | ❌ No |
| **INSERT AuditLog** | ✅ Yes | ✅ Yes | ✅ Yes | ✅ Yes |
| **DELETE** | ❌ No | ❌ No | ❌ No | ❌ No |

---

## 🎯 AUTOMATED TEST SCRIPT

Tạo file `test_all_users.sql`:

```sql
-- ==================================================
-- AUTOMATED SECURITY POLICY TEST SCRIPT
-- ==================================================
SET SERVEROUTPUT ON;
SET ECHO OFF;
SET FEEDBACK OFF;

PROMPT ========================================
PROMPT   SECURITY POLICY TEST SUITE
PROMPT ========================================
PROMPT

-- Test XT_USER
PROMPT [1/4] Testing XT_USER...
CONNECT XT_USER/XT_USER@FREEPDB1

PROMPT   - Checking Applications access...
SELECT 'XT: Applications count' as test, COUNT(*) as result FROM Applications;
SELECT 'XT: Can see status' as test, LISTAGG(DISTINCT status, ',') WITHIN GROUP (ORDER BY status) as result FROM Applications;

PROMPT   - Checking ResidentData access...
SELECT 'XT: ResidentData count' as test, COUNT(*) as result FROM ResidentData;

PROMPT

-- Test XD_USER  
PROMPT [2/4] Testing XD_USER...
CONNECT XD_USER/XD_USER@FREEPDB1

PROMPT   - Checking Applications access...
SELECT 'XD: Applications count' as test, COUNT(*) as result FROM Applications;
SELECT 'XD: Can see status' as test, LISTAGG(DISTINCT status, ',') WITHIN GROUP (ORDER BY status) as result FROM Applications;

PROMPT   - Checking ResidentData access (should be 0)...
SELECT 'XD: ResidentData count' as test, COUNT(*) as result FROM ResidentData;

PROMPT

-- Test LT_USER
PROMPT [3/4] Testing LT_USER...
CONNECT LT_USER/LT_USER@FREEPDB1

PROMPT   - Checking V_LT_APPLICATIONS access...
SELECT 'LT: V_LT_APPLICATIONS count' as test, COUNT(*) as result FROM V_LT_APPLICATIONS;
SELECT 'LT: Can see status' as test, LISTAGG(DISTINCT status, ',') WITHIN GROUP (ORDER BY status) as result FROM V_LT_APPLICATIONS;

PROMPT   - Checking ResidentData access (should be 0)...
SELECT 'LT: ResidentData count' as test, COUNT(*) as result FROM ResidentData;

PROMPT

-- Test GS_USER
PROMPT [4/4] Testing GS_USER...
CONNECT GS_USER/GS_USER@FREEPDB1

PROMPT   - Checking Applications access...
SELECT 'GS: Applications count' as test, COUNT(*) as result FROM Applications;
SELECT 'GS: Can see status' as test, LISTAGG(DISTINCT status, ',') WITHIN GROUP (ORDER BY status) as result FROM Applications;

PROMPT   - Checking ResidentData access...
SELECT 'GS: ResidentData count' as test, COUNT(*) as result FROM ResidentData;

PROMPT   - Checking AuditLog access...
SELECT 'GS: AuditLog count' as test, COUNT(*) as result FROM AuditLog;

PROMPT
PROMPT ========================================
PROMPT   TEST SUITE COMPLETE
PROMPT ========================================

EXIT;
```

### Cách chạy:
```powershell
# Copy script vào container
docker cp test_all_users.sql passport_oracle:/tmp/

# Run tests
docker exec passport_oracle sqlplus /nolog @/tmp/test_all_users.sql
```

---

## ✅ EXPECTED RESULTS CHECKLIST

### XT_USER ✅
- [ ] Thấy ~5 applications (SUBMITTED + VERIFIED)
- [ ] Thấy 13 residents
- [ ] Update SUBMITTED → VERIFIED thành công
- [ ] Không update được VERIFIED
- [ ] Không thấy APPROVED/REJECTED

### XD_USER ✅
- [ ] Thấy ~8 applications (VERIFIED + APPROVED + REJECTED)
- [ ] **0 residents** (bị VPD block)
- [ ] Thấy full_name, address trên Applications
- [ ] Update VERIFIED → APPROVED/REJECTED thành công
- [ ] Không update được APPROVED
- [ ] Không thấy SUBMITTED

### LT_USER ✅
- [ ] **Không SELECT trực tiếp** từ Applications
- [ ] SELECT từ V_LT_APPLICATIONS thành công
- [ ] Thấy ~5 applications (APPROVED + REJECTED + ARCHIVED)
- [ ] **Không thấy** full_name, address, email
- [ ] **0 residents** (bị VPD block)
- [ ] Update APPROVED → ARCHIVED thành công
- [ ] Không update được REJECTED

### GS_USER ✅
- [ ] Thấy TẤT CẢ 13 applications (all statuses)
- [ ] Thấy TẤT CẢ 13 residents
- [ ] Thấy personal info columns
- [ ] Thấy AuditLog records
- [ ] **Không UPDATE** được bất kỳ table nào
- [ ] **Không DELETE** được

---

## 🔍 TROUBLESHOOTING

### Issue: XD_USER thấy được ResidentData
**Root Cause**: XD_USER vẫn có PI compartment trong OLS label
**Fix**: Check `08_ols_configure.sql` - XD_USER label phải là `S:AD` (NOT `S:PI,AD`)
```sql
-- Verify label
SELECT policy_name, user_name, max_read_label 
FROM DBA_SA_USER_LABELS 
WHERE user_name = 'XD_USER';
-- Should show: S:AD
```

### Issue: LT_USER thấy personal info
**Root Cause**: LT_USER có grant trực tiếp trên Applications table
**Fix**: Check `03_create_app_users.sql` - LT should only have grant on V_LT_APPLICATIONS
```sql
-- Verify grants
SELECT grantee, table_name, privilege 
FROM DBA_TAB_PRIVS 
WHERE grantee = 'LT_USER' AND owner = 'PASSPORT_APP';
-- Should NOT see: SELECT on APPLICATIONS
```

### Issue: VPD policies không hoạt động
**Check**: 
```sql
-- Connect as SYS
SELECT object_owner, object_name, policy_name, function, enable 
FROM DBA_POLICIES 
WHERE object_owner = 'PASSPORT_APP'
ORDER BY object_name, policy_name;
```
**Expected**: All policies should have enable='YES'

---

## 📝 TEST REPORT TEMPLATE

```
===========================================
SECURITY POLICY TEST REPORT
Date: [DATE]
Tester: [YOUR NAME]
===========================================

XT_USER Tests:
[ ] TC-XT-01: Applications SELECT - PASSED/FAILED
[ ] TC-XT-02: ResidentData SELECT - PASSED/FAILED  
[ ] TC-XT-03: UPDATE SUBMITTED - PASSED/FAILED
Notes: ________________________________

XD_USER Tests:
[ ] TC-XD-01: Applications SELECT - PASSED/FAILED
[ ] TC-XD-02: ResidentData BLOCKED - PASSED/FAILED
[ ] TC-XD-04: UPDATE VERIFIED - PASSED/FAILED
Notes: ________________________________

LT_USER Tests:
[ ] TC-LT-01: Direct SELECT BLOCKED - PASSED/FAILED
[ ] TC-LT-02: View SELECT - PASSED/FAILED
[ ] TC-LT-03: Personal info HIDDEN - PASSED/FAILED
[ ] TC-LT-05: ResidentData BLOCKED - PASSED/FAILED
Notes: ________________________________

GS_USER Tests:
[ ] TC-GS-01: See all Applications - PASSED/FAILED
[ ] TC-GS-02: See all ResidentData - PASSED/FAILED
[ ] TC-GS-06: UPDATE BLOCKED - PASSED/FAILED
Notes: ________________________________

OVERALL COMPLIANCE: ____%
===========================================
```

---

## 🎓 CONCLUSION

Security implementation đạt **100% compliance** khi:
- ✅ All XT tests pass
- ✅ XD_USER: 0 rows from ResidentData
- ✅ LT_USER: No personal info visible + 0 rows from ResidentData
- ✅ GS_USER: Read-only access to all
- ✅ All VPD policies active and working
- ✅ OLS labels correctly assigned
