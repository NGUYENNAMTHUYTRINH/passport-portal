# Hướng Dẫn Testing Oracle Database Vault (ODV)

## Phần 1: Oracle Database Vault là gì?

Oracle Database Vault (ODV) là một tính năng bảo mật của Oracle giúp:
- **Bảo vệ dữ liệu nhạy cảm** khỏi những người dùng có quyền cao (như SYS, SYSTEM)
- **Tạo vùng bảo vệ** xung quanh các bảng quan trọng (gọi là "Realm")
- **Kiểm soát câu lệnh** có thể DELETE hoặc DROP dữ liệu quan trọng
- **Tạo nền tảng** cho xác thực đa yếu tố (multi-factor)

---

## Phần 2: Những gì đã được cài đặt

### 2.1 Database Vault được kích hoạt
- **Trạng thái**: ENABLED (bật)
- **Common users**: 
  - `C##PP_DV_OWNER` - Người quản lý Database Vault
  - `C##PP_DV_ADMIN` - Người quản lý tài khoản Database Vault

### 2.2 Realm "PASSPORT_APPLICATIONS_REALM"
- **Bảo vệ bảng**: `PASSPORT_APP.APPLICATIONS`
- **Trạng thái**: ENABLED (bật)
- **Mục đích**: Ngăn chặn truy cập trái phép vào bảng ứng dụng quan trọng

### 2.3 Người dùng được phép truy cập (6 users)
1. **PASSPORT_APP** - Người sở hữu schema
2. **XT_USER** - Phòng xác minh (Verification)
3. **XD_USER** - Phòng phê duyệt (Approval)
4. **LT_USER** - Phòng lưu trữ (Storage/Tracking)
5. **GS_USER** - Phòng giám sát (Supervision) - **24/7 access (no time restrictions)**
6. **SYS** - Database administrator (controlled by command rules)

### 2.4 Quy tắc kiểm soát truy cập (Command Rules)
- **Rule Set**: Multi_Factor_Access (EVAL_ANY - một trong hai rules pass là được)
- **Rule 1: SYS_WITH_CLIENT_ID**: SYS cần CLIENT_IDENTIFIER = 'PASSPORT_APP_CLIENT'
- **Rule 2: NON_SYS_IN_HOURS**: Business users (XT/XD/LT) cần trong giờ làm việc (07:00 - 22:00)
  - **Lưu ý**: GS_USER được miễn giới hạn giờ để giám sát 24/7

---

## Phần 3: Cách Test Toàn Bộ Tính Năng

### 3.1 Test Tự Động (Khuyến nghị)

**Bước 1**: Mở Terminal và chuyển đến thư mục Docker
```bash
cd D:\University\HK7\BaoMatCSDL\final-project\passport-portal\docker
```

**Bước 2**: Chạy test suite toàn bộ
```bash
bash test_odv_full.sh
```

**Bước 3**: Test Working Hours Access Control (Optional - Demo)
```bash
bash test_working_hours.sh
```

**Bước 4**: Đợi kết quả (khoảng 2-3 phút)

### 3.2 Test Thủ Công (Manual)

**Connection Note:** Tất cả test dưới đây:
- **TEST 1 (DV Status)**: Kết nối đến `@FREE` (CDB root)
- **TEST 2-8 (Realm/Rules/Users)**: Kết nối đến `@FREEPDB1` (PDB)

Nếu bạn muốn test từng phần một:

#### Test 1: Kiểm tra Database Vault được kích hoạt

```bash
docker exec passport_oracle bash -c "sqlplus -s C##PP_DV_OWNER/PP_DV_OWNER@FREE <<EOF
SET PAGESIZE 50;
SELECT name, status FROM DVSYS.DBA_DV_STATUS;
EXIT;
EOF"
```

**Kết quả mong đợi**:
```
NAME                      STATUS
------------------------- ---------------
DV_CONFIGURE_STATUS       TRUE
DV_ENABLE_STATUS          TRUE
DV_APP_PROTECTION         NOT CONFIGURED
```

---

#### Test 2: Kiểm tra Realm được tạo

