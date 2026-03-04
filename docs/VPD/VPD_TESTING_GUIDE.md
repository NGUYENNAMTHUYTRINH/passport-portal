# VPD POLICY TESTING GUIDE - PASSPORT PORTAL

## 📋 TỔNG QUAN

Virtual Private Database (VPD) là một trong những cơ chế bảo mật chính trong hệ thống Passport Portal. Tài liệu này hướng dẫn test chi tiết 7 VPD policies đã được implement.

## 🔐 DANH SÁCH VPD POLICIES

### Applications Table (6 policies)
1. **XT_SELECT_POLICY** - Giới hạn XT_USER chỉ xem SUBMITTED và VERIFIED
2. **XT_UPDATE_POLICY** - Giới hạn XT_USER chỉ update SUBMITTED
3. **XD_SELECT_POLICY** - Giới hạn XD_USER chỉ xem VERIFIED, APPROVED, REJECTED
4. **XD_UPDATE_POLICY** - Giới hạn XD_USER chỉ update VERIFIED
5. **LT_SELECT_POLICY** - Giới hạn LT_USER chỉ xem APPROVED, REJECTED, ARCHIVED
6. **LT_UPDATE_POLICY** - Giới hạn LT_USER chỉ update APPROVED hoặc REJECTED (archive)

### ResidentData Table (1 policy)
7. **RESIDENT_ACCESS_POLICY** - Chặn hoàn toàn XD_USER và LT_USER

---

## 🧪 CÁCH KIỂM TRA VPD POLICIES

### Bước 1: Kiểm tra VPD policies đã được apply
```sql
-- Connect as SYS
docker exec -it passport_oracle sqlplus sys/dangkhoa`@FREEPDB1 as sysdba

-- Query all VPD policies
SELECT 
    object_owner,
    object_name,
    policy_name,
    function,
    sel,
    ins,
    upd,
    del,
    enable
FROM DBA_POLICIES 
WHERE object_owner = 'PASSPORT_APP'
ORDER BY object_name, policy_name;
```

**Expected Output:**
```
OBJECT_OWNER  OBJECT_NAME   POLICY_NAME              FUNCTION                        SEL INS UPD DEL ENABLE
------------- ------------- ------------------------ ------------------------------- --- --- --- --- ------
PASSPORT_APP  APPLICATIONS  LT_SELECT_POLICY         lt_select_policy_func          YES  NO  NO  NO YES
PASSPORT_APP  APPLICATIONS  LT_UPDATE_POLICY         lt_update_policy_func           NO  NO YES  NO YES
PASSPORT_APP  APPLICATIONS  XD_SELECT_POLICY         xd_select_policy_func          YES  NO  NO  NO YES
PASSPORT_APP  APPLICATIONS  XD_UPDATE_POLICY         xd_update_policy_func           NO  NO YES  NO YES
PASSPORT_APP  APPLICATIONS  XT_SELECT_POLICY         xt_select_policy_func          YES  NO  NO  NO YES
PASSPORT_APP  APPLICATIONS  XT_UPDATE_POLICY         xt_application_update_policy    NO  NO YES  NO YES
PASSPORT_APP  RESIDENTDATA  RESIDENT_ACCESS_POLICY   resident_access_policy         YES  NO  NO  NO YES
```

### Bước 2: Xem source code của VPD functions
```sql
-- Xem source code function
SELECT text 
FROM ALL_SOURCE 
WHERE owner = 'PASSPORT_APP' 
  AND name = 'XT_SELECT_POLICY_FUNC'
ORDER BY line;
```

---

## 1️⃣ TEST XT_USER VPD POLICIES

### Policy 1: XT_SELECT_POLICY

**Mục đích**: XT_USER chỉ được xem Applications có status IN ('SUBMITTED', 'VERIFIED')

**Function Code:**
```sql
CREATE OR REPLACE FUNCTION PASSPORT_APP.xt_select_policy_func(
    schema_var IN VARCHAR2,
    table_var  IN VARCHAR2
) RETURN VARCHAR2
AS
    current_user_name VARCHAR2(128);
BEGIN
    current_user_name := SYS_CONTEXT('USERENV', 'SESSION_USER');
    IF current_user_name = 'XT_USER' THEN
        RETURN q'[status IN ('SUBMITTED', 'VERIFIED')]';
    END IF;
    RETURN '1=1';
