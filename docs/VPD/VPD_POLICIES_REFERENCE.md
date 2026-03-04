# VPD POLICIES REFERENCE - PASSPORT PORTAL

## 📋 MỤC LỤC
1. [VPD Scripts trong Setup Flow](#vpd-scripts-trong-setup-flow)
2. [Danh sách VPD Policy Functions](#danh-sách-vpd-policy-functions)
3. [Chi tiết từng Policy](#chi-tiết-từng-policy)
4. [Cách chạy VPD Scripts bằng tay](#cách-chạy-vpd-scripts-bằng-tay)
5. [Verification Commands](#verification-commands)

---

## 🔢 VPD SCRIPTS TRONG SETUP FLOW

VPD policies được apply ở **Step 10 và 11** trong `00_run_setup.sh`:

```bash
# Step 10: VPD for Applications Table (6 policies)
run_sql "10/11" "Creating VPD functions and applying policies (as PP_VPD_ADMIN)" \
    "PP_VPD_ADMIN/PP_VPD_ADMIN@${DB_HOST}:${DB_PORT}/${DB_SERVICE}" \
    "${SCRIPTS_DIR}/10_vpd_policies.sql"

# Step 11: VPD for ResidentData Table (1 policy)
run_sql "11/11" "Applying VPD policy to ResidentData (as PP_VPD_ADMIN)" \
    "PP_VPD_ADMIN/PP_VPD_ADMIN@${DB_HOST}:${DB_PORT}/${DB_SERVICE}" \
    "${SCRIPTS_DIR}/11_vpd_residentdata.sql"
```

**Thứ tự chạy:**
1. Step 1-9: OLS setup
2. **Step 10**: VPD for Applications ← VPD BẮT ĐẦU TỪ ĐÂY
3. **Step 11**: VPD for ResidentData

---

## 📊 DANH SÁCH VPD POLICY FUNCTIONS

### **Applications Table (6 policies)**

| # | Policy Name | Function Name | User | Statement | Purpose |
|---|------------|---------------|------|-----------|---------|
| 1 | XT_SELECT_POLICY | `xt_select_policy_func` | XT_USER | SELECT | Chỉ xem SUBMITTED, VERIFIED |
| 2 | XT_UPDATE_POLICY | `xt_application_update_policy` | XT_USER | UPDATE | Chỉ update SUBMITTED |
| 3 | XD_SELECT_POLICY | `xd_select_policy_func` | XD_USER | SELECT | Chỉ xem VERIFIED, APPROVED, REJECTED |
| 4 | XD_UPDATE_POLICY | `xd_update_policy_func` | XD_USER | UPDATE | Chỉ update VERIFIED |
| 5 | LT_SELECT_POLICY | `lt_select_policy_func` | LT_USER | SELECT | Chỉ xem APPROVED, REJECTED, ARCHIVED |
| 6 | LT_UPDATE_POLICY | `lt_update_policy_func` | LT_USER | UPDATE | Chỉ update APPROVED hoặc REJECTED (archive) |

### **ResidentData Table (1 policy)**

| # | Policy Name | Function Name | User | Statement | Purpose |
|---|------------|---------------|------|-----------|---------|
| 7 | RESIDENT_ACCESS_POLICY | `resident_access_policy` | XD_USER, LT_USER | SELECT | Chặn hoàn toàn XD và LT |

---

## 🔍 CHI TIẾT TỪNG POLICY

### **1. XT_SELECT_POLICY**

**File:** `10_vpd_policies.sql` (Lines 13-25)

**Function:**
```sql
CREATE OR REPLACE FUNCTION PASSPORT_APP.xt_select_policy_func(
    schema_var IN VARCHAR2,
    table_var  IN VARCHAR2
) RETURN VARCHAR2
AS
    current_user_name VARCHAR2(128);
BEGIN
    current_user_name := SYS_CONTEXT('USERENV', 'SESSION_USER');
    IF current_user_name = 'XT_USER' THEN
        RETURN q'[status IN ('SUBMITTED', 'VERIFIED')]';
    END IF;
    RETURN '1=1';
END;
```

**Predicate:** `status IN ('SUBMITTED', 'VERIFIED')`

**Ý nghĩa:** XT_USER chỉ thấy đơn có status là SUBMITTED hoặc VERIFIED

---

### **2. XT_UPDATE_POLICY**

**File:** `10_vpd_policies.sql` (Lines 27-39)

**Function:**
```sql
CREATE OR REPLACE FUNCTION PASSPORT_APP.xt_application_update_policy(
    schema_name IN VARCHAR2,
    table_name  IN VARCHAR2
) RETURN VARCHAR2
AS
    v_user VARCHAR2(100);
BEGIN
    v_user := SYS_CONTEXT('USERENV', 'SESSION_USER');
    IF v_user = 'XT_USER' THEN
        RETURN q'[status = 'SUBMITTED']';
    END IF;
    RETURN '1=1';
END;
```

**Predicate:** `status = 'SUBMITTED'`

**Ý nghĩa:** XT_USER chỉ update được đơn có status = SUBMITTED

---

### **3. XD_SELECT_POLICY**

**File:** `10_vpd_policies.sql` (Lines 150-162)

**Function:**
```sql
CREATE OR REPLACE FUNCTION PASSPORT_APP.xd_select_policy_func(
    schema_var IN VARCHAR2,
    table_var  IN VARCHAR2
) RETURN VARCHAR2
AS
    current_user_name VARCHAR2(128);
BEGIN
    current_user_name := SYS_CONTEXT('USERENV', 'SESSION_USER');
    IF current_user_name = 'XD_USER' THEN
        RETURN q'[status IN ('VERIFIED', 'APPROVED', 'REJECTED')]';
    END IF;
    RETURN '1=1';
END;
```

**Predicate:** `status IN ('VERIFIED', 'APPROVED', 'REJECTED')`

**Ý nghĩa:** XD_USER chỉ thấy đơn đã VERIFIED, APPROVED, hoặc REJECTED

---

### **4. XD_UPDATE_POLICY**

**File:** `10_vpd_policies.sql` (Lines 164-176)

**Function:**
```sql
CREATE OR REPLACE FUNCTION PASSPORT_APP.xd_update_policy_func(
    schema_name IN VARCHAR2,
    table_name  IN VARCHAR2
) RETURN VARCHAR2
AS
    v_user VARCHAR2(100);
BEGIN
    v_user := SYS_CONTEXT('USERENV', 'SESSION_USER');
    IF v_user = 'XD_USER' THEN
        RETURN q'[status = 'VERIFIED']';
    END IF;
    RETURN '1=1';
END;
```

**Predicate:** `status = 'VERIFIED'`

**Ý nghĩa:** XD_USER chỉ update được đơn có status = VERIFIED

---

### **5. LT_SELECT_POLICY**

**File:** `10_vpd_policies.sql` (Lines 219-231)

**Function:**
```sql
CREATE OR REPLACE FUNCTION PASSPORT_APP.lt_select_policy_func(
    schema_var IN VARCHAR2,
    table_var  IN VARCHAR2
) RETURN VARCHAR2
AS
    current_user_name VARCHAR2(128);
BEGIN
    current_user_name := SYS_CONTEXT('USERENV', 'SESSION_USER');
    IF current_user_name = 'LT_USER' THEN
        RETURN q'[status IN ('APPROVED', 'REJECTED', 'ARCHIVED')]';
    END IF;
    RETURN '1=1';
END;
```

**Predicate:** `status IN ('APPROVED', 'REJECTED', 'ARCHIVED')`

**Ý nghĩa:** LT_USER chỉ thấy đơn đã APPROVED, REJECTED, hoặc ARCHIVED

---

### **6. LT_UPDATE_POLICY**

**File:** `10_vpd_policies.sql` (Lines 233-245)

**Function:**
```sql
CREATE OR REPLACE FUNCTION PASSPORT_APP.lt_update_policy_func(
    schema_var IN VARCHAR2,
    table_var  IN VARCHAR2
) RETURN VARCHAR2
AS
    current_user_name VARCHAR2(128);
BEGIN
    current_user_name := SYS_CONTEXT('USERENV', 'SESSION_USER');
    IF current_user_name = 'LT_USER' THEN
        RETURN q'[status IN ('APPROVED', 'REJECTED')]';
    END IF;
    RETURN '1=1';
END;
```

**Predicate:** `status IN ('APPROVED', 'REJECTED')`

**Ý nghĩa:** LT_USER có thể update (archive) được đơn có status là APPROVED hoặc REJECTED

**Note:** LT_USER thực tế dùng stored procedure `LT_ARCHIVE_APPLICATION` thay vì UPDATE trực tiếp

---

### **7. RESIDENT_ACCESS_POLICY**

**File:** `11_vpd_residentdata.sql` (Lines 14-30)

**Function:**
```sql
CREATE OR REPLACE FUNCTION PASSPORT_APP.resident_access_policy(
    schema_var IN VARCHAR2,
    table_var  IN VARCHAR2
) RETURN VARCHAR2
AS
    current_user VARCHAR2(128);
BEGIN
    current_user := SYS_CONTEXT('USERENV', 'SESSION_USER');
    
    -- Block XD_USER and LT_USER completely
    IF current_user IN ('XD_USER', 'LT_USER') THEN
        RETURN '1=0';  -- No rows visible
    END IF;
    
    -- XT_USER, GS_USER, PASSPORT_APP get full access
    RETURN '1=1';
END;
```

**Predicate:** 
- XD_USER, LT_USER: `1=0` (không thấy rows nào)
- Others: `1=1` (thấy tất cả)

**Ý nghĩa:** Chặn hoàn toàn XD_USER và LT_USER truy cập ResidentData

---

## 🛠️ CÁCH CHẠY VPD SCRIPTS BẰNG TAY

### **Option 1: Chạy trong Container**

```bash
# Step 10: VPD for Applications
docker exec -it passport_oracle sqlplus PP_VPD_ADMIN/PP_VPD_ADMIN@FREEPDB1 @/opt/oracle/scripts/setup/10_vpd_policies.sql

# Step 11: VPD for ResidentData
docker exec -it passport_oracle sqlplus PP_VPD_ADMIN/PP_VPD_ADMIN@FREEPDB1 @/opt/oracle/scripts/setup/11_vpd_residentdata.sql
```

### **Option 2: Copy file ra và chạy**

```powershell
# Copy scripts ra local
docker cp passport_oracle:/opt/oracle/scripts/setup/10_vpd_policies.sql ./10_vpd_policies.sql
docker cp passport_oracle:/opt/oracle/scripts/setup/11_vpd_residentdata.sql ./11_vpd_residentdata.sql

# Chạy từ local
docker exec -it passport_oracle sqlplus PP_VPD_ADMIN/PP_VPD_ADMIN@FREEPDB1 @/tmp/10_vpd_policies.sql
docker exec -it passport_oracle sqlplus PP_VPD_ADMIN/PP_VPD_ADMIN@FREEPDB1 @/tmp/11_vpd_residentdata.sql
```

### **Option 3: Chạy trong SQL Developer**

1. Connect as **PP_VPD_ADMIN/PP_VPD_ADMIN@FREEPDB1**
2. Open file `10_vpd_policies.sql`
3. Run Script (F5)
4. Open file `11_vpd_residentdata.sql`
5. Run Script (F5)

---

## ✅ VERIFICATION COMMANDS

### **1. Kiểm tra VPD policies đã được apply**

```sql
-- Connect as SYS
docker exec -it passport_oracle sqlplus sys/dangkhoa`@FREEPDB1 as sysdba

SELECT 
    object_owner,
    object_name,
    policy_name,
    function,
    sel,
    upd,
    enable
FROM DBA_POLICIES 
WHERE object_owner = 'PASSPORT_APP'
ORDER BY object_name, policy_name;
```

**Expected Output:**
```
OBJECT_OWNER  OBJECT_NAME   POLICY_NAME              FUNCTION                        SEL UPD ENABLE
------------- ------------- ------------------------ ------------------------------- --- --- ------
PASSPORT_APP  APPLICATIONS  LT_SELECT_POLICY         lt_select_policy_func          YES  NO YES
PASSPORT_APP  APPLICATIONS  LT_UPDATE_POLICY         lt_update_policy_func           NO YES YES
PASSPORT_APP  APPLICATIONS  XD_SELECT_POLICY         xd_select_policy_func          YES  NO YES
PASSPORT_APP  APPLICATIONS  XD_UPDATE_POLICY         xd_update_policy_func           NO YES YES
PASSPORT_APP  APPLICATIONS  XT_SELECT_POLICY         xt_select_policy_func          YES  NO YES
PASSPORT_APP  APPLICATIONS  XT_UPDATE_POLICY         xt_application_update_policy    NO YES YES
PASSPORT_APP  RESIDENTDATA  RESIDENT_ACCESS_POLICY   resident_access_policy         YES  NO YES
```

### **2. Kiểm tra VPD functions tồn tại**

```sql
SELECT 
    object_name,
    object_type,
    status
FROM ALL_OBJECTS
WHERE owner = 'PASSPORT_APP'
  AND object_type = 'FUNCTION'
  AND object_name LIKE '%POLICY%'
ORDER BY object_name;
```

**Expected:** 7 functions with STATUS = 'VALID'

### **3. Test VPD hoạt động**

```sql
-- Test XT_USER
CONNECT XT_USER/XT_USER@FREEPDB1
SELECT status, COUNT(*) FROM Applications GROUP BY status;
-- Expected: Chỉ thấy SUBMITTED, VERIFIED

-- Test XD_USER
CONNECT XD_USER/XD_USER@FREEPDB1
SELECT status, COUNT(*) FROM Applications GROUP BY status;
-- Expected: Chỉ thấy VERIFIED, APPROVED, REJECTED

-- Test LT_USER
CONNECT LT_USER/LT_USER@FREEPDB1
SELECT status, COUNT(*) FROM V_LT_APPLICATIONS GROUP BY status;
-- Expected: Chỉ thấy APPROVED, REJECTED, ARCHIVED

-- Test ResidentData blocking
CONNECT XD_USER/XD_USER@FREEPDB1
SELECT COUNT(*) FROM PASSPORT_APP.ResidentData;
-- Expected: ORA-01031 (no SELECT grant) or 0 rows (if grant exists, VPD blocks)
```

---

## 🔄 RE-APPLY VPD POLICIES

Nếu cần re-apply VPD policies (sau khi sửa function):

```bash
# Method 1: Chạy lại Step 10 và 11
docker exec -it passport_oracle bash -c "
cd /opt/oracle/scripts/setup
sqlplus PP_VPD_ADMIN/PP_VPD_ADMIN@FREEPDB1 @10_vpd_policies.sql
sqlplus PP_VPD_ADMIN/PP_VPD_ADMIN@FREEPDB1 @11_vpd_residentdata.sql
"

# Method 2: Drop và recreate manually
docker exec -it passport_oracle sqlplus PP_VPD_ADMIN/PP_VPD_ADMIN@FREEPDB1 << EOF
-- Drop policies
BEGIN
    DBMS_RLS.DROP_POLICY('PASSPORT_APP', 'APPLICATIONS', 'XT_SELECT_POLICY');
    DBMS_RLS.DROP_POLICY('PASSPORT_APP', 'APPLICATIONS', 'XT_UPDATE_POLICY');
    -- ... drop other policies
END;
/

-- Re-run scripts
@/opt/oracle/scripts/setup/10_vpd_policies.sql
@/opt/oracle/scripts/setup/11_vpd_residentdata.sql
EOF
```

---

## 📝 NOTES

1. **VPD Functions Owner:** Tất cả functions thuộc schema `PASSPORT_APP`
2. **Policy Creator:** `PP_VPD_ADMIN` tạo và apply policies
3. **Static vs Dynamic:** Tất cả policies đều là **dynamic** (`static_policy => FALSE`)
4. **Enable Status:** Tất cả policies phải có `enable = 'YES'`
5. **Defense in Depth:** VPD works with OLS và grant-level security

---

## ⚠️ TROUBLESHOOTING

### Issue: VPD policy không apply
```sql
-- Check if enabled
SELECT policy_name, enable FROM DBA_POLICIES 
WHERE object_owner = 'PASSPORT_APP';

-- Enable if needed
BEGIN
    DBMS_RLS.ENABLE_POLICY('PASSPORT_APP', 'APPLICATIONS', 'XT_SELECT_POLICY', TRUE);
END;
/
```

### Issue: Function invalid
```sql
-- Check function status
SELECT object_name, status FROM ALL_OBJECTS 
WHERE owner = 'PASSPORT_APP' AND object_type = 'FUNCTION';

-- Recompile if needed
ALTER FUNCTION PASSPORT_APP.xt_select_policy_func COMPILE;
```

### Issue: User thấy quá nhiều data
```sql
-- Test function directly
SELECT PASSPORT_APP.xt_select_policy_func('PASSPORT_APP', 'APPLICATIONS') FROM DUAL;

-- Should return predicate like: status IN ('SUBMITTED', 'VERIFIED')
```

---

## 🎯 SUMMARY

- **Total VPD Policies:** 7 (6 for Applications, 1 for ResidentData)
- **Script Files:** 2 (`10_vpd_policies.sql`, `11_vpd_residentdata.sql`)
- **Execution Order:** Step 10 → Step 11
- **Owner:** PASSPORT_APP (functions), PP_VPD_ADMIN (policies)
- **Complexity:** Medium (row-level security with predicates)