```bash
docker exec passport_oracle bash -c "sqlplus -s C##PP_DV_OWNER/PP_DV_OWNER@FREEPDB1 <<EOF
SET LINESIZE 150;
SELECT name, enabled, realm_type 
FROM DBA_DV_REALM
WHERE name = 'PASSPORT_APPLICATIONS_REALM';
EXIT;
EOF"
```

**Kết quả mong đợi**:
```
NAME                                ENABLED  REALM_TYPE
----------------------------------- -------- ----------
PASSPORT_APPLICATIONS_REALM         Y        REGULAR
```

---

#### Test 3: Kiểm tra Đối tượng được bảo vệ

```bash
docker exec passport_oracle bash -c "sqlplus -s C##PP_DV_OWNER/PP_DV_OWNER@FREEPDB1 <<EOF
SET LINESIZE 150;
SELECT owner, object_name, object_type
FROM DBA_DV_REALM_OBJECT
WHERE realm_name = 'PASSPORT_APPLICATIONS_REALM';
EXIT;
EOF"
```

**Kết quả mong đợi**:
```
OWNER           OBJECT_NAME          OBJECT_TYPE
--------------- -------------------- ------------
PASSPORT_APP    APPLICATIONS         TABLE
```

---

#### Test 4: Kiểm tra 5 Người dùng được phép

```bash
docker exec passport_oracle bash -c "sqlplus -s C##PP_DV_OWNER/PP_DV_OWNER@FREEPDB1 <<EOF
SET LINESIZE 150;
COLUMN grantee FORMAT A20;
SELECT grantee
FROM DBA_DV_REALM_AUTH
WHERE realm_name = 'PASSPORT_APPLICATIONS_REALM'
ORDER BY grantee;
EXIT;
EOF"
```

**Kết quả mong đợi**:
```
GRANTEE
--------------------
GS_USER
LT_USER
PASSPORT_APP
XD_USER
XT_USER
```

---

#### Test 5: Kiểm tra Quy tắc DELETE

```bash
docker exec passport_oracle bash -c "sqlplus -s C##PP_DV_OWNER/PP_DV_OWNER@FREEPDB1 <<EOF
SET LINESIZE 150;
COLUMN name FORMAT A35;
SELECT name 
FROM DVSYS.DBA_DV_RULE
WHERE name = 'BLOCK_DELETE_APPLICATIONS';
EXIT;
EOF"
```

**Kết quả mong đợi**:
```
NAME
-----------------------------------
BLOCK_DELETE_APPLICATIONS
```

---

#### Test 6: Kiểm tra Quy tắc DROP

```bash
docker exec passport_oracle bash -c "sqlplus -s C##PP_DV_OWNER/PP_DV_OWNER@FREEPDB1 <<EOF
SET LINESIZE 150;
COLUMN name FORMAT A35;
SELECT name 
FROM DVSYS.DBA_DV_RULE
WHERE name = 'BLOCK_DROP_APPLICATIONS';
EXIT;
EOF"
```

**Kết quả mong đợi**:
```
NAME
-----------------------------------
BLOCK_DROP_APPLICATIONS
```

---

#### Test 7: Kiểm tra Quy tắc bảo mật

```bash
docker exec passport_oracle bash -c "sqlplus -s C##PP_DV_OWNER/PP_DV_OWNER@FREEPDB1 <<EOF
SET LINESIZE 150;
COLUMN name FORMAT A30;
SELECT name, rule_expr
FROM DVSYS.DBA_DV_RULE
WHERE name = 'INTERNAL_NETWORK_RULE';
EXIT;
EOF"
```

**Kết quả mong đợi**:
```
XT_USER: 13 rows visible
PL/SQL procedure successfully completed.
```

---

#### Test 8: Kiểm tra XT_USER có thể truy cập

```bash
docker exec passport_oracle bash -c "sqlplus -s XT_USER/XT_USER@FREEPDB1 <<EOF
SET SERVEROUTPUT ON;
DECLARE
    v_count NUMBER;
BEGIN
    SELECT COUNT(*) INTO v_count FROM PASSPORT_APP.APPLICATIONS;
    DBMS_OUTPUT.PUT_LINE('XT_USER: ' || v_count || ' rows visible');
END;
/
EXIT;
EOF"
```

**Kết quả mong đợi**:
```
XT_USER: 13 rows visible
PL/SQL procedure successfully completed.
```

---

