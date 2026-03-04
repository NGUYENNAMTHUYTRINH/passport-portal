# Passport Issuance System

A web-based passport application system built with Flask and Oracle Database, implementing Mandatory Access Control (MAC) for the Database Security course.

## � Quick Start (Docker - RECOMMENDED)

### New Team Member / New Device
```bash
# 1. Clone repository
git clone <repository-url>
cd passport_app/docker

# 2. Start Docker (auto-setup: 2-3 minutes)
docker compose up -d

# 3. Monitor initialization
docker compose logs -f oracle
# Wait for: "✓ SETUP COMPLETE!"

# 4. Access application
# Web: http://localhost:5555
# Login: xt_user / password123
```

**✅ Setup chạy TỰ ĐỘNG** - Không cần command thủ công!

> � **Detailed guides**:
> - Team members: [TEAM_QUICK_START.md](TEAM_QUICK_START.md)
> - Developers: [docker/README.md](docker/README.md)
> - Production: Use backup/restore (see Docker README)

### Data Persistence
- ✅ `docker compose down` → Data **KEPT**
- ❌ `docker compose down -v` → Data **DELETED** (fresh start)
- ✅ `docker compose restart` → Data **KEPT**

**Test accounts** (password: `password123`):
- `xt_user` - Verification Department (CONFIDENTIAL access)
- `xd_user` - Approval Department (SECRET access)
- `lt_user` - Storage Department (UNCLASSIFIED)
- `gs_user` - Supervision (TOP_SECRET access)

---

## System Overview

This system manages the first-time passport issuance process with MAC to protect sensitive citizen information.

### Departments

| Code | Department | Function |
|------|------------|----------|
| XT | Verification | Receive applications, verify citizen information |
| XD | Approval | Review verified applications, make approval decisions |
| LT | Storage | Store approved passports, notify citizens |
| GS | Supervision | Monitor all activities, audit trail |

### MAC Security Model

```
Level          Description                    Access
--------------------------------------------------------------
UNCLASSIFIED   Policy information             XT, XD, LT, GS
CONFIDENTIAL   Personal info (ID, residence)  XT, GS only
SECRET         Form status, application data  XT, XD, GS
TOP_SECRET     Audit logs, decisions          GS only
```

### Data Flow

```
[Citizen] --> [XT: Verify] --> [XD: Approve] --> [LT: Issue] --> [Citizen]
                                     |
                              [GS: Monitor All]
```

---

## Project Structure

```
passport_app/
├── app.py              # Main Flask application
├── docker/             # Docker configuration
│   ├── Dockerfile      # Oracle DB image
│   ├── Dockerfile.flask # Flask app image
│   ├── docker-compose.yml
│   └── oracle-scripts/ # Database setup scripts
├── api/                # REST API endpoints
├── database/           # Database connection
├── utils/              # Utilities (crypto, auth, audit)
├── templates/          # HTML templates
└── docs/               # System documentation
```

---

## Local Development (Without Docker)

1. Install Oracle 23ai Free locally
2. Run setup scripts from `docker/oracle-scripts/setup/` in order
3. Create virtual environment:
   ```cmd
   python -m venv venv
   venv\Scripts\activate
   pip install -r requirements.txt
   ```
4. Copy `.env_example` to `.env` and configure
5. Run: `python app.py`

---

## 🔒 Security Features

### Implementation Status: ✅ PRODUCTION READY

| Feature | Implementation | Status | Test Results |
|---------|----------------|--------|--------------|
| **Access Control** | Oracle Label Security (OLS/LBACSYS) | ✅ ENABLED | [Verified](SECURITY_VERIFICATION_REPORT_FINAL.md) |
| **Row-Level Security** | Virtual Private Database (VPD) | ✅ ENFORCED | [Verified](SECURITY_VERIFICATION_REPORT_FINAL.md) |
| **Data Encryption** | Fernet for sensitive information | ✅ IMPLEMENTED | In app.py |
| **Audit Trail** | Complete logging system | ✅ READY | Infrastructure configured |
| **Authentication** | JWT tokens + user isolation | ✅ IMPLEMENTED | test/test_user_operations.py |

### OLS (Mandatory Access Control)
- **Policy**: PASSPORT_POLICY enabled
- **Levels**: 4 (UNCLASSIFIED, CONFIDENTIAL, SECRET, TOP_SECRET)
- **Compartments**: 3 (PERSONAL_INFO, APPROVAL_DATA, AUDIT_DATA)
- **Protected Tables**: RESIDENTDATA, APPLICATIONS, AUDITLOG
- **User Labels**: XT_USER (C:PI), XD_USER (S:AD), GS_USER (TS:PI,AD,AU)

### VPD (Row-Level Security)
- **Custom Policies**: 3 policies on APPLICATIONS table
  - `XD_SELECT_POLICY` - Can view VERIFIED/APPROVED/REJECTED only
  - `XD_UPDATE_POLICY` - Can update VERIFIED status only
  - `XT_UPDATE_POLICY` - Can update SUBMITTED status only
- **Policy Functions**: 2 active functions (XD_SELECT_POLICY_FUNC, XD_UPDATE_POLICY_FUNC)

### Security Verification
**Run comprehensive health check:**
```cmd
cd test\sql
.\run_complete_health_check.bat
```

Or manually:
```cmd
# Full verification
docker exec passport_oracle sqlplus -S "sys/xuanquang@localhost:1521/FREEPDB1 as sysdba" "@/tmp/health_check_complete.sql"

# Test XT_USER
docker exec passport_oracle sqlplus -S "XT_USER/XT_USER@localhost:1521/FREEPDB1" "@/tmp/test_functional_access.sql"

# Test XD_USER
docker exec passport_oracle sqlplus -S "XD_USER/XD_USER@localhost:1521/FREEPDB1" "@/tmp/test_functional_access.sql"
```

**Last Verification**: December 14, 2025 - All tests ✅ PASSED

See [SECURITY_VERIFICATION_REPORT_FINAL.md](SECURITY_VERIFICATION_REPORT_FINAL.md) for complete test results and evidence.

---

## Documentation

| Document | Description |
|----------|-------------|
| [Docker Setup](docker/README.md) | Container deployment guide |
| [Security Report](SECURITY_VERIFICATION_REPORT_FINAL.md) | OLS & VPD verification results |
| [Test Suite](test/README.md) | Health checks and functional tests |
| [Use Case Diagram](docs/use_case_diagram.md) | Actors and system interactions |
| [Database Schema](docs/database_schema.md) | Tables with MAC labels |
| [Access Control Policy](docs/access_control_policy.md) | MAC configuration details |

---

## License

Educational project for Database Security course.
