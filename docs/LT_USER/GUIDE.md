# LT_USER Guide - Storage Department

## 📋 Overview

**Department:** Storage Department (Lưu Trữ)  
**Oracle User:** `LT_USER`  
**Password:** `LT_USER` (development) / secure password (production)  
**OLS Level:** `UNCLASSIFIED (UC)` - Lowest clearance level  
**Responsibilities:** Issue and store passports for approved applications

---

## 🔒 Security Configuration

### OLS (Oracle Label Security)

```
Max Read Label: UC (UNCLASSIFIED, Level 10)
Max Write Label: UC
Compartments: None
```

**Access Rules:**
- ✅ Can see data labeled `UC` (UNCLASSIFIED)
- ❌ Cannot see `C` (CONFIDENTIAL) - ResidentData blocked
- ❌ Cannot see `S` (SECRET) - XD approval data blocked
- ❌ Cannot see `TS` (TOP_SECRET) - Audit logs blocked

### VPD (Virtual Private Database)

#### LT_SELECT_POLICY
```sql
-- Function: PASSPORT_APP.lt_select_policy_func
-- Applied to: PASSPORT_APP.APPLICATIONS (SELECT)
-- Filter: status IN ('APPROVED', 'REJECTED', 'ARCHIVED')
```

**Effect:** LT_USER can only view applications that have been finalized:
- ✅ APPROVED - Ready for passport issuance
- ✅ REJECTED - Denied applications (for record)
- ✅ ARCHIVED - Processed applications
- ❌ SUBMITTED - In verification (hidden)
- ❌ VERIFIED - Pending approval (hidden)

#### LT_UPDATE_POLICY
```sql
-- Function: PASSPORT_APP.lt_update_policy_func
-- Applied to: PASSPORT_APP.APPLICATIONS (UPDATE)
-- Filter: status = 'APPROVED'
```

**Effect:** LT_USER can only update APPROVED applications:
- ✅ Change `APPROVED` → `ARCHIVED` after issuing passport
- ❌ Cannot modify SUBMITTED, VERIFIED, REJECTED, or already ARCHIVED

---

## 🛠️ Database Operations

### Direct SQL Access

```powershell
# Connect via Docker
docker exec -it passport_oracle sqlplus LT_USER/LT_USER@localhost:1521/FREEPDB1

# Connect via SQLcl
sql LT_USER/LT_USER@localhost:1521/FREEPDB1
```

### Common Queries

#### 1. View APPROVED Applications
```sql
-- See all applications ready for passport issuance
SELECT app_id, id_number, status, approved_at
FROM PASSPORT_APP.APPLICATIONS
WHERE status = 'APPROVED'
ORDER BY approved_at;
```

#### 2. Issue Passport (Update to ARCHIVED)
```sql
-- After issuing passport, archive the application
UPDATE PASSPORT_APP.APPLICATIONS
SET status = 'ARCHIVED',
    updated_at = SYSTIMESTAMP
WHERE app_id = :application_id
  AND status = 'APPROVED';

COMMIT;
```

#### 3. Archive Rejected Application
```sql
-- Archive rejected application for record keeping
UPDATE PASSPORT_APP.APPLICATIONS
SET status = 'ARCHIVED',
    updated_at = SYSTIMESTAMP
WHERE app_id = :application_id
  AND status = 'REJECTED';

COMMIT;
```

#### 4. View Rejected Applications
```sql
-- Check rejected applications for records (without rejection reason)
SELECT app_id, id_number, status, rejected_at
FROM PASSPORT_APP.APPLICATIONS
WHERE status = 'REJECTED'
ORDER BY rejected_at DESC;

-- Note: rejection_reason field is NOT visible to LT users for security
```

---

## 🔍 What LT_USER Can and Cannot Do

### ✅ Allowed Operations

| Operation | Target | Explanation |
|-----------|--------|-------------|
| SELECT | APPROVED applications | View applications ready for passport issuance |
| SELECT | REJECTED applications | View denied applications for record keeping (without rejection reason) |
| SELECT | ARCHIVED applications | View already processed applications |
| UPDATE | APPROVED → ARCHIVED | Mark application as completed after issuing passport |
| UPDATE | REJECTED → ARCHIVED | Archive rejected applications for record keeping |
| INSERT | AUDITLOG | Log passport issuance and archival activities |

### ❌ Blocked Operations

| Operation | Target | Reason | Error |
|-----------|--------|--------|-------|
| SELECT | RESIDENTDATA | OLS blocks (UC < CONFIDENTIAL) | ORA-00942 or ORA-41900 |
| SELECT | SUBMITTED apps | VPD filter excludes | Returns 0 rows |
| SELECT | VERIFIED apps | VPD filter excludes | Returns 0 rows |
| SELECT | AUDITLOG | OLS blocks (UC < TOP_SECRET) | ORA-41900 |
| UPDATE | SUBMITTED apps | VPD policy blocks | 0 rows updated |
| UPDATE | VERIFIED apps | VPD policy blocks | 0 rows updated |
| SELECT | Rejection reasons | Security/Privacy protection | Field not returned in API |
| DELETE | Any table | No DELETE privilege | ORA-01031 |

---

## 🧪 Testing Access Control

### Run SQL Tests

```powershell
# Copy test file to container
docker cp test/sql/test_lt_gs_access.sql passport_oracle:/tmp/

# Run LT & GS test suite
docker exec passport_oracle sqlplus /nolog @/tmp/test_lt_gs_access.sql
```

