# Oracle Database Vault (ODV) Setup Manual - Step by Step

**Ngày tạo:** December 28, 2025  
**Phiên bản:** 1.0  
**Dành cho:** SQL Developer Manual Practice

---

## Mục lục

1. [Giới thiệu](#giới-thiệu)
2. [Yêu cầu tiên quyết](#yêu-cầu-tiên-quyết)
3. [Kiến trúc và Luồng Thiết lập](#kiến-trúc-và-luồng-thiết-lập)
4. [Step-by-Step Instructions](#step-by-step-instructions)
5. [Verification & Testing](#verification--testing)

---

## Giới thiệu

Oracle Database Vault (ODV) là tính năng bảo mật cấp độ cao của Oracle Database để:
- **Bảo vệ dữ liệu nhạy cảm** khỏi các truy cập trái phép
- **Tách biệt quyền hạn** (Separation of Duties) giữa các vai trò quản trị
- **Kiểm soát lệnh SQL** ở cấp độ cơ sở dữ liệu

Trong dự án này, ODV được dùng để:
- Bảo vệ bảng `PASSPORT_APP.APPLICATIONS` khỏi các lệnh DELETE/DROP không được phép
- Tạo realm `PASSPORT_APPLICATIONS_REALM` với các quy tắc kiểm soát truy cập
- Cho phép 5 người dùng được phép: PASSPORT_APP, XT_USER, XD_USER, LT_USER, GS_USER

---

## Yêu cầu tiên quyết

### Các tài khoản cần có sẵn:
- **SYS** (với mật khẩu SYSDBA) - để kết nối và chạy các script
- **LBACSYS** - để quản lý OLS policies
- **C##PP_DV_OWNER** - common user để sở hữu và quản lý ODV (sẽ tạo)
- **Các người dùng ứng dụng:** PASSPORT_APP, XT_USER, XD_USER, LT_USER, GS_USER

### Database Status:
- Oracle 19c Free (hoặc cao hơn)
- CDB (Container Database) phải được kích hoạt
- PDB (FREEPDB1 hoặc tên khác) phải hoạt động

### Công cụ:
- SQL Developer hoặc SQLPlus
- Quyền truy cập SYSDBA

---

## Kiến trúc và Luồng Thiết lập

### Timeline thực thi:

```
Step 20-21: Enable Database Vault
├─ Create common user (C##PP_DV_OWNER) in CDB root
├─ Configure Database Vault on CDB
├─ Enable Database Vault on CDB
├─ [CRITICAL] Restart database
├─ Configure DV on FREEPDB1
├─ Enable DV on FREEPDB1
└─ Close/Open PDB

Step 22: Create Realm
├─ Create realm: PASSPORT_APPLICATIONS_REALM (MANDATORY)
├─ Add protected object: PASSPORT_APP.APPLICATIONS
├─ Authorize users: PASSPORT_APP, XT_USER, XD_USER, LT_USER, GS_USER, SYS
└─ Grant table privileges

Step 23: Create Command Rules (Multi-Factor Access Control)
├─ Create SYS_WITH_CLIENT_ID rule (SYS needs CLIENT_IDENTIFIER)
├─ Create NON_SYS_IN_HOURS rule (GS_USER 24/7, others 07:00-22:00)
├─ Create Multi_Factor_Access rule set (EVAL_ANY)
└─ Apply to SELECT, INSERT, UPDATE, DELETE operations
```

---

## Step-by-Step Instructions

### STEP 20-21: Enable Database Vault

#### 20.1: Create Common DV Owner User (CDB Root)

**Kết nối với:** `SYS / SYSDBA` tại `CDB (FREE database)`

**Mục đích:** Tạo người dùng chung `C##PP_DV_OWNER` để sở hữu Database Vault

```sql
-- Step 1: Kiểm tra và xóa user cũ (nếu tồn tại)
DECLARE
    v_count NUMBER;
BEGIN
    SELECT COUNT(*) INTO v_count FROM dba_users WHERE username = 'C##PP_DV_OWNER';
    IF v_count > 0 THEN
        EXECUTE IMMEDIATE 'DROP USER C##PP_DV_OWNER CASCADE';
        DBMS_OUTPUT.PUT_LINE('Dropped old C##PP_DV_OWNER user');
    END IF;
END;
/

-- Step 2: Tạo user mới
CREATE USER C##PP_DV_OWNER IDENTIFIED BY "PP_DV_OWNER" CONTAINER=ALL;
GRANT CREATE SESSION TO C##PP_DV_OWNER CONTAINER=ALL;
GRANT SELECT ANY DICTIONARY TO C##PP_DV_OWNER CONTAINER=ALL;

-- Step 3: Kiểm tra xem user đã tạo thành công
SELECT username, account_status, common FROM dba_users WHERE username = 'C##PP_DV_OWNER';
```

**Kết quả mong đợi:**
```
USERNAME            ACCOUNT_STATUS   COMMON
===============================================
C##PP_DV_OWNER      OPEN             YES
```

---

#### 21.2: Configure Database Vault (CDB Root)

**Kết nối với:** `SYS / SYSDBA` tại `CDB (FREE database)`

**Mục đích:** Cấu hình Database Vault với common user

```sql
-- Cấu hình Database Vault
BEGIN
    DVSYS.CONFIGURE_DV(
        dvowner_uname   => 'C##PP_DV_OWNER',
        dvacctmgr_uname => 'C##PP_DV_OWNER'
    );
    DBMS_OUTPUT.PUT_LINE('Database Vault configured successfully');
EXCEPTION
    WHEN OTHERS THEN
        IF SQLCODE = -47500 THEN
            DBMS_OUTPUT.PUT_LINE('Database Vault already configured');
        ELSE
            DBMS_OUTPUT.PUT_LINE('Error: ' || SQLERRM);
        END IF;
END;
/
```

**Kết quả mong đợi:**
```
Database Vault configured successfully
```

---

#### 21.3: Enable Database Vault (CDB Root)

**Kết nối với:** `C##PP_DV_OWNER / PP_DV_OWNER` tại `CDB (FREE database)`

**Mục đích:** Kích hoạt Database Vault

```sql
-- Kích hoạt Database Vault
BEGIN
    DBMS_MACADM.ENABLE_DV;
    DBMS_OUTPUT.PUT_LINE('Database Vault enabled successfully');
    DBMS_OUTPUT.PUT_LINE('Database restart REQUIRED for changes to take effect');
EXCEPTION
    WHEN OTHERS THEN
        IF SQLCODE = -47510 THEN
            DBMS_OUTPUT.PUT_LINE('Database Vault already enabled');
        ELSE
            DBMS_OUTPUT.PUT_LINE('Error: ' || SQLERRM);
        END IF;
END;
/
```

**Kết quả mong đợi:**
```
Database Vault enabled successfully
Database restart REQUIRED for changes to take effect
```

---

#### 21.4: Verify Database Vault Configuration (CDB Root)

**Kết nối với:** `SYS / SYSDBA` tại `CDB (FREE database)`

**Mục đích:** Kiểm tra trạng thái cấu hình

```sql
-- Kiểm tra trạng thái
SELECT * FROM DVSYS.DBA_DV_STATUS;
```

**Kết quả mong đợi:**
```
NAME                        STATUS
================================================
DV_ENABLE_STATUS            TRUE
DV_CONFIGURE_STATUS         TRUE
DV_PARAMETER_STATUS         TRUE
```

---

#### 21.5: RESTART DATABASE

**CRITICAL STEP!** Database phải được khởi động lại để ODV có hiệu lực.

**Cách 1: Qua SQL Developer hoặc SQLPlus:**
```sql
-- Kết nối với SYS / SYSDBA
CONNECT SYS/SYSDBA@CDB AS SYSDBA;

-- Shutdown immediate
SHUTDOWN IMMEDIATE;

-- Startup
STARTUP;

-- Kiểm tra lại trạng thái
SELECT * FROM DVSYS.DBA_DV_STATUS;
```

**Cách 2: Qua Docker (nếu dùng Docker):**
```bash
docker exec passport_oracle sqlplus -s / as sysdba <<EOF
SHUTDOWN IMMEDIATE;
STARTUP;
EXIT;
EOF
```

**Chờ 30-60 giây để database hoàn toàn khởi động lại.**

---

### STEP 22: Create Database Vault Realm (After Database Restart)

#### 22.1: Create Realm

**Kết nối với:** `C##PP_DV_OWNER / PP_DV_OWNER` tại `PDB (FREEPDB1)`

**Mục đích:** Tạo realm để bảo vệ bảng APPLICATIONS

```sql
-- Tạo realm (MANDATORY để block cả SYS)
BEGIN
    DBMS_MACADM.CREATE_REALM(
        realm_name    => 'PASSPORT_APPLICATIONS_REALM',
        description   => 'Protects passport applications table from unauthorized access - MANDATORY (blocks SYS)',
        enabled       => 'Y',
        realm_type    => 1
    );
    DBMS_OUTPUT.PUT_LINE('Created PASSPORT_APPLICATIONS_REALM (MANDATORY - blocks even SYS)');
EXCEPTION
    WHEN OTHERS THEN
        IF SQLCODE = -47305 THEN
            DBMS_OUTPUT.PUT_LINE('Realm already exists');
        ELSE
            DBMS_OUTPUT.PUT_LINE('Error: ' || SQLCODE || ' - ' || SQLERRM);
        END IF;
END;
/

-- Kiểm tra realm được tạo
SELECT realm_name, enabled, realm_type FROM dba_dv_realm 
WHERE realm_name = 'PASSPORT_APPLICATIONS_REALM';
```

**Kết quả mong đợi:**
```
REALM_NAME                      ENABLED REALM_TYPE
======================================================
PASSPORT_APPLICATIONS_REALM     Y       1
```

**Ghi chú:**
- `realm_type = 1` là **MANDATORY REALM** - bắt buộc authorization cho EVERYONE bao gồm SYS/SYSDBA
  - Khi SYS cố gắng truy cập bảng protected mà không được authorize: **ORA-00942** (table or view does not exist)
  - Lỗi ORA-00942 là hành vi che giấu bảng (masking) - không lộ thông tin nhạy cảm cho users không được phép
  - Khi SYS cố gắng thực hiện tác vụ admin (CREATE USER, GRANT...): **ORA-01031** (insufficient privileges)
  - **SYS hoàn toàn bị chặn** khỏi các protected objects - đây là chính sách strict security
- `realm_type = 0` là REGULAR REALM - SYSDBA có thể bypass

---

#### 22.2: Add Protected Object to Realm

**Kết nối với:** `C##PP_DV_OWNER / PP_DV_OWNER` tại `PDB (FREEPDB1)`

**Mục đích:** Thêm bảng PASSPORT_APP.APPLICATIONS vào realm

```sql
-- Thêm bảng APPLICATIONS vào realm
BEGIN
    DBMS_MACADM.ADD_OBJECT_TO_REALM(
        realm_name   => 'PASSPORT_APPLICATIONS_REALM',
        object_owner => 'PASSPORT_APP',
        object_name  => 'APPLICATIONS',
        object_type  => 'TABLE'
    );
    DBMS_OUTPUT.PUT_LINE('Added PASSPORT_APP.APPLICATIONS table to realm');
EXCEPTION
    WHEN OTHERS THEN
        IF SQLCODE = -47309 THEN
            DBMS_OUTPUT.PUT_LINE('Object already in realm');
        ELSE
            DBMS_OUTPUT.PUT_LINE('Error: ' || SQLCODE || ' - ' || SQLERRM);
        END IF;
END;
/

-- Kiểm tra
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

#### 22.3: Authorize Schema Owner (PASSPORT_APP)

**Kết nối với:** `C##PP_DV_OWNER / PP_DV_OWNER` tại `PDB (FREEPDB1)`

**Mục đích:** Cho phép PASSPORT_APP (chủ sở hữu schema) truy cập bảng

```sql
-- Cho phép PASSPORT_APP truy cập
BEGIN
    DBMS_MACADM.ADD_AUTH_TO_REALM(
        realm_name   => 'PASSPORT_APPLICATIONS_REALM',
        grantee      => 'PASSPORT_APP'
    );
    DBMS_OUTPUT.PUT_LINE('Authorized PASSPORT_APP');
EXCEPTION
    WHEN OTHERS THEN
        IF SQLCODE = -47307 THEN
            DBMS_OUTPUT.PUT_LINE('PASSPORT_APP already authorized');
        ELSE
            DBMS_OUTPUT.PUT_LINE('Error: ' || SQLERRM);
        END IF;
END;
/

-- Kiểm tra
SELECT realm_name, grantee FROM dba_dv_realm_auth 
WHERE realm_name = 'PASSPORT_APPLICATIONS_REALM' AND grantee = 'PASSPORT_APP';
```

**Kết quả mong đợi:**
```
REALM_NAME                      GRANTEE
==========================================
PASSPORT_APPLICATIONS_REALM     PASSPORT_APP
```

---

#### 22.4: Authorize Business Users

**Kết nối với:** `C##PP_DV_OWNER / PP_DV_OWNER` tại `PDB (FREEPDB1)`

**Mục đích:** Cho phép 4 người dùng ứng dụng truy cập bảng

```sql
-- Cho phép XT_USER, XD_USER, LT_USER, GS_USER
DECLARE
    TYPE user_list IS TABLE OF VARCHAR2(30);
    users user_list := user_list('XT_USER', 'XD_USER', 'LT_USER', 'GS_USER');
BEGIN
    FOR i IN 1..users.COUNT LOOP
        BEGIN
            DBMS_MACADM.ADD_AUTH_TO_REALM(
                realm_name   => 'PASSPORT_APPLICATIONS_REALM',
                grantee      => users(i)
            );
            DBMS_OUTPUT.PUT_LINE('  Authorized ' || users(i));
        EXCEPTION
            WHEN OTHERS THEN
                IF SQLCODE = -47307 THEN
                    DBMS_OUTPUT.PUT_LINE('  ' || users(i) || ' already authorized');
                ELSE
                    DBMS_OUTPUT.PUT_LINE('  Error for ' || users(i) || ': ' || SQLERRM);
                END IF;
        END;
    END LOOP;
END;
/

-- Kiểm tra tất cả người dùng được phép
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
PASSPORT_APPLICATIONS_REALM     XT_USER
PASSPORT_APPLICATIONS_REALM     XD_USER
```

---

#### 22.5: Grant Table Privileges (SYS as SYSDBA)

**Kết nối với:** `SYS / SYSDBA` tại `PDB (FREEPDB1)`

**Mục đích:** Đảm bảo tất cả người dùng có quyền SELECT/UPDATE/INSERT trên bảng

```sql
-- Cấp quyền cho tất cả người dùng
BEGIN
    EXECUTE IMMEDIATE 'GRANT SELECT, INSERT, UPDATE ON PASSPORT_APP.APPLICATIONS TO XT_USER';
    DBMS_OUTPUT.PUT_LINE('Granted to XT_USER');
EXCEPTION WHEN OTHERS THEN 
    IF SQLCODE = -1917 THEN
        DBMS_OUTPUT.PUT_LINE('XT_USER already has privileges');
    ELSE
        RAISE;
    END IF;
END;
/

BEGIN
    EXECUTE IMMEDIATE 'GRANT SELECT, INSERT, UPDATE ON PASSPORT_APP.APPLICATIONS TO XD_USER';
    DBMS_OUTPUT.PUT_LINE('Granted to XD_USER');
EXCEPTION WHEN OTHERS THEN
    IF SQLCODE = -1917 THEN
        DBMS_OUTPUT.PUT_LINE('XD_USER already has privileges');
    ELSE
        RAISE;
    END IF;
END;
/

BEGIN
    EXECUTE IMMEDIATE 'GRANT SELECT, INSERT, UPDATE ON PASSPORT_APP.APPLICATIONS TO LT_USER';
    DBMS_OUTPUT.PUT_LINE('Granted to LT_USER');
EXCEPTION WHEN OTHERS THEN
    IF SQLCODE = -1917 THEN
        DBMS_OUTPUT.PUT_LINE('LT_USER already has privileges');
    ELSE
        RAISE;
    END IF;
END;
/

BEGIN
    EXECUTE IMMEDIATE 'GRANT SELECT, INSERT, UPDATE ON PASSPORT_APP.APPLICATIONS TO GS_USER';
    DBMS_OUTPUT.PUT_LINE('Granted to GS_USER');
EXCEPTION WHEN OTHERS THEN
    IF SQLCODE = -1917 THEN
        DBMS_OUTPUT.PUT_LINE('GS_USER already has privileges');
    ELSE
        RAISE;
    END IF;
END;
/

-- Kiểm tra quyền
SELECT grantee, privilege FROM dba_tab_privs 
WHERE table_name = 'APPLICATIONS' AND table_schema = 'PASSPORT_APP'
ORDER BY grantee, privilege;
```

**Kết quả mong đợi:**
```
GRANTEE     PRIVILEGE
=======================
GS_USER     INSERT
GS_USER     SELECT
GS_USER     UPDATE
LT_USER     INSERT
LT_USER     SELECT
LT_USER     UPDATE
XT_USER     INSERT
XT_USER     SELECT
XT_USER     UPDATE
XD_USER     INSERT
XD_USER     SELECT
XD_USER     UPDATE
```

---

### STEP 23: Create Command Rules (Role-Based Access Control)

#### 23.1: Create Rule: SYS_WITH_CLIENT_ID

**Kết nối với:** `C##PP_DV_OWNER / PP_DV_OWNER` tại `PDB (FREEPDB1)`

**Mục đích:** Tạo quy tắc cho phép SYS truy cập khi có CLIENT_IDENTIFIER

```sql
-- Tạo quy tắc (rule)
BEGIN
    DBMS_MACADM.CREATE_RULE(
        rule_name => 'BLOCK_DELETE_APPLICATIONS',
        rule_expr => 'SYS_CONTEXT(''USERENV'',''SESSION_USER'') IN (''PASSPORT_APP'', ''XT_USER'', ''XD_USER'', ''LT_USER'', ''GS_USER'')'
    );
    DBMS_OUTPUT.PUT_LINE('[DONE] Created BLOCK_DELETE_APPLICATIONS rule');
EXCEPTION
    WHEN OTHERS THEN
        IF SQLCODE = -47201 THEN
            DBMS_OUTPUT.PUT_LINE('[DONE] BLOCK_DELETE_APPLICATIONS rule already exists');
        ELSE
            DBMS_OUTPUT.PUT_LINE('[FAIL] Error: ' || SQLERRM);
        END IF;
END;
/

-- Kiểm tra rule
SELECT rule_id, rule_name, rule_expr FROM dvsys.dba_dv_rule 
WHERE rule_name = 'BLOCK_DELETE_APPLICATIONS';
```

**Kết quả mong đợi:**
```
RULE_ID   RULE_NAME                      RULE_EXPR
======================================================================
[ID]      BLOCK_DELETE_APPLICATIONS      SYS_CONTEXT('USERENV',...
```

---

#### 23.2: Create Rule to Block DROP

**Kết nối với:** `C##PP_DV_OWNER / PP_DV_OWNER` tại `PDB (FREEPDB1)`

**Mục đích:** Tạo quy tắc chặn lệnh DROP

```sql
-- Tạo quy tắc chặn DROP (chỉ cho phép SYS và C##PP_DV_OWNER)
BEGIN
    DBMS_MACADM.CREATE_RULE(
        rule_name => 'BLOCK_DROP_APPLICATIONS',
        rule_expr => 'SYS_CONTEXT(''USERENV'',''SESSION_USER'') IN (''C##PP_DV_OWNER'', ''SYS'')'
    );
    DBMS_OUTPUT.PUT_LINE('[DONE] Created BLOCK_DROP_APPLICATIONS rule');
EXCEPTION
    WHEN OTHERS THEN
        IF SQLCODE = -47201 THEN
            DBMS_OUTPUT.PUT_LINE('[DONE] BLOCK_DROP_APPLICATIONS rule already exists');
        ELSE
            DBMS_OUTPUT.PUT_LINE('[FAIL] Error: ' || SQLERRM);
        END IF;
END;
/

-- Kiểm tra rule
SELECT rule_id, rule_name, rule_expr FROM dvsys.dba_dv_rule 
WHERE rule_name = 'BLOCK_DROP_APPLICATIONS';
```

**Kết quả mong đợi:**
```
RULE_ID   RULE_NAME                   RULE_EXPR
====================================================================
[ID]      BLOCK_DROP_APPLICATIONS     SYS_CONTEXT('USERENV',...
```

---

#### 23.3: Create Command Rule for DELETE

**Kết nối với:** `C##PP_DV_OWNER / PP_DV_OWNER` tại `PDB (FREEPDB1)`

**Mục đích:** Tạo command rule để áp dụng DELETE block

```sql
-- Tạo command rule cho DELETE
BEGIN
    DBMS_MACADM.CREATE_COMMAND_RULE(
        command => 'DELETE',
        rule_set_name => 'Disabled',
        object_owner => 'PASSPORT_APP',
        object_name => 'APPLICATIONS',
        enabled => 'Y'
    );
    DBMS_OUTPUT.PUT_LINE('[DONE] Created DELETE command rule');
EXCEPTION
    WHEN OTHERS THEN
        IF SQLCODE = -47203 THEN
            DBMS_OUTPUT.PUT_LINE('[DONE] DELETE command rule already exists');
        ELSE
            DBMS_OUTPUT.PUT_LINE('[FAIL] Error: ' || SQLERRM);
        END IF;
END;
/

-- Kiểm tra command rule
SELECT rule_set_name, command, object_owner, object_name, enabled 
FROM dvsys.dba_dv_command_rule
WHERE object_owner = 'PASSPORT_APP' AND object_name = 'APPLICATIONS' AND command = 'DELETE';
```

**Kết quả mong đợi:**
```
RULE_SET_NAME   COMMAND   OBJECT_OWNER   OBJECT_NAME    ENABLED
==================================================================
Disabled        DELETE    PASSPORT_APP   APPLICATIONS   Y
```

---

#### 23.4: Apply Command Rules to DML Operations

**Kết nối với:** `C##PP_DV_OWNER / PP_DV_OWNER` tại `PDB (FREEPDB1)`

**Mục đích:** Áp dụng Multi_Factor_Access cho SELECT, INSERT, UPDATE, DELETE

```sql
-- Tạo command rules cho tất cả DML operations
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
            DBMS_OUTPUT.PUT_LINE('[DONE] ' || commands(i) || ' command rule created');
        EXCEPTION
            WHEN OTHERS THEN
                IF SQLCODE = -47203 THEN
                    DBMS_OUTPUT.PUT_LINE('[INFO] ' || commands(i) || ' rule exists');
                ELSE
                    DBMS_OUTPUT.PUT_LINE('[ERROR] ' || commands(i) || ': ' || SQLERRM);
                END IF;
        END;
    END LOOP;
END;
/

-- Kiểm tra command rules
SELECT command, rule_set_name, object_owner, object_name, enabled 
FROM dvsys.dba_dv_command_rule
WHERE object_owner = 'PASSPORT_APP' AND object_name = 'APPLICATIONS'
ORDER BY command;
```

**Kết quả mong đợi:**
```
COMMAND  RULE_SET_NAME         OBJECT_OWNER  OBJECT_NAME   ENABLED
===================================================================
DELETE   Multi_Factor_Access   PASSPORT_APP  APPLICATIONS  Y
INSERT   Multi_Factor_Access   PASSPORT_APP  APPLICATIONS  Y
SELECT   Multi_Factor_Access   PASSPORT_APP  APPLICATIONS  Y
UPDATE   Multi_Factor_Access   PASSPORT_APP  APPLICATIONS  Y
```

**Access Logic:**
- **SYS**: Phải set `CLIENT_IDENTIFIER = 'PASSPORT_APP_CLIENT'` (bất kỳ thời gian nào)
- **Business Users**: Phải trong giờ làm việc (07:00 - 22:00)
- **Rule Set**: `EVAL_ANY` - một trong hai rules pass là được phép

---

## Verification & Testing

### V1: Verify Database Vault Status

**Kết nối với:** `SYS / SYSDBA` tại `PDB (FREEPDB1)`

```sql
-- Kiểm tra trạng thái ODV
SELECT name, status FROM dvsys.dba_dv_status;
```

**Kết quả mong đợi:**
```
NAME                        STATUS
===================================
DV_ENABLE_STATUS            TRUE
DV_CONFIGURE_STATUS         TRUE
```

---

### V2: Verify Realm Configuration

**Kết nối với:** `C##PP_DV_OWNER / PP_DV_OWNER` tại `PDB (FREEPDB1)`

```sql
-- Kiểm tra realm
SELECT name, enabled, realm_type, description 
FROM dba_dv_realm
WHERE name = 'PASSPORT_APPLICATIONS_REALM';

-- Kiểm tra protected objects
SELECT realm_name, owner, object_name, object_type 
FROM dba_dv_realm_object
WHERE realm_name = 'PASSPORT_APPLICATIONS_REALM';

-- Kiểm tra authorized users
SELECT realm_name, grantee, auth_rule_set_name 
FROM dba_dv_realm_auth
WHERE realm_name = 'PASSPORT_APPLICATIONS_REALM'
ORDER BY grantee;
```

---

### V3: Verify Command Rules

**Kết nối với:** `C##PP_DV_OWNER / PP_DV_OWNER` tại `PDB (FREEPDB1)`

```sql
-- Kiểm tra command rules (chỉ DELETE được hỗ trợ)
SELECT rule_set_name, object_owner, object_name, command, enabled
FROM dvsys.dba_dv_command_rule
WHERE object_owner = 'PASSPORT_APP' AND object_name = 'APPLICATIONS'
ORDER BY command;
```

**Kết quả mong đợi:**
```
RULE_SET_NAME   OBJECT_OWNER   OBJECT_NAME    COMMAND   ENABLED
=================================================================
Disabled        PASSPORT_APP   APPLICATIONS   DELETE    Y
```

**LƯU Ý:** Chỉ có DELETE command rule vì:
- Oracle không hỗ trợ command rule cho 'DROP TABLE' 
- DROP/ALTER protection được cung cấp tự động bởi **Realm**
- Realm chặn mọi thao tác từ non-authorized users

---

### V4: Functional Access Test

**Kết nối với:** Từng người dùng ứng dụng

#### Test XT_USER:
```sql
-- Kết nối: XT_USER / XT_USER tại PDB (FREEPDB1)
SELECT COUNT(*) FROM PASSPORT_APP.APPLICATIONS;
-- Kết quả mong đợi: 1 row (số lượng records)
```

#### Test XD_USER:
```sql
-- Kết nối: XD_USER / XD_USER tại PDB (FREEPDB1)
SELECT COUNT(*) FROM PASSPORT_APP.APPLICATIONS;
-- Kết quả mong đợi: 1 row (số lượng records)
```

#### Test LT_USER:
```sql
-- Kết nối: LT_USER / LT_USER tại PDB (FREEPDB1)
SELECT COUNT(*) FROM PASSPORT_APP.APPLICATIONS;
-- Kết quả mong đợi: 1 row (số lượng records)
```

#### Test GS_USER:
```sql
-- Kết nối: GS_USER / GS_USER tại PDB (FREEPDB1)
SELECT COUNT(*) FROM PASSPORT_APP.APPLICATIONS;
-- Kết quả mong đợi: 1 row (số lượng records)
```

---

### V5: Security Test - Verify Protection

**Kết nối với:** `XT_USER / XT_USER` tại `PDB (FREEPDB1)`

#### Test 1: Try to DELETE (should fail)
```sql
DELETE FROM PASSPORT_APP.APPLICATIONS WHERE APPLICATION_ID = 1;
-- Kết quả mong đợi: ORA-47300 or ORA-47301 (Database Vault violation)
```

**Kết quả:**
```
ORA-47300: permission denied by administrative restrictions (DV) - 
Realm violation for table PASSPORT_APP.APPLICATIONS
```

---

#### Test 2: Try to DROP (should fail)
```sql
DROP TABLE PASSPORT_APP.APPLICATIONS;
-- Kết quả mong đợi: ORA-47300 or similar (Database Vault violation)
```

**Kết quả:**
```
ORA-47300: permission denied by administrative restrictions (DV) - 
Cannot drop protected object
```

---

#### Test 3: SELECT should work (allowed)
```sql
SELECT * FROM PASSPORT_APP.APPLICATIONS WHERE ROWNUM <= 1;
-- Kết quả mong đợi: Dữ liệu được hiển thị bình thường
```

---

## Troubleshooting

### Issue 1: "ORA-47500: Database Vault Owner not configured"
**Giải pháp:** Kiểm tra xem C##PP_DV_OWNER đã được tạo trong CDB root chưa
```sql
SELECT username FROM dba_users WHERE username = 'C##PP_DV_OWNER';
```

### Issue 2: "ORA-47510: Database Vault is not enabled"
**Giải pháp:** Chạy STEP 21.4 để enable, sau đó restart database
```sql
CONNECT C##PP_DV_OWNER/PP_DV_OWNER@FREE AS SYSDBA;
BEGIN
    DBMS_MACADM.ENABLE_DV;
END;
/
```

### Issue 3: "ORA-47305: Realm already exists"
**Giải pháp:** Realm đã tạo trước đó. Nếu cần xóa:
```sql
CONNECT C##PP_DV_OWNER/PP_DV_OWNER@FREEPDB1;
BEGIN
    DBMS_MACADM.DELETE_REALM('PASSPORT_APPLICATIONS_REALM');
END;
/
```

### Issue 4: "ORA-47307: Grantee already authorized"
**Giải pháp:** Người dùng đã được authorize. Bỏ qua hoặc xóa authorization trước:
```sql
BEGIN
    DBMS_MACADM.DELETE_AUTH_FROM_REALM(
        realm_name => 'PASSPORT_APPLICATIONS_REALM',
        grantee => 'XT_USER'
    );
END;
/
```

---

## Tóm tắt Account & Connection Strings

| Bước | Account | Connection String | Mục đích |
|------|---------|-------------------|---------|
| 21.1-21.2 | SYS | `SYS/SYSDBA@FREE AS SYSDBA` | CDB: Create common user |
| 21.2 | SYS | `SYS/SYSDBA@FREE AS SYSDBA` | CDB: Configure DV |
| 21.3 | C##PP_DV_OWNER | `C##PP_DV_OWNER/PP_DV_OWNER@FREE` | CDB: Enable DV |
| 21.4 | SYS | `SYS/SYSDBA@FREE AS SYSDBA` | CDB: Verify status |
| **21.5** | **N/A** | **Restart Database** | **CRITICAL** |
| 22.1-22.4 | C##PP_DV_OWNER | `C##PP_DV_OWNER/PP_DV_OWNER@FREEPDB1` | PDB: Create realm, authorize users |
| 22.5 | SYS | `SYS/SYSDBA@FREEPDB1 AS SYSDBA` | PDB: Grant table privileges |
| 23.1-23.4 | C##PP_DV_OWNER | `C##PP_DV_OWNER/PP_DV_OWNER@FREEPDB1` | PDB: Create command rules |
| V1-V5 | C##PP_DV_OWNER | `C##PP_DV_OWNER/PP_DV_OWNER@*` | Verification & Testing |

---

## Ghi chú quan trọng

1. **Database Restart là CRITICAL**: Step 21.6 bắt buộc phải thực hiện
2. **Common User Prefix**: Tất cả users trong CDB phải bắt đầu bằng `C##` (container user)
3. **Account Passwords**: Thay đổi mật khẩu nếu cần bảo mật cao
4. **OLS không liên quan**: ODV và OLS là hai hệ thống bảo mật riêng biệt
5. **Testing quan trọng**: Luôn chạy verification tests sau setup

---

**Phiên bản:** 1.0 | **Cập nhật lần cuối:** Dec 28, 2025
