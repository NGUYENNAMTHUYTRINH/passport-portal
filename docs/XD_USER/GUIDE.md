# XD_USER - Access Control & Testing Guide

**Phòng Ban:** Approval Department (Phòng Xét Duyệt)  
**Mã User:** XD  
**OLS Level:** SECRET + PERSONAL_INFO + APPROVAL_DATA (S:PI,AD)  
**Chức Năng:** Xét duyệt hồ sơ đã được xác thực

---

## 📋 Access Control Policy

### XD_USER Có Thể Truy Cập

| Table | Quyền | Cơ Chế | Điều Kiện |
|-------|-------|--------|----------|
| **RESIDENTDATA** | ❌ Blocked | OLS Label Security | Level CONFIDENTIAL < SECRET |
| **APPLICATIONS (VERIFIED)** | ✅ SELECT, UPDATE | VPD Policy | `status = 'VERIFIED'` |
| **APPLICATIONS (APPROVED/REJECTED)** | ✅ SELECT | VPD Policy | `status IN ('APPROVED', 'REJECTED')` |
| **APPLICATIONS (SUBMITTED)** | ❌ Không thấy | VPD Policy | XD_SELECT_POLICY blocks |
| **AUDITLOG** | ❌ Blocked | OLS Label Security | Level TOP_SECRET > SECRET |

### XD_USER KHÔNG Thể Truy Cập

❌ **RESIDENTDATA** → ORA-00942 (table does not exist)
- Lý do: OLS blocks access (CONFIDENTIAL level < SECRET level)

❌ **SUBMITTED Applications** → 0 rows
- Lý do: VPD policy filters: `status != 'SUBMITTED'`

❌ **AUDITLOG** → ORA-41900 (missing READ privilege)
- Lý do: AUDITLOG có OLS label TOP_SECRET, XD_USER chỉ có SECRET

---

## 🧪 Testing Methods

### 1️⃣ Testing trên SQL Developer

#### A. Login vào SQL Developer
```
Connection Type: Basic
Username: XD_USER
Password: XD_USER (hoặc xem docker/.env)
Hostname: localhost
Port: 1522
Service: FREEPDB1
```

#### B. Test: KHÔNG thấy RESIDENTDATA
```sql
-- ❌ Nên bị error ORA-00942
SELECT COUNT(*) FROM PASSPORT_APP.RESIDENTDATA;

-- Error: ORA-00942: table or view "PASSPORT_APP"."RESIDENTDATA" does not exist
```

#### C. Test: Đọc VERIFIED applications
```sql
-- ✅ Nên thấy VERIFIED applications
SELECT id, applicant_id, status 
FROM PASSPORT_APP.APPLICATIONS 
WHERE status = 'VERIFIED';

-- Result:
-- ID  APPLICANT_ID    STATUS
-- 2   222222222222    VERIFIED
```

#### D. Test: KHÔNG thấy SUBMITTED applications
```sql
-- ❌ Nên trả 0 (VPD SELECT policy blocks)
SELECT COUNT(*) 
FROM PASSPORT_APP.APPLICATIONS 
WHERE status = 'SUBMITTED';

-- Result: 0
```

#### E. Test: Cập nhật VERIFIED application
```sql
-- ✅ Nên thành công (cập nhật status thành APPROVED)
UPDATE PASSPORT_APP.APPLICATIONS 
SET status = 'APPROVED'
WHERE status = 'VERIFIED' AND id = 2;

COMMIT;
```

#### F. Test: KHÔNG thấy AUDITLOG
```sql
-- ❌ Nên bị error ORA-41900
SELECT COUNT(*) FROM PASSPORT_APP.AUDITLOG;

-- Error: ORA-41900: missing READ privilege on "PASSPORT_APP"."AUDITLOG"
```

#### G. Test: Kiểm tra tất cả applications
```sql
-- ✅ Nên thấy VERIFIED + APPROVED + REJECTED (KHÔNG SUBMITTED)
SELECT status, COUNT(*) as count
FROM PASSPORT_APP.APPLICATIONS
GROUP BY status;

-- Result:
-- STATUS        COUNT
-- VERIFIED      0 (hoặc số lượng nếu có thêm)
-- APPROVED      1
-- REJECTED      0
```

### 2️⃣ Testing trên WebApp

#### A. Login
```
URL: http://localhost:5555
Username: xd_user
Password: password123
```

#### B. Kiểm Tra Quyền Truy Cập
- ❌ **Verification Dashboard**: KHÔNG thấy (không phải XT_USER)
- ❌ **Residents List**: KHÔNG thấy (blocked by OLS)
- ✅ **Approval Dashboard**: Thấy applications chờ xét duyệt
- ✅ **VERIFIED Applications**: Thấy đơn VERIFIED
- ❌ **SUBMITTED Applications**: KHÔNG thấy (blocked by VPD)
- ❌ **Audit Log**: KHÔNG thấy

#### C. Thực Hiện Xét Duyệt
```
1. Mở application VERIFIED
2. Xem chi tiết (KHÔNG thể xem RESIDENTDATA)
3. Click "Approve" hoặc "Reject" → Status = APPROVED/REJECTED
4. Application chuyển sang "Completed"
```

#### D. Refresh Dashboard
```
- VERIFIED applications giảm (vừa approve)
- APPROVED applications tăng
- SUBMITTED applications vẫn KHÔNG thấy
- RESIDENTDATA: KHÔNG truy cập được
```

