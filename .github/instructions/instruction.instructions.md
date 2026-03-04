---
applyTo: '**/*.ts'
---
# Project Instructions - Passport Portal

## 📋 Tổng Quan

Document này quy định cách setup và sử dụng Passport Portal project với Docker, Oracle Database 23ai, Flask, và các security policies (OLS/MAC/VPD).

---

## 🚀 Quick Start (Docker - Recommended)

### Yêu cầu
- Docker Desktop (4GB+ RAM)
- 10GB free disk space
- PowerShell hoặc Terminal

### Setup Mới (New Device)

```powershell
# 1. Clone repository
git clone <repository-url>
cd passport_app

# 2. Configure environment
cd docker
cp .env.example .env
# Edit .env if needed (default values work for development)

# 3. Start Docker services (automatic setup runs)
docker compose up -d

# 4. Monitor initialization (2-3 minutes on first boot)
docker compose logs -f oracle
# Chờ đợi: "✓ SETUP COMPLETE!"

# 5. Verify setup completed
docker compose ps
# Cả 2 containers phải là "Up (healthy)"

# 6. Run tests to verify all policies
cd ..
docker cp test/sql/test_all_access_control.sql passport_oracle:/tmp/
docker exec passport_oracle sqlplus /nolog @/tmp/test_all_access_control.sql
```

### Truy cập Hệ Thống

| Dịch Vụ | URL | Tài Khoản |
|---------|-----|----------|
| **Web App** | http://localhost:5555 | xt_user / password123 |
| **Oracle DB** | localhost:1522 | PASSPORT_APP / Pass1234 |
| **EM Express** | http://localhost:5501/em | sys / xuanquang |

**Tài Khoản Test:**
- `xt_user` / password123 - Verification Department (có quyền xem CONFIDENTIAL data)
- `xd_user` / password123 - Approval Department (bị chặn xem SUBMITTED apps)
- `lt_user` / password123 - Storage Department
- `gs_user` / password123 - Supervision (audit access)

---

## 📁 Directory Structure

```
docker/
├── docker-compose.yml           # Service definitions
├── Dockerfile                   # Oracle container
├── Dockerfile.flask             # Flask container
├── .env.example                 # Environment template
├── README.md                    # Docker documentation
└── oracle-scripts/
    ├── setup/                   # First-time initialization (8 scripts)
    │   ├── 00_run_setup.sh      # Main setup orchestrator
    │   ├── 01_create_security_admins.sql
    │   ├── 02_database_schema.sql
    │   ├── 03_create_app_users.sql
    │   ├── 04_grant_lbacsys_privs.sql
    │   ├── 05_enable_ols.sql
    │   ├── 06_ols_policy_setup.sql
    │   ├── 07_seed_ols_data.sql
    │   └── 08_vpd_policies.sql
    └── startup/
        └── 99_healthcheck.sql

test/
├── sql/                         # SQL integration tests
│   ├── test_all_access_control.sql  # XT & XD AC test suite (11 tests)
│   ├── test_lt_gs_access.sql        # LT & GS AC test suite (9 tests)
│   ├── run_tests.sh             # Test runner script
│   └── README.md                # SQL test documentation
├── test_xt_module.py            # XT user tests (11 tests)
├── test_xd_module.py            # XD user tests (5 tests)
└── conftest.py                  # Pytest fixtures

docs/
├── DOCKER_SETUP_GUIDE.md        # Development workflow
├── access_control_policy.md     # MAC/OLS/VPD rules
├── database_schema.md           # Table definitions
├── XD_USER/, XT_USER/           # Role-specific guides
└── LT_USER/, GS_USER/           # Storage & Supervision guides
```

---

## 🐳 Automatic Setup Process

Docker tự động chạy 8 scripts theo thứ tự:

| # | Script | Thời gian | Mô tả |
|---|--------|----------|-------|
| 1 | `01_create_security_admins.sql` | ~5s | Tạo PP_SEC_ADMIN, PP_SEC_MGR |
| 2 | `02_database_schema.sql` | ~10s | Tạo tables + sample data (3 apps) |
| 3 | `03_create_app_users.sql` | ~5s | Tạo XT_USER, XD_USER, LT_USER, GS_USER |
| 4 | `04_grant_lbacsys_privs.sql` | ~5s | Grant OLS privileges |
| 5 | `05_enable_ols.sql` | ~5s | Enable Oracle Label Security |
| 6 | `06_ols_policy_setup.sql` | ~10s | Tạo OLS policies và labels (all 4 users) |
| 7 | `07_seed_ols_data.sql` | ~5s | Seed OLS labels vào data |
| 8 | `08_vpd_policies.sql` | ~10s | Tạo VPD functions + apply policies (all users) |