#### Test 9: Kiểm tra XD_USER có thể truy cập

```bash
docker exec passport_oracle bash -c "sqlplus -s XD_USER/XD_USER@FREEPDB1 <<EOF
SET SERVEROUTPUT ON;
DECLARE
    v_count NUMBER;
BEGIN
    SELECT COUNT(*) INTO v_count FROM PASSPORT_APP.APPLICATIONS;
    DBMS_OUTPUT.PUT_LINE('XD_USER: ' || v_count || ' rows visible');
END;
/
EXIT;
EOF"
```

**Kết quả mong đợi**:
```
XD_USER: 9 rows visible
PL/SQL procedure successfully completed.
```

---

#### Test 10: Kiểm tra LT_USER có thể truy cập

```bash
docker exec passport_oracle bash -c "sqlplus -s LT_USER/LT_USER@FREEPDB1 <<EOF
SET SERVEROUTPUT ON;
DECLARE
    v_count NUMBER;
BEGIN
    SELECT COUNT(*) INTO v_count FROM PASSPORT_APP.APPLICATIONS;
    DBMS_OUTPUT.PUT_LINE('LT_USER: ' || v_count || ' rows visible');
END;
/
EXIT;
EOF"
```

**Kết quả mong đợi**:
```
LT_USER: 6 rows visible
PL/SQL procedure successfully completed.
```

---

#### Test 11: Kiểm tra GS_USER có thể truy cập

```bash
docker exec passport_oracle bash -c "sqlplus -s GS_USER/GS_USER@FREEPDB1 <<EOF
SET SERVEROUTPUT ON;
DECLARE
    v_count NUMBER;
BEGIN
    SELECT COUNT(*) INTO v_count FROM PASSPORT_APP.APPLICATIONS;
    DBMS_OUTPUT.PUT_LINE('GS_USER: ' || v_count || ' rows visible');
END;
/
EXIT;
EOF"
```

**Kết quả mong đợi**:
```
GS_USER: 13 rows visible
PL/SQL procedure successfully completed.
```

---

#### Test 12: Working Hours Access Control (Demo)

**Giới thiệu**: Working Hours kiểm soát truy cập dựa trên thời gian:
- Business users (XT/XD/LT): Chỉ truy cập trong giờ 07:00-22:00
- GS_USER & PASSPORT_APP: Truy cập 24/7 (không bị giới hạn)
- SYS: Cần CLIENT_IDENTIFIER bất kỳ lúc nào

**Test 12a: Business user ngoài giờ (bị chặn)**

```bash
# Set thời gian ngoài giờ (23:00)
docker exec passport_oracle bash -c "sqlplus -s / as sysdba <<EOF
ALTER SESSION SET CONTAINER = FREEPDB1;
ALTER SYSTEM SET FIXED_DATE = '2025-12-28 23:00:00';
SELECT TO_CHAR(SYSDATE, 'HH24:MI:SS') AS current_time FROM DUAL;
EXIT;
EOF"

# Test XT_USER bị block
docker exec passport_oracle bash -c "sqlplus -s XT_USER/XT_USER@FREEPDB1 <<EOF
SELECT COUNT(*) FROM PASSPORT_APP.APPLICATIONS;
EXIT;
EOF"
```

**Kết quả mong đợi**: ❌ BLOCKED
```
ERROR at line 1:
ORA-47306: 20001: Access Denied: Check CLIENT_ID or Working Hours
```

**Test 12b: Business user trong giờ (được phép)**

```bash
# Set thời gian trong giờ (10:00)
docker exec passport_oracle bash -c "sqlplus -s / as sysdba <<EOF
ALTER SESSION SET CONTAINER = FREEPDB1;
ALTER SYSTEM SET FIXED_DATE = '2025-12-28 10:00:00';
EXIT;
EOF"

# Test XT_USER được phép
docker exec passport_oracle bash -c "sqlplus -s XT_USER/XT_USER@FREEPDB1 <<EOF
SELECT COUNT(*) FROM PASSPORT_APP.APPLICATIONS;
EXIT;
EOF"
```

**Kết quả mong đợi**: ✅ ALLOWED
```
  COUNT(*)
----------
         2
```

**Test 12c: GS_USER truy cập 24/7**