END;
```

**Test Cases:**

#### TC-VPD-XT-01: Verify chỉ thấy SUBMITTED và VERIFIED
```sql
-- Connect as XT_USER
docker exec -it passport_oracle sqlplus XT_USER/XT_USER`@FREEPDB1

-- Test 1: Count by status
SELECT status, COUNT(*) as count 
FROM Applications 
GROUP BY status 
ORDER BY status;
```
**Expected**: 
- Chỉ thấy 2 status: SUBMITTED, VERIFIED
- KHÔNG thấy: APPROVED, REJECTED, ARCHIVED

#### TC-VPD-XT-02: Verify không thấy APPROVED apps
```sql
-- Try to select APPROVED applications
SELECT app_id, full_name, status 
FROM Applications 
WHERE status = 'APPROVED';
```
**Expected**: 0 rows returned (VPD blocks these rows)

#### TC-VPD-XT-03: Verify thấy SUBMITTED apps
```sql
SELECT app_id, full_name, status 
FROM Applications 
WHERE status = 'SUBMITTED';
```
**Expected**: Thấy các đơn SUBMITTED (ví dụ: Nguyen Van An, Pham Thi Dung, Do Van Hung)

#### TC-VPD-XT-04: Test với subquery
```sql
-- VPD should also apply to subqueries
SELECT COUNT(*) 
FROM (SELECT * FROM Applications);
```
**Expected**: Chỉ count SUBMITTED + VERIFIED rows

---

### Policy 2: XT_UPDATE_POLICY

**Mục đích**: XT_USER chỉ được update Applications có status = 'SUBMITTED'

**Function Code:**
```sql
CREATE OR REPLACE FUNCTION PASSPORT_APP.xt_application_update_policy(
    schema_name IN VARCHAR2,
    table_name  IN VARCHAR2
) RETURN VARCHAR2
AS
    v_user VARCHAR2(100);
BEGIN
    v_user := SYS_CONTEXT('USERENV', 'SESSION_USER');
    IF v_user = 'XT_USER' THEN
        RETURN q'[status = 'SUBMITTED']';
    END IF;
    RETURN '1=1';
END;
```

**Test Cases:**

#### TC-VPD-XT-05: Update SUBMITTED application (Should SUCCEED)
```sql
-- Connect as XT_USER
-- Find a SUBMITTED application
SELECT app_id, status FROM Applications WHERE status = 'SUBMITTED' AND ROWNUM = 1;

-- Try to update it
UPDATE Applications 
SET status = 'VERIFIED',
    verified_at = SYSDATE,
    verified_by = 1,
    verification_notes = 'Verified by XT in VPD test'
WHERE app_id = 1 AND status = 'SUBMITTED';

-- Check result (Oracle PL/SQL)
DECLARE
    v_rows NUMBER := SQL%ROWCOUNT;
BEGIN
    DBMS_OUTPUT.PUT_LINE('Rows updated: ' || v_rows);
END;
/
ROLLBACK;
```
**Expected**: 1 row updated (if app_id 1 is SUBMITTED)

#### TC-VPD-XT-06: Update VERIFIED application (Should FAIL)
```sql
-- Try to update a VERIFIED application
UPDATE Applications 
SET verification_notes = 'Trying to edit VERIFIED app'
WHERE status = 'VERIFIED';
```
**Expected**: 0 rows updated (VPD blocks UPDATE on non-SUBMITTED rows)

#### TC-VPD-XT-07: Bypass attempt with OR condition
```sql
-- Try to bypass VPD with OR
UPDATE Applications 
SET status = 'VERIFIED'
WHERE status = 'SUBMITTED' OR status = 'VERIFIED';
```
**Expected**: Chỉ SUBMITTED rows được update (VPD vẫn chặn VERIFIED)

---

## 2️⃣ TEST XD_USER VPD POLICIES

### Policy 3: XD_SELECT_POLICY

**Mục đích**: XD_USER chỉ được xem Applications có status IN ('VERIFIED', 'APPROVED', 'REJECTED')

**Test Cases:**

#### TC-VPD-XD-01: Verify chỉ thấy VERIFIED, APPROVED, REJECTED
```sql
-- Connect as XD_USER
docker exec -it passport_oracle sqlplus XD_USER/XD_USER`@FREEPDB1