**Tổng thời gian:** ~60 giây

**Sample Data Được Tạo:**
- 3 Residents: 111111111111, 222222222222, 333333333333
- 3 Applications: SUBMITTED, VERIFIED, APPROVED statuses
- 4 Users: xt_user, xd_user, lt_user, gs_user
- 4 Roles: XT, XD, LT, GS

---

## 👥 User Responsibilities Matrix

### Nguyên Tắc: Separation of Duties

#### 1️⃣ Principles

**Separation of Duties**
- SYS/SYSDBA chỉ dùng cho **bootstrap** (khởi tạo) và tác vụ DBA bắt buộc
- Quản trị bảo mật được tách thành các vai trò riêng:
  - **OLS Admin**: Quản trị Oracle Label Security policy và labels
  - **VPD Admin**: Quản trị VPD/RLS policies
  - **Audit Admin**: Quản trị audit policies
  - **Audit Viewer**: Chỉ đọc và phân tích audit logs

**Least Privilege**
- Mỗi user chỉ được cấp quyền tối thiểu để thực hiện đúng nhiệm vụ
- Không dùng SYS để thao tác policy thường xuyên
- Tránh cấp quyền "bypass enforcement" (ví dụ EXEMPT ACCESS POLICY) cho user nghiệp vụ

**Testing Integrity**
- ❌ **KHÔNG** kiểm thử VPD/OLS bằng SYS vì có thể bypass enforcement
- ✅ Kiểm thử bằng business users (XT_USER, XD_USER, LT_USER, GS_USER)

---

#### 2️⃣ Users & Naming Standard

**Naming Convention**
- Prefix hệ thống: `PP_`
- **Role-based admin accounts:**
  - `PP_OLS_ADMIN` – OLS security officer
  - `PP_VPD_ADMIN` – VPD/RLS manager
  - `PP_AUDIT_ADMIN` – Audit policy administrator
  - `PP_AUDIT_VIEWER` – Read-only audit reviewer
- **Application schema owner:** `PASSPORT_APP`
- **Business end-users:** `XT_USER`, `XD_USER`, `LT_USER`, `GS_USER`

**Password Rule**
- Lab: password đơn giản trong `.env` để tiện chạy script
- Production: Không đặt password = username, sử dụng vault

---

#### 3️⃣ Responsibility Matrix

```
┌─────────────────────────────────────────────────────────────────┐
│ SYS (SYSDBA) - Bootstrap Only (Docker Startup)                  │
│   ✅ Create users, schema, enable OLS                           │
│   ❌ NO business operations, NO testing                         │
├─────────────────────────────────────────────────────────────────┤
│ LBACSYS - OLS System Account (One-time)                         │
│   ✅ System-level OLS setup (if required by Oracle docs)        │
│   ❌ NO business label operations                               │
├─────────────────────────────────────────────────────────────────┤
│ PP_OLS_ADMIN - OLS Security Officer                             │
│   ✅ Create/alter OLS policy, labels, components                │
│   ✅ Apply OLS policy to tables                                 │
│   ✅ Assign OLS labels to users                                 │
│   ❌ NO VPD policies, NO audit policies                         │
├─────────────────────────────────────────────────────────────────┤
│ PP_VPD_ADMIN - VPD/RLS Manager                                  │
│   ✅ Create/maintain VPD policy functions                       │
│   ✅ Add/alter/drop VPD policies (DBMS_RLS)                     │
│   ✅ Maintain application context                               │
│   ❌ NO OLS labels, NO audit policies                           │
├─────────────────────────────────────────────────────────────────┤
│ PP_AUDIT_ADMIN - Audit Policy Administrator                     │
│   ✅ Create/alter/enable unified audit policies                 │
│   ✅ Configure audit settings                                   │
│   ❌ NO OLS/VPD policies                                        │
├─────────────────────────────────────────────────────────────────┤
│ PP_AUDIT_VIEWER - Audit Reviewer (Read-only)                    │
│   ✅ Read audit trails/views                                    │
│   ✅ Export audit reports                                       │
│   ❌ NO create/alter policies                                   │
├─────────────────────────────────────────────────────────────────┤
│ Business Users - Daily Operations                               │
│   XT_USER (CONFIDENTIAL): Verify residents                      │
│   XD_USER (SECRET): Approve applications                        │
│   LT_USER (UNCLASSIFIED): Issue passports                       │
│   GS_USER (TOP_SECRET): Supervision                             │
│   ✅ Business operations only                                   │
│   ❌ NO policy administration                                   │
└─────────────────────────────────────────────────────────────────┘
```

