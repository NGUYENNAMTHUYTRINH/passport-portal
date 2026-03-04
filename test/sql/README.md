# SQL Security Test Suite

Comprehensive SQL test scripts for validating security controls in the Passport Application database.

## 📋 Test Files

### Test File

#### `master_security_test.sql` ⭐ **ALL-IN-ONE**
**Purpose**: Complete security validation suite (30+ tests)

**Tests All Security Controls:**
- **Infrastructure** - OLS enabled, PASSPORT_POLICY configured, VPD policies active
- **User Labels** - All 4 users (XT, XD, LT, GS) correctly labeled
- **Data Labeling** - RESIDENTDATA (C:PI), APPLICATIONS (C:PI), AUDITLOG (TS:AU)
- **XT_USER** - Verification Dept (C:PI) - 5 tests
- **XD_USER** - Approval Dept (S:AD) - 5 tests  
- **LT_USER** - Storage Dept (UC) - 4 tests
- **GS_USER** - Supervision (TS:PI,AD,AU) - 4 tests
- **Data Isolation** - Cross-user access matrix verification

**Run as SYS:**
```bash
sqlplus /nolog @master_security_test.sql
```

**Or via Docker:**
```bash
docker cp test/sql/master_security_test.sql passport_oracle:/tmp/
docker exec passport_oracle sqlplus /nolog @/tmp/master_security_test.sql
```

### Quick Test Commands

**Windows (PowerShell):**
```powershell
cd docker
docker cp ../test/sql/master_security_test.sql passport_oracle:/tmp/
docker exec passport_oracle sqlplus /nolog @/tmp/master_security_test.sql
```

**Linux/Mac:**
```bash
cd docker
docker cp test/sql/master_security_test.sql passport_oracle:/tmp/
docker exec passport_oracle sqlplus /nolog @/tmp/master_security_test.sql
```

## 🚀 Running Tests

### Master Test Suite (All-in-One)

**Step 1: Copy test to container**
```bash
docker cp test/sql/master_security_test.sql passport_oracle:/tmp/
```

**Step 2: Run complete test suite**
```bash
docker exec passport_oracle sqlplus /nolog @/tmp/master_security_test.sql
```

The master test will:
1. Connect as SYS and verify infrastructure
2. Automatically test all 4 users (XT, XD, LT, GS)
3. Validate OLS/MAC enforcement
4. Validate VPD/RLS policies
5. Verify data isolation
6. Generate comprehensive report

## 🛠️ Troubleshooting

### "ORA-00942: table or view does not exist"
✅ **This is EXPECTED behavior!**
- XD_USER, LT_USER blocked from RESIDENTDATA by OLS
- Proves MAC (Mandatory Access Control) is working

### "ORA-41900: missing READ/UPDATE privilege"
✅ **This is EXPECTED behavior!**
- Users blocked by OLS label restrictions
- GS_USER blocked from UPDATE operations (read-only)

### "0 rows updated" on VPD tests
✅ **This is EXPECTED behavior!**
- VPD policies filtering rows based on status
- Proves Row-Level Security is working

### Test shows "✗ FAIL"
❌ **Security control not working correctly**
- Check setup scripts ran successfully
- Verify: `docker logs passport_oracle | grep "SETUP COMPLETE"`
- Re-run: `docker exec passport_oracle bash /opt/oracle/scripts/setup/00_run_setup.sh`

## 📚 Resources

- [Master Security Test](master_security_test.sql) - Primary test script
- [OLS Documentation](https://docs.oracle.com/en/database/oracle/oracle-database/23/olsag/)
- [VPD Guide](https://docs.oracle.com/en/database/oracle/oracle-database/23/dvsga/)
- [Project Documentation](../../docs/)
- [Docker Setup](../../docker/README.md)

## 📊 Expected Test Results

### Infrastructure (Part A-C)
| Check | Expected |
|-------|----------|
| OLS Enabled | ✓ TRUE |
| PASSPORT_POLICY | ✓ ENABLED |
| Security Levels | ✓ 4 levels (UC, C, S, TS) |
| Compartments | ✓ 3 compartments (PI, AD, AU) |
| VPD Policies | ✓ 5 policies on APPLICATIONS |
| User Labels | ✓ 4 users labeled correctly |

### User Access Tests (Part D-G)
| User | ResidentData | Apps (SUBMITTED) | Apps (VERIFIED) | AuditLog |
|------|--------------|------------------|-----------------|----------|
| XT_USER (C:PI) | ✓ 3 rows | ✓ Visible | ✓ Visible | ✗ Blocked |
| XD_USER (S:AD) | ✗ Blocked | ✗ Blocked | ✓ Visible | ✗ Blocked |
| LT_USER (UC) | ✗ Blocked | ✗ Blocked | ✗ Blocked | ✗ Blocked |
| GS_USER (TS:ALL) | ✓ 3 rows | ✓ Visible | ✓ Visible | ✓ Visible |

### Update Capabilities
| User | Can Update SUBMITTED | Can Update VERIFIED | Can Update APPROVED |
|------|---------------------|---------------------|---------------------|
| XT_USER | ✓ Yes (→VERIFIED) | ✗ No (VPD blocks) | ✗ No (VPD blocks) |
| XD_USER | ✗ No (VPD blocks) | ✓ Yes (→APPROVED) | ✗ No (VPD blocks) |
| LT_USER | ✗ No (VPD blocks) | ✗ No (VPD blocks) | ✓ Yes (→ARCHIVED) |
| GS_USER | ✗ No (no UPDATE privilege) | ✗ No | ✗ No |

---

**Last Updated:** December 14, 2025  
**Test Suite Version:** 2.0 (Master Security Test)  
**Total Tests:** 30+ security validations
|------|-----------------|
| Resident count | 3 |
| Application count | 3 |
| User count | 4 |
| VPD policies | 3 policies enabled |

## 📊 Test Coverage

- **MAC/OLS Policies**: 4 tests
- **VPD Policies**: 3 tests
- **Data Integrity**: 2 tests
- **Total**: 9 test scenarios

## 🔧 Troubleshooting

### Test fails with connection error
```sql
-- Check Oracle container is running
docker compose ps

-- Check Oracle is fully initialized
docker compose logs oracle | grep "DATABASE IS READY"
```

### No test data found
```sql
-- Verify setup completed successfully
docker exec passport_oracle bash /opt/oracle/scripts/setup/00_run_setup.sh
```

### VPD policies not working
```sql
-- Check policies are enabled
SELECT object_name, policy_name, enable 
FROM DBA_POLICIES 
WHERE object_owner = 'PASSPORT_APP';
```

## 📝 Notes

- Tests are **non-destructive** - they only read data
- Tests use `WHENEVER SQLERROR CONTINUE` for expected errors
- All test files should exit with status 0 on success
- Test output includes ✓ or ✗ markers for visual feedback