SELECT status, COUNT(*) as count 
FROM Applications 
GROUP BY status 
ORDER BY status;
```
**Expected**: 
- Thấy: APPROVED, REJECTED, VERIFIED
- KHÔNG thấy: SUBMITTED, ARCHIVED

#### TC-VPD-XD-02: Try to see SUBMITTED apps
```sql
SELECT app_id, full_name, status 
FROM Applications 
WHERE status = 'SUBMITTED';
```
**Expected**: 0 rows (VPD blocks SUBMITTED for XD_USER)

#### TC-VPD-XD-03: Try to see ARCHIVED apps
```sql
SELECT app_id, full_name, status 
FROM Applications 
WHERE status = 'ARCHIVED';
```
**Expected**: 0 rows (VPD blocks ARCHIVED for XD_USER)

#### TC-VPD-XD-04: Verify thấy personal info
```sql
-- XD should be able to see personal info on visible apps
SELECT full_name, address, email, phone, id_number 
FROM Applications 
WHERE status = 'VERIFIED' 
AND ROWNUM = 1;
```
**Expected**: All columns visible (VPD doesn't hide columns, just rows)

---

### Policy 4: XD_UPDATE_POLICY

**Mục đích**: XD_USER chỉ được update Applications có status = 'VERIFIED'

**Test Cases:**

#### TC-VPD-XD-05: Update VERIFIED to APPROVED (Should SUCCEED)
```sql
-- Connect as XD_USER
-- Find a VERIFIED application
SELECT app_id FROM Applications WHERE status = 'VERIFIED' AND ROWNUM = 1;

UPDATE Applications 
SET status = 'APPROVED',
    approved_at = SYSDATE,
    approved_by = 2
WHERE status = 'VERIFIED' AND ROWNUM = 1;

-- Check result
DECLARE
    v_rows NUMBER := SQL%ROWCOUNT;
BEGIN
    DBMS_OUTPUT.PUT_LINE('Rows updated: ' || v_rows);
END;
/
ROLLBACK;
```
**Expected**: 1 row updated

#### TC-VPD-XD-06: Update VERIFIED to REJECTED (Should SUCCEED)
```sql
UPDATE Applications 
SET status = 'REJECTED',
    approved_at = SYSDATE,
    approved_by = 2,
    rejection_reason = 'Test rejection in VPD test'
WHERE status = 'VERIFIED' AND ROWNUM = 1;

ROLLBACK;
```
**Expected**: 1 row updated

#### TC-VPD-XD-07: Try to update APPROVED (Should FAIL)
```sql
-- XD can SEE APPROVED but cannot UPDATE it
UPDATE Applications 
SET rejection_reason = 'Trying to modify APPROVED app'
WHERE status = 'APPROVED';
```
**Expected**: 0 rows updated (VPD UPDATE policy blocks)

#### TC-VPD-XD-08: Try to update REJECTED (Should FAIL)
```sql
UPDATE Applications 
SET rejection_reason = 'Trying to modify REJECTED app'
WHERE status = 'REJECTED';
```
**Expected**: 0 rows updated

---

## 3️⃣ TEST LT_USER VPD POLICIES

### Policy 5: LT_SELECT_POLICY

**Mục đích**: LT_USER chỉ được xem Applications có status IN ('APPROVED', 'REJECTED', 'ARCHIVED')

**Test Cases:**

#### TC-VPD-LT-01: Verify chỉ thấy APPROVED, REJECTED (và ARCHIVED nếu có)
```sql
-- Connect as LT_USER
docker exec -it passport_oracle sqlplus LT_USER/LT_USER`@FREEPDB1

-- LT queries Applications table directly (has SELECT grant)
-- VPD LT_SELECT_POLICY filters rows automatically
SELECT status, COUNT(*) as count 
FROM Applications 
GROUP BY status 
ORDER BY status;
```
**Expected**: 
- Thấy: APPROVED, REJECTED (currently no ARCHIVED status in DB)
- KHÔNG thấy: SUBMITTED, VERIFIED

**Note**: No rows with status='ARCHIVED' because LT only sets archived_at column, not status

#### TC-VPD-LT-02: Try to see SUBMITTED apps
```sql
-- LT has SELECT grant, but VPD blocks SUBMITTED rows
SELECT COUNT(*) FROM Applications 
WHERE status = 'SUBMITTED';
```
**Expected**: 0 rows (VPD LT_SELECT_POLICY blocks)

#### TC-VPD-LT-03: Try to see VERIFIED apps  
```sql
SELECT COUNT(*) FROM Applications 
WHERE status = 'VERIFIED';
```
**Expected**: 0 rows (VPD blocks)

