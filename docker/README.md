# Passport Portal - Docker Setup Guide

---

## Quick Start (5 phút)

```powershell
# 1. Clone & vào folder docker
git clone <repository-url>
cd passport_app/docker

# 2. Setup environment
cp .env.example .env

# 3. Chạy Docker (setup tự động)
docker compose up -d

# 4. Chờ hoàn tất (2-3 phút)
docker compose logs -f oracle

# 5. Kiểm tra (cả 2 container phải "healthy")
docker compose ps
```

✅ **Xong!** Toàn bộ cơ sở dữ liệu, user, policy được tạo tự động.

---

## Yêu Cầu

- **Docker Desktop** (4GB+ RAM)
- **10GB free disk space**
- **PowerShell** (Windows) hoặc **Terminal** (Linux/Mac)

---

## Truy Cập Hệ Thống

| Dịch Vụ | URL | Tài Khoản |
|---------|-----|----------|
| **Web App** | http://localhost:5555 | xt_user / password123 |
| **Oracle DB** | localhost:1522 | PASSPORT_APP / Pass1234 |
| **EM Express** | http://localhost:5501/em | sys / xuanquang |

---

## Cách Thực Hiện

### Lần Đầu Tiên
```powershell
docker compose up -d
docker compose logs -f oracle

# Chờ thông báo: "✓ SETUP COMPLETE!"
# Thời gian: ~2-3 phút
```

**Công việc tự động:**
- Tạo 4 security admins (PP_OLS_ADMIN, PP_VPD_ADMIN, PP_AUDIT_ADMIN, PP_AUDIT_VIEWER)
- Tạo 4 business users (XT_USER, XD_USER, LT_USER, GS_USER)
- Tạo database schema (PASSPORT_APP)
- Setup OLS policy (Oracle Label Security)
- Setup VPD policy (Virtual Private Database)
- Tạo sample data (3 residents, 3 applications)

### Lần Thứ 2 Trở Đi
```powershell
docker compose down    # Dừng service - DATA GIỮ NGUYÊN
docker compose up -d   # Bật service - Dùng data cũ (không setup lại)
```

### Reset Dữ Liệu
```powershell
docker compose down -v  # XÓA volume
docker compose up -d    # Setup tự động chạy lại, tạo data mới
```

---

## Kiểm Tra

### Health Check
```powershell
docker compose ps

# Kết quả: cả 2 container phải "Up (healthy)"
```

### Kết Nối Database
```powershell
docker exec passport_oracle sqlplus -S PASSPORT_APP/Pass1234@localhost:1521/FREEPDB1 <<< "SELECT COUNT(*) FROM Applications;"

# Kết quả: 3
```

### Chạy SQL Tests
```powershell
cd docker
docker cp ../test/sql/master_security_test.sql passport_oracle:/tmp/
docker exec passport_oracle sqlplus /nolog @/tmp/master_security_test.sql
```

### Chạy Python Tests
```powershell
cd ..
python -m pytest test/test_xt_module.py test/test_xd_module.py -v
```

---

## Kết Nối Database

### SQL Developer
```
Host: localhost
Port: 1522
User: XT_USER
Password: XT_USER (hoặc xem .env)
Service: FREEPDB1
```

### Command Line
```powershell
# Kết nối XT_USER
docker exec -it passport_oracle sqlplus XT_USER/XT_USER@localhost:1521/FREEPDB1

# Kết nối XD_USER
docker exec -it passport_oracle sqlplus XD_USER/XD_USER@localhost:1521/FREEPDB1

# Kết nối SYS (admin)
docker exec -it passport_oracle sqlplus sys/xuanquang@localhost:1521/FREEPDB1 as sysdba
```

---

## Quản Lý Docker

### Xem Logs
```powershell
docker compose logs -f oracle   # Oracle logs
docker compose logs -f flask    # Flask logs
docker compose logs -f          # Tất cả
```

### Dừng/Khởi Động
```powershell
docker compose down              # Dừng (giữ data)
docker compose down -v           # Dừng & XÓA data
docker compose restart           # Restart service
docker compose build --no-cache  # Build lại image
```

### Kiểm Tra Policy
```powershell
# VPD policies
docker exec passport_oracle sqlplus -S sys/xuanquang@localhost:1521/FREEPDB1 as sysdba <<< "SELECT object_name, policy_name FROM DBA_POLICIES WHERE object_owner='PASSPORT_APP';"

# OLS labels
docker exec passport_oracle sqlplus -S sys/xuanquang@localhost:1521/FREEPDB1 as sysdba <<< "SELECT table_name FROM DBA_OLS_TABLES WHERE table_owner='PASSPORT_APP';"
```

---

## Xử Lý Sự Cố

