# GS_USER Guide - Supervision Department

## 📋 Overview

**Department:** Supervision Department (Giám Sát)  
**Oracle User:** `GS_USER`  
**Password:** `GS_USER` (development) / secure password (production)  
**OLS Level:** `TOP_SECRET (TS)` - Highest clearance level  
**Compartments:** `PI,AD,AU` (Personal Info, Approval Data, Audit)  
**Responsibilities:** Audit and supervise all passport operations

---

## 🔒 Security Configuration

### OLS (Oracle Label Security)

```
Max Read Label: TS:PI,AD,AU (TOP_SECRET with all compartments, Level 40)
Max Write Label: TS:AU (TOP_SECRET with Audit compartment only)
Compartments: PERSONAL_INFO, APPROVAL_DATA, AUDIT
```

**Access Rules:**
- ✅ Can READ all data at all levels (TS ≥ S ≥ C ≥ UC)
- ✅ Can READ all compartments (PI, AD, AU)
- ✅ Can WRITE only to AUDITLOG (AU compartment)
- ❌ Cannot WRITE to operational data (no PI or AD write access)

### Data Access Matrix

| Table | Read Access | Write Access | Label | Reason |
|-------|-------------|--------------|-------|--------|
| RESIDENTDATA | ✅ Yes | ❌ No | C:PI | Can read CONFIDENTIAL data |
| APPLICATIONS | ✅ Yes | ❌ No | S:AD / UC | Can read SECRET approval data |
| AUDITLOG | ✅ Yes | ✅ Yes | TS:AU | Can read and write audit logs |
| ROLES | ✅ Yes | ❌ No | UC | Can read role definitions |
| USERS | ✅ Yes | ❌ No | UC | Can read user accounts |

### VPD (Virtual Private Database)

**No VPD Policies Applied to GS_USER**

GS_USER has unrestricted SELECT access to verify OLS/VPD enforcement is working correctly for other users. This is intentional for supervision purposes.

---

## 🛠️ Database Operations

### Direct SQL Access

```powershell
# Connect via Docker
docker exec -it passport_oracle sqlplus GS_USER/GS_USER@localhost:1521/FREEPDB1

# Connect via SQLcl
sql GS_USER/GS_USER@localhost:1521/FREEPDB1
```

### Common Queries

#### 1. View All Applications (All Statuses)
```sql
-- GS can see all applications regardless of status
SELECT app_id, id_number, status, submitted_at, verified_at, approved_at
FROM PASSPORT_APP.APPLICATIONS
ORDER BY submitted_at DESC;
```

#### 2. View Resident Personal Data
```sql
-- GS can see all resident personal information
SELECT id_number, full_name, date_of_birth, address
FROM PASSPORT_APP.RESIDENTDATA
ORDER BY full_name;
```

#### 3. Audit User Activities
```sql
-- View all audit log entries
SELECT log_id, user_id, action, details, timestamp
FROM PASSPORT_APP.AUDITLOG
ORDER BY timestamp DESC
FETCH FIRST 20 ROWS ONLY;
```

#### 4. Monitor Policy Violations
```sql
-- Check for suspicious access patterns
SELECT user_id, action, COUNT(*) as attempt_count
FROM PASSPORT_APP.AUDITLOG
WHERE action LIKE '%FAILED%'
  AND timestamp > SYSTIMESTAMP - INTERVAL '1' DAY
GROUP BY user_id, action
ORDER BY attempt_count DESC;
```

#### 5. Verify Access Control
```sql
-- Check VPD policies on APPLICATIONS
SELECT object_name, policy_name, function, sel, upd, enable
FROM DBA_POLICIES
WHERE object_owner = 'PASSPORT_APP'
ORDER BY policy_name;

-- Check OLS labels on users
SELECT user_name, max_read_label, max_write_label
FROM DBA_SA_USER_LABELS
WHERE policy_name = 'PASSPORT_POLICY'
ORDER BY user_name;
```

---

## 🔍 What GS_USER Can and Cannot Do

### ✅ Allowed Operations

| Operation | Target | Explanation |
|-----------|--------|-------------|
| SELECT | RESIDENTDATA | View all resident personal data (C:PI clearance) |
| SELECT | APPLICATIONS (all statuses) | View all applications including SUBMITTED, VERIFIED |
| SELECT | AUDITLOG | View all audit logs (TS:AU clearance) |
| SELECT | ROLES, USERS | View system configuration |
| SELECT | DBA views | Check policies (DBA_POLICIES, DBA_SA_USER_LABELS) |
| INSERT | AUDITLOG | Log supervision activities |
| UPDATE | AUDITLOG (own entries) | Correct audit log entries if needed |

### ❌ Blocked Operations