---

### Policy 6: LT_UPDATE_POLICY

**Mục đích**: LT_USER chỉ được update Applications có status IN ('APPROVED', 'REJECTED')

**Approach**: LT_USER có SELECT grant và column-level UPDATE grant (chỉ archived_at), không cần stored procedure

**⚠️ IMPORTANT - Archiving Behavior:**
- LT_USER chỉ có UPDATE grant trên cột `archived_at`
- KHÔNG có quyền sửa cột `status`
- Khi "archive", LT set `archived_at = SYSDATE`
- Status vẫn là 'APPROVED' hoặc 'REJECTED' (KHÔNG đổi thành 'ARCHIVED')
- Web UI hiển thị "Archived" dựa vào `archived_at IS NOT NULL`

**Test Cases:**

#### TC-VPD-LT-04: Update APPROVED to ARCHIVED (Should SUCCEED)
```sql
-- Connect as LT_USER
docker exec -it passport_oracle sqlplus LT_USER/LT_USER`@FREEPDB1

-- Find an APPROVED application
SELECT app_id, status, archived_at 
FROM Applications 
WHERE status = 'APPROVED' AND ROWNUM = 1;

-- Archive directly (LT now has SELECT and UPDATE grants)
UPDATE Applications 
SET archived_at = SYSDATE
WHERE status = 'APPROVED' AND ROWNUM = 1;
-- Note: chỉ update archived_at, không update status
-- Status sẽ được update bởi trigger hoặc application logic

ROLLBACK;
```
**Expected**: 1 row updated (VPD allows APPROVED rows)

---

#### TC-VPD-LT-05: Update REJECTED to ARCHIVED (Should SUCCEED)
```sql
-- LT can also archive REJECTED applications
SELECT app_id, status, archived_at 
FROM Applications 
WHERE status = 'REJECTED' AND ROWNUM = 1;

UPDATE Applications 
SET archived_at = SYSDATE
WHERE status = 'REJECTED' AND ROWNUM = 1;

ROLLBACK;
```
**Expected**: 1 row updated (VPD policy updated to allow APPROVED and REJECTED)

---

#### TC-VPD-LT-06: Try to UPDATE VERIFIED (Should FAIL - VPD blocks)
```sql
-- LT should NOT be able to update VERIFIED (VPD blocks)
UPDATE Applications 
SET archived_at = SYSDATE
WHERE status = 'VERIFIED';
```
**Expected**: 0 rows updated (VPD policy blocks non-APPROVED/REJECTED statuses)

---

#### TC-VPD-LT-07: Try to UPDATE other columns (Should FAIL - Grant blocks)
```sql
-- LT only has UPDATE grant on archived_at column
UPDATE Applications 
SET status = 'ARCHIVED', 
    archived_at = SYSDATE
WHERE status = 'APPROVED';
```
**Expected**: ORA-01031: insufficient privileges (column-level grant violation)

---

#### TC-VPD-LT-08: Verify SELECT works but returns filtered data
```sql
-- LT has SELECT grant, but VPD filters rows
SELECT status, COUNT(*) 
FROM Applications 
GROUP BY status 
ORDER BY status;
```
**Expected**: Only see APPROVED, REJECTED, ARCHIVED (VPD LT_SELECT_POLICY filters)

---

#### TC-VPD-LT-09: Verify cannot see ARCHIVED rows for UPDATE
```sql
-- LT can SEE ARCHIVED but cannot UPDATE them
UPDATE Applications 
SET archived_at = SYSDATE
WHERE status = 'ARCHIVED';
```
**Expected**: 0 rows updated (VPD LT_UPDATE_POLICY only allows APPROVED, REJECTED)

**Summary**: 
- ✅ LT has SELECT grant (filtered by VPD LT_SELECT_POLICY)
- ✅ LT has UPDATE (archived_at) grant (filtered by VPD LT_UPDATE_POLICY)
- ✅ VPD LT_UPDATE_POLICY predicate: `status IN ('APPROVED', 'REJECTED')`
- ✅ Column-level grant ensures LT cannot modify other columns

---

## 4️⃣ TEST RESIDENT_ACCESS_POLICY

### Policy 7: RESIDENT_ACCESS_POLICY

**Mục đích**: Chặn hoàn toàn XD_USER và LT_USER từ ResidentData table

**Function Code:**
```sql
CREATE OR REPLACE FUNCTION PASSPORT_APP.resident_access_policy(
    schema_var IN VARCHAR2,
    table_var  IN VARCHAR2
) RETURN VARCHAR2
AS
    current_user VARCHAR2(128);
