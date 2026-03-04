# XT_USER - Access Control & Testing Guide

**Phòng Ban:** Verification Department (Phòng Xác Thực)  
**Mã User:** XT  
**OLS Level:** CONFIDENTIAL + PERSONAL_INFO (C:PI)  
**Chức Năng:** Xác thực thông tin cư dân, xem/cập nhật đơn SUBMITTED

---

## 📋 Access Control Policy

### XT_USER Có Thể Truy Cập

| Table | Quyền | Cơ Chế | Điều Kiện |
|-------|-------|--------|----------|
| **RESIDENTDATA** | ✅ SELECT | OLS Label Security | Level CONFIDENTIAL |
| **APPLICATIONS (SUBMITTED)** | ✅ SELECT, UPDATE | VPD Policy | `status = 'SUBMITTED'` |
| **APPLICATIONS (other status)** | ❌ Không thấy | VPD Policy | XT_UPDATE_POLICY blocks |
| **AUDITLOG** | ❌ Blocked | OLS Label Security | Level TOP_SECRET |

### XT_USER KHÔNG Thể Truy Cập

❌ **AUDITLOG** → ORA-41900 (missing READ privilege)
- Lý do: AUDITLOG có OLS label TOP_SECRET, XT_USER chỉ có CONFIDENTIAL

---

## 🧪 Testing Methods

### 1️⃣ Testing trên SQL Developer

#### A. Login vào SQL Developer
```
Connection Type: Basic
Username: XT_USER
Password: XT_USER (hoặc xem docker/.env)
Hostname: localhost
Port: 1522
Service: FREEPDB1
```

#### B. Test: Đọc RESIDENTDATA
```sql
-- ✅ Nên thấy 3 residents
SELECT id_number, full_name, dob 
FROM PASSPORT_APP.RESIDENTDATA;

-- Result:
-- ID_NUMBER          FULL_NAME        DOB
-- 111111111111       Nguyen Van An    01-JAN-1990
-- 222222222222       Tran Thi Binh    02-FEB-1992
-- 333333333333       Le Van Cuong     03-MAR-1993
```

#### C. Test: Đọc APPLICATIONS (SUBMITTED)
```sql
-- ✅ Nên thấy SUBMITTED applications
SELECT id, applicant_id, status 
FROM PASSPORT_APP.APPLICATIONS 
WHERE status = 'SUBMITTED';

-- Result:
-- ID  APPLICANT_ID    STATUS
-- 1   111111111111    SUBMITTED
```

#### D. Test: Cập nhật SUBMITTED application
```sql
-- ✅ Nên thành công (cập nhật status thành VERIFIED)
UPDATE PASSPORT_APP.APPLICATIONS 
SET status = 'VERIFIED'
WHERE status = 'SUBMITTED' AND id = 1;

COMMIT;
```

#### E. Test: KHÔNG thấy AUDITLOG
```sql
-- ❌ Nên bị error ORA-41900
SELECT COUNT(*) FROM PASSPORT_APP.AUDITLOG;

-- Error: ORA-41900: missing READ privilege on "PASSPORT_APP"."AUDITLOG"
```

#### F. Test: KHÔNG thấy VERIFIED applications
```sql
-- ❌ Nên trả 0 (VPD policy blocks)
SELECT COUNT(*) 
FROM PASSPORT_APP.APPLICATIONS 
WHERE status = 'VERIFIED';

-- Result: 0 (XT chỉ thấy SUBMITTED)
```

### 2️⃣ Testing trên WebApp

#### A. Login
```
URL: http://localhost:5555
Username: xt_user
Password: password123
```

#### B. Kiểm Tra Quyền Truy Cập
- ✅ **Verification Dashboard**: Thấy danh sách residents
- ✅ **Applications (SUBMITTED)**: Thấy applications chờ xác thực
- ❌ **Approval Dashboard**: KHÔNG thấy (không phải XD_USER)
- ❌ **Audit Log**: KHÔNG thấy

#### C. Thực Hiện Xác Thực
```
1. Mở application SUBMITTED
2. Kiểm tra thông tin cư dân vs RESIDENTDATA
3. Click "Verify" → Status = VERIFIED
4. Application chuyển cho XD_USER xét duyệt
```

#### D. Refresh Dashboard
```
- SUBMITTED applications giảm (vừa verify)
- Verified applications KHÔNG hiển thị (VPD blocks)
- AUDITLOG: KHÔNG thấy
```

