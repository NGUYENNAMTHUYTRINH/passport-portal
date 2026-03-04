# Oracle Label Security (OLS) Setup Guide

## OLS Status
Oracle Label Security has been successfully enabled and configured for the Passport Application System.

## Enable OLS in Oracle 23ai

### Step 1: Configure OLS
```sql
-- As SYSDBA
LBACSYS.CONFIGURE_OLS;
```

### Step 2: Enable OLS
```sql
-- As SYSDBA
LBACSYS.OLS_ENFORCEMENT.ENABLE_OLS;
```

### Verify OLS is Enabled
```sql
-- Check dba_ols_status
SELECT name, status FROM dba_ols_status;
-- Expected: OLS_CONFIGURE_STATUS = TRUE, OLS_ENABLE_STATUS = TRUE

-- Check v$option
SELECT value FROM v$option WHERE parameter = 'Oracle Label Security';
-- Expected: TRUE
```

## Policy Configuration: PASSPORT_POLICY

### Security Levels
| Level | Short | Long | Value |
|-------|-------|------|-------|
| UC | UC | UNCLASSIFIED | 1000 |
| C | C | CONFIDENTIAL | 2000 |
| S | S | SECRET | 3000 |
| TS | TS | TOP_SECRET | 4000 |

### Compartments
| Comp # | Short | Long | Purpose |
|--------|-------|------|---------|
| 100 | PI | PERSONAL_INFO | Personal data access |
| 200 | AD | APPROVAL_DATA | Approval workflow data |
| 300 | AU | AUDIT_DATA | Audit logs |

### Data Labels by Status
| Application Status | OLS Label | Label Value | Who Can Read |
|-------------------|-----------|-------------|--------------|
| SUBMITTED | C:PI | 2000 | XT_USER, GS_USER |
| VERIFIED | S:PI,AD | 3000 | XD_USER, GS_USER |
| APPROVED/REJECTED | UC | 1000 | ALL users (for archive) |

### User Label Assignments
| User | Max Read | Max Write | Purpose |
|------|----------|-----------|---------|
| XT_USER | C:PI | C:PI | Reception - verify personal data |
| XD_USER | S:AD | S:AD | Approval - approve/reject apps |
| LT_USER | C:PI,AD | C:AD | Archive - archive completed apps |
| GS_USER | TS:PI,AD,AU | TS:AU | Supervision - read all, write audit |
| PASSPORT_APP | FULL | FULL | Application user - bypass OLS |

## Tables with OLS Policy Applied
1. **APPLICATIONS** - READ_CONTROL, WRITE_CONTROL
2. **RESIDENTDATA** - READ_CONTROL
3. **AUDITLOG** - READ_CONTROL, WRITE_CONTROL

## How OLS Enforces Access

### Dominance Rules
A user can read a row if their label **dominates** the row's label:
1. User's level >= Row's level
2. User's compartments contain Row's compartments

### Example
- `C:PI` (level=2000, comp={PI}) dominates `UC` (level=1000, comp={}) ✅
- `C:PI` does NOT dominate `C:AD` (level=2000, comp={AD}) because {PI} ⊄ {AD} ❌

## Important Notes

1. **OLS_LABEL Column**: Created automatically by `SA_POLICY_ADMIN.APPLY_TABLE_POLICY`. Do NOT manually create with RAW(4) type.

2. **PASSPORT_APP User**: Has `FULL` privilege to bypass OLS - necessary for the web application to function.

3. **VPD Integration**: OLS works together with VPD policies. OLS controls sensitivity levels, VPD controls business logic filtering.

4. **Label Updates**: When application status changes, the OLS_LABEL should be updated accordingly:
   - `SUBMITTED` → `C:PI`
   - `VERIFIED` → `S:PI,AD`
   - `APPROVED`/`REJECTED` → `UC`

## Test Script
Run the OLS test script to verify configuration:
```powershell
.\scripts\test_ols_access_control.ps1
```

## Troubleshooting

### User Cannot See Data
1. Check user's assigned labels: `SELECT * FROM dba_sa_user_labels WHERE user_name = 'USER_NAME'`
2. Check row's label: `SELECT app_id, status, OLS_LABEL FROM PASSPORT_APP.APPLICATIONS`
3. Verify dominance: User's max_read_label must dominate row's OLS_LABEL

### OLS Not Working
1. Verify OLS is enabled: `SELECT * FROM dba_ols_status`
2. Check policy status: `SELECT * FROM dba_sa_table_policies`
3. Verify CHAR_TO_LABEL function: `SELECT CHAR_TO_LABEL('PASSPORT_POLICY', 'C:PI') FROM DUAL`

### Policy Application Errors
If `SA_POLICY_ADMIN.APPLY_TABLE_POLICY` fails with "cannot change HIDDEN property":
1. Remove the policy from the table
2. Drop the OLS_LABEL column manually
3. Re-apply the policy (OLS will create the column with correct type)

```sql
-- As PP_OLS_ADMIN
SA_POLICY_ADMIN.REMOVE_TABLE_POLICY('PASSPORT_POLICY', 'PASSPORT_APP', 'APPLICATIONS');

-- As SYS
ALTER TABLE PASSPORT_APP.APPLICATIONS DROP COLUMN OLS_LABEL;

-- As PP_OLS_ADMIN
SA_POLICY_ADMIN.APPLY_TABLE_POLICY('PASSPORT_POLICY', 'PASSPORT_APP', 'APPLICATIONS', 'READ_CONTROL,WRITE_CONTROL');
```
