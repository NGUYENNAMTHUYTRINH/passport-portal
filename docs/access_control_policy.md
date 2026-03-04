# Mandatory Access Control Policy

## Overview

This document defines the Mandatory Access Control (MAC) policy for the Passport Portal System. MAC is a rigid access control model where users cannot negotiate access rights.

---

## 1. Data Classification Model

### Security Levels

| Level | Numeric | Description | Accessible By |
|-------|---------|-------------|---------------|
| UNCLASSIFIED | 10 | Policy information | XT, XD, LT, GS |
| CONFIDENTIAL | 20 | Personal info (ID card, residence) | XT, GS |
| SECRET | 30 | Form status, application content | XT, XD, GS |
| TOP_SECRET | 40 | Audit logs, decisions | GS only |

### Hierarchy

```
TOP_SECRET (40)     - GS only
     |
SECRET (30)         - XT, XD, GS
     |
CONFIDENTIAL (20)   - XT, GS
     |
UNCLASSIFIED (10)   - XT, XD, LT, GS
```

---

## 2. Department Clearance Levels

| Department | Code | Clearance Level | Can Read Up To |
|------------|------|-----------------|----------------|
| Verification | XT | CONFIDENTIAL | CONFIDENTIAL, UNCLASSIFIED |
| Approval | XD | SECRET | SECRET, UNCLASSIFIED (not CONFIDENTIAL) |
| Storage | LT | UNCLASSIFIED | UNCLASSIFIED only |
| Supervision | GS | TOP_SECRET | All levels |

### Special Rules

1. **XD cannot read CONFIDENTIAL data**: XD has SECRET clearance but is restricted from CONFIDENTIAL (personal info). This is a compartment-based restriction.

2. **LT sees minimal data**: LT can only see approval results without personal information.

3. **GS is read-only**: GS can read all data but cannot modify operational data.

---

## 3. Data Classification by Table

| Table | Classification | Accessible By |
|-------|---------------|---------------|
| ROLES | UNCLASSIFIED | XT, XD, LT, GS |
| USERS | UNCLASSIFIED | XT, XD, LT, GS |
| RESIDENT_DATA | CONFIDENTIAL | XT, GS only |
| PASSPORT_APPLICATIONS | SECRET | XT, XD, GS |
| APPROVAL_RESULTS | SECRET | XD, LT (limited), GS |
| AUDIT_LOGS | TOP_SECRET | GS only |

---

## 4. Column-Level Classification

### PASSPORT_APPLICATIONS Table

| Column | Classification | XT | XD | LT | GS |
|--------|---------------|----|----|----|----|
| app_id | UNCLASSIFIED | R | R | R | R |
| full_name | CONFIDENTIAL | R | - | - | R |
| id_number | CONFIDENTIAL | R | - | - | R |
| address | CONFIDENTIAL | R | - | - | R |
| phone | CONFIDENTIAL | R | - | - | R |
| email | CONFIDENTIAL | R | - | - | R |
| status | SECRET | R/W | R/W | R | R |
| submitted_at | SECRET | R | R | - | R |
| verified_at | SECRET | R/W | R | - | R |
| verified_by | SECRET | W | - | - | R |

Legend: R = Read, W = Write, R/W = Read and Write, - = No Access

### APPROVAL_RESULTS Table

| Column | Classification | XT | XD | LT | GS |
|--------|---------------|----|----|----|----|
| result_id | SECRET | - | R | R | R |
| app_id | SECRET | - | R/W | R | R |
| decision | SECRET | - | R/W | R | R |
| decision_reason | TOP_SECRET | - | W | - | R |
| approved_by | TOP_SECRET | - | W | - | R |
| approved_at | SECRET | - | W | R | R |

---

## 5. MAC Access Rules

### Rule 1: No Read Up

A user cannot read data with a classification higher than their clearance.

```
User Clearance < Data Classification = ACCESS DENIED
```

Examples:
- LT (UNCLASSIFIED) reads PASSPORT_APPLICATIONS (SECRET) = DENIED
- XT (CONFIDENTIAL) reads AUDIT_LOGS (TOP_SECRET) = DENIED
- GS (TOP_SECRET) reads any table = ALLOWED

### Rule 2: No Write Down

A user cannot write data to a lower classification level.

```
User writes at their level or higher, never lower
```

### Rule 3: Compartment Restrictions

Even with sufficient clearance level, compartment access may be denied.

```
XD has SECRET clearance but lacks PERSONAL_INFO compartment
Therefore: XD cannot read CONFIDENTIAL personal data
```

---

## 6. Access Control Matrix

### Read Access

| Resource | XT | XD | LT | GS |
|----------|----|----|----|----|
| Policy Info | Yes | Yes | Yes | Yes |
| Resident Database | Yes | No | No | Yes |
| Application Forms | Yes | Yes (limited) | No | Yes |
| Verification Status | Yes | Yes | No | Yes |
| Approval Decisions | No | Yes | Yes (no details) | Yes |
| Audit Logs | No | No | No | Yes |

### Write Access

| Resource | XT | XD | LT | GS |
|----------|----|----|----|----|
| Verification Status | Yes | No | No | No |
| Approval Decisions | No | Yes | No | No |
| Issuance Status | No | No | Yes | No |
| Audit Logs | Insert | Insert | Insert | Insert |
| Supervision Notes | No | No | No | Yes |