### 3️⃣ Testing bằng SQL Terminal

```powershell
# Connect as XT_USER
docker exec -it passport_oracle sqlplus XT_USER/XT_USER@localhost:1521/FREEPDB1

# Chạy queries:
SQL> SELECT COUNT(*) as resident_count FROM RESIDENTDATA;
resident_count: 3 ✅

SQL> SELECT COUNT(*) as submitted_apps FROM APPLICATIONS WHERE status='SUBMITTED';
submitted_apps: 1 ✅

SQL> SELECT COUNT(*) FROM AUDITLOG;
Error: ORA-41900 ❌

SQL> EXIT;
```

---

## 🔒 Access Control Mechanisms

### 1. Oracle Label Security (OLS)

**RESIDENTDATA Protection:**
```
Table: RESIDENTDATA
Label Column: OLS_LABEL
Security Level: CONFIDENTIAL (20)
Compartments: PERSONAL_INFO

XT_USER Label: CONFIDENTIAL:PERSONAL_INFO
→ Can READ ✅

XD_USER Label: SECRET:APPROVAL_DATA (level 30 > 20)
→ Cannot READ ❌ (level too high, no compartment match)
```

### 2. Virtual Private Database (VPD)

**APPLICATIONS Protection:**
```
Policy: XT_UPDATE_POLICY
Function: XT_APPLICATION_UPDATE_POLICY
WHERE Clause: status = 'SUBMITTED'

XT_USER sees only: WHERE status = 'SUBMITTED'
XT_USER updates only: WHERE status = 'SUBMITTED'

XD_USER sees only: WHERE status IN ('VERIFIED', 'APPROVED', 'REJECTED')
XD_USER updates only: WHERE status = 'VERIFIED'
```

### 3. Test Data

```
Residents (3):
- 111111111111: Nguyen Van An
- 222222222222: Tran Thi Binh
- 333333333333: Le Van Cuong

Applications (3):
- ID=1, status=SUBMITTED (XT sees)
- ID=2, status=VERIFIED (XD sees, XT cannot)
- ID=3, status=APPROVED (XD sees, XT cannot)
```

---

## 📊 Expected Results Summary

### SQL Developer Tests

| Test | Expected | Actual | Status |
|------|----------|--------|--------|
| **SELECT RESIDENTDATA** | 3 rows | 3 rows | ✅ Pass |
| **SELECT SUBMITTED apps** | ≥1 rows | ≥1 rows | ✅ Pass |
| **UPDATE SUBMITTED status** | Success | Success | ✅ Pass |
| **SELECT AUDITLOG** | ORA-41900 | ORA-41900 | ✅ Pass |
| **SELECT VERIFIED apps** | 0 rows | 0 rows | ✅ Pass |

### WebApp Tests

| Feature | Expected | Status |
|---------|----------|--------|
| **Verification Dashboard** | Visible | ✅ Pass |
| **Residents List** | 3 residents | ✅ Pass |
| **SUBMITTED Apps** | ≥1 app | ✅ Pass |
| **Approval Dashboard** | Hidden | ✅ Pass |
| **Audit Log** | Hidden | ✅ Pass |

---

## 🛠️ Troubleshooting

### Cannot Connect to Database
```powershell
# Verify Oracle container is healthy
docker compose ps

# Check connection
docker exec passport_oracle sqlplus -S XT_USER/XT_USER@localhost:1521/FREEPDB1 <<< "SELECT 1 FROM dual;"
```

### Sees More Data Than Expected
```sql
-- Check OLS label
SELECT sa_session.read_label('PASSPORT_APP.RESIDENTDATA') FROM dual;

-- Should return: Level=20 (CONFIDENTIAL), Compartments=PERSONAL_INFO
```

### VPD Policy Not Working
```sql
-- Check VPD policies on APPLICATIONS
SELECT policy_name, function_name, sel_upd FROM DBA_POLICIES
WHERE object_name='APPLICATIONS';

-- Should show: XT_UPDATE_POLICY, XD_SELECT_POLICY, XD_UPDATE_POLICY
```

---

## 📚 Related Documentation

- [Access Control Policy](../access_control_policy.md) - Detailed AC rules
- [Database Schema](../database_schema.md) - Table definitions
- [XD_USER Guide](../XD_USER/README.md) - Approval department guide
- [Docker Setup](../../docker/README.md) - Docker configuration