BEGIN
    current_user := SYS_CONTEXT('USERENV', 'SESSION_USER');
    
    -- Block XD_USER and LT_USER completely
    IF current_user IN ('XD_USER', 'LT_USER') THEN
        RETURN '1=0';  -- No rows visible
    END IF;
    
    -- XT_USER, GS_USER, PASSPORT_APP get full access
    RETURN '1=1';
END;
```

**Test Cases:**

#### TC-VPD-RES-01: XT_USER can see ResidentData (Should SUCCEED)
```sql
-- Connect as XT_USER
docker exec -it passport_oracle sqlplus XT_USER/XT_USER`@FREEPDB1

SELECT COUNT(*) as total_residents FROM ResidentData;
```
**Expected**: 13 rows (all residents visible)

#### TC-VPD-RES-02: XD_USER CANNOT see ResidentData (Should be BLOCKED)
```sql
-- Connect as XD_USER
docker exec -it passport_oracle sqlplus XD_USER/XD_USER`@FREEPDB1

SELECT COUNT(*) as total_residents FROM ResidentData;
```
**Expected**: 0 rows (VPD returns '1=0' predicate)

#### TC-VPD-RES-03: XD try specific query (Should be BLOCKED)
```sql
SELECT * FROM ResidentData WHERE id_number = '111111111111';
```
**Expected**: 0 rows

#### TC-VPD-RES-04: XD try with JOIN (Should be BLOCKED)
```sql
-- Even with JOIN, VPD applies
SELECT a.full_name, r.address 
FROM Applications a 
LEFT JOIN ResidentData r ON a.id_number = r.id_number
WHERE a.status = 'VERIFIED';
```
**Expected**: Applications data visible, but r.address will be NULL (no ResidentData rows)

#### TC-VPD-RES-05: LT_USER CANNOT see ResidentData (Should be BLOCKED)
```sql
-- Connect as LT_USER
docker exec -it passport_oracle sqlplus LT_USER/LT_USER`@FREEPDB1

SELECT COUNT(*) as total_residents FROM ResidentData;
```
**Expected**: 0 rows

#### TC-VPD-RES-06: GS_USER can see ResidentData (Should SUCCEED)
```sql
-- Connect as GS_USER
docker exec -it passport_oracle sqlplus GS_USER/GS_USER`@FREEPDB1

SELECT COUNT(*) as total_residents FROM ResidentData;
```
**Expected**: 13 rows (all residents visible)

---

## 🔍 COMPREHENSIVE VPD TESTING SCENARIOS

### Scenario 1: Cross-User Data Visibility Test

```sql
-- Run this script to compare what each user can see

-- As SYS, create temp table to store results
CREATE GLOBAL TEMPORARY TABLE vpd_test_results (
    test_user VARCHAR2(20),
    table_name VARCHAR2(50),
    visible_rows NUMBER
) ON COMMIT PRESERVE ROWS;

-- Test XT_USER
CONNECT XT_USER/XT_USER@FREEPDB1
INSERT INTO vpd_test_results VALUES ('XT_USER', 'Applications', (SELECT COUNT(*) FROM Applications));
INSERT INTO vpd_test_results VALUES ('XT_USER', 'ResidentData', (SELECT COUNT(*) FROM ResidentData));

-- Test XD_USER
CONNECT XD_USER/XD_USER@FREEPDB1
INSERT INTO vpd_test_results VALUES ('XD_USER', 'Applications', (SELECT COUNT(*) FROM Applications));
INSERT INTO vpd_test_results VALUES ('XD_USER', 'ResidentData', (SELECT COUNT(*) FROM ResidentData));

-- Test LT_USER
CONNECT LT_USER/LT_USER@FREEPDB1
INSERT INTO vpd_test_results VALUES ('LT_USER', 'Applications', (SELECT COUNT(*) FROM Applications));
INSERT INTO vpd_test_results VALUES ('LT_USER', 'ResidentData', (SELECT COUNT(*) FROM ResidentData));