| Operation | Target | Reason | Error |
|-----------|--------|--------|-------|
| UPDATE | RESIDENTDATA | No write access to PI compartment | ORA-28115 or ORA-01031 |
| UPDATE | APPLICATIONS | No write access to AD compartment | ORA-28115 or ORA-01031 |
| DELETE | Any table | No DELETE privilege granted | ORA-01031 |
| INSERT | RESIDENTDATA | No write access to operational data | ORA-01031 |
| INSERT | APPLICATIONS | No write access to operational data | ORA-01031 |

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
- ✅ Test 5.1: GS can see all RESIDENTDATA (3 residents)
- ✅ Test 5.2: GS can see all APPLICATIONS (all statuses)
- ✅ Test 5.3: GS can see AUDITLOG entries
- ✅ Test 5.4: GS cannot UPDATE operational data (read-only)

### Manual Verification

```sql
-- Test 1: Can see all residents (OLS allows TS:PI)
CONNECT GS_USER/GS_USER@localhost:1521/FREEPDB1

SELECT COUNT(*) FROM PASSPORT_APP.RESIDENTDATA;
-- Expected: 3 residents

-- Test 2: Can see all applications (no VPD filter)
SELECT DISTINCT status FROM PASSPORT_APP.APPLICATIONS;
-- Expected: SUBMITTED, VERIFIED, APPROVED (all statuses)

-- Test 3: Can see audit logs
SELECT COUNT(*) FROM PASSPORT_APP.AUDITLOG;
-- Expected: > 0 audit entries

-- Test 4: Cannot modify applications
UPDATE PASSPORT_APP.APPLICATIONS SET status = 'REJECTED' WHERE app_id = 1;
-- Expected: ORA-01031 (insufficient privileges) or ORA-28115 (policy violation)

ROLLBACK;

-- Test 5: Can write to audit log
INSERT INTO PASSPORT_APP.AUDITLOG (user_id, action, details)
VALUES (gs_user_id, 'SUPERVISION_CHECK', 'Verified access controls');
-- Expected: 1 row inserted

COMMIT;
```

---

## 🌐 Web Application Access

### Login Credentials

```
URL: http://localhost:5555
Username: gs_user
Password: password123 (development)
```

### Dashboard Features

**GS Dashboard** (`templates/gs_dashboard.html`):
- View all applications (all statuses)
- View all resident data (read-only)
- View audit log entries
- Monitor policy violations
- Generate supervision reports

**Full Visibility:**
- ✅ Can see resident personal data (name, address, date of birth)
- ✅ Can see all application statuses (SUBMITTED, VERIFIED, APPROVED, REJECTED, ARCHIVED)
- ✅ Can see all audit log entries (who did what, when)

**Read-Only Restrictions:**
- ❌ Cannot modify applications
- ❌ Cannot modify resident data
- ❌ Cannot approve or reject applications

---

## 📊 Typical Workflow

### Step-by-Step Supervision Process

1. **Login to System**
   ```
   Navigate to http://localhost:5555
   Login as gs_user / password123
   ```

2. **Daily Access Control Verification**
   ```sql
   -- Check if VPD policies are active
   SELECT object_name, policy_name, enable
   FROM DBA_POLICIES
   WHERE object_owner = 'PASSPORT_APP'
     AND enable = 'NO';
   -- Expected: 0 rows (all policies should be enabled)
   ```

3. **Monitor User Activities**
   ```sql
   -- View today's activities
   SELECT user_id, action, COUNT(*) as action_count
   FROM PASSPORT_APP.AUDITLOG
   WHERE TRUNC(timestamp) = TRUNC(SYSTIMESTAMP)
   GROUP BY user_id, action
   ORDER BY action_count DESC;
   ```

4. **Investigate Suspicious Activities**
   ```sql
   -- Check for failed access attempts
   SELECT user_id, action, details, timestamp
   FROM PASSPORT_APP.AUDITLOG
   WHERE action LIKE '%FAILED%'
     AND timestamp > SYSTIMESTAMP - INTERVAL '7' DAY
   ORDER BY timestamp DESC;
   ```

5. **Generate Supervision Report**
   ```sql
   -- Monthly statistics
   SELECT 
       TO_CHAR(timestamp, 'YYYY-MM') as month,
       user_id,
       COUNT(*) as total_actions
   FROM PASSPORT_APP.AUDITLOG
   WHERE timestamp > ADD_MONTHS(SYSTIMESTAMP, -3)
   GROUP BY TO_CHAR(timestamp, 'YYYY-MM'), user_id
   ORDER BY month DESC, total_actions DESC;
   ```

6. **Log Supervision Activity**
   ```sql
   INSERT INTO PASSPORT_APP.AUDITLOG (user_id, action, details)
   VALUES (gs_user_id, 'SUPERVISION_REPORT', 
           'Generated monthly supervision report');
   
   COMMIT;
   ```