### 3️⃣ Testing bằng SQL Terminal

```powershell
# Connect as XD_USER
docker exec -it passport_oracle sqlplus XD_USER/XD_USER@localhost:1521/FREEPDB1

# Chạy queries:
SQL> SELECT COUNT(*) as verified_apps FROM APPLICATIONS WHERE status='VERIFIED';
verified_apps: 1 ✅

SQL> SELECT COUNT(*) as submitted_apps FROM APPLICATIONS WHERE status='SUBMITTED';
submitted_apps: 0 ✅ (blocked by VPD)

SQL> SELECT COUNT(*) FROM RESIDENTDATA;
Error: ORA-00942 ✅ (blocked by OLS)

SQL> SELECT COUNT(*) FROM AUDITLOG;
Error: ORA-41900 ✅ (blocked by OLS)

SQL> EXIT;
```

---

## 🔒 Access Control Mechanisms

### 1. Oracle Label Security (OLS) - RESIDENTDATA

**Why XD cannot access RESIDENTDATA:**
```
RESIDENTDATA OLS Label: CONFIDENTIAL (20)
XT_USER Label: CONFIDENTIAL:PI (20) → Can access ✅
XD_USER Label: SECRET:PI,AD (30) → Cannot access ❌

Rule: User level MUST <= Table level
- XD level (30) > RESIDENTDATA level (20) → DENIED ❌
```

### 2. Virtual Private Database (VPD) - APPLICATIONS

**XD_SELECT_POLICY:**
```
Policy: XD_SELECT_POLICY
Function: XD_SELECT_POLICY_FUNC
WHERE Clause: status IN ('VERIFIED', 'APPROVED', 'REJECTED')

XD_USER SELECT sees only: VERIFIED, APPROVED, REJECTED
XD_USER CANNOT see: SUBMITTED
```

**XD_UPDATE_POLICY:**
```
Policy: XD_UPDATE_POLICY
Function: XD_UPDATE_POLICY_FUNC
WHERE Clause: status = 'VERIFIED'

XD_USER UPDATE allowed only: WHERE status = 'VERIFIED'
XD_USER CANNOT update: SUBMITTED, APPROVED, REJECTED
```

### 3. Test Data

```
Applications (3):
- ID=1, status=SUBMITTED (XT sees, XD cannot)
- ID=2, status=VERIFIED (XD sees & can update)
- ID=3, status=APPROVED (XD sees, cannot update)

Residents (3):
- Only accessible to XT_USER via OLS
- XD_USER blocked by OLS label
```

---

## 📊 Expected Results Summary

### SQL Developer Tests

| Test | Expected | Actual | Status |
|------|----------|--------|--------|
| **SELECT RESIDENTDATA** | ORA-00942 | ORA-00942 | ✅ Pass |
| **SELECT SUBMITTED apps** | 0 rows | 0 rows | ✅ Pass |
| **SELECT VERIFIED apps** | ≥1 rows | ≥1 rows | ✅ Pass |
| **UPDATE VERIFIED status** | Success | Success | ✅ Pass |
| **SELECT AUDITLOG** | ORA-41900 | ORA-41900 | ✅ Pass |
| **SELECT All statuses** | VERIFIED/APPROVED/REJECTED only | Same | ✅ Pass |

### WebApp Tests

| Feature | Expected | Status |
|---------|----------|--------|
| **Verification Dashboard** | Hidden | ✅ Pass |
| **Residents List** | Hidden | ✅ Pass |
| **Approval Dashboard** | Visible | ✅ Pass |
| **VERIFIED Apps** | ≥1 app | ✅ Pass |
| **SUBMITTED Apps** | Hidden | ✅ Pass |
| **Audit Log** | Hidden | ✅ Pass |

---

## 🛠️ Troubleshooting

### Cannot Connect to Database
```powershell
# Verify Oracle container is healthy
docker compose ps

# Check connection
docker exec passport_oracle sqlplus -S XD_USER/XD_USER@localhost:1521/FREEPDB1 <<< "SELECT 1 FROM dual;"
```

### Can See SUBMITTED Applications
```sql
-- VPD policy not working properly
-- Verify XD_SELECT_POLICY exists:
SELECT policy_name, function_name FROM DBA_POLICIES
WHERE object_name='APPLICATIONS' AND policy_name='XD_SELECT_POLICY';

-- If missing, re-run setup:
-- docker exec passport_oracle bash /opt/oracle/scripts/setup/00_run_setup.sh
```

### Can See RESIDENTDATA
```sql
-- OLS policy not working
-- Check OLS label on RESIDENTDATA:
SELECT table_name, ols_column, label_tag FROM DBA_OLS_TABLES;

-- Verify XD_USER label:
SELECT username, ols_label FROM DBA_SA_USER_LABELS;
```

### VPD Policy Allows Update on SUBMITTED
```sql
-- XD_UPDATE_POLICY not working
-- Check policy:
SELECT policy_name, function_name FROM DBA_POLICIES
WHERE object_name='APPLICATIONS' AND policy_name='XD_UPDATE_POLICY';

-- Should see: XD_UPDATE_POLICY with WHERE clause "status = 'VERIFIED'"
```

---

## 📚 Related Documentation

- [Access Control Policy](../access_control_policy.md) - Detailed AC rules
- [Database Schema](../database_schema.md) - Table definitions
- [XT_USER Guide](../XT_USER/GUIDE.md) - Verification department guide
- [Docker Setup](../../docker/README.md) - Docker configuration