-- Test GS_USER
CONNECT GS_USER/GS_USER@FREEPDB1
INSERT INTO vpd_test_results VALUES ('GS_USER', 'Applications', (SELECT COUNT(*) FROM Applications));
INSERT INTO vpd_test_results VALUES ('GS_USER', 'ResidentData', (SELECT COUNT(*) FROM ResidentData));

-- View results
SELECT * FROM vpd_test_results ORDER BY table_name, test_user;
```

**Expected Results:**
```
TEST_USER  TABLE_NAME    VISIBLE_ROWS
---------- ------------- ------------
XT_USER    Applications  5-6          (SUBMITTED + VERIFIED)
XD_USER    Applications  7-8          (VERIFIED + APPROVED + REJECTED)
LT_USER    Applications  5-6          (APPROVED + REJECTED + ARCHIVED)
GS_USER    Applications  13           (ALL)
XT_USER    ResidentData  13           (ALL)
XD_USER    ResidentData  0            (BLOCKED by VPD)
LT_USER    ResidentData  0            (BLOCKED by VPD)
GS_USER    ResidentData  13           (ALL)
```

---

### Scenario 2: Performance Test - VPD Overhead

```sql
-- Test VPD performance impact
SET TIMING ON;

-- As GS_USER (no VPD restrictions)
CONNECT GS_USER/GS_USER@FREEPDB1
SELECT COUNT(*) FROM Applications;  -- Baseline

-- As XT_USER (with VPD)
CONNECT XT_USER/XT_USER@FREEPDB1
SELECT COUNT(*) FROM Applications;  -- Should be similar time

-- Check execution plan
EXPLAIN PLAN FOR SELECT * FROM Applications;
SELECT * FROM TABLE(DBMS_XPLAN.DISPLAY);
```

**Expected**: VPD predicate should appear in execution plan

---

### Scenario 3: Audit VPD Policy Execution

```sql
-- Enable SQL trace to see VPD predicates
ALTER SESSION SET SQL_TRACE = TRUE;

SELECT * FROM Applications WHERE ROWNUM <= 5;

ALTER SESSION SET SQL_TRACE = FALSE;

-- Check trace file for predicate pushdown
-- Should see: WHERE (status IN ('SUBMITTED', 'VERIFIED')) AND ROWNUM <= 5
```

---

## 📊 VPD TEST RESULTS CHECKLIST

### Applications Table VPD

#### XT_USER
- [ ] SELECT: Chỉ thấy SUBMITTED, VERIFIED (không thấy APPROVED, REJECTED, ARCHIVED)
- [ ] UPDATE: Chỉ update được SUBMITTED rows
- [ ] UPDATE: Không update được VERIFIED, APPROVED rows
- [ ] Subquery: VPD applies to subqueries

#### XD_USER
- [ ] SELECT: Chỉ thấy VERIFIED, APPROVED, REJECTED (không thấy SUBMITTED, ARCHIVED)
- [ ] UPDATE: Chỉ update được VERIFIED rows
- [ ] UPDATE: Không update được APPROVED, REJECTED rows
- [ ] Personal info: Vẫn thấy được trên visible rows

#### LT_USER
- [ ] SELECT: Chỉ thấy APPROVED, REJECTED, ARCHIVED (không thấy SUBMITTED, VERIFIED)
- [ ] UPDATE: Có thể update APPROVED và REJECTED rows (archive)
- [ ] UPDATE: Không update được SUBMITTED, VERIFIED, ARCHIVED rows
- [ ] Column Grant: Chỉ update được cột archived_at, không sửa được status
- [ ] SELECT grant: Có full SELECT nhưng VPD filter rows

### ResidentData Table VPD

#### XT_USER
- [ ] SELECT: Thấy tất cả 13 residents
- [ ] JOIN: JOIN với Applications thành công

#### XD_USER
- [ ] SELECT: 0 rows (bị VPD block)
- [ ] Direct query: 0 rows
- [ ] JOIN: Applications visible but no ResidentData

#### LT_USER
- [ ] SELECT: 0 rows (bị VPD block)
- [ ] All queries: Return 0 rows

#### GS_USER
- [ ] SELECT: Thấy tất cả 13 residents
- [ ] Full access: No restrictions

---

## 🔧 TROUBLESHOOTING

### Issue 1: VPD policy không apply
**Symptom**: User thấy được data không nên thấy

**Debug Steps:**
```sql
-- Check if policy is enabled
SELECT object_name, policy_name, enable 
FROM DBA_POLICIES 
WHERE object_owner = 'PASSPORT_APP' 
  AND policy_name = 'XT_SELECT_POLICY';

