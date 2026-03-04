# Oracle Database Vault - Complete Setup & Testing Guide

**Ngày tạo:** December 29, 2025  
**Phiên bản:** 2.0 (Updated với OLS Label Fix & Working Hours)  
**Mục đích:** Hướng dẫn setup thủ công từng bước và test cases đầy đủ

---

## Mục lục

1. [Tổng quan](#tổng-quan)
2. [Yêu cầu tiên quyết](#yêu-cầu-tiên-quyết)
3. [STEP 20-21: Enable Database Vault](#step-20-21-enable-database-vault)
4. [STEP 22: Create Database Vault Realm](#step-22-create-database-vault-realm)
5. [STEP 23: Create Command Rules](#step-23-create-command-rules)
6. [Test Cases Đầy Đủ](#test-cases-đầy-đủ)
7. [Troubleshooting](#troubleshooting)

---

## Tổng quan

### Kiến trúc bảo mật

Hệ thống Passport Portal sử dụng **3 lớp bảo mật** được tích hợp chặt chẽ để đảm bảo:
- **Separation of Duties** (tách biệt quyền hạn)
- **Least Privilege** (quyền tối thiểu cần thiết)
- **Defense in Depth** (bảo vệ nhiều tầng)

#### 1. Oracle Label Security (OLS) - Row-Level Security

**Mục đích:** Kiểm soát truy cập dữ liệu theo mức độ bảo mật

**Policy Name:** `PASSPORT_POLICY`

**Label Hierarchy:**
- **UC (1000)** - Unclassified: Dữ liệu đã xử lý xong, archive
  - LT_USER có quyền đọc để quản lý lưu trữ
- **C:PI (2000)** - Confidential:Personal Info: Hồ sơ đang xử lý
  - XT_USER, XD_USER có quyền đọc để xét duyệt
  - Chứa thông tin cá nhân nhạy cảm (CCCD, sinh nhật)
- **S:PI,AD (3000)** - Secret:Personal Info,Administrative: Hồ sơ đang kiểm tra
  - GS_USER có quyền đọc để giám sát
- **TS:PI,AD,AU (4000)** - Top Secret: Truy cập đầy đủ
  - Chỉ GS_USER (supervisor) có quyền

**Label Assignment:**
- **SUBMITTED** status → OLS_LABEL = 2000 (C:PI)
- **APPROVED/REJECTED** status → OLS_LABEL = 1000 (UC) để archive

---

#### 2. Virtual Private Database (VPD) - Status-Based Filtering

**Mục đích:** Lọc dữ liệu theo trạng thái workflow, đảm bảo mỗi vai trò chỉ thấy đúng giai đoạn công việc

**Policy Name:** `APPLICATIONS_STATUS_POLICY`

**Access Matrix:**

| User Role | SUBMITTED | UNDER_REVIEW | APPROVED | REJECTED | Mục đích |
|-----------|-----------|--------------|----------|----------|----------|
| XT_USER   | ✅        | ❌           | ❌       | ❌       | Xét duyệt ban đầu |
| XD_USER   | ✅        | ✅           | ✅       | ❌       | Phê duyệt hồ sơ |
| LT_USER   | ❌        | ❌           | ✅       | ✅       | Quản lý lưu trữ |
| GS_USER   | ✅        | ✅           | ✅       | ✅       | Giám sát toàn bộ |

**VPD Function:** `GET_STATUS_PREDICATE` - Tự động inject WHERE clause dựa trên SESSION_USER

---

#### 3. Oracle Database Vault (ODV) - Command-Level Protection

**Mục đích:** 
- Bảo vệ dữ liệu khỏi truy cập trái phép ở cấp độ lệnh SQL
- Kiểm soát thời gian truy cập (working hours)
- Ngăn chặn SYS/SYSDBA truy cập trực tiếp dữ liệu nhạy cảm
- Đảm bảo mọi truy cập đều thông qua application logic

### 3.1 Database Vault Realm

**Realm Name:** `PASSPORT_APPLICATIONS_REALM`

**Realm Type:** `MANDATORY` (realm_type = 1)
- Nghĩa: Bắt buộc kiểm tra authorization cho **TẤT CẢ** users, kể cả SYS/SYSDBA
- Khi user không được authorize: **ORA-47306 (realm violation)**
- Ngay cả SYS cũng KHÔNG thể bypass realm này

**Protected Objects:**
- `PASSPORT_APP.APPLICATIONS` table (toàn bộ dữ liệu hồ sơ)

**Authorized Users:**
- **PASSPORT_APP**: Schema owner, toàn quyền quản lý table
- **XT_USER**: Nhân viên xét duyệt
- **XD_USER**: Nhân viên phê duyệt
- **LT_USER**: Nhân viên lưu trữ
- **GS_USER**: Giám sát viên
- **SYS**: DBA (nhưng bị hạn chế bởi Command Rules)

**Lưu ý quan trọng:**
- Realm chỉ kiểm tra **có được phép truy cập hay không**
- Không kiểm tra **truy cập lúc nào** (do Command Rules đảm nhiệm)
- Không lọc dữ liệu theo row (do OLS + VPD đảm nhiệm)

---

### 3.2 Command Rules - Multi-Factor Access Control

**Rule Set Name:** `Multi_Factor_Access`

**Evaluation Mode:** `EVAL_ANY` 
- Nghĩa: **BẤT KỲ** rule nào = TRUE → cho phép truy cập
- Tất cả rules = FALSE → block với ORA-20001

**Protected Commands:** SELECT, INSERT, UPDATE, DELETE trên `PASSPORT_APP.APPLICATIONS`

---

#### Rule 1: SYS_WITH_CLIENT_ID

**Mục đích:** SYS chỉ được truy cập khi có CLIENT_IDENTIFIER hợp lệ

**Rule Expression:**
```sql
SYS_CONTEXT('USERENV', 'SESSION_USER') = 'SYS' 
AND SYS_CONTEXT('USERENV', 'CLIENT_IDENTIFIER') = 'PASSPORT_APP_CLIENT'
```

**Logic:**
- SYS/SYSDBA không thể truy cập trực tiếp dữ liệu
- Phải set CLIENT_IDENTIFIER trước:
  ```sql
  EXEC DBMS_SESSION.SET_IDENTIFIER('PASSPORT_APP_CLIENT');
  ```
- Đảm bảo mọi truy cập của SYS đều được ghi nhận (audit trail)

**Use Case:**
- Emergency access (khẩn cấp)
- Maintenance (bảo trì)
- Data recovery (phục hồi dữ liệu)

---

#### Rule 2: NON_SYS_IN_HOURS

**Mục đích:** Kiểm soát thời gian làm việc, ngăn truy cập ngoài giờ

**Rule Expression:**
```sql
SYS_CONTEXT('USERENV', 'SESSION_USER') = 'GS_USER'           -- 24/7 access
OR SYS_CONTEXT('USERENV', 'SESSION_USER') = 'PASSPORT_APP'   -- 24/7 access
OR (SYS_CONTEXT('USERENV', 'SESSION_USER') <> 'SYS'          -- Other users
    AND TO_NUMBER(TO_CHAR(SYSDATE, 'HH24')) BETWEEN 7 AND 22) -- 07:00-22:00
```

**Access Control Matrix:**

| User | Thời gian cho phép | Lý do |
|------|-------------------|-------|
| **GS_USER** | 24/7 | Giám sát viên cần truy cập bất kỳ lúc nào |
| **PASSPORT_APP** | 24/7 | Application service không bị giới hạn giờ |
| **XT_USER** | 07:00 - 22:00 | Nhân viên xét duyệt, giờ hành chính |
| **XD_USER** | 07:00 - 22:00 | Nhân viên phê duyệt, giờ hành chính |
| **LT_USER** | 07:00 - 22:00 | Nhân viên lưu trữ, giờ hành chính |

**Blocked Scenario:**
```sql
-- 23:00 - XT_USER cố truy cập
CONNECT XT_USER/Oracle_2024@FREEPDB1;
SELECT * FROM PASSPORT_APP.APPLICATIONS;
-- Result: ORA-20001: Access Denied: Check CLIENT_ID or Working Hours
```

---

### 3.3 Tích hợp 3 lớp bảo mật

**Flow khi user truy cập dữ liệu:**

```
1. ODV Realm Check
   ├─ User có trong authorized list?
   │  ├─ NO  → ORA-47306 (realm violation)
   │  └─ YES → Continue to step 2
   
2. ODV Command Rules Check (EVAL_ANY)
   ├─ Rule 1: SYS_WITH_CLIENT_ID = TRUE?
   │  └─ YES → Allow (bypass step 2b)
   ├─ Rule 2: NON_SYS_IN_HOURS = TRUE?
   │  └─ YES → Allow
   └─ All rules = FALSE → ORA-20001 (command rule violation)

3. VPD Status Filter
   ├─ Inject WHERE clause dựa trên SESSION_USER
   │  ├─ XT_USER: status = 'SUBMITTED'
   │  ├─ XD_USER: status IN ('SUBMITTED', 'UNDER_REVIEW', 'APPROVED')
   │  ├─ LT_USER: status IN ('APPROVED', 'REJECTED')
   │  └─ GS_USER: no filter (see all)
   
4. OLS Label Check
   ├─ Check user's max_read_label
   │  ├─ XT_USER: max_read = C:PI (2000) → see SUBMITTED only
   │  ├─ XD_USER: max_read = C:PI (2000) → see SUBMITTED, UNDER_REVIEW, APPROVED
   │  ├─ LT_USER: max_read = UC (1000) → see APPROVED, REJECTED (archive)
   │  └─ GS_USER: max_read = TS:PI,AD,AU (4000) → see everything
   
5. Return Filtered Data
   └─ Chỉ trả về rows thỏa mãn TẤT CẢ 4 layers
```

**Ví dụ cụ thể - XT_USER query lúc 10:00:**

```sql
-- XT_USER query at 10:00
SELECT * FROM PASSPORT_APP.APPLICATIONS;

-- Layer 1: ODV Realm → XT_USER authorized ✅
-- Layer 2: ODV Rules → 10:00 in working hours ✅
-- Layer 3: VPD → Add WHERE status = 'SUBMITTED' ✅
-- Layer 4: OLS → Filter OLS_LABEL <= 2000 (C:PI) ✅

-- Final SQL executed:
SELECT * FROM PASSPORT_APP.APPLICATIONS 
WHERE status = 'SUBMITTED'           -- VPD injected
  AND ols_label <= 2000;             -- OLS filtered
```

---

### Lợi ích của kiến trúc 3 lớp

1. **Separation of Duties (Tách biệt quyền hạn)**
   - DBA (SYS) không thể truy cập dữ liệu trực tiếp
   - Mỗi role chỉ thấy đúng phần công việc của mình
   - Audit trail đầy đủ cho mọi truy cập

2. **Defense in Depth (Bảo vệ nhiều tầng)**
   - Nếu bypass được 1 layer, vẫn bị chặn bởi 2 layers khác
   - ODV: Command-level protection
   - VPD: Status-based filtering
   - OLS: Sensitivity-based filtering

3. **Compliance & Audit**
   - Đáp ứng yêu cầu bảo mật dữ liệu cá nhân
   - Working hours enforcement theo quy định lao động
   - Audit log ghi nhận mọi truy cập (WHO, WHEN, WHAT)

4. **Flexibility & Maintainability**
   - Thay đổi policy không cần sửa application code
   - Dễ dàng thêm/bớt users vào authorized list
   - Điều chỉnh working hours theo nhu cầu

---

## Yêu cầu tiên quyết

### Database Setup

```sql
-- Kiểm tra CDB/PDB status
CONNECT SYS/Oracle_2024@localhost:1521/FREE AS SYSDBA;
SELECT NAME, OPEN_MODE FROM V$PDBS;
```

### Các users cần có:

- **SYS** - SYSDBA
- **LBACSYS** - OLS admin (tự động có)
- **C##PP_DV_OWNER** - sẽ tạo trong step 20
- **PASSPORT_APP** - schema owner
- **XT_USER, XD_USER, LT_USER, GS_USER** - business users

---

## STEP 20-21: Enable Database Vault

### Step 20.1: Create C##PP_DV_OWNER (CDB ROOT)

**Kết nối:** `SYS / SYSDBA @ CDB$ROOT`

```sql
-- Kết nối CDB ROOT
CONNECT SYS/Oracle_2024@localhost:1521/FREE AS SYSDBA;
ALTER SESSION SET CONTAINER = CDB$ROOT;
SHOW CON_NAME;

SET SERVEROUTPUT ON;

-- Xóa user cũ nếu tồn tại
DECLARE
    v_count NUMBER;
BEGIN
    SELECT COUNT(*) INTO v_count FROM dba_users WHERE username = 'C##PP_DV_OWNER';
    IF v_count > 0 THEN
        EXECUTE IMMEDIATE 'DROP USER C##PP_DV_OWNER CASCADE';
        DBMS_OUTPUT.PUT_LINE('Dropped existing C##PP_DV_OWNER');
    END IF;
END;
/

-- Tạo common user mới
CREATE USER C##PP_DV_OWNER IDENTIFIED BY "PP_DV_OWNER"
    DEFAULT TABLESPACE USERS
    TEMPORARY TABLESPACE TEMP
    QUOTA 100M ON USERS
    CONTAINER=ALL;

GRANT CREATE SESSION TO C##PP_DV_OWNER CONTAINER=ALL;
GRANT SELECT ANY DICTIONARY TO C##PP_DV_OWNER CONTAINER=ALL;
GRANT SYSDBA TO C##PP_DV_OWNER CONTAINER=ALL;

-- Verify
SELECT username, account_status, common FROM dba_users WHERE username = 'C##PP_DV_OWNER';
```

**Kết quả mong đợi:**
```
USERNAME            ACCOUNT_STATUS   COMMON
===============================================
C##PP_DV_OWNER      OPEN             YES
```

---

### Step 20.2: Configure Database Vault (CDB ROOT)

**Kết nối:** `SYS / SYSDBA @ CDB$ROOT`

```sql
-- Đảm bảo đang ở CDB ROOT
SHOW CON_NAME;

-- Cấu hình Database Vault
BEGIN
    DVSYS.CONFIGURE_DV(
        dvowner_uname   => 'C##PP_DV_OWNER',
        dvacctmgr_uname => 'C##PP_DV_OWNER'
    );
    DBMS_OUTPUT.PUT_LINE('[OK] Database Vault CONFIGURED on CDB ROOT');
EXCEPTION
    WHEN OTHERS THEN
        IF SQLCODE = -47500 THEN
            DBMS_OUTPUT.PUT_LINE('[OK] DV already configured');
        ELSE
            DBMS_OUTPUT.PUT_LINE('[ERROR] ' || SQLERRM);
            RAISE;
        END IF;
END;
/
```

**Kết quả mong đợi:**
```
[OK] Database Vault CONFIGURED on CDB ROOT
```

---

### Step 20.3: Enable Database Vault (CDB ROOT)

**Kết nối:** `C##PP_DV_OWNER @ CDB$ROOT`

**QUAN TRỌNG:** Chỉ DV_OWNER mới có quyền enable DV!

```sql
-- Connect as DV_OWNER
CONNECT C##PP_DV_OWNER/"PP_DV_OWNER"@localhost:1521/FREE;
SHOW CON_NAME;

SET SERVEROUTPUT ON;

-- Enable DV
BEGIN
    DVSYS.DBMS_MACADM.ENABLE_DV;
    DBMS_OUTPUT.PUT_LINE('[OK] Database Vault ENABLED on CDB ROOT');
    DBMS_OUTPUT.PUT_LINE('[CRITICAL] Database restart REQUIRED!');
EXCEPTION
    WHEN OTHERS THEN
        IF SQLCODE = -47302 THEN
            DBMS_OUTPUT.PUT_LINE('[OK] DV already enabled');
        ELSE
            DBMS_OUTPUT.PUT_LINE('[ERROR] ' || SQLERRM);
            RAISE;
        END IF;
END;
/
```

**Kết quả mong đợi:**
```
[OK] Database Vault ENABLED on CDB ROOT
[CRITICAL] Database restart REQUIRED!
```

---

### Step 20.4: RESTART DATABASE

**CRITICAL:** Database phải restart để DV có hiệu lực!

**Cách 1: Via SQLPlus**
```sql
CONNECT SYS/Oracle_2024@localhost:1521/FREE AS SYSDBA;
SHUTDOWN IMMEDIATE;
STARTUP;

-- Verify
ALTER SESSION SET CONTAINER = CDB$ROOT;
SELECT * FROM DVSYS.DBA_DV_STATUS;
```

**Cách 2: Via Docker (Windows PowerShell)**
```powershell
docker exec passport_oracle sqlplus / as sysdba <<EOF
SHUTDOWN IMMEDIATE;
STARTUP;
EXIT;
EOF

# Chờ 30-60 giây
Start-Sleep -Seconds 60

# Verify containers
docker compose ps
```

---

### Step 21.1: Configure DV on FREEPDB1

**Kết nối:** OS Authentication (sau khi DV enabled)

**QUAN TRỌNG:** Sau khi DV enabled trên CDB, phải dùng `/ as sysdba` (OS auth)

```sql
-- Kết nối bằng OS auth
CONNECT / AS SYSDBA;
SHOW CON_NAME;

-- Mở PDB
ALTER PLUGGABLE DATABASE FREEPDB1 OPEN;

-- Chuyển sang PDB
ALTER SESSION SET CONTAINER = FREEPDB1;
SHOW CON_NAME;

SET SERVEROUTPUT ON;

-- Configure DV trên PDB
BEGIN
    DVSYS.CONFIGURE_DV(
        dvowner_uname   => 'C##PP_DV_OWNER',
        dvacctmgr_uname => 'C##PP_DV_OWNER'
    );
    DBMS_OUTPUT.PUT_LINE('[OK] CONFIGURE_DV on FREEPDB1 completed');
EXCEPTION
    WHEN OTHERS THEN
        IF SQLCODE = -47500 THEN
            DBMS_OUTPUT.PUT_LINE('[OK] DV already configured on FREEPDB1');
        ELSE
            DBMS_OUTPUT.PUT_LINE('[ERROR] ' || SQLERRM);
            RAISE;
        END IF;
END;
/
```

---

### Step 21.2: Enable DV on FREEPDB1

**Kết nối:** `C##PP_DV_OWNER @ FREEPDB1`

```sql
CONNECT C##PP_DV_OWNER/"PP_DV_OWNER"@localhost:1521/FREEPDB1;
SHOW CON_NAME;

SET SERVEROUTPUT ON;

-- Enable DV
BEGIN
    DBMS_MACADM.ENABLE_DV;
    DBMS_OUTPUT.PUT_LINE('[OK] ENABLE_DV executed on FREEPDB1');
EXCEPTION
    WHEN OTHERS THEN
        IF SQLCODE = -47302 THEN
            DBMS_OUTPUT.PUT_LINE('[OK] DV already enabled');
        ELSE
            RAISE;
        END IF;
END;
/
```

---

### Step 21.3: Close/Open PDB

**Kết nối:** OS Authentication

```sql
CONNECT / AS SYSDBA;
SHOW CON_NAME;

-- Close và Open PDB
ALTER PLUGGABLE DATABASE FREEPDB1 CLOSE IMMEDIATE;
ALTER PLUGGABLE DATABASE FREEPDB1 OPEN;

-- Verify
SELECT 'PDB reopened successfully' AS STATUS FROM DUAL;
```

---

### Step 21.4: Verify DV Status

**Kết nối:** OS Authentication @ FREEPDB1

```sql
@"
CONNECT / AS SYSDBA;
ALTER SESSION SET CONTAINER = FREEPDB1;
SHOW CON_NAME;
SELECT parameter, value FROM V`$OPTION WHERE PARAMETER = 'Oracle Database Vault';
EXIT;
"@ | docker exec -i passport_oracle sqlplus -s / as sysdba
```

**Kết quả mong đợi:**
```
NAME                        STATUS
================================================
DV_ENABLE_STATUS            TRUE
DV_CONFIGURE_STATUS         TRUE

PARAMETER                   VALUE
====================================
Oracle Database Vault       TRUE
```

---

## STEP 22: Create Database Vault Realm

### Step 22.1: Create MANDATORY Realm

**Kết nối:** `C##PP_DV_OWNER @ FREEPDB1`

```sql
CONNECT C##PP_DV_OWNER/PP_DV_OWNER@FREEPDB1;
SHOW CON_NAME;

SET SERVEROUTPUT ON;

-- Tạo MANDATORY realm (chặn cả SYS)
BEGIN
    DBMS_MACADM.CREATE_REALM(
        realm_name    => 'PASSPORT_APPLICATIONS_REALM',
        description   => 'Protects APPLICATIONS table - MANDATORY realm blocks even SYS',
        enabled       => 'Y',
        realm_type    => 1  -- MANDATORY
    );
    DBMS_OUTPUT.PUT_LINE('[OK] Created PASSPORT_APPLICATIONS_REALM (MANDATORY)');
EXCEPTION
    WHEN OTHERS THEN
        IF SQLCODE = -47305 THEN
            DBMS_OUTPUT.PUT_LINE('[INFO] Realm already exists');
        ELSE
            DBMS_OUTPUT.PUT_LINE('[ERROR] ' || SQLERRM);
        END IF;
END;
/

-- Verify realm
SELECT realm_name, enabled, realm_type FROM dba_dv_realm 
WHERE realm_name = 'PASSPORT_APPLICATIONS_REALM';
```

**Kết quả mong đợi:**
```
REALM_NAME                      ENABLED REALM_TYPE
======================================================
PASSPORT_APPLICATIONS_REALM     Y       1
```

**Lưu ý:** realm_type = 1 (MANDATORY) → bắt buộc authorization cho TẤT CẢ users, kể cả SYS/SYSDBA

---

### Step 22.2: Add Protected Object

**Kết nối:** `C##PP_DV_OWNER @ FREEPDB1`

```sql
-- Thêm bảng APPLICATIONS vào realm
BEGIN
    DBMS_MACADM.ADD_OBJECT_TO_REALM(
        realm_name   => 'PASSPORT_APPLICATIONS_REALM',
        object_owner => 'PASSPORT_APP',
        object_name  => 'APPLICATIONS',
        object_type  => 'TABLE'
    );
    DBMS_OUTPUT.PUT_LINE('[OK] Added PASSPORT_APP.APPLICATIONS to realm');
EXCEPTION
    WHEN OTHERS THEN
        IF SQLCODE = -47309 THEN
            DBMS_OUTPUT.PUT_LINE('[INFO] Object already in realm');
        ELSE
            DBMS_OUTPUT.PUT_LINE('[ERROR] ' || SQLERRM);
        END IF;
END;
/

-- Verify
SELECT realm_name, owner, object_name, object_type FROM dba_dv_realm_object
WHERE realm_name = 'PASSPORT_APPLICATIONS_REALM';
```

**Kết quả mong đợi:**
```
REALM_NAME                      OWNER           OBJECT_NAME    OBJECT_TYPE
========================================================================
PASSPORT_APPLICATIONS_REALM     PASSPORT_APP    APPLICATIONS   TABLE
```

---

### Step 22.3: Authorize Users

**Kết nối:** `C##PP_DV_OWNER @ FREEPDB1`

```sql
-- Authorize PASSPORT_APP (schema owner)
BEGIN
    DBMS_MACADM.ADD_AUTH_TO_REALM(
        realm_name   => 'PASSPORT_APPLICATIONS_REALM',
        grantee      => 'PASSPORT_APP'
    );
    DBMS_OUTPUT.PUT_LINE('[OK] Authorized PASSPORT_APP');
EXCEPTION
    WHEN OTHERS THEN
        IF SQLCODE = -47307 THEN
            DBMS_OUTPUT.PUT_LINE('[INFO] Already authorized');
        ELSE
            DBMS_OUTPUT.PUT_LINE('[ERROR] ' || SQLERRM);
        END IF;
END;
/

-- Authorize business users (XT, XD, LT, GS) và SYS
DECLARE
    TYPE user_list IS TABLE OF VARCHAR2(30);
    users user_list := user_list('XT_USER', 'XD_USER', 'LT_USER', 'GS_USER', 'SYS');
BEGIN
    FOR i IN 1..users.COUNT LOOP
        BEGIN
            DBMS_MACADM.ADD_AUTH_TO_REALM(
                realm_name   => 'PASSPORT_APPLICATIONS_REALM',
                grantee      => users(i)
            );
            DBMS_OUTPUT.PUT_LINE('[OK] Authorized ' || users(i));
        EXCEPTION
            WHEN OTHERS THEN
                IF SQLCODE = -47307 THEN
                    DBMS_OUTPUT.PUT_LINE('[INFO] ' || users(i) || ' already authorized');
                ELSE
                    DBMS_OUTPUT.PUT_LINE('[ERROR] ' || users(i) || ': ' || SQLERRM);
                END IF;
        END;
    END LOOP;
END;
/

-- Verify tất cả authorizations
SELECT realm_name, grantee FROM dba_dv_realm_auth 
WHERE realm_name = 'PASSPORT_APPLICATIONS_REALM'
ORDER BY grantee;
```

**Kết quả mong đợi:**
```
REALM_NAME                      GRANTEE
==========================================
PASSPORT_APPLICATIONS_REALM     GS_USER
PASSPORT_APPLICATIONS_REALM     LT_USER
PASSPORT_APPLICATIONS_REALM     PASSPORT_APP
PASSPORT_APPLICATIONS_REALM     SYS
PASSPORT_APPLICATIONS_REALM     XD_USER
PASSPORT_APPLICATIONS_REALM     XT_USER
```

---

### Step 22.4: Grant Table Privileges

**Kết nối:** OS Authentication @ FREEPDB1

```sql
CONNECT / AS SYSDBA;
ALTER SESSION SET CONTAINER = FREEPDB1;

SET SERVEROUTPUT ON;

-- Grant privileges to LT_USER
BEGIN
    EXECUTE IMMEDIATE 'GRANT SELECT, UPDATE ON PASSPORT_APP.APPLICATIONS TO LT_USER';
    DBMS_OUTPUT.PUT_LINE('[OK] Granted privileges to LT_USER');
EXCEPTION
    WHEN OTHERS THEN
        IF SQLCODE = -1917 THEN
            DBMS_OUTPUT.PUT_LINE('[INFO] LT_USER already has privileges');
        ELSE
            DBMS_OUTPUT.PUT_LINE('[ERROR] ' || SQLERRM);
        END IF;
END;
/

-- Verify all privileges
SELECT grantee, privilege FROM dba_tab_privs 
WHERE table_name = 'APPLICATIONS' AND table_schema = 'PASSPORT_APP'
ORDER BY grantee, privilege;
```

**Kết quả mong đợi:** XT_USER, XD_USER, LT_USER, GS_USER có SELECT, INSERT, UPDATE

---

## STEP 23: Create Command Rules

### Step 23.1: Cleanup Existing Rules

**Kết nối:** `C##PP_DV_OWNER @ FREEPDB1`

```sql
CONNECT C##PP_DV_OWNER/PP_DV_OWNER@FREEPDB1;
SHOW CON_NAME;

SET SERVEROUTPUT ON;

-- Cleanup script
BEGIN
    -- Delete command rules
    BEGIN DBMS_MACADM.DELETE_COMMAND_RULE('SELECT', 'PASSPORT_APP', 'APPLICATIONS'); EXCEPTION WHEN OTHERS THEN NULL; END;
    BEGIN DBMS_MACADM.DELETE_COMMAND_RULE('INSERT', 'PASSPORT_APP', 'APPLICATIONS'); EXCEPTION WHEN OTHERS THEN NULL; END;
    BEGIN DBMS_MACADM.DELETE_COMMAND_RULE('UPDATE', 'PASSPORT_APP', 'APPLICATIONS'); EXCEPTION WHEN OTHERS THEN NULL; END;
    BEGIN DBMS_MACADM.DELETE_COMMAND_RULE('DELETE', 'PASSPORT_APP', 'APPLICATIONS'); EXCEPTION WHEN OTHERS THEN NULL; END;
    
    -- Delete rules from rule sets
    BEGIN DBMS_MACADM.DELETE_RULE_FROM_RULE_SET('Multi_Factor_Access', 'SYS_WITH_CLIENT_ID'); EXCEPTION WHEN OTHERS THEN NULL; END;
    BEGIN DBMS_MACADM.DELETE_RULE_FROM_RULE_SET('Multi_Factor_Access', 'NON_SYS_IN_HOURS'); EXCEPTION WHEN OTHERS THEN NULL; END;
    
    -- Delete rule set
    BEGIN DBMS_MACADM.DELETE_RULE_SET('Multi_Factor_Access'); EXCEPTION WHEN OTHERS THEN NULL; END;
    
    -- Delete rules
    BEGIN DBMS_MACADM.DELETE_RULE('SYS_WITH_CLIENT_ID'); EXCEPTION WHEN OTHERS THEN NULL; END;
    BEGIN DBMS_MACADM.DELETE_RULE('NON_SYS_IN_HOURS'); EXCEPTION WHEN OTHERS THEN NULL; END;
    
    DBMS_OUTPUT.PUT_LINE('[OK] Cleaned up old rules');
END;
/
```

---

### Step 23.2: Create Rule for SYS Access

**Mục đích:** SYS cần CLIENT_IDENTIFIER = 'PASSPORT_APP_CLIENT'

```sql
BEGIN
    DBMS_MACADM.CREATE_RULE(
        rule_name => 'SYS_WITH_CLIENT_ID',
        rule_expr => 'SYS_CONTEXT(''USERENV'', ''SESSION_USER'') = ''SYS'' ' ||
                     'AND SYS_CONTEXT(''USERENV'', ''CLIENT_IDENTIFIER'') = ''PASSPORT_APP_CLIENT'''
    );
    DBMS_OUTPUT.PUT_LINE('[OK] Created SYS_WITH_CLIENT_ID rule');
EXCEPTION
    WHEN OTHERS THEN
        IF SQLCODE = -47201 THEN
            DBMS_OUTPUT.PUT_LINE('[INFO] Rule already exists');
        ELSE
            DBMS_OUTPUT.PUT_LINE('[ERROR] ' || SQLERRM);
        END IF;
END;
/
```

---

### Step 23.3: Create Rule for Working Hours

**Mục đích:** GS_USER và PASSPORT_APP có 24/7 access, users khác restricted 07:00-22:00

```sql
BEGIN
    DBMS_MACADM.CREATE_RULE(
        rule_name => 'NON_SYS_IN_HOURS',
        rule_expr => 'SYS_CONTEXT(''USERENV'', ''SESSION_USER'') = ''GS_USER'' ' ||
                     'OR SYS_CONTEXT(''USERENV'', ''SESSION_USER'') = ''PASSPORT_APP'' ' ||
                     'OR (SYS_CONTEXT(''USERENV'', ''SESSION_USER'') <> ''SYS'' ' ||
                     'AND TO_NUMBER(TO_CHAR(SYSDATE, ''HH24'')) BETWEEN 7 AND 22)'
    );
    DBMS_OUTPUT.PUT_LINE('[OK] Created NON_SYS_IN_HOURS rule');
    DBMS_OUTPUT.PUT_LINE('[INFO] GS_USER: 24/7 access');
    DBMS_OUTPUT.PUT_LINE('[INFO] PASSPORT_APP: 24/7 access');
    DBMS_OUTPUT.PUT_LINE('[INFO] XT/XD/LT_USER: 07:00-22:00 only');
EXCEPTION
    WHEN OTHERS THEN
        IF SQLCODE = -47201 THEN
            DBMS_OUTPUT.PUT_LINE('[INFO] Rule already exists');
        ELSE
            DBMS_OUTPUT.PUT_LINE('[ERROR] ' || SQLERRM);
        END IF;
END;
/
```

---

### Step 23.4: Create Rule Set (EVAL_ANY)

**Mục đích:** ANY rule = TRUE → allow access

```sql
BEGIN
    DBMS_MACADM.CREATE_RULE_SET(
        rule_set_name    => 'Multi_Factor_Access',
        description      => 'SYS needs CLIENT_ID, Others need Working Hours',
        enabled          => DVSYS.DBMS_MACUTL.G_YES,
        eval_options     => DVSYS.DBMS_MACUTL.G_RULESET_EVAL_ANY,
        fail_options     => DVSYS.DBMS_MACUTL.G_RULESET_FAIL_SHOW,
        fail_message     => 'Access Denied: Check CLIENT_ID or Working Hours',
        fail_code        => 20001
    );
    DBMS_OUTPUT.PUT_LINE('[OK] Created Multi_Factor_Access rule set (EVAL_ANY)');
EXCEPTION
    WHEN OTHERS THEN
        IF SQLCODE = -47202 THEN
            DBMS_OUTPUT.PUT_LINE('[INFO] Rule set already exists');
        ELSE
            DBMS_OUTPUT.PUT_LINE('[ERROR] ' || SQLERRM);
            RAISE;
        END IF;
END;
/
```

---

### Step 23.5: Add Rules to Rule Set

```sql
-- Add Rule 1: SYS with CLIENT_ID
BEGIN
    DBMS_MACADM.ADD_RULE_TO_RULE_SET(
        rule_set_name => 'Multi_Factor_Access',
        rule_name     => 'SYS_WITH_CLIENT_ID'
    );
    DBMS_OUTPUT.PUT_LINE('[OK] Added SYS_WITH_CLIENT_ID to rule set');
EXCEPTION
    WHEN OTHERS THEN
        IF SQLCODE = -47208 THEN
            DBMS_OUTPUT.PUT_LINE('[INFO] Already in rule set');
        ELSE
            DBMS_OUTPUT.PUT_LINE('[ERROR] ' || SQLERRM);
        END IF;
END;
/

-- Add Rule 2: Non-SYS in Working Hours
BEGIN
    DBMS_MACADM.ADD_RULE_TO_RULE_SET(
        rule_set_name => 'Multi_Factor_Access',
        rule_name     => 'NON_SYS_IN_HOURS'
    );
    DBMS_OUTPUT.PUT_LINE('[OK] Added NON_SYS_IN_HOURS to rule set');
EXCEPTION
    WHEN OTHERS THEN
        IF SQLCODE = -47208 THEN
            DBMS_OUTPUT.PUT_LINE('[INFO] Already in rule set');
        ELSE
            DBMS_OUTPUT.PUT_LINE('[ERROR] ' || SQLERRM);
        END IF;
END;
/
```

---

### Step 23.6: Apply Command Rules

```sql
-- Apply to all DML operations
DECLARE
    TYPE cmd_list IS TABLE OF VARCHAR2(10);
    commands cmd_list := cmd_list('SELECT', 'INSERT', 'UPDATE', 'DELETE');
BEGIN
    FOR i IN 1..commands.COUNT LOOP
        BEGIN
            DBMS_MACADM.CREATE_COMMAND_RULE(
                command       => commands(i),
                rule_set_name => 'Multi_Factor_Access',
                object_owner  => 'PASSPORT_APP',
                object_name   => 'APPLICATIONS',
                enabled       => 'Y'
            );
            DBMS_OUTPUT.PUT_LINE('[OK] ' || commands(i) || ' command rule created');
        EXCEPTION
            WHEN OTHERS THEN
                IF SQLCODE = -47203 THEN
                    DBMS_OUTPUT.PUT_LINE('[INFO] ' || commands(i) || ' already exists');
                ELSE
                    DBMS_OUTPUT.PUT_LINE('[ERROR] ' || commands(i) || ': ' || SQLERRM);
                END IF;
        END;
    END LOOP;
END;
/
```

---

### Step 23.7: Verify Configuration

```sql
-- Count rules
SELECT COUNT(*) AS RULES_COUNT FROM DVSYS.DBA_DV_RULE 
WHERE name IN ('SYS_WITH_CLIENT_ID', 'NON_SYS_IN_HOURS');

-- Count rules in rule set
SELECT COUNT(*) AS RULESET_RULES_COUNT FROM DVSYS.DBA_DV_RULE_SET_RULE 
WHERE rule_set_name = 'Multi_Factor_Access';

-- Count command rules
SELECT COUNT(*) AS COMMAND_RULES_COUNT FROM DBA_DV_COMMAND_RULE 
WHERE object_owner = 'PASSPORT_APP' AND rule_set_name = 'Multi_Factor_Access';

-- Detailed view
COLUMN RULE_NAME FORMAT A25
COLUMN RULE_EXPR FORMAT A50
SELECT name AS RULE_NAME, rule_expr FROM DVSYS.DBA_DV_RULE 
WHERE name IN ('SYS_WITH_CLIENT_ID', 'NON_SYS_IN_HOURS');
```

**Kết quả mong đợi:**
```
RULES_COUNT: 2
RULESET_RULES_COUNT: 2
COMMAND_RULES_COUNT: 4
```

---

## Test Cases Đầy Đủ

### Thứ tự Test Logic

```
Layer 1: Foundation
  ├─ Test 1: Verify OLS Label Assignment ✓ (data layer)
  └─ Test 2: Realm Protection (MANDATORY) ✓ (access control layer)

Layer 2: Access Control
  ├─ Test 3: Business User Visibility ✓ (role-based)
  ├─ Test 4: VPD + OLS Integration ✓ (2-layer filtering)
  └─ Test 5: Working Hours Enforcement ✓ (time-based)

Layer 3: Emergency & Workflows
  ├─ Test 6: SYS Multi-Factor Access ✓ (emergency access)
  └─ Test 7: Application Submission & OLS Label ✓ (new submission)

Layer 4: End-to-End
  └─ Test 8: Complete Workflow Test ✓ (full scenario)
```

---

### Test 1: Verify OLS Label Assignment

**Mục đích:** Kiểm tra foundation - applications có OLS_LABEL được set đúng

**Tại sao test trước:** OLS labels phải được set đúng trước khi test access control

```sql
-- Connect as PASSPORT_APP
CONNECT PASSPORT_APP/Oracle_2024@FREEPDB1;

-- Kiểm tra OLS_LABEL values
SELECT 
    application_id,
    full_name,
    status,
    ols_label,
    LABEL_TO_CHAR(CHAR_TO_LABEL('PASSPORT_POLICY', ols_label)) AS label_text
FROM applications
ORDER BY application_id;
```

**Kết quả mong đợi:**
- SUBMITTED applications: OLS_LABEL = 2000, label_text = 'C:PI'
- APPROVED/REJECTED: OLS_LABEL = 1000, label_text = 'UC'

---

### Test 2: Realm Protection (MANDATORY)

**Mục đích:** Kiểm tra realm hoạt động - bảo vệ table khỏi unauthorized users

**Tại sao test này:** Phải verify realm đã setup đúng trước khi test access rules

**Test 2.1: SYS blocked from direct access (without CLIENT_IDENTIFIER)**

```sql
CONNECT / AS SYSDBA;
ALTER SESSION SET CONTAINER = FREEPDB1;

-- Without CLIENT_IDENTIFIER, SYS is blocked
SELECT * FROM PASSPORT_APP.APPLICATIONS WHERE ROWNUM = 1;
```

**Kết quả mong đợi:** ORA-20001 (command rule blocks) hoặc ORA-47306 (realm blocks)

**Test 2.2: Unauthorized user blocked**

```sql
-- Create test user NOT in authorized list
CONNECT / AS SYSDBA;
ALTER SESSION SET CONTAINER = FREEPDB1;

CREATE USER TEST_USER IDENTIFIED BY Oracle_2024;
GRANT CREATE SESSION TO TEST_USER;
GRANT SELECT ON PASSPORT_APP.APPLICATIONS TO TEST_USER;

-- Try to access
CONNECT TEST_USER/Oracle_2024@FREEPDB1;
SELECT * FROM PASSPORT_APP.APPLICATIONS;
```

**Kết quả mong đợi:** ORA-47306 (realm violation - not authorized)

**Cleanup:**
```sql
CONNECT / AS SYSDBA;
ALTER SESSION SET CONTAINER = FREEPDB1;
DROP USER TEST_USER CASCADE;
```

---

### Test 3: Business User Visibility

**Mục đích:** Kiểm tra mỗi user thấy đúng applications dựa trên role + OLS label

**Tại sao test này:** Verify realm + OLS hoạt động đúng cho mỗi user

**Test 3.1: XT_USER sees SUBMITTED apps**

```sql
CONNECT XT_USER/Oracle_2024@FREEPDB1;

SELECT application_id, full_name, status FROM applications;
```

**Kết quả mong đợi:** Chỉ thấy applications với status = 'SUBMITTED'

**Test 3.2: XD_USER sees SUBMITTED, UNDER_REVIEW, APPROVED**

```sql
CONNECT XD_USER/Oracle_2024@FREEPDB1;

SELECT application_id, full_name, status FROM applications;
```

**Kết quả mong đợi:** Thấy SUBMITTED, UNDER_REVIEW, APPROVED (không thấy REJECTED)

**Test 3.3: LT_USER sees APPROVED, REJECTED (archive)**

```sql
CONNECT LT_USER/Oracle_2024@FREEPDB1;

SELECT application_id, full_name, status FROM applications;
```

**Kết quả mong đợi:** Chỉ thấy APPROVED và REJECTED

**Test 3.4: GS_USER sees all**

```sql
CONNECT GS_USER/Oracle_2024@FREEPDB1;

SELECT application_id, full_name, status FROM applications;
```

**Kết quả mong đợi:** Thấy TẤT CẢ applications (full supervisor access)

---

### Test 4: VPD + OLS Integration

**Mục đích:** Kiểm tra tích hợp 2 layers - cả VPD và OLS phải pass

**Tại sao test này:** Verify defense in depth - không layer nào có thể bypass

**Test 4.1: XT_USER with correct label but wrong status**

```sql
-- Connect as PASSPORT_APP and create test data
CONNECT PASSPORT_APP/Oracle_2024@FREEPDB1;

INSERT INTO applications (
    full_name, citizen_id, date_of_birth, gender, 
    passport_type, status, ols_label
) VALUES (
    'VPD Test', '999999999999', TO_DATE('1995-05-05', 'YYYY-MM-DD'), 'F',
    'REGULAR', 'APPROVED', 2000
);
COMMIT;

-- Try to see as XT_USER (should NOT see APPROVED even with C:PI label)
CONNECT XT_USER/Oracle_2024@FREEPDB1;
SELECT application_id, full_name, status FROM applications 
WHERE full_name = 'VPD Test';
```

**Kết quả mong đợi:** 0 rows (VPD blocks APPROVED status for XT_USER)

**Test 4.2: Update status and verify visibility changes**

```sql
-- Update to SUBMITTED
CONNECT PASSPORT_APP/Oracle_2024@FREEPDB1;
UPDATE applications SET status = 'SUBMITTED' WHERE full_name = 'VPD Test';
COMMIT;

-- Now XT_USER should see it
CONNECT XT_USER/Oracle_2024@FREEPDB1;
SELECT application_id, full_name, status FROM applications 
WHERE full_name = 'VPD Test';
```

**Kết quả mong đợi:** 1 row returned (now visible because status = SUBMITTED)

---

### Test 5: Working Hours Enforcement

**Mục đích:** Kiểm tra time-based access control hoạt động đúng

**Tại sao test này:** Verify command rules kiểm soát giờ truy cập

**Test 5.1: GS_USER - 24/7 Access**

```sql
CONNECT GS_USER/Oracle_2024@FREEPDB1;

-- Test bất kỳ giờ nào
SELECT TO_CHAR(SYSDATE, 'HH24:MI:SS') AS CURRENT_TIME FROM DUAL;
SELECT COUNT(*) FROM PASSPORT_APP.APPLICATIONS;
```

**Kết quả mong đợi:** Luôn thành công (không bị chặn bởi giờ)

**Test 5.2: XT_USER - Restricted to 07:00-22:00**

```sql
CONNECT XT_USER/Oracle_2024@FREEPDB1;

-- Kiểm tra giờ hiện tại
SELECT TO_CHAR(SYSDATE, 'HH24:MI:SS') AS CURRENT_TIME FROM DUAL;

-- Thử query
SELECT COUNT(*) FROM PASSPORT_APP.APPLICATIONS;
```

**Kết quả mong đợi:**
- **07:00-22:00**: Thành công
- **22:01-06:59**: ORA-47306 (realm violation) hoặc ORA-20001 (command rule)

**Test 5.3: Simulate Outside Working Hours**

```sql
-- Connect as SYS to modify time (for testing)
CONNECT / AS SYSDBA;
ALTER SESSION SET CONTAINER = FREEPDB1;

-- Set test time (23:00)
ALTER SYSTEM SET FIXED_DATE = '2025-12-29-23:00:00';

-- Test as XT_USER
CONNECT XT_USER/Oracle_2024@FREEPDB1;
SELECT COUNT(*) FROM PASSPORT_APP.APPLICATIONS;
-- Expected: ORA-20001

-- Reset time
CONNECT / AS SYSDBA;
ALTER SESSION SET CONTAINER = FREEPDB1;
ALTER SYSTEM SET FIXED_DATE = NONE;
```

---

### Test 6: SYS Multi-Factor Access

**Mục đích:** Kiểm tra emergency access - SYS cần CLIENT_IDENTIFIER

**Tại sao test này:** Verify SYS không thể bypass mà cần special credential

**Test 6.1: SYS without CLIENT_IDENTIFIER (blocked)**

```sql
CONNECT / AS SYSDBA;
ALTER SESSION SET CONTAINER = FREEPDB1;

-- Try to query (should fail)
SELECT COUNT(*) FROM PASSPORT_APP.APPLICATIONS;
```

**Kết quả mong đợi:** ORA-20001 (Access Denied: Check CLIENT_ID or Working Hours)

**Test 6.2: SYS with CLIENT_IDENTIFIER (allowed)**

```sql
CONNECT / AS SYSDBA;
ALTER SESSION SET CONTAINER = FREEPDB1;

-- Set CLIENT_IDENTIFIER
EXEC DBMS_SESSION.SET_IDENTIFIER('PASSPORT_APP_CLIENT');

-- Now query should work
SELECT COUNT(*) FROM PASSPORT_APP.APPLICATIONS;

-- Check CLIENT_ID
SELECT SYS_CONTEXT('USERENV', 'CLIENT_IDENTIFIER') AS CLIENT_ID FROM DUAL;

-- Clear CLIENT_ID
EXEC DBMS_SESSION.CLEAR_IDENTIFIER;
```

**Kết quả mong đợi:** Query thành công khi có CLIENT_IDENTIFIER

---

### Test 7: Application Submission & OLS Label

**Mục đích:** Kiểm tra submission flow - dữ liệu mới phải có OLS label

**Tại sao test này:** Verify automation hoạt động cho new records

**Test 7.1: Submit via Flask API**

```powershell
# Windows PowerShell
$body = @{
    full_name = "Test User"
    citizen_id = "001234567890"
    date_of_birth = "1990-01-01"
    gender = "M"
    passport_type = "REGULAR"
} | ConvertTo-Json

Invoke-RestMethod -Method Post -Uri "http://localhost:5000/api/applications" `
    -ContentType "application/json" -Body $body
```


**Kết quả mong đợi:** HTTP 201 Created

**Test 7.2: Verify OLS_LABEL was set**

```sql
CONNECT PASSPORT_APP/Oracle_2024@FREEPDB1;

SELECT 
    application_id,
    full_name,
    ols_label,
    LABEL_TO_CHAR(CHAR_TO_LABEL('PASSPORT_POLICY', ols_label)) AS label_text
FROM applications
WHERE application_id = (SELECT MAX(application_id) FROM applications);
```

**Kết quả mong đợi:** 
```
APPLICATION_ID  FULL_NAME    OLS_LABEL  LABEL_TEXT
=====================================================
[NEW_ID]        Test User    2000       C:PI
```

**Test 7.3: Verify XT_USER can see new application**

```sql
CONNECT XT_USER/Oracle_2024@FREEPDB1;

SELECT application_id, full_name, status 
FROM applications
WHERE status = 'SUBMITTED'
ORDER BY application_id DESC;
```

**Kết quả mong đợi:** New application visible in result

---

### Test 8: Complete Workflow Test

**Mục đích:** End-to-end scenario - submit → review → approve → archive

**Tại sao test này:** Verify toàn bộ quy trình hoạt động đúng từ đầu đến cuối

**Scenario:** Resident submits → XT reviews → XD approves → LT archives

**Step 1: Resident submits application**
```sql
CONNECT PASSPORT_APP/Oracle_2024@FREEPDB1;

INSERT INTO applications (
    full_name, citizen_id, date_of_birth, gender, 
    passport_type, status, ols_label
) VALUES (
    'Workflow Test', '111111111111', TO_DATE('1985-03-15', 'YYYY-MM-DD'), 'M',
    'OFFICIAL', 'SUBMITTED', 2000
);
COMMIT;

SELECT application_id FROM applications WHERE full_name = 'Workflow Test';
-- Note the ID (e.g., 100)
```

**Step 2: XT_USER reviews**
```sql
CONNECT XT_USER/Oracle_2024@FREEPDB1;

-- See the application
SELECT application_id, full_name, status FROM applications 
WHERE full_name = 'Workflow Test';

-- Update to UNDER_REVIEW (XT cannot see after this due to VPD)
UPDATE applications SET status = 'UNDER_REVIEW' WHERE application_id = 100;
COMMIT;

-- Verify XT cannot see it anymore
SELECT COUNT(*) FROM applications WHERE application_id = 100;
-- Expected: 0 rows
```

**Step 3: XD_USER approves**
```sql
CONNECT XD_USER/Oracle_2024@FREEPDB1;

-- XD can see UNDER_REVIEW
SELECT application_id, full_name, status FROM applications 
WHERE application_id = 100;

-- Approve and set UC label
UPDATE applications SET status = 'APPROVED', ols_label = 1000 
WHERE application_id = 100;
COMMIT;

-- XD can still see APPROVED
SELECT application_id, status FROM applications WHERE application_id = 100;
```

**Step 4: LT_USER archives**
```sql
CONNECT LT_USER/Oracle_2024@FREEPDB1;

-- LT can see APPROVED (archive access)
SELECT application_id, full_name, status FROM applications 
WHERE application_id = 100;

-- Verify label
SELECT 
    application_id,
    ols_label,
    LABEL_TO_CHAR(CHAR_TO_LABEL('PASSPORT_POLICY', ols_label)) AS label_text
FROM applications WHERE application_id = 100;
-- Expected: OLS_LABEL = 1000, label_text = 'UC'
```

**Step 5: GS_USER sees everything**
```sql
CONNECT GS_USER/Oracle_2024@FREEPDB1;

-- GS can see all stages
SELECT application_id, full_name, status, ols_label FROM applications
WHERE application_id = 100;
```

**Kết quả mong đợi:** Toàn bộ workflow hoạt động đúng:
- Application được insert với OLS_LABEL = 2000
- XT_USER thấy SUBMITTED, không thấy sau khi thay đổi status
- XD_USER thấy UNDER_REVIEW và APPROVED
- LT_USER thấy APPROVED (archive) với OLS_LABEL = 1000
- GS_USER thấy all stages

---

---

SELECT application_id FROM applications WHERE full_name = 'Workflow Test';
-- Note the ID (e.g., 100)
```

**Step 2: XT_USER reviews**
```sql
CONNECT XT_USER/Oracle_2024@FREEPDB1;

-- See the application
SELECT application_id, full_name, status FROM applications 
WHERE full_name = 'Workflow Test';

-- Update to UNDER_REVIEW (XT cannot see after this due to VPD)
UPDATE applications SET status = 'UNDER_REVIEW' WHERE application_id = 100;
COMMIT;

-- Verify XT cannot see it anymore
SELECT COUNT(*) FROM applications WHERE application_id = 100;
-- Expected: 0 rows
```

**Step 3: XD_USER approves**
```sql
CONNECT XD_USER/Oracle_2024@FREEPDB1;

-- XD can see UNDER_REVIEW
SELECT application_id, full_name, status FROM applications 
WHERE application_id = 100;

-- Approve and set UC label
UPDATE applications SET status = 'APPROVED', ols_label = 1000 
WHERE application_id = 100;
COMMIT;

-- XD can still see APPROVED
SELECT application_id, status FROM applications WHERE application_id = 100;
```

**Step 4: LT_USER archives**
```sql
CONNECT LT_USER/Oracle_2024@FREEPDB1;

-- LT can see APPROVED (archive access)
SELECT application_id, full_name, status FROM applications 
WHERE application_id = 100;

-- Verify label
SELECT 
    application_id,
    ols_label,
    LABEL_TO_CHAR(CHAR_TO_LABEL('PASSPORT_POLICY', ols_label)) AS label_text
FROM applications WHERE application_id = 100;
-- Expected: OLS_LABEL = 1000, label_text = 'UC'
```

**Step 5: GS_USER sees everything**
```sql
CONNECT GS_USER/Oracle_2024@FREEPDB1;

-- GS can see all stages
SELECT application_id, full_name, status, ols_label FROM applications
WHERE application_id = 100;
```

**Kết quả mong đợi:** Toàn bộ workflow hoạt động đúng:
- Application được insert với OLS_LABEL = 2000
- XT_USER thấy SUBMITTED, không thấy sau khi thay đổi status
- XD_USER thấy UNDER_REVIEW và APPROVED
- LT_USER thấy APPROVED (archive) với OLS_LABEL = 1000
- GS_USER thấy all stages

---

## Troubleshooting

### Issue 1: ORA-47306 (Realm Violation)

**Nguyên nhân:** User không được authorize vào realm

**Giải pháp:**
```sql
CONNECT C##PP_DV_OWNER/PP_DV_OWNER@FREEPDB1;

-- Check authorizations
SELECT grantee FROM dba_dv_realm_auth 
WHERE realm_name = 'PASSPORT_APPLICATIONS_REALM';

-- Add missing user
BEGIN
    DBMS_MACADM.ADD_AUTH_TO_REALM(
        realm_name => 'PASSPORT_APPLICATIONS_REALM',
        grantee    => 'YOUR_USER'
    );
END;
/
```

---

### Issue 2: ORA-20001 (Command Rule Failure)

**Nguyên nhân:** Ngoài working hours hoặc thiếu CLIENT_IDENTIFIER

**Giải pháp:**
```sql
-- Check current time
SELECT TO_CHAR(SYSDATE, 'HH24:MI:SS') AS CURRENT_TIME FROM DUAL;

-- For SYS, set CLIENT_IDENTIFIER
EXEC DBMS_SESSION.SET_IDENTIFIER('PASSPORT_APP_CLIENT');

-- For business users, wait until working hours (07:00-22:00)
```

---

### Issue 3: NULL OLS_LABEL on Applications

**Nguyên nhân:** PASSPORT_APP có FULL privilege (bypass OLS)

**Kiểm tra:**
```sql
CONNECT PASSPORT_APP/Oracle_2024@FREEPDB1;

SELECT 
    SA_USER_ADMIN.GET_USER_PRIVS('PASSPORT_POLICY', 'PASSPORT_APP') AS PRIVILEGES
FROM DUAL;
```

**Giải pháp:** Ensure PASSPORT_APP has READ+WRITEUP+WRITEDOWN (not FULL)
```sql
CONNECT LBACSYS/Oracle_2024@FREEPDB1;

-- Set correct privileges
BEGIN
    SA_USER_ADMIN.SET_USER_PRIVS(
        policy_name => 'PASSPORT_POLICY',
        user_name   => 'PASSPORT_APP',
        privileges  => 'READ,WRITEUP,WRITEDOWN'
    );
END;
/
```

---

### Issue 4: Database Vault Not Enabled

**Kiểm tra:**
```sql
CONNECT / AS SYSDBA;
ALTER SESSION SET CONTAINER = FREEPDB1;

SELECT * FROM DVSYS.DBA_DV_STATUS;
```

**Giải pháp:** Follow STEP 20-21 và RESTART database

---

### Issue 5: Users Cannot Connect After DV Enabled

**Nguyên nhân:** Phải dùng OS auth (/ as sysdba) thay vì password

**Giải pháp:**
```sql
-- Instead of:
CONNECT SYS/Oracle_2024@localhost:1521/FREE AS SYSDBA;

-- Use:
CONNECT / AS SYSDBA;
```

---

## Summary Checklist

### Setup Complete When:

- [  ] Database Vault enabled on CDB và FREEPDB1
- [  ] PASSPORT_APPLICATIONS_REALM created (MANDATORY, realm_type=1)
- [  ] 6 users authorized: PASSPORT_APP, XT_USER, XD_USER, LT_USER, GS_USER, SYS
- [  ] Command rules created: SYS_WITH_CLIENT_ID, NON_SYS_IN_HOURS
- [  ] Multi_Factor_Access rule set applied to SELECT, INSERT, UPDATE, DELETE
- [  ] All test cases pass

### Security Features Verified:

- [  ] OLS labels automatically set on INSERT (2000 for SUBMITTED)
- [  ] Business users see correct applications based on OLS+VPD
- [  ] GS_USER has 24/7 access
- [  ] PASSPORT_APP has 24/7 submission capability
- [  ] XT/XD/LT_USER restricted to 07:00-22:00
- [  ] SYS blocked without CLIENT_IDENTIFIER
- [  ] MANDATORY realm blocks unauthorized users

---

**End of Guide**
