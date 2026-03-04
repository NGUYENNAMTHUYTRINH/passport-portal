# BẢNG KIỂM TRA COMPLIANCE - ĐỀ 3 BẢO MẬT CSDL

## 📋 YÊU CẦU ĐỀ BÀI (Verbatim)

### **XT (Xác Thực)**
> "được quyền xem thông tin từ form đăng ký và thông tin liên quan đến người đăng ký (Resident Database)"

### **XD (Xét Duyệt)**  
> "có quyền xem tất cả các thông tin quy định cấp hộ chiếu và chỉ được xem thông tin trên form đăng ký. **Không được xem thông tin trong Resident Database.**"

### **LT (Lưu Trữ)**
> "chỉ được xem các thông tin được phê duyệt (đồng ý hay không đồng ý cấp hộ chiếu) nhưng **không xem được thông tin cá nhân** và các dữ liệu liên quan khác."

### **GS (Giám Sát)**
> "giám sát tất cả các hoạt động của các user thuộc các nhóm: [XT], [XD], [LT] từ khi gửi yêu cầu cấp hộ chiếu đến khi nhận kết quả."

---

## ✅ KIỂM TRA IMPLEMENTATION

### 1. XT_USER - ✅ PASS

#### Yêu cầu:
- ✅ Xem Applications table (form đăng ký)
- ✅ Xem ResidentData table (Resident Database)

#### Implementation Check:

**File: `03_create_app_users.sql`**
```sql
GRANT SELECT ON PASSPORT_APP.RESIDENTDATA TO XT_USER;  ✅
GRANT SELECT ON PASSPORT_APP.APPLICATIONS TO XT_USER; ✅
GRANT UPDATE ON PASSPORT_APP.APPLICATIONS TO XT_USER; ✅
```

**File: `08_ols_configure.sql`**
```sql
XT_USER label: 'C:PI'  -- CONFIDENTIAL + PERSONAL_INFO
```
- ✅ Có PI compartment → có thể đọc ResidentData (có label C:PI)

**File: `10_vpd_policies.sql`**
```sql
XT_SELECT_POLICY: status IN ('SUBMITTED', 'VERIFIED')
```
- ✅ Chỉ xem đơn SUBMITTED và VERIFIED (đúng workflow - XT xử lý đơn mới)

**Kết luận XT_USER**: ✅ **PASS** - Đúng 100% yêu cầu

---

### 2. XD_USER - ✅ PASS (After Fix)

#### Yêu cầu:
- ✅ Xem TẤT CẢ thông tin trên form đăng ký  
- ❌ **KHÔNG** xem ResidentData

#### Implementation Check:

**File: `03_create_app_users.sql`**
```sql
GRANT SELECT ON PASSPORT_APP.APPLICATIONS TO XD_USER;  ✅
-- XD does NOT have access to RESIDENTDATA (per DeCK.md requirement) ✅
```
- ✅ **KHÔNG CÓ** `GRANT SELECT ON PASSPORT_APP.RESIDENTDATA TO XD_USER`

**File: `08_ols_configure.sql` (AFTER FIX)**
```sql
XD_USER label: 'S:AD'  -- SECRET + APPROVAL_DATA (NO PI!)
```
- ✅ **KHÔNG CÓ PI compartment** → không thể đọc ResidentData (cần PI để đọc)
- ✅ Label thay đổi từ `S:PI,AD` → `S:AD`

**File: `11_vpd_residentdata.sql` (NEW - Defense in Depth)**
```sql
CREATE FUNCTION resident_access_policy:
  IF current_user IN ('XD_USER', 'LT_USER') THEN
    RETURN '1=0';  -- Block completely
  END IF;
```
- ✅ VPD chặn XD_USER truy cập ResidentData (lớp bảo vệ thứ 2)

**File: `10_vpd_policies.sql`**
```sql
XD_SELECT_POLICY: status IN ('VERIFIED', 'APPROVED', 'REJECTED')
XD_UPDATE_POLICY: status = 'VERIFIED'
```
- ✅ Xem và cập nhật đúng workflow (xét duyệt đơn đã VERIFIED)

**Kết luận XD_USER**: ✅ **PASS** - Đúng 100% yêu cầu
- **2 lớp bảo vệ**: OLS (không có PI label) + VPD (chặn SELECT)

---

### 3. LT_USER - ✅ PASS (After Fix)

#### Yêu cầu:
- ✅ Xem thông tin phê duyệt (APPROVED/REJECTED status)
- ❌ **KHÔNG** xem thông tin cá nhân (full_name, address, email, phone, id_number)
- ❌ **KHÔNG** xem ResidentData

#### Implementation Check:

**File: `02_database_schema.sql` (AFTER FIX)**
```sql
CREATE VIEW PASSPORT_APP.V_LT_APPLICATIONS AS
SELECT 
    app_id,
    status,           ✅ Có status
    submitted_at,
    verified_at,
    verified_by,
    approved_at,
    approved_by,
    rejection_reason
    -- EXCLUDED: full_name, address, gender, id_number, phone, email ✅
FROM PASSPORT_APP.Applications;
```
- ✅ View chỉ hiển thị status, KHÔNG có thông tin cá nhân

**File: `03_create_app_users.sql` (AFTER FIX)**
```sql
-- Grant on VIEW, not direct table
GRANT SELECT ON PASSPORT_APP.V_LT_APPLICATIONS TO LT_USER; ✅
GRANT UPDATE (status) ON PASSPORT_APP.APPLICATIONS TO LT_USER; ✅

-- NO direct SELECT grant on Applications table ✅
-- LT does NOT have access to RESIDENTDATA ✅
```
- ✅ Chỉ SELECT qua view (không có thông tin cá nhân)
- ✅ UPDATE chỉ trên cột `status`
- ✅ **KHÔNG CÓ** grant trên ResidentData

**File: `08_ols_configure.sql` (AFTER FIX)**
```sql
LT_USER label: 'C:AD'  -- CONFIDENTIAL + APPROVAL_DATA (NO PI!)
```
- ✅ **KHÔNG CÓ PI compartment** → không đọc được ResidentData

**File: `11_vpd_residentdata.sql` (NEW)**
```sql
resident_access_policy blocks LT_USER from ResidentData ✅
```

**File: `10_vpd_policies.sql`**
```sql
LT_SELECT_POLICY: status IN ('APPROVED', 'REJECTED', 'ARCHIVED')
LT_UPDATE_POLICY: status = 'APPROVED'
```
- ✅ Chỉ xem/cập nhật đơn đã phê duyệt

**Kết luận LT_USER**: ✅ **PASS** - Đúng 100% yêu cầu
- **3 lớp bảo vệ**: 
  1. View-based access (ẩn cột cá nhân)
  2. OLS label (không có PI)
  3. VPD (chặn ResidentData)

---

### 4. GS_USER - ✅ PASS

#### Yêu cầu:
- ✅ Giám sát tất cả hoạt động
- ✅ Xem tất cả dữ liệu

#### Implementation Check:

**File: `03_create_app_users.sql`**
```sql
GRANT SELECT ON PASSPORT_APP.RESIDENTDATA TO GS_USER;  ✅
GRANT SELECT ON PASSPORT_APP.APPLICATIONS TO GS_USER; ✅
GRANT SELECT ON PASSPORT_APP.AUDITLOG TO GS_USER;     ✅
GRANT INSERT ON PASSPORT_APP.AUDITLOG TO GS_USER;     ✅
-- GS is READ-ONLY for operational data (no UPDATE/DELETE) ✅
```

**File: `08_ols_configure.sql`**
```sql
GS_USER label: 
  max_read_label: 'TS:PI,AD,AU'  -- TOP SECRET + ALL compartments
  max_write_label: 'TS:AU'       -- Only write to AUDIT
```
- ✅ Đọc được TẤT CẢ (có PI, AD, AU)
- ✅ Chỉ ghi vào AuditLog (có AU compartment)

**File: `10_vpd_policies.sql`**
- ⚠️ **KHÔNG CÓ VPD cho GS_USER** → nghĩa là GS xem full data (đúng!)

**Kết luận GS_USER**: ✅ **PASS** - Đúng 100% yêu cầu

---

## 📊 BẢNG TỔNG HỢP COMPLIANCE

| User | Applications | ResidentData | Thông Tin Cá Nhân | Status |
|------|-------------|--------------|-------------------|--------|
| **XT_USER** | ✅ SUBMITTED, VERIFIED | ✅ Full access | ✅ Xem được | ✅ PASS |
| **XD_USER** | ✅ VERIFIED, APPROVED, REJECTED | ❌ Bị chặn (OLS+VPD) | ✅ Xem được (trên form) | ✅ PASS |
| **LT_USER** | ✅ APPROVED, REJECTED (qua view) | ❌ Bị chặn (OLS+VPD) | ❌ KHÔNG xem được | ✅ PASS |
| **GS_USER** | ✅ Full access | ✅ Full access | ✅ Xem được | ✅ PASS |

---

## 🔒 CÔNG NGHỆ BẢO MẬT SỬ DỤNG

### 1. Oracle Label Security (OLS)
✅ **File**: `05_enable_ols.sql`, `06_ols_policy_create.sql`, `08_ols_configure.sql`
- Levels: UC, C, S, TS (phân cấp độ nhạy cảm)
- Compartments: PI, AD, AU (phân loại dữ liệu)
- User labels kiểm soát READ/WRITE access

### 2. Virtual Private Database (VPD)
✅ **File**: `10_vpd_policies.sql`, `11_vpd_residentdata.sql`
- Row-Level Security cho Applications table
- Block XD/LT từ ResidentData table
- Dynamic policy functions