-- If ENABLE = 'NO', enable it
BEGIN
    DBMS_RLS.ENABLE_POLICY(
        object_schema => 'PASSPORT_APP',
        object_name   => 'APPLICATIONS',
        policy_name   => 'XT_SELECT_POLICY',
        enable        => TRUE
    );
END;
/
```

### Issue 2: VPD function returns wrong predicate
**Symptom**: User thấy quá nhiều hoặc quá ít data

**Debug Steps:**
```sql
-- Test function directly
SELECT PASSPORT_APP.xt_select_policy_func('PASSPORT_APP', 'APPLICATIONS') 
FROM DUAL;

-- Should return: status IN ('SUBMITTED', 'VERIFIED') for XT_USER
-- Should return: 1=1 for other users
```

### Issue 3: Performance issues
**Symptom**: Queries chậm sau khi apply VPD

**Debug Steps:**
```sql
-- Check if predicate can use index
EXPLAIN PLAN FOR 
SELECT * FROM Applications WHERE status = 'SUBMITTED';

-- Consider adding index on status
CREATE INDEX idx_applications_status ON PASSPORT_APP.Applications(status);
```

---

## 📈 AUTOMATED VPD TEST SCRIPT

Tạo file `vpd_automated_test.sql`:

```sql
SET SERVEROUTPUT ON;
SET VERIFY OFF;
WHENEVER SQLERROR CONTINUE;

PROMPT ================================================
PROMPT    VPD POLICY AUTOMATED TEST SUITE
PROMPT ================================================
PROMPT

DEFINE total_tests=0
DEFINE passed_tests=0

-- Test 1: XT can see SUBMITTED
PROMPT [Test 1/12] XT_USER can see SUBMITTED applications...
CONNECT XT_USER/XT_USER@FREEPDB1
DECLARE
    v_count NUMBER;
BEGIN
    SELECT COUNT(*) INTO v_count FROM Applications WHERE status = 'SUBMITTED';
    IF v_count > 0 THEN
        DBMS_OUTPUT.PUT_LINE('   PASS - XT sees ' || v_count || ' SUBMITTED apps');
    ELSE
        DBMS_OUTPUT.PUT_LINE('   FAIL - XT should see SUBMITTED apps');
    END IF;
END;
/

-- Test 2: XT cannot see APPROVED
PROMPT [Test 2/12] XT_USER cannot see APPROVED applications...
DECLARE
    v_count NUMBER;
BEGIN
    SELECT COUNT(*) INTO v_count FROM Applications WHERE status = 'APPROVED';
    IF v_count = 0 THEN
        DBMS_OUTPUT.PUT_LINE('   PASS - XT correctly blocked from APPROVED');
    ELSE
        DBMS_OUTPUT.PUT_LINE('   FAIL - XT should NOT see APPROVED apps');
    END IF;
END;
/

-- Test 3: XD cannot see SUBMITTED
PROMPT [Test 3/12] XD_USER cannot see SUBMITTED applications...
CONNECT XD_USER/XD_USER@FREEPDB1
DECLARE
    v_count NUMBER;
BEGIN
    SELECT COUNT(*) INTO v_count FROM Applications WHERE status = 'SUBMITTED';
    IF v_count = 0 THEN
        DBMS_OUTPUT.PUT_LINE('   PASS - XD correctly blocked from SUBMITTED');
    ELSE
        DBMS_OUTPUT.PUT_LINE('   FAIL - XD should NOT see SUBMITTED apps');
    END IF;
END;
/

-- Test 4: XD can see VERIFIED
PROMPT [Test 4/12] XD_USER can see VERIFIED applications...
DECLARE
    v_count NUMBER;
BEGIN
    SELECT COUNT(*) INTO v_count FROM Applications WHERE status = 'VERIFIED';
    IF v_count > 0 THEN
        DBMS_OUTPUT.PUT_LINE('   PASS - XD sees ' || v_count || ' VERIFIED apps');
    ELSE
        DBMS_OUTPUT.PUT_LINE('   FAIL - XD should see VERIFIED apps');
    END IF;
END;
/

-- Test 5: XD CANNOT see ResidentData
PROMPT [Test 5/12] XD_USER CANNOT access ResidentData...
DECLARE
    v_count NUMBER;