---

## 7. Oracle Label Security Implementation

### Create Policy

```sql
BEGIN
    SA_SYSDBA.CREATE_POLICY(
        policy_name     => 'PASSPORT_MAC_POLICY',
        column_name     => 'MAC_LABEL',
        default_options => 'READ_CONTROL,WRITE_CONTROL'
    );
END;
/
```

### Create Levels

```sql
BEGIN
    SA_COMPONENTS.CREATE_LEVEL('PASSPORT_MAC_POLICY', 10, 'U', 'UNCLASSIFIED');
    SA_COMPONENTS.CREATE_LEVEL('PASSPORT_MAC_POLICY', 20, 'C', 'CONFIDENTIAL');
    SA_COMPONENTS.CREATE_LEVEL('PASSPORT_MAC_POLICY', 30, 'S', 'SECRET');
    SA_COMPONENTS.CREATE_LEVEL('PASSPORT_MAC_POLICY', 40, 'TS', 'TOP_SECRET');
END;
/
```

### Create Compartments

```sql
BEGIN
    SA_COMPONENTS.CREATE_COMPARTMENT('PASSPORT_MAC_POLICY', 100, 'PI', 'PERSONAL_INFO');
    SA_COMPONENTS.CREATE_COMPARTMENT('PASSPORT_MAC_POLICY', 200, 'AD', 'APPROVAL_DATA');
    SA_COMPONENTS.CREATE_COMPARTMENT('PASSPORT_MAC_POLICY', 300, 'AU', 'AUDIT_DATA');
END;
/
```

### Create Labels

```sql
BEGIN
    SA_LABEL_ADMIN.CREATE_LABEL('PASSPORT_MAC_POLICY', 1000, 'U');
    SA_LABEL_ADMIN.CREATE_LABEL('PASSPORT_MAC_POLICY', 2000, 'C:PI');
    SA_LABEL_ADMIN.CREATE_LABEL('PASSPORT_MAC_POLICY', 3000, 'S');
    SA_LABEL_ADMIN.CREATE_LABEL('PASSPORT_MAC_POLICY', 3100, 'S:AD');
    SA_LABEL_ADMIN.CREATE_LABEL('PASSPORT_MAC_POLICY', 4000, 'TS:AU');
END;
/
```

### Assign User Labels

```sql
-- XT: Can read CONFIDENTIAL personal info
BEGIN
    SA_USER_ADMIN.SET_USER_LABELS(
        policy_name     => 'PASSPORT_MAC_POLICY',
        user_name       => 'XT_USER',
        max_read_label  => 'C:PI',
        max_write_label => 'S',
        default_label   => 'S'
    );
END;
/

-- XD: SECRET level but NO personal info compartment
BEGIN
    SA_USER_ADMIN.SET_USER_LABELS(
        policy_name     => 'PASSPORT_MAC_POLICY',
        user_name       => 'XD_USER',
        max_read_label  => 'S:AD',
        max_write_label => 'S:AD',
        default_label   => 'S:AD'
    );
END;
/

-- LT: UNCLASSIFIED only
BEGIN
    SA_USER_ADMIN.SET_USER_LABELS(
        policy_name     => 'PASSPORT_MAC_POLICY',
        user_name       => 'LT_USER',
        max_read_label  => 'U',
        max_write_label => 'U',
        default_label   => 'U'
    );
END;
/

-- GS: TOP_SECRET with all compartments
BEGIN
    SA_USER_ADMIN.SET_USER_LABELS(
        policy_name     => 'PASSPORT_MAC_POLICY',
        user_name       => 'GS_USER',
        max_read_label  => 'TS:PI,AD,AU',
        max_write_label => 'TS:AU',
        default_label   => 'TS:AU'
    );
END;
/
```

---

## 8. Access Verification Examples

### Example 1: XT Accesses Resident Data

```
User: XT001 (Department: XT)
Target: RESIDENT_DATA table
Data Classification: CONFIDENTIAL
XT Clearance: CONFIDENTIAL + PERSONAL_INFO compartment
Result: ALLOWED
```

### Example 2: XT Accesses Audit Logs

```
User: XT001 (Department: XT)
Target: AUDIT_LOGS table
Data Classification: TOP_SECRET
XT Clearance: CONFIDENTIAL
Result: DENIED (CONFIDENTIAL < TOP_SECRET)
```

### Example 3: XD Accesses Resident Data

```
User: XD001 (Department: XD)
Target: RESIDENT_DATA table
Data Classification: CONFIDENTIAL (PERSONAL_INFO)
XD Clearance: SECRET (no PERSONAL_INFO compartment)
Result: DENIED (lacks required compartment)
```

### Example 4: LT Accesses Application Forms

```
User: LT001 (Department: LT)
Target: PASSPORT_APPLICATIONS table
Data Classification: SECRET
LT Clearance: UNCLASSIFIED
Result: DENIED (UNCLASSIFIED < SECRET)
```

---

## 9. Enforcement Summary

| Department | Level | Compartments | Can Access |
|------------|-------|--------------|------------|
| XT | CONFIDENTIAL | PERSONAL_INFO | Resident data, applications |
| XD | SECRET | APPROVAL_DATA | Applications (no personal info), decisions |
| LT | UNCLASSIFIED | None | Approval results only |
| GS | TOP_SECRET | ALL | Everything (read-only for main data) |