**Expected Results:**
- ✅ Test 4.1: LT sees only APPROVED/REJECTED/ARCHIVED apps
- ✅ Test 4.2: LT cannot see RESIDENTDATA (OLS blocks)
- ✅ Test 4.3: LT cannot see AUDITLOG (OLS blocks)
- ✅ Test 4.4: LT can update APPROVED → ARCHIVED
- ✅ Test 4.5: LT can update REJECTED → ARCHIVED
- ✅ Test 4.6: LT cannot update VERIFIED apps (VPD blocks)
- ✅ Test 4.7: LT cannot see rejection reasons

### Manual Verification

```sql
-- Test 1: Can only see approved/rejected/archived
CONNECT LT_USER/LT_USER@localhost:1521/FREEPDB1

SELECT app_id, status FROM PASSPORT_APP.APPLICATIONS;
-- Expected: Only APPROVED, REJECTED, ARCHIVED statuses

-- Test 2: Cannot see RESIDENTDATA
SELECT * FROM PASSPORT_APP.RESIDENTDATA;
-- Expected: ORA-00942 or ORA-41900 (table not accessible)

-- Test 3: Can update APPROVED
UPDATE PASSPORT_APP.APPLICATIONS 
SET status = 'ARCHIVED' 
WHERE status = 'APPROVED' AND ROWNUM = 1;
-- Expected: 1 row updated (if APPROVED app exists)

ROLLBACK;

-- Test 4: Can update REJECTED
UPDATE PASSPORT_APP.APPLICATIONS 
SET status = 'ARCHIVED' 
WHERE status = 'REJECTED' AND ROWNUM = 1;
-- Expected: 1 row updated (if REJECTED app exists)

ROLLBACK;

-- Test 5: Cannot update VERIFIED
UPDATE PASSPORT_APP.APPLICATIONS 
SET status = 'ARCHIVED' 
WHERE status = 'VERIFIED';
-- Expected: 0 rows updated (VPD policy blocks)
```

---

## 🌐 Web Application Access

### Login Credentials

```
URL: http://localhost:5555
Username: lt_user
Password: password123 (development)
```

### Dashboard Features

**LT Dashboard** (`templates/lt_dashboard.html`):
- View approved applications ready for passport issuance
- Issue passports (update APPROVED → ARCHIVED)
- View rejected applications for record keeping
- Archive rejected applications (update REJECTED → ARCHIVED)
- Search by ID number or application ID

**Limited Visibility:**
- ❌ Cannot see resident personal data (name, address, etc.)
- ❌ Cannot see applications in SUBMITTED or VERIFIED status
- ❌ Cannot access verification or approval workflows
- ❌ Cannot see rejection reasons (security/privacy protection)

---

## 📊 Typical Workflow

### Step-by-Step Process

1. **Login to System**
   ```
   Navigate to http://localhost:5555
   Login as lt_user / password123
   ```

2. **View Approved Applications**
   ```sql
   SELECT app_id, id_number, approved_at
   FROM PASSPORT_APP.APPLICATIONS
   WHERE status = 'APPROVED'
   ORDER BY approved_at;
   ```

3. **Prepare Passport**
   - Physical passport document preparation
   - Verify approval status in system
   - Record passport number

4. **Issue Passport and Archive**
   ```sql
   UPDATE PASSPORT_APP.APPLICATIONS
   SET status = 'ARCHIVED',
       updated_at = SYSTIMESTAMP
   WHERE app_id = 1
     AND status = 'APPROVED';
   
   COMMIT;
   ```

5. **Log Activity**
   ```sql
   INSERT INTO PASSPORT_APP.AUDITLOG (user_id, action, details)
   VALUES (lt_user_id, 'PASSPORT_ISSUED', 'Issued passport for app_id 1');
   
   COMMIT;
   ```

---

## 🔧 Troubleshooting

### Common Issues

#### Issue: "ORA-00942: table or view does not exist" when accessing RESIDENTDATA
```
Cause: OLS policy blocks UC users from seeing CONFIDENTIAL data
Solution: This is expected behavior. LT cannot access resident personal data.
Workaround: Request data through authorized channels (XT_USER).
```

#### Issue: Cannot see SUBMITTED or VERIFIED applications
```
Cause: VPD policy filters out non-finalized applications
Solution: This is expected behavior. LT only works with approved/rejected apps.
Workaround: Wait for applications to reach APPROVED or REJECTED status.
```

#### Issue: UPDATE returns "0 rows updated" for VERIFIED applications
```
Cause: VPD UPDATE policy only allows updating APPROVED status
Solution: This is expected behavior. LT cannot modify pending applications.
Workaround: Contact XD_USER to approve application first.
```

---

## 📚 Related Documentation

- [Access Control Policy](../access_control_policy.md) - Full OLS/VPD rules
- [Database Schema](../database_schema.md) - Table definitions
- [XT_USER Guide](../XT_USER/GUIDE.md) - Verification department
- [XD_USER Guide](../XD_USER/GUIDE.md) - Approval department
- [GS_USER Guide](../GS_USER/GUIDE.md) - Supervision department

---

## 🔐 Security Notes

1. **Separation of Duties:** LT cannot see personal data (RESIDENTDATA) to prevent identity theft
2. **Privacy Protection:** Rejection reasons are NOT visible to LT users as they may contain sensitive information
3. **Audit Trail:** All passport issuances and archival actions are logged in AUDITLOG (visible to GS_USER only)
4. **No Backdating:** Cannot modify already archived applications
5. **Read-Only Personal Data:** Even if accessed through API, personal data is encrypted
6. **Business Rule Enforcement:** LT only receives final approval results (approved/rejected) without access to decision details

---

**Department:** Storage Department (Phòng Lưu Trữ)  
**Clearance:** UNCLASSIFIED  
**Last Updated:** 2024-01-XX