BEGIN
    SELECT COUNT(*) INTO v_count FROM ResidentData;
    IF v_count = 0 THEN
        DBMS_OUTPUT.PUT_LINE('   PASS - XD correctly blocked from ResidentData');
    ELSE
        DBMS_OUTPUT.PUT_LINE('   FAIL - XD should be BLOCKED from ResidentData, saw ' || v_count || ' rows');
    END IF;
END;
/

-- Test 6: LT cannot see SUBMITTED
PROMPT [Test 6/12] LT_USER cannot see SUBMITTED applications...
CONNECT LT_USER/LT_USER@FREEPDB1
DECLARE
    v_count NUMBER;
BEGIN
    SELECT COUNT(*) INTO v_count FROM Applications WHERE status = 'SUBMITTED';
    IF v_count = 0 THEN
        DBMS_OUTPUT.PUT_LINE('   PASS - LT correctly blocked from SUBMITTED');
    ELSE
        DBMS_OUTPUT.PUT_LINE('   FAIL - LT should NOT see SUBMITTED apps');
    END IF;
END;
/

-- Test 7: LT can see APPROVED
PROMPT [Test 7/12] LT_USER can see APPROVED applications...
DECLARE
    v_count NUMBER;
BEGIN
    SELECT COUNT(*) INTO v_count FROM Applications WHERE status = 'APPROVED';
    IF v_count > 0 THEN
        DBMS_OUTPUT.PUT_LINE('   PASS - LT sees ' || v_count || ' APPROVED apps');
    ELSE
        DBMS_OUTPUT.PUT_LINE('   FAIL - LT should see APPROVED apps');
    END IF;
END;
/

-- Test 8: LT CANNOT see ResidentData
PROMPT [Test 8/12] LT_USER CANNOT access ResidentData...
DECLARE
    v_count NUMBER;
BEGIN
    SELECT COUNT(*) INTO v_count FROM ResidentData;
    IF v_count = 0 THEN
        DBMS_OUTPUT.PUT_LINE('   PASS - LT correctly blocked from ResidentData');
    ELSE
        DBMS_OUTPUT.PUT_LINE('   FAIL - LT should be BLOCKED from ResidentData, saw ' || v_count || ' rows');
    END IF;
END;
/

-- Test 9: GS can see ALL applications
PROMPT [Test 9/12] GS_USER can see ALL applications...
CONNECT GS_USER/GS_USER@FREEPDB1
DECLARE
    v_count NUMBER;
    v_statuses NUMBER;
BEGIN
    SELECT COUNT(*) INTO v_count FROM Applications;
    SELECT COUNT(DISTINCT status) INTO v_statuses FROM Applications;
    IF v_count >= 13 AND v_statuses >= 4 THEN
        DBMS_OUTPUT.PUT_LINE('   PASS - GS sees all ' || v_count || ' apps with ' || v_statuses || ' statuses');
    ELSE
        DBMS_OUTPUT.PUT_LINE('   FAIL - GS should see ALL applications');
    END IF;
END;
/

-- Test 10: GS can see ALL ResidentData
PROMPT [Test 10/12] GS_USER can see ALL ResidentData...
DECLARE
    v_count NUMBER;
BEGIN
    SELECT COUNT(*) INTO v_count FROM ResidentData;
    IF v_count = 13 THEN
        DBMS_OUTPUT.PUT_LINE('   PASS - GS sees all 13 residents');
    ELSE
        DBMS_OUTPUT.PUT_LINE('   FAIL - GS should see 13 residents, saw ' || v_count);
    END IF;
END;
/

PROMPT
PROMPT ================================================
PROMPT    VPD TEST SUITE COMPLETE
PROMPT ================================================

EXIT;
```

**Cách chạy:**
```powershell
docker cp vpd_automated_test.sql passport_oracle:/tmp/
docker exec passport_oracle sqlplus /nolog @/tmp/vpd_automated_test.sql
```

---

## ✅ CONCLUSION

VPD policies hoạt động đúng khi:
1. ✅ 7/7 policies đều enabled
2. ✅ Mỗi user chỉ thấy đúng data theo role
3. ✅ UPDATE policies chặn correct rows
4. ✅ ResidentData bị chặn cho XD và LT
5. ✅ GS_USER không bị ảnh hưởng (full access)
6. ✅ Performance acceptable (execution plan shows predicate pushdown)

**Khi tất cả test PASS** → VPD implementation đạt 100% compliance!
