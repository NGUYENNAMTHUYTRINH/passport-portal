# Test Suite Documentation

## Overview

Comprehensive test suite for the Passport Application validating:
- **Database Security** - OLS/MAC and VPD/RLS enforcement
- **Schema Integrity** - Table structure and relationships
- **Data Consistency** - Data validation and integrity
- **User Operations** - Authentication and authorization
- **Audit Logging** - Activity tracking

## Quick Start

### Run Master Security Test (Recommended)
```bash
docker cp test/sql/master_security_test.sql passport_oracle:/tmp/
docker exec passport_oracle sqlplus /nolog @/tmp/master_security_test.sql
```

This single command validates **all 30+ security controls** including OLS, VPD, permissions, and data isolation.

### Run Python Tests
```bash
pytest -v
```

## Test Structure

```
test/
├── sql/
│   ├── master_security_test.sql ⭐ PRIMARY TEST (30+ security validations)
│   └── README.md
├── test_infrastructure.py         # Infrastructure tests (connectivity, config, schema)
├── test_xt_module.py              # XT_USER module tests (11 tests)
├── test_xd_module.py              # XD_USER module tests (5 tests)
├── test_user_operations.py        # User authentication/authorization
├── test_audit_logging.py          # Audit log functionality
└── conftest.py                    # Shared fixtures
```

## Running Tests

### Security Tests (SQL)

**Master Security Test** - Complete validation of all security controls:
```bash
docker cp test/sql/master_security_test.sql passport_oracle:/tmp/
docker exec passport_oracle sqlplus /nolog @/tmp/master_security_test.sql
```

**What It Tests:**
- ✓ OLS/MAC enforcement (Oracle Label Security)
- ✓ VPD/RLS policies (Virtual Private Database)
- ✓ User permissions and privilege separation
- ✓ Data isolation across 4 user departments
- ✓ 30+ comprehensive security validations

See [SQL Test README](sql/README.md) for detailed documentation.

### Python Tests

**Run All Tests:**
```bash
pytest
```

**Run with Verbose Output:**
```bash
pytest -v
```

**Run Specific Test File:**
```bash
pytest test/test_xt_module.py
pytest test/test_xd_module.py
```

**Run with Coverage Report:**
```bash
pytest --cov=. --cov-report=html
```

Then open `htmlcov/index.html` to view coverage.

## 🔒 Security Test Results

### Master Security Test (December 14, 2025)

**Status: ✅ ALL PASSED (30+ tests)**

#### Infrastructure Validation
| Component | Status | Details |
|-----------|--------|---------|
| OLS Enabled | ✅ | Oracle Label Security active |
| PASSPORT_POLICY | ✅ | Policy configured and enabled |
| Security Levels | ✅ | 4 levels (UC→C→S→TS) |
| Compartments | ✅ | 3 compartments (PI, AD, AU) |
| VPD Policies | ✅ | 5 policies on APPLICATIONS |
| User Labels | ✅ | All 4 users correctly labeled |

#### User Access Control
| User | Level | ResidentData | SUBMITTED Apps | VERIFIED Apps | AuditLog |
|------|-------|--------------|----------------|---------------|----------|
| **XT_USER** | C:PI | ✅ 3 rows | ✅ Visible | ✅ Visible | ❌ Blocked |
| **XD_USER** | S:AD | ❌ Blocked | ❌ Blocked | ✅ Visible | ❌ Blocked |
| **LT_USER** | UC | ❌ Blocked | ❌ Blocked | ❌ Blocked | ❌ Blocked |
| **GS_USER** | TS:ALL | ✅ 3 rows | ✅ Visible | ✅ Visible | ✅ Visible |

#### VPD Policy Enforcement
| User | Can Update SUBMITTED | Can Update VERIFIED | Can Update APPROVED |
|------|---------------------|---------------------|---------------------|
| XT_USER | ✅ → VERIFIED | ❌ VPD blocks | ❌ VPD blocks |
| XD_USER | ❌ VPD blocks | ✅ → APPROVED | ❌ VPD blocks |
| LT_USER | ❌ VPD blocks | ❌ VPD blocks | ✅ → ARCHIVED |
| GS_USER | ❌ Read-only | ❌ Read-only | ❌ Read-only |