---

## 🔧 Troubleshooting

### Common Issues

#### Issue: "ORA-01031: insufficient privileges" when updating APPLICATIONS
```
Cause: GS_USER is read-only for operational data by design
Solution: This is expected behavior. GS supervises but does not modify.
Workaround: Contact appropriate department (XT/XD/LT) to make changes.
```

#### Issue: Cannot see DBA views (DBA_POLICIES, DBA_SA_USER_LABELS)
```
Cause: Missing SELECT_CATALOG_ROLE privilege
Solution: Grant SELECT_CATALOG_ROLE to GS_USER
Command: GRANT SELECT_CATALOG_ROLE TO GS_USER;
```

#### Issue: Audit log missing entries
```
Cause: Audit triggers may not be firing correctly
Solution: Verify triggers are enabled
Check: SELECT trigger_name, status FROM DBA_TRIGGERS WHERE table_owner = 'PASSPORT_APP';
```

---

## 📋 Supervision Checklist

### Daily Checks

- [ ] All VPD policies enabled (`DBA_POLICIES.ENABLE = 'YES'`)
- [ ] OLS policy active (`DBA_SA_POLICIES.STATUS = 'ENABLED'`)
- [ ] No unauthorized access attempts in last 24 hours
- [ ] All audit triggers functioning (`DBA_TRIGGERS.STATUS = 'ENABLED'`)

### Weekly Checks

- [ ] Review audit log for anomalies
- [ ] Verify user OLS labels unchanged (`DBA_SA_USER_LABELS`)
- [ ] Check for new users or role assignments
- [ ] Generate activity report for management

### Monthly Checks

- [ ] Comprehensive audit log analysis
- [ ] Policy effectiveness review
- [ ] User access pattern analysis
- [ ] Security incident report (if any)

---

## 🔐 Advanced Queries

### 1. Access Pattern Analysis
```sql
-- Identify most active users
SELECT u.username, COUNT(*) as activity_count
FROM PASSPORT_APP.AUDITLOG a
JOIN PASSPORT_APP.USERS u ON a.user_id = u.user_id
WHERE a.timestamp > SYSTIMESTAMP - INTERVAL '30' DAY
GROUP BY u.username
ORDER BY activity_count DESC;
```

### 2. Policy Violation Detection
```sql
-- Check for potential policy bypasses
SELECT user_id, action, details
FROM PASSPORT_APP.AUDITLOG
WHERE details LIKE '%POLICY%'
   OR details LIKE '%BYPASS%'
   OR action LIKE '%FAILED%'
ORDER BY timestamp DESC;
```

### 3. Data Modification Timeline
```sql
-- Track all modifications to applications
SELECT 
    app_id,
    status,
    submitted_at,
    verified_at,
    approved_at,
    rejected_at,
    updated_at
FROM PASSPORT_APP.APPLICATIONS
ORDER BY updated_at DESC;
```

### 4. Cross-Reference Audit Logs
```sql
-- Match audit logs with application changes
SELECT 
    a.app_id,
    a.status,
    l.user_id,
    l.action,
    l.timestamp
FROM PASSPORT_APP.APPLICATIONS a
LEFT JOIN PASSPORT_APP.AUDITLOG l 
    ON l.details LIKE '%app_id:' || a.app_id || '%'
ORDER BY l.timestamp DESC;
```

---

## 📚 Related Documentation

- [Access Control Policy](../access_control_policy.md) - Full OLS/VPD rules
- [Database Schema](../database_schema.md) - Table definitions
- [XT_USER Guide](../XT_USER/GUIDE.md) - Verification department
- [XD_USER Guide](../XD_USER/GUIDE.md) - Approval department
- [LT_USER Guide](../LT_USER/GUIDE.md) - Storage department

---

## 🔐 Security Notes

1. **Read-Only Principle:** GS can see everything but modify nothing (except audit logs)
2. **No Bypass:** GS_USER does NOT have `EXEMPT ACCESS POLICY` - still subject to OLS write restrictions
3. **Audit Trail:** GS activities are also logged in AUDITLOG (supervision of supervisors)
4. **Separation of Duties:** GS cannot both supervise AND perform operational tasks

---

## ⚠️ Important Warnings

> [!CAUTION]
> **NEVER use GS_USER for operational tasks!**
> GS_USER is strictly for supervision and auditing purposes only.

> [!IMPORTANT]
> All GS_USER activities are logged and may be subject to external audit.

> [!WARNING]
> Attempting to bypass access controls as GS_USER may result in:
> - Immediate account suspension
> - Security incident investigation
> - Legal consequences (if applicable)

---

**Department:** Supervision Department (Phòng Giám Sát)  
**Clearance:** TOP_SECRET with all compartments  
**Last Updated:** 2024-01-XX