---

#### 4️⃣ Application Schema Owner Rule

**Default Rule**
- Schema owner (PASSPORT_APP) không phải end-user
- Schema owner chỉ sở hữu objects (tables, packages)

**Anti-pattern to Avoid**
- ❌ Không set schema owner = "FULL bypass / all access" khi chạy enforcement demo
- ❌ Không dùng PASSPORT_APP để test OLS/VPD (sẽ mất ý nghĩa enforcement)

**Recommended Patterns**
- Demo/Lab: chạy nghiệp vụ bằng XT_USER, XD_USER, LT_USER, GS_USER
- App thực: dùng proxy/auth context để policy dựa trên end-user identity

---

#### 5️⃣ Docker Script Ownership Rules

**File Locations**
- Setup Scripts: `docker/oracle-scripts/setup/`
  - User Creation: `01_create_security_admins.sql`, `03_create_app_users.sql`
- Environment Config: `docker/.env`

**Change Management**
- Khi thêm user mới:
  - ✅ BẮT BUỘC update `03_create_app_users.sql`
  - ✅ Update `.env` với password/env vars
  - ✅ Gắn role nghiệp vụ và (nếu dùng OLS) gắn label theo matrix

**Enforcement Consistency**
- Mọi thay đổi VPD/OLS/Audit phải có script tương ứng trong setup/
- Tránh thao tác tay trong database vì khó tái lập

---

#### 6️⃣ Quick Reference – Who Does What

| Task | Run As |
|------|--------|
| Create users, schema objects, bootstrap | **SYS** (SYSDBA) |
| OLS policy + labels + user authorizations | **PP_OLS_ADMIN** |
| VPD/RLS policies (DBMS_RLS) | **PP_VPD_ADMIN** |
| Create/enable audit policies | **PP_AUDIT_ADMIN** |
| Read audit trails, reporting | **PP_AUDIT_VIEWER** |
| Business operations | **XT_USER / XD_USER / LT_USER / GS_USER** |

---

### System Users (Docker Setup)

| User | Purpose | Khi Tạo | Responsibility |
|------|---------|---------|----------------|
| **SYS** | Bootstrap only | Step 1-8 tự động | Create all users & schema |
| **LBACSYS** | OLS system setup | Step 4-5 tự động | System-level OLS only |
| **PP_OLS_ADMIN** | OLS Security Officer | Step 1 tự động | OLS policies & labels |
| **PP_VPD_ADMIN** | VPD/RLS Manager | Step 1 tự động | VPD policies & functions |
| **PP_AUDIT_ADMIN** | Audit Administrator | Step 1 tự động | Audit policies |
| **PP_AUDIT_VIEWER** | Audit Reviewer | Step 1 tự động | Read-only audit access |

### Application Users

| User | Password | Level | Compartments | Purpose |
|------|----------|-------|--------------|---------|
| **XT_USER** | *(see .env)* | CONFIDENTIAL | PERSONAL_INFO | Verify residents |
| **XD_USER** | *(see .env)* | SECRET | APPROVAL_DATA | Approve applications |
| **LT_USER** | *(see .env)* | UNCLASSIFIED | - | Issue passports |
| **GS_USER** | *(see .env)* | TOP_SECRET | ALL | Audit activities |

---

## 📁 User Configuration

Xem file `docker/.env` để biết danh sách users và credentials.

> [!IMPORTANT]
> Khi tạo user mới, **LUÔN** update `.env` với thông tin user đó!

---

## 📝 Coding Rules

### 1. SQL Script Headers

Mỗi SQL script PHẢI có header comment:

```sql
-- ============================================
-- Script: [Tên script]
-- Purpose: [Mô tả ngắn]
-- Run As: [SYS as SYSDBA, PP_SEC_ADMIN, etc.]
-- ============================================
-- Sử dụng trong Docker hoặc local
-- ============================================
```

### 2. User Separation (Bắt Buộc)

> [!CAUTION]
> **KHÔNG BAO GIỜ** sửa các scripts trong `docker/oracle-scripts/setup/`!
> **LUôN** chạy setup thông qua Docker!

| Task | Đúng | Sai |
|------|------|-----|
| Initial setup | `docker compose up -d` | Chạy scripts thủ công |
| Tạo OLS policy | Modify docker scripts | SYS quản lý sau |
| Tạo VPD policy | Modify docker scripts | PP_SEC_MGR quản lý sau |
| Gán labels | Modify docker scripts | PP_SEC_ADMIN quản lý sau |