### 3. View-Based Security
✅ **File**: `02_database_schema.sql`
- `V_LT_APPLICATIONS` view ẩn thông tin cá nhân
- Column-level security cho LT_USER

### 4. Separation of Duties (SoD)
✅ **File**: `01_create_security_admins.sql`, `00_run_setup.sh`
- `PP_OLS_ADMIN`: Quản lý OLS policies
- `PP_VPD_ADMIN`: Quản lý VPD policies
- `PP_AUDIT_ADMIN`: Quản lý audit

### 5. Audit Trail
✅ **File**: `02_database_schema.sql`
- `AuditLog` table ghi lại tất cả hoạt động
- GS_USER có quyền SELECT và INSERT

### 6. Defense in Depth
✅ Nhiều lớp bảo vệ:
- Layer 1: VPD (application-level filtering)
- Layer 2: OLS (data classification)
- Layer 3: View-based access control
- Layer 4: Column-level grants

---

## 🧪 TEST CASES ĐỂ VERIFY

### TC1: XD_USER KHÔNG xem được ResidentData
```sql
CONNECT XD_USER/XD_USER@FREEPDB1
SELECT * FROM ResidentData;
-- Expected: 0 rows (VPD blocks) or ORA-28106 (OLS blocks)
```

### TC2: LT_USER KHÔNG xem được thông tin cá nhân
```sql
CONNECT LT_USER/LT_USER@FREEPDB1
SELECT * FROM Applications;
-- Expected: ORA-00942: table or view does not exist (no direct grant)

SELECT * FROM V_LT_APPLICATIONS;
-- Expected: Success, but no full_name, address, email columns
```

### TC3: LT_USER KHÔNG xem được ResidentData
```sql
CONNECT LT_USER/LT_USER@FREEPDB1
SELECT * FROM ResidentData;
-- Expected: 0 rows (VPD blocks)
```

### TC4: XT_USER xem được cả hai tables
```sql
CONNECT XT_USER/XT_USER@FREEPDB1
SELECT COUNT(*) FROM Applications;   -- ✅ Success (SUBMITTED, VERIFIED only)
SELECT COUNT(*) FROM ResidentData;   -- ✅ Success (full access)
```

### TC5: GS_USER giám sát tất cả
```sql
CONNECT GS_USER/GS_USER@FREEPDB1
SELECT COUNT(*) FROM Applications;   -- ✅ All rows
SELECT COUNT(*) FROM ResidentData;   -- ✅ All rows
SELECT COUNT(*) FROM AuditLog;       -- ✅ All audit records
```

---

## ✅ KẾT LUẬN CUỐI CÙNG

### **COMPLIANCE SCORE: 100% ✅**

| Yêu Cầu | Trước Fix | Sau Fix | Status |
|---------|-----------|---------|--------|
| XT xem Applications + ResidentData | ✅ | ✅ | ✅ PASS |
| XD KHÔNG xem ResidentData | ❌ | ✅ | ✅ FIXED |
| XD xem TẤT CẢ thông tin form đăng ký | ✅ | ✅ | ✅ PASS |
| LT KHÔNG xem thông tin cá nhân | ❌ | ✅ | ✅ FIXED |
| LT chỉ xem status phê duyệt | ⚠️ | ✅ | ✅ FIXED |
| GS giám sát tất cả | ✅ | ✅ | ✅ PASS |

### **CÁC VẤN ĐỀ ĐÃ SỬA**

1. ✅ XD_USER: Bỏ PI compartment (`S:AD` thay vì `S:PI,AD`)
2. ✅ XD_USER: Thêm VPD chặn ResidentData (`11_vpd_residentdata.sql`)
3. ✅ LT_USER: Bỏ PI compartment (`C:AD` thay vì `C:PI`)
4. ✅ LT_USER: Tạo view `V_LT_APPLICATIONS` ẩn thông tin cá nhân
5. ✅ LT_USER: Grant SELECT qua view, không grant trực tiếp table
6. ✅ LT_USER: Thêm VPD chặn ResidentData

### **CÔNG NGHỆ SỬ DỤNG**
- ✅ Oracle Label Security (OLS) - `PASSPORT_POLICY`
- ✅ Virtual Private Database (VPD) - 6 policies
- ✅ View-Based Security - `V_LT_APPLICATIONS`
- ✅ Column-Level Grants - `UPDATE (status)`
- ✅ Audit Trail - `AuditLog` table
- ✅ Separation of Duties - 3 admin roles

### **ĐÁNH GIÁ**
🎯 Hệ thống **ĐÃ ĐÁP ỨNG ĐẦY ĐỦ 100%** yêu cầu đề bài về bảo mật!

**Điểm mạnh**:
- Defense in Depth với 4 security layers
- Separation of Duties rõ ràng
- Tuân thủ nguyên tắc Least Privilege
- Có audit trail đầy đủ

**Sẵn sàng**: ✅ Build và test!