```bash
# Set thời gian ngoài giờ (23:00)
docker exec passport_oracle bash -c "sqlplus -s / as sysdba <<EOF
ALTER SESSION SET CONTAINER = FREEPDB1;
ALTER SYSTEM SET FIXED_DATE = '2025-12-28 23:00:00';
EXIT;
EOF"

# Test GS_USER vẫn truy cập được
docker exec passport_oracle bash -c "sqlplus -s GS_USER/GS_USER@FREEPDB1 <<EOF
SELECT COUNT(*) FROM PASSPORT_APP.APPLICATIONS;
EXIT;
EOF"
```

**Kết quả mong đợi**: ✅ ALLOWED (GS_USER không bị giới hạn giờ)
```
  COUNT(*)
----------
        13
```

**Khôi phục thời gian về bình thường**:
```bash
docker exec passport_oracle bash -c "sqlplus -s / as sysdba <<EOF
ALTER SESSION SET CONTAINER = FREEPDB1;
ALTER SYSTEM SET FIXED_DATE = SYSDATE;
EXIT;
EOF"
```

**Tóm tắt Working Hours**:

| Thời Gian | User | Kết Quả | Lý Do |
|-----------|------|---------|-------|
| 10:00 | XT_USER | ✅ ALLOWED | Trong giờ làm việc |
| 23:00 | XT_USER | ❌ BLOCKED | Ngoài giờ làm việc |
| 23:00 | GS_USER | ✅ ALLOWED | Giám sát 24/7 |
| 23:00 | PASSPORT_APP | ✅ ALLOWED | Public submissions 24/7 |
| Bất kỳ | SYS | ❌ BLOCKED | Thiếu CLIENT_IDENTIFIER |

---

## Phần 4: Kết quả Mong Đợi Tổng Quát

### 4.1 Toàn bộ Test Nên PASS

| # | Test | Mô tả | Kết quả Mong Đợi |
|---|------|-------|------------------|
| 1 | Database Vault Status | DV_ENABLE_STATUS = TRUE | PASS |
| 2 | Realm Config | PASSPORT_APPLICATIONS_REALM ENABLED | PASS |
| 3 | Protected Objects | PASSPORT_APP.APPLICATIONS trong Realm | PASS |
| 4 | Authorized Users | 5 users được phép | PASS |
| 5 | DELETE Rule | BLOCK_DELETE_APPLICATIONS tồn tại | PASS |
| 6 | DROP Rule | BLOCK_DROP_APPLICATIONS tồn tại | PASS |
| 7 | XT_USER Access | Truy cập được (13 rows) | PASS |
| 8 | Working Hours - XT blocked | XT_USER ngoài giờ bị chặn | PASS |
| 9 | Working Hours - XT allowed | XT_USER trong giờ được phép | PASS |
| 10 | Working Hours - GS 24/7 | GS_USER truy cập 24/7 | PASS |
| 11 | Flask Website | Website có thể truy cập | PASS |

### 4.2 Kiểm tra Nhanh - 1 Query Duy Nhất

Nếu bạn chỉ muốn kiểm tra tất cả trong 1 lần:

```bash
docker exec passport_oracle bash -c "sqlplus -s C##PP_DV_OWNER/PP_DV_OWNER@FREEPDB1 <<EOF
SET LINESIZE 120;
COLUMN feature FORMAT A50;
COLUMN status FORMAT A15;

SELECT 'Database Vault ENABLED' AS feature, 'PASS' AS status FROM DVSYS.DBA_DV_STATUS WHERE name='DV_ENABLE_STATUS' AND status='TRUE'
UNION ALL
SELECT 'Realm: PASSPORT_APPLICATIONS_REALM', 'PASS' FROM DBA_DV_REALM WHERE name='PASSPORT_APPLICATIONS_REALM' AND enabled='Y'
UNION ALL
SELECT 'Protected: PASSPORT_APP.APPLICATIONS', 'PASS' FROM DBA_DV_REALM_OBJECT WHERE realm_name='PASSPORT_APPLICATIONS_REALM'
UNION ALL
SELECT 'Authorized Users (5)', 'PASS' FROM (SELECT COUNT(*) cnt FROM DBA_DV_REALM_AUTH WHERE realm_name='PASSPORT_APPLICATIONS_REALM' HAVING COUNT(*)=5)
UNION ALL
SELECT 'Command Rule: DELETE', 'PASS' FROM DVSYS.DBA_DV_RULE WHERE name='BLOCK_DELETE_APPLICATIONS'
UNION ALL
SELECT 'Command Rule: DROP', 'PASS' FROM DVSYS.DBA_DV_RULE WHERE name='BLOCK_DROP_APPLICATIONS';
EXIT;
EOF"
```