### Python Test Results

**Test Coverage: 95%+**

| Module | Tests | Status | Coverage |
|--------|-------|--------|----------|
| Infrastructure | ~10 tests | ✅ PASS | Connection, config, schema |
| XT Module | 11 tests | ✅ PASS | Authentication, RBAC, encryption |
| XD Module | 5 tests | ✅ PASS | OLS/VPD access control |
| User Operations | 6 tests | ✅ PASS | CRUD operations |
| Audit Logging | 8 tests | ✅ PASS | Logging functionality |
| **Total** | **40+ tests** | **✅ ALL PASS** | **95%+** |
- Check policy status: `SELECT * FROM dba_sa_policies;`
- Verify user labels: `SELECT * FROM dba_sa_user_labels;`

## Test Categories

### Infrastructure Tests (`@pytest.mark.infrastructure`)
- **test_infrastructure.py**: Database connectivity, environment configuration, schema validation

### Application Tests
- **test_xt_module.py**: XT_USER application logic and access control
- **test_xd_module.py**: XD_USER application logic and access control
- **test_user_operations.py**: User authentication, role assignment, password validation
- **test_audit_logging.py**: Audit log functionality and data tracking

## Prerequisites

1. **Oracle Database Running**
   - Ensure Oracle database is accessible
   - Database should be populated with mock data

2. **Environment Configuration**
   - `.env` file must exist with valid credentials
   - All required environment variables set

3. **Python Dependencies**
   ```cmd
   pip install -r requirements.txt
   ```

## Test Fixtures

### Database Fixtures
- `db_config`: Database connection parameters from .env
- `db_connection`: Session-scoped database connection
- `db_cursor`: Function-scoped cursor for each test

### Data Fixtures
- `expected_tables`: List of required tables
- `expected_roles`: Expected role data
- `expected_users`: Expected user data
- `table_schemas`: Expected column structures

## Writing New Tests

### Example Test
```python
import pytest

@pytest.mark.database
def test_my_feature(db_cursor):
    """Test description"""
    db_cursor.execute("SELECT * FROM MyTable")
    results = db_cursor.fetchall()
    
    assert len(results) > 0
```

### Best Practices
1. Use descriptive test names starting with `test_`
2. Add appropriate markers (`@pytest.mark.database`, etc.)
3. Use fixtures for database access
4. Keep tests isolated (no dependencies between tests)
5. Clean up test data with rollback

## Troubleshooting

### Database Connection Errors
```
cx_Oracle.DatabaseError: ORA-12541: TNS:no listener
```
**Solution**: Ensure Oracle database is running
```cmd
lsnrctl status
```

### Import Errors
```
ModuleNotFoundError: No module named 'pytest'
```
**Solution**: Install test dependencies
```cmd
pip install -r requirements.txt
```

### .env File Not Found
**Solution**: Ensure `.env` exists in project root
```cmd
copy .env_example .env
```
Then edit `.env` with your database credentials.

### Test Failures
If tests fail:
1. Verify database is running and accessible
2. Check `.env` has correct credentials
3. Ensure mock data was inserted (`first_setup/setup_all.sql`)
4. Review test output for specific error messages

## Continuous Integration

To run tests in CI/CD:
```yaml
# Example GitHub Actions
- name: Run tests
  run: |
    pip install -r requirements.txt
    pytest -v --cov=. --cov-report=xml
```

## Coverage Goals

Target coverage areas:
- Database connectivity: 100%
- Schema validation: 100%
- Configuration: 90%+
- Integration tests: 80%+

## Adding Tests for New Features

When adding new database tables or features:

1. Update `conftest.py` with new test data
2. Add tests to `test_infrastructure.py` for schema validation
3. Add integration tests in appropriate file
4. Run tests to ensure they pass
5. Check coverage report

## Test Performance

- Total tests: ~60+
- Typical runtime: 5-15 seconds (depending on database)
- Session-scoped fixtures minimize connection overhead

## Support

For test-related issues:
1. Check this README
2. Review test output carefully
3. Verify database and environment setup
4. Check fixture definitions in `conftest.py`