### 3. Password Management

```env
# File: docker/.env
ORACLE_PWD=xuanquang          # SYS password (từ .env.example)
JWT_SECRET=your_secret        # Flask JWT secret
DATA_ENCRYPT_KEY=your_key     # Fernet encryption key
```

**Production Rules:**
- ✅ Development: Sử dụng default passwords từ `.env.example`
- ✅ Never commit `.env` file to Git
- ✅ Production: Thay đổi tất cả passwords
- ✅ Sensitive passwords: Lưu trong secure vault

### 4. Adding New Features

#### Modifying Database
```powershell
# 1. Tạo migration script
touch database/migrations/001_feature_name.sql

# 2. Test trong Docker
docker cp database/migrations/001_feature_name.sql passport_oracle:/tmp/
docker exec passport_oracle sqlplus PASSPORT_APP/Pass1234@localhost:1521/FREEPDB1 @/tmp/001_feature_name.sql

# 3. Update docker setup scripts nếu cần
# 4. Tạo rollback script
touch database/migrations/001_feature_name_rollback.sql
```

#### Adding API Endpoints
```python
# api/new_module.py
from flask import Blueprint, request, jsonify
from utils.auth_utils import token_required, role_required

new_bp = Blueprint('new', __name__)

@new_bp.route('/endpoint', methods=['GET'])
@token_required
@role_required(['XT', 'XD'])
def new_endpoint(current_user):
    """Endpoint description"""
    return jsonify({'status': 'success'})
```

#### Adding Tests
```python
# test/test_new_module.py
import pytest

def test_new_endpoint(client, xt_token):
    """Test endpoint"""
    response = client.get('/api/endpoint',
        headers={'Authorization': f'Bearer {xt_token}'})
    assert response.status_code == 200
```

---

## 🧪 Testing

### Master Security Test
```powershell
# Copy master test to container
docker cp test/sql/master_security_test.sql passport_oracle:/tmp/

# Run complete security validation (30+ tests)
docker exec passport_oracle sqlplus /nolog @/tmp/master_security_test.sql
```

**Tests:**
- Infrastructure: OLS enabled, VPD policies active
- User Labels: All 4 users (XT, XD, LT, GS)
- Data Labeling: RESIDENTDATA, APPLICATIONS, AUDITLOG
- Access Control: 18 user-specific tests
- Data Isolation: Cross-user access matrix

**Expected: 30+ tests ✅ ALL PASS**

### Python Tests
```powershell
# All tests
python -m pytest test/ -v

# Specific module
python -m pytest test/test_xt_module.py -v
python -m pytest test/test_xd_module.py -v

# With coverage
python -m pytest test/ --cov=api --cov=utils
```

**Test Coverage:**
- Infrastructure Tests: ~10 tests (connectivity, config, schema)
- XT Module: 11 tests (authentication, RBAC, encryption)
- XD Module: 5 tests (OLS/VPD, access control)
- User Operations: 6 tests (CRUD, password validation)
- Audit Logging: 8 tests (audit trail functionality)
- SQL Master Test: 30+ tests (OLS/MAC, VPD/RLS, permissions, isolation)
- **Total: 70+ tests, 95%+ coverage**

---

## 🔒 Security Policies (Automatic)

### Access Control Matrix

| Table | XT_USER | XD_USER | LT_USER | GS_USER | Enforcement |
|-------|---------|---------|---------|---------|-------------|
| **RESIDENTDATA** | ✅ Read | ❌ Hidden | ❌ Hidden | ✅ Read | OLS (CONFIDENTIAL) |
| **APPLICATIONS (SUBMITTED)** | ✅ R/W | ❌ Hidden | ❌ Hidden | ✅ Read | VPD SELECT |
| **APPLICATIONS (VERIFIED)** | ✅ Read | ✅ R/W | ❌ Hidden | ✅ Read | VPD UPDATE |
| **AUDITLOG** | ❌ Hidden | ❌ Hidden | ❌ Hidden | ✅ Read | OLS (TOP_SECRET) |

### OLS Labels (Automatic)
- XT_USER: Level=CONFIDENTIAL, Compartments=PERSONAL_INFO (C:PI)
- XD_USER: Level=SECRET, Compartments=APPROVAL_DATA (S:AD)
- LT_USER: Level=UNCLASSIFIED (UC)
- GS_USER: Level=TOP_SECRET, Compartments=ALL (TS:PI,AD,AU)