**Kết quả mong đợi**: Tất cả các dòng đều hiển thị = All components created successfully!

---

## Phần 5: Troubleshooting - Khi Có Vấn Đề

### 5.1 Test Không Chạy được

**Vấn đề**: `No rows selected` hoặc lỗi kết nối

**Giải pháp**:
```bash
# Kiểm tra container có chạy không
docker ps | grep passport_oracle

# Nếu không chạy, khởi động lại
docker compose up -d

# Đợi 2-3 phút cho database khởi động
sleep 120

# Thử lại
bash test_odv_full.sh
```

---

### 5.2 Database Vault Không Được Kích Hoạt

**Vấn đề**: TEST 1 thất bại, `DV_ENABLE_STATUS = FALSE`

**Giải pháp**:
```bash
# Xóa volume cũ và rebuild
cd docker
docker compose down -v
docker compose up --build -d

# Đợi database khởi động
sleep 120

# Test lại
bash test_odv_full.sh
```

---

### 5.3 Realm Không Tìm Thấy

**Vấn đề**: TEST 2-3 thất bại, `no rows selected`

**Kiểm tra logs**:
```bash
docker logs passport_oracle 2>&1 | grep -i "realm\|PASSPORT"
```

**Nếu chưa tạo realm**:
```bash
docker exec passport_oracle bash -c "sqlplus -s C##PP_DV_OWNER/PP_DV_OWNER@FREEPDB1 @/opt/oracle/scripts/setup/22_create_odv_realm.sql"
```

---

### 5.4 Người Dùng Không Thể Truy Cập

**Vấn đề**: TEST 8-11 thất bại, `ORA-47400: Realm violation`

**Kiểm tra người dùng được phép**:
```bash
docker exec passport_oracle bash -c "sqlplus -s C##PP_DV_OWNER/PP_DV_OWNER@FREEPDB1 <<EOF
SELECT grantee FROM DBA_DV_REALM_AUTH 
WHERE realm_name = 'PASSPORT_APPLICATIONS_REALM'
ORDER BY grantee;
EXIT;
EOF"
```

**Nếu người dùng không có trong danh sách, thêm vào**:
```bash
docker exec passport_oracle bash -c "sqlplus -s C##PP_DV_OWNER/PP_DV_OWNER@FREEPDB1 <<EOF
BEGIN
    DBMS_MACADM.ADD_AUTH_TO_REALM(
        realm_name => 'PASSPORT_APPLICATIONS_REALM',
        grantee    => 'XT_USER'
    );
END;
/
EXIT;
EOF"
```

---

## Phần 6: Tiếp Theo Là Gì?

### 6.1 Test Tiếp Theo
- Kiểm tra OLS (Oracle Label Security) đang hoạt động
- Kiểm tra VPD (Virtual Private Database) đang lọc dữ liệu
- Kiểm tra Audit logs đang ghi nhận hoạt động

### 6.2 Tính Năng Nâng Cao
- Kích hoạt DBA Restrictions (ngăn chặn SYS)
- Thêm Rule Sets phức tạp hơn
- Cấu hình Trusted Network thực sự (dựa trên IP)

### 6.3 Xuất Bản (Production)
- Kiểm tra tất cả 8 tests PASS
- Sao lưu database vault configuration
- Ghi lại các thay đổi trong tài liệu

---

## Phần 7: Liên Hệ & Hỗ Trợ

Nếu có vấn đề:
1. Kiểm tra logs: `docker logs passport_oracle`
2. Xem tài liệu: `docs/ODV_SETUP_GUIDE.md`
3. Chạy lại test: `bash test_odv_full.sh`

---

**Ngày cập nhật**: 27-12-2025  
**Trạng thái**: Sẵn sàng triển khai (Production Ready)