### Oracle Không Khởi Động
```powershell
# Kiểm tra Docker có đủ RAM không (4GB+)
# Xem logs
docker compose logs oracle

# Check disk space
docker system df

# Reset
docker compose down -v
docker compose up -d
```

### Setup Scripts Không Chạy
```powershell
# Chạy manual (an toàn, idempotent)
docker exec passport_oracle bash /opt/oracle/scripts/setup/00_run_setup.sh
```

### Update Setup Scripts (Development)
Nếu update file trong `docker/oracle-scripts/setup/`:
```powershell
# Cách tốt nhất: Restart container
# Script 99_auto_rerun.sh sẽ tự động detect thay đổi và re-run setup
docker compose restart oracle

# Hoặc nếu cần reset data:
docker compose down -v
docker compose up -d

# Manual run (nếu cần):
docker exec passport_oracle bash /opt/oracle/scripts/setup/00_run_setup.sh
```

**Cách hoạt động:**
- Files trong `docker/oracle-scripts/setup/` được mount từ host (volume)
- Khi container restart, script `99_auto_rerun.sh` chạy tự động
- Script detect thay đổi bằng file hash
- Nếu files thay đổi → run setup lại
- Nếu không thay đổi → skip (tiết kiệm thời gian)

### VPD Policy Không Hoạt Động
```powershell
# Kiểm tra function có tồn tại không
docker exec passport_oracle sqlplus -S sys/xuanquang@localhost:1521/FREEPDB1 as sysdba <<< "SELECT object_name FROM dba_objects WHERE owner='PASSPORT_APP' AND object_type='FUNCTION';"

# Nếu thiếu, chạy lại step 8
docker exec passport_oracle sqlplus sys/xuanquang@localhost:1521/FREEPDB1 as sysdba @/opt/oracle/scripts/setup/08_apply_vpd.sql
```

### Flask Không Kết Nối Oracle
```powershell
# Chờ Oracle healthy
docker compose ps

# Restart Flask
docker compose restart flask
```

---

## Dữ Liệu & Volume

### Thông Tin Quan Trọng

```
Volumes:
├── passport_portal_oracle_data (Data - persistent)
│   ├── Toàn bộ database data
│   ├── Tất cả users & policies
│   └── Sample data (residents, apps)
│
└── oracle-scripts/* (Scripts - mounted from host - development only)
    ├── Tự động reload khi update files local
    ├── Không cần rebuild Docker
    └── ⚠️ Chỉ dùng development, production thì remove mount
```

### Lệnh & Ảnh Hưởng Đến Data

| Lệnh | Data | Tái Setup |
|------|------|----------|
| `docker compose up -d` | ✅ Giữ | Chỉ nếu volume rỗng |
| `docker compose down` | ✅ Giữ | ❌ Không |
| `docker compose restart` | ✅ Giữ | ❌ Không |
| `docker compose down -v` | ❌ XÓA | ✅ Có |

---

## Cấu Trúc Thư Mục

```
docker/
├── .env.example                 # Environment template
├── .env                         # Your config (tạo từ .env.example)
├── docker-compose.yml           # Service definitions
├── Dockerfile                   # Oracle image
├── Dockerfile.flask             # Flask image
├── README.md                    # File này
└── oracle-scripts/
    ├── setup/                   # Setup scripts (chạy 1 lần lúc boot đầu)
    │   ├── 00_run_setup.sh
    │   ├── 01_create_security_admins.sql
    │   ├── 02_database_schema.sql
    │   ├── 03_create_app_users.sql
    │   ├── 04_grant_lbacsys_privs.sql
    │   ├── 05_enable_ols.sql
    │   ├── 06_ols_policy_setup.sql
    │   ├── 07_vpd_policies.sql
    │   └── 08_apply_vpd.sql
    └── startup/
        └── 99_healthcheck.sql
```

---

## Environment Variables

Edit `.env` file:

```env
# Database
ORACLE_PWD=xuanquang              # SYS password
PP_OLS_ADMIN_PWD=OlsAdmin123      # OLS admin
PP_VPD_ADMIN_PWD=VpdAdmin123      # VPD admin
PP_AUDIT_ADMIN_PWD=AuditAdmin123  # Audit admin
PP_AUDIT_VIEWER_PWD=AuditViewer123 # Audit viewer

# Business Users
XT_USER_PWD=XT_USER
XD_USER_PWD=XD_USER
LT_USER_PWD=LT_USER
GS_USER_PWD=GS_USER

# Flask
JWT_SECRET=your_secret_here
DATA_ENCRYPT_KEY=your_key_here
```

⚠️ **Không commit `.env` vào Git!**

---

## Security Policies

### Oracle Label Security (OLS)
```
RESIDENTDATA: CONFIDENTIAL level

XT_USER (CONFIDENTIAL)    → ✅ Có quyền đọc
XD_USER (SECRET)          → ❌ Bị chặn
GS_USER (TOP_SECRET)      → ✅ Có quyền đọc
```

