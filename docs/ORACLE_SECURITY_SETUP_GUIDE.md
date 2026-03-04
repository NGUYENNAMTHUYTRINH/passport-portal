# Hướng Dẫn Chi Tiết Setup Oracle Security

Tài liệu này giải thích chi tiết các bước setup Oracle Label Security (OLS) và Virtual Private Database (VPD) cho Passport Portal, bao gồm lý do và nguyên tắc bảo mật đằng sau mỗi bước.

## 📚 Mục Lục

1. [Tổng Quan Kiến Trúc Bảo Mật](#-tổng-quan-kiến-trúc-bảo-mật)
2. [Nguyên Tắc Separation of Duties](#-nguyên-tắc-separation-of-duties)
3. [Nguyên Tắc Least Privilege](#-nguyên-tắc-least-privilege)
4. [Chi Tiết Các Bước Setup](#-chi-tiết-các-bước-setup)
5. [Giải Thích OLS (Oracle Label Security)](#-giải-thích-ols)
6. [Giải Thích VPD (Virtual Private Database)](#-giải-thích-vpd)

---

## 🏗️ Tổng Quan Kiến Trúc Bảo Mật

### Các Lớp Bảo Mật

```
┌─────────────────────────────────────────────────────────────────┐
│                     APPLICATION LAYER                           │
│  Flask API + JWT Authentication + bcrypt Password Hashing      │
├─────────────────────────────────────────────────────────────────┤
│                     ENCRYPTION LAYER                            │
│  AES-256 Encryption cho id_number trong Applications           │
├─────────────────────────────────────────────────────────────────┤
│                     DATABASE VAULT                              │
│  Realm-based protection - chặn SYS/SYSTEM truy cập dữ liệu     │
├─────────────────────────────────────────────────────────────────┤
│                     MAC (Mandatory Access Control)              │
│  Oracle Label Security (OLS) - Row-level security by labels    │
├─────────────────────────────────────────────────────────────────┤
│                     DAC (Discretionary Access Control)          │
│  Virtual Private Database (VPD) - Row-level security by rules  │
├─────────────────────────────────────────────────────────────────┤
│                     RBAC (Role-Based Access Control)            │
│  Oracle Users + Grants + Roles                                  │
└─────────────────────────────────────────────────────────────────┘
```

### Các User Trong Hệ Thống

| User | Mật Khẩu | Vai Trò | Mô Tả |
|------|----------|---------|-------|
| `SYS` | (your password) | Database Admin | Quản trị toàn bộ database |
| `LBACSYS` | lbacsys | OLS Owner | Sở hữu các package OLS |
| `PP_SEC_ADMIN` | PP_SEC_ADMIN | OLS Administrator | Quản lý chính sách OLS |
| `PP_SEC_MGR` | PP_SEC_MGR | VPD Manager | Quản lý chính sách VPD |
| `PASSPORT_APP` | Pass1234 | Application Schema | Sở hữu tables ứng dụng |
| `XT_USER` | XT_USER | Verification User | User xác thực hồ sơ |

---

## 🔐 Nguyên Tắc Separation of Duties

### Tại Sao Cần Separation of Duties?

**Separation of Duties (SoD)** là nguyên tắc bảo mật yêu cầu:
- Không ai có toàn quyền trên hệ thống
- Các chức năng quan trọng được phân chia cho nhiều người
- Giảm rủi ro lạm dụng quyền hạn

### Phân Chia Vai Trò

```
┌─────────────────────────────────────────────────────────────────┐
│ SYS (SYSDBA)                                                     │
│  ✓ Tạo/xóa users                                                │
│  ✓ Grant privileges cơ bản                                      │
│  ✓ Apply OLS/VPD policies to tables                             │
│  ✓ Tạo OLS levels, compartments, labels                         │
│  ✗ KHÔNG quản lý policy logic                                   │
├─────────────────────────────────────────────────────────────────┤
│ LBACSYS                                                          │
│  ✓ Grant OLS privileges cho PP_SEC_ADMIN                        │
│  ✓ Sở hữu SA_* packages                                         │
│  ✗ KHÔNG tạo/sửa policies                                       │
├─────────────────────────────────────────────────────────────────┤
│ PP_SEC_ADMIN                                                     │
│  ✓ Tạo OLS policies                                             │
│  ✓ Định nghĩa cấu trúc policy                                   │
│  ✗ KHÔNG apply policies to tables (cần SYS)                     │
│  ✗ KHÔNG tạo levels/compartments (cần SYS)                      │
├─────────────────────────────────────────────────────────────────┤
│ PP_SEC_MGR                                                       │
│  ✓ Tạo VPD policy functions                                     │
│  ✓ Định nghĩa logic VPD                                         │
│  ✗ KHÔNG apply policies (cần SYS)                               │
│  ✗ KHÔNG quản lý OLS                                            │
└─────────────────────────────────────────────────────────────────┘
```

### Lý Do Phân Chia Như Vậy

1. **SYS không quản lý policy logic**
   - Admin database không nên hiểu/sửa business rules
   - Tránh SYS vô tình phá vỡ security policies

2. **PP_SEC_ADMIN không thể apply policies**
   - Đây là giới hạn của Oracle: chỉ SYS/SYSDBA hoặc table owner mới có quyền
   - Đảm bảo cần 2 người để setup hoàn chỉnh OLS

3. **LBACSYS chỉ grant, không create**
   - LBACSYS sở hữu OLS packages nhưng không nên tự tạo policies
   - Vai trò trung gian: nhận quyền từ SYS, grant tiếp cho PP_SEC_ADMIN

---

## 🛡️ Nguyên Tắc Least Privilege

### Tại Sao Cần Least Privilege?

**Least Privilege** yêu cầu mỗi user chỉ có **đúng quyền cần thiết** để hoàn thành công việc, không hơn.

### Ví Dụ Áp Dụng

| User | Trước (Over-privileged) | Sau (Least Privilege) |
|------|-------------------------|----------------------|
| PP_SEC_ADMIN | `GRANT ALL ON tables` | `GRANT SELECT, UPDATE ON tables` |
| PP_SEC_MGR | `GRANT ALL + EXEMPT ACCESS POLICY` | `GRANT SELECT ON tables` |
| LBACSYS | `GRANT ALL WITH GRANT OPTION` | `GRANT SELECT, UPDATE WITH GRANT OPTION` |
| XT_USER | Full table access | OLS-restricted (C:PI only) + VPD-restricted (SUBMITTED only) |

### Lý Do

1. **Giảm attack surface**
   - Nếu account bị compromise, damage limited

2. **Audit rõ ràng hơn**
   - Dễ trace ai làm gì khi mỗi người có quyền riêng biệt

3. **Compliance requirements**
   - PCI-DSS, HIPAA, SOX đều yêu cầu Least Privilege

---

## 📋 Chi Tiết Các Bước Setup

### Bước 0: Reset Database

```sql
-- USER: SYS as SYSDBA
-- File: 01_reset_database.sql

-- Kill sessions và drop users
-- Drop OLS Policy nếu có
```

**Lý do:** Đảm bảo clean state trước khi setup mới.

---

### Bước 1: Tạo Security Admin Users

```sql
-- USER: SYS as SYSDBA
-- File: 02_create_security_admins.sql

CREATE USER PP_SEC_ADMIN ...
GRANT LBAC_DBA TO PP_SEC_ADMIN;
GRANT EXECUTE ON SA_* TO PP_SEC_ADMIN;

CREATE USER PP_SEC_MGR ...
GRANT EXECUTE ON DBMS_RLS TO PP_SEC_MGR;
```

**Lý do:**
- `PP_SEC_ADMIN` cần `LBAC_DBA` role để quản lý OLS
- `PP_SEC_MGR` cần `EXECUTE ON DBMS_RLS` để tạo VPD functions
- Tách biệt 2 user cho OLS và VPD (Separation of Duties)

---

### Bước 2: Tạo Database và Tables

```sql
-- USER: SYS as SYSDBA
-- File: 03_create_database.sql

CREATE USER PASSPORT_APP ...
CREATE TABLE PASSPORT_APP.Roles ...
CREATE TABLE PASSPORT_APP.Users ...
CREATE TABLE PASSPORT_APP.ResidentData ...
CREATE TABLE PASSPORT_APP.Applications ...
CREATE TABLE PASSPORT_APP.AuditLog ...
```

**Lý do:**
- `PASSPORT_APP` là schema owner, chứa tất cả application data
- SYS tạo vì cần quyền CREATE USER

---

### Bước 3: Tạo XT_USER

```sql
-- USER: SYS as SYSDBA
-- File: 04_create_xt_user.sql

CREATE USER XT_USER ...
GRANT SELECT ON PASSPORT_APP.RESIDENTDATA TO XT_USER;
GRANT SELECT, UPDATE ON PASSPORT_APP.APPLICATIONS TO XT_USER;
```

**Lý do:**
- XT_USER là Verification Officer
- Chỉ cần SELECT để xem data, UPDATE để cập nhật status
- Không cần DELETE, INSERT (Least Privilege)

---

### Bước 4: Grant Privileges cho LBACSYS

```sql
-- USER: SYS as SYSDBA
-- File: 05_grant_lbacsys_privs.sql

GRANT EXECUTE ON SA_* TO LBACSYS WITH GRANT OPTION;
GRANT SELECT, UPDATE ON PASSPORT_APP.* TO LBACSYS WITH GRANT OPTION;
```

**Lý do:**
- LBACSYS cần `WITH GRANT OPTION` để có thể grant tiếp cho PP_SEC_ADMIN
- `SELECT, UPDATE` thay vì `ALL` (Least Privilege)

---

### Bước 5: LBACSYS Grant OLS Privileges

```sql
-- USER: LBACSYS
-- File: 06_enable_ols_lbacsys.sql

GRANT EXECUTE ON SA_* TO PP_SEC_ADMIN;
GRANT LBAC_DBA TO PP_SEC_ADMIN;
GRANT SELECT, UPDATE ON PASSPORT_APP.* TO PP_SEC_ADMIN;
```

**Lý do:**
- LBACSYS sở hữu SA_* packages, chỉ nó mới có thể grant
- Bước này tách biệt khỏi SYS (Separation of Duties)

---

### Bước 6: PP_SEC_ADMIN Tạo OLS Policy

```sql
-- USER: PP_SEC_ADMIN
-- File: 07_create_ols_policy.sql

SA_SYSDBA.CREATE_POLICY('PASSPORT_POLICY', 'OLS_LABEL', 'NO_CONTROL');
SA_SYSDBA.ENABLE_POLICY('PASSPORT_POLICY');
```

**Lý do:**
- PP_SEC_ADMIN tạo policy structure
- Không tạo được levels/compartments vì Oracle yêu cầu SYS

**Tại sao PP_SEC_ADMIN không thể tạo levels?**
- Oracle OLS yêu cầu `policy administrator privileges` để tạo components
- Privilege này chỉ có thể được grant bởi SYS sau khi policy được tạo
- Đây là design của Oracle để enforce Separation of Duties

---

### Bước 7: SYS Apply OLS

```sql
-- USER: SYS as SYSDBA
-- File: 08_apply_ols_sys.sql

-- Tạo Levels
SA_COMPONENTS.CREATE_LEVEL('PASSPORT_POLICY', 10, 'UC', 'UNCLASSIFIED');
SA_COMPONENTS.CREATE_LEVEL('PASSPORT_POLICY', 20, 'C', 'CONFIDENTIAL');
...

-- Tạo Compartments
SA_COMPONENTS.CREATE_COMPARTMENT('PASSPORT_POLICY', 100, 'PI', 'PERSONAL_INFO');
...

-- Tạo Labels
SA_LABEL_ADMIN.CREATE_LABEL('PASSPORT_POLICY', 2000, 'C:PI');
...

-- Apply to Tables
SA_POLICY_ADMIN.APPLY_TABLE_POLICY('PASSPORT_POLICY', 'PASSPORT_APP', 'RESIDENTDATA', 'READ_CONTROL');
...

-- Label existing data
UPDATE PASSPORT_APP.ResidentData SET OLS_LABEL = CHAR_TO_LABEL('PASSPORT_POLICY', 'C:PI');
...

-- Assign user labels
SA_USER_ADMIN.SET_USER_LABELS('PASSPORT_POLICY', 'XT_USER', 'C:PI', ...);
```

**Lý do từng phần:**

1. **Levels (UC, C, S, TS):**
   - Phân cấp độ mật: Unclassified < Confidential < Secret < Top Secret
   - User có level thấp không đọc được data level cao

2. **Compartments (PI, AD, AU):**
   - Phân loại theo chức năng: Personal Info, Approval Data, Audit Data
   - User phải có đúng compartment mới truy cập được

3. **Labels (C:PI, TS:AU):**
   - Kết hợp Level + Compartment
   - VD: C:PI = Confidential + Personal Info

4. **Apply to Tables:**
   - READ_CONTROL: Chỉ đọc được rows có label phù hợp
   - WRITE_CONTROL: Chỉ ghi được rows có label phù hợp

5. **Label existing data:**
   - Data phải có label, nếu không sẽ không ai thấy được

6. **Assign user labels:**
   - XT_USER được gán C:PI → có thể đọc data có label C:PI

---

### Bước 8: PP_SEC_MGR Tạo VPD Function

```sql
-- USER: PP_SEC_MGR
-- File: 09_create_vpd_function.sql

CREATE FUNCTION xt_application_update_policy(...)
BEGIN
    IF USER = 'XT_USER' THEN
        RETURN 'status = ''SUBMITTED''';
    ELSE
        RETURN NULL;
    END IF;
END;
```

**Lý do:**
- VPD function trả về WHERE clause được thêm vào query
- XT_USER chỉ UPDATE được rows có status='SUBMITTED'
- Các user khác không bị giới hạn (RETURN NULL)

---

### Bước 9: SYS Apply VPD

```sql
-- USER: SYS as SYSDBA
-- File: 10_apply_vpd_sys.sql

DBMS_RLS.ADD_POLICY(
    object_schema   => 'PASSPORT_APP',
    object_name     => 'APPLICATIONS',
    policy_name     => 'XT_UPDATE_POLICY',
    function_schema => 'PP_SEC_MGR',
    policy_function => 'xt_application_update_policy',
    statement_types => 'UPDATE'
);
```

**Lý do:**
- Chỉ SYS có quyền ADD_POLICY vào table của PASSPORT_APP
- PP_SEC_MGR tạo function, SYS apply function

---

## 🏷️ Giải Thích OLS

### OLS Là Gì?

**Oracle Label Security (OLS)** là cơ chế **Mandatory Access Control (MAC)**:
- Mỗi row có một **label** (nhãn bảo mật)
- Mỗi user có **clearance** (độ tin cậy)
- User chỉ truy cập được rows có label phù hợp với clearance

### Cấu Trúc Label

```
LABEL = LEVEL : COMPARTMENTS : GROUPS

Ví dụ: C:PI,AD
       │  └── Compartments: PI và AD
       └── Level: Confidential
```

### So Sánh User Labels và Data Labels

| Data Label | XT_USER (C:PI) | PASSPORT_APP (FULL) |
|------------|----------------|---------------------|
| UC | ✅ Đọc được | ✅ Đọc được |
| C:PI | ✅ Đọc được | ✅ Đọc được |
| C:AD | ❌ Không đọc được | ✅ Đọc được |
| TS:AU | ❌ Không đọc được | ✅ Đọc được |

---

## 📊 Giải Thích VPD

### VPD Là Gì?

**Virtual Private Database (VPD)** là cơ chế **Row-Level Security (RLS)**:
- Tự động thêm WHERE clause vào mọi query
- User không biết rows bị ẩn
- Transparent với application

### Cách VPD Hoạt Động

```sql
-- User chạy:
UPDATE PASSPORT_APP.Applications SET status = 'VERIFIED';

-- Oracle tự động thêm:
UPDATE PASSPORT_APP.Applications 
SET status = 'VERIFIED'
WHERE status = 'SUBMITTED';  -- ← VPD policy thêm vào
```

### So Sánh OLS vs VPD

| Đặc Điểm | OLS | VPD |
|----------|-----|-----|
| Loại | MAC (Mandatory) | DAC (Discretionary) |
| Cơ chế | Labels | WHERE clauses |
| Flexibility | Cứng nhắc, system-enforced | Linh hoạt, business rules |
| Use case | Classification (Secret, Top Secret) | Business logic (chỉ owner mới sửa) |
| Performance | Tốt hơn | Function call mỗi query |

---

## ✅ Kết Luận

Setup này đảm bảo:

1. **Defense in Depth**: Nhiều lớp bảo mật chồng lên nhau
2. **Separation of Duties**: Không ai có toàn quyền
3. **Least Privilege**: Mỗi user chỉ có quyền tối thiểu
4. **Audit Trail**: Mọi action được log trong AuditLog
5. **Compliance Ready**: Đáp ứng các chuẩn bảo mật (PCI-DSS, HIPAA)

---

**Tài liệu được tạo: 2025-12-11**