### VPD Policies (Automatic)
- **XT_UPDATE_POLICY**: XT chỉ update SUBMITTED applications
- **XD_SELECT_POLICY**: XD chỉ thấy VERIFIED/APPROVED/REJECTED
- **XD_UPDATE_POLICY**: XD chỉ update VERIFIED applications

---

## 🛠️ Common Docker Commands

### Container Management
```powershell
# Stop services
docker compose down

# Stop and remove all data (fresh start)
docker compose down -v

# Restart
docker compose restart

# View logs
docker compose logs -f oracle   # Oracle logs
docker compose logs -f flask    # Flask logs
```

### Database Access
```powershell
# Connect as PASSPORT_APP
docker exec -it passport_oracle sqlplus PASSPORT_APP/Pass1234@localhost:1521/FREEPDB1

# Connect as XT_USER
docker exec -it passport_oracle sqlplus XT_USER/XT_USER@localhost:1521/FREEPDB1

# Connect as SYS
docker exec -it passport_oracle sqlplus sys/xuanquang@localhost:1521/FREEPDB1 as sysdba
```

### Health Checks
```powershell
# Check container status
docker compose ps

# Verify VPD policies
docker exec passport_oracle sqlplus -S sys/xuanquang@localhost:1521/FREEPDB1 as sysdba <<< "SELECT object_name, policy_name FROM DBA_POLICIES WHERE object_owner='PASSPORT_APP';"

# Verify test data
docker exec passport_oracle sqlplus -S PASSPORT_APP/Pass1234@localhost:1521/FREEPDB1 <<< "SELECT COUNT(*) FROM Applications;"
```

---

## 📚 Documentation

| Document | Mô tả |
|----------|-------|
| [Docker README](docker/README.md) | Complete Docker setup guide |
| [Development Guide](docs/DOCKER_SETUP_GUIDE.md) | Development workflow |
| [SQL Test Guide](test/sql/README.md) | SQL testing documentation |
| [Access Control Policy](docs/access_control_policy.md) | MAC/OLS/VPD rules |
| [Database Schema](docs/database_schema.md) | Table definitions |
| [Test Results](TEST_RESULTS.md) | Test verification report |

---

## 🎯 Verification Checklist

Sau khi setup, xác minh:

- [ ] Docker containers running và healthy (`docker compose ps`)
- [ ] Setup scripts completed (8/8) - check logs
- [ ] Sample data loaded (3 apps, 3 residents, 4 users)
- [ ] SQL tests pass: `docker exec passport_oracle sqlplus /nolog @/tmp/test_all_access_control.sql`
- [ ] Python tests pass: `pytest test/ -v`
- [ ] Web UI accessible: http://localhost:5555
- [ ] Can login as xt_user and xd_user
- [ ] VPD policies working: XD_USER không thấy SUBMITTED apps
- [ ] OLS labels working: XT_USER có thể xem RESIDENTDATA, XD_USER không

---

## 💡 Tips for Development

1. **Docker First**: Tất cả development đều trong Docker
2. **Never Modify Setup**: Các scripts trong `docker/oracle-scripts/setup/` là sacred
3. **Test Everything**: Chạy SQL + Python tests sau mỗi thay đổi
4. **Git Workflow**: Feature branches, never commit directly to main
5. **Environment Variables**: Không bao giờ commit `.env` file

---

## 🔧 Troubleshooting

### Oracle Won't Start
```powershell
# Check Docker has 4GB+ RAM
# Check disk space: docker system df

# Re-run setup
docker exec passport_oracle bash /opt/oracle/scripts/setup/00_run_setup.sh

# Check logs
docker compose logs oracle | grep ERROR
```

### VPD Policies Not Working
```powershell
# Verify policies exist
docker exec passport_oracle sqlplus -S sys/xuanquang@localhost:1521/FREEPDB1 as sysdba <<< "SELECT * FROM DBA_POLICIES WHERE object_owner='PASSPORT_APP';"

# If missing, re-run step 8
docker exec passport_oracle sqlplus sys/xuanquang@localhost:1521/FREEPDB1 as sysdba @/opt/oracle/scripts/setup/08_apply_vpd.sql
```

### Test Data Missing
```powershell
# Re-run setup
docker exec passport_oracle bash /opt/oracle/scripts/setup/00_run_setup.sh

# Verify data
docker exec passport_oracle sqlplus -S PASSPORT_APP/Pass1234@localhost:1521/FREEPDB1 <<< "SELECT COUNT(*) as app_count FROM Applications; SELECT COUNT(*) as resident_count FROM ResidentData;"
```

---

**Status: Production Ready** ✅

All setup automated, all security policies verified and working!