### Virtual Private Database (VPD)
```
APPLICATIONS table:

XT_USER:
  - SELECT: status = 'SUBMITTED'
  - UPDATE: status = 'SUBMITTED'

XD_USER:
  - SELECT: status IN ('VERIFIED', 'APPROVED', 'REJECTED')
  - UPDATE: status = 'VERIFIED'
```

### Expected Results
```
XT_USER:
  SELECT RESIDENTDATA    → ✅ 3 rows
  SELECT SUBMITTED apps → ✅ 1 row
  UPDATE SUBMITTED       → ✅ Success

XD_USER:
  SELECT RESIDENTDATA    → ❌ ORA-00942
  SELECT SUBMITTED apps → ❌ 0 rows
  SELECT VERIFIED apps   → ✅ 1 row
  UPDATE VERIFIED        → ✅ Success
```

---

## 🔒 Security Health Check

### Verify OLS & VPD are Working

**Automated test suite (Recommended):**
```powershell
cd ../test/sql
.\run_complete_health_check.bat
```

**Manual verification:**

1. **Health Check (SYS - comprehensive):**
```powershell
docker cp ../test/sql/health_check_complete.sql passport_oracle:/tmp/
docker exec passport_oracle sqlplus -S "sys/xuanquang@localhost:1521/FREEPDB1 as sysdba" "@/tmp/health_check_complete.sql"
```

2. **Test XT_USER:**
```powershell
docker cp ../test/sql/test_functional_access.sql passport_oracle:/tmp/
docker exec passport_oracle sqlplus -S "XT_USER/XT_USER@localhost:1521/FREEPDB1" "@/tmp/test_functional_access.sql"
```

3. **Test XD_USER:**
```powershell
docker exec passport_oracle sqlplus -S "XD_USER/XD_USER@localhost:1521/FREEPDB1" "@/tmp/test_functional_access.sql"
```

### Test Results (December 14, 2025)

**All tests ✅ PASSED:**

| Check | Result |
|-------|--------|
| OLS Enabled | ✅ TRUE |
| PASSPORT_POLICY | ✅ ENABLED |
| Security Levels (4) | ✅ UC, C, S, TS |
| Compartments (3) | ✅ PI, AD, AU |
| User Labels | ✅ XT_USER(C:PI), XD_USER(S:AD) |
| Table Protection | ✅ 3 tables |
| VPD Policies | ✅ 3 policies |
| VPD Functions | ✅ 2 VALID |
| **XT_USER Access** | ✅ 3 RESIDENTDATA rows |
| **XD_USER OLS Block** | ✅ ORA-00942 (correct!) |
| **XD_USER VPD Filter** | ✅ 0 SUBMITTED rows |
| **Policy Enforcement** | ✅ ORA-28115 on violation |

**See:** [Security Verification Report](../SECURITY_VERIFICATION_REPORT_FINAL.md)

---

## Testing

### SQL Developer
Xem hướng dẫn: [docs/XT_USER/GUIDE.md](../docs/XT_USER/GUIDE.md), [docs/XD_USER/GUIDE.md](../docs/XD_USER/GUIDE.md)

### WebApp
```
Login 1: xt_user / password123
         → Verification Dashboard visible
         → Can see residents & SUBMITTED apps

Login 2: xd_user / password123
         → Approval Dashboard visible
         → Cannot see residents (OLS blocks)
         → Cannot see SUBMITTED apps (VPD blocks)
```

---

## Best Practices

1. ✅ **Không sửa setup scripts** - dùng cho mỗi lần deploy mới
2. ✅ **Dùng `.env` cho mọi secrets** - không hardcode password
3. ✅ **Test sau khi setup** - chạy SQL & Python tests
4. ✅ **Backup trước thay đổi lớn** - dùng `backup_database.ps1`
5. ✅ **Giữ data trong volume** - không dùng `docker compose down -v` production
6. ✅ **Share Docker image hoặc backup** - cách dễ nhất share với team

---

## Tài Liệu Liên Quan

- [Quick Start Testing](../QUICK_START_TESTING.md) - Run security tests
- [Security Verification Report](../SECURITY_VERIFICATION_REPORT_FINAL.md) - Complete test results & evidence
- [Test Suite Guide](../test/README.md) - All testing information
- [SQL Tests Guide](../test/sql/README.md) - Detailed SQL test documentation
- [XT_USER Testing Guide](../docs/XT_USER/GUIDE.md) - Test XT access control
- [XD_USER Testing Guide](../docs/XD_USER/GUIDE.md) - Test XD access control  
- [Access Control Policy](../docs/access_control_policy.md) - Policy details
- [Project Instructions](../.github/instructions/instruction.instructions.md) - Development rules

---

**Status: Production Ready ✅**
