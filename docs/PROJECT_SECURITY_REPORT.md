# HỆ THỐNG CẤP HỘ CHIẾU - BÁO CÁO BẢO MẬT CSDL


---

## 👥 Users & Roles

| User | Password | Role | Xem đơn có status |
|------|----------|------|-------------------|
| `xt_user` | `password123` | Xác Thực | SUBMITTED, VERIFIED |
| `xd_user` | `password123` | Xét Duyệt | VERIFIED, APPROVED, REJECTED |
| `lt_user` | `password123` | Lưu Trữ | APPROVED, REJECTED, ARCHIVED |
| `gs_user` | `password123` | Giám Sát | Tất cả + Audit Logs |



## Bảo mật Database

### 1. VPD (Virtual Private Database)
Row-level security - mỗi user chỉ thấy dữ liệu theo role.

**File:** `docker/oracle-scripts/setup/08_vpd_policies.sql`

```sql
-- Ví dụ: XT chỉ xem SUBMITTED/VERIFIED
IF current_user_name = 'XT_USER' THEN
    RETURN q'[status IN ('SUBMITTED', 'VERIFIED')]';
END IF;
```

### 2. OLS (Oracle Label Security)
⚠️ **Không hoạt động** trong Oracle 23ai Free. Config sẵn trong `06_ols_policy_setup.sql`.

### 3. Mã hóa (Fernet AES-128)
Các trường mã hóa: `id_number`, `full_name`, `address`, `phone`, `email`

---

## 📝 Audit Logging

Bảng `AuditLog` ghi lại: LOGIN, VERIFY, APPROVE, REJECT, ARCHIVE

GS Dashboard xem được: timestamp, user, action, app_id, reason

---

## 🔧 Các fix quan trọng đã làm

| Vấn đề | Fix |
|--------|-----|
| ORA-00942 (table not found) | `ALTER SESSION SET CURRENT_SCHEMA=PASSPORT_APP` |
| Timestamp sai múi giờ | `ALTER SESSION SET TIME_ZONE = '+07:00'` |
| OLS blocking queries | Disable LBAC policies, dùng VPD only |


---

## 📁 Cấu trúc quan trọng

```
api/              # REST endpoints
  applications.py # CRUD đơn, workflow actions
  auditlogs.py    # Audit log queries
  auth.py         # Login/JWT

database/
  db.py           # Oracle connection (set schema + timezone)

docker/oracle-scripts/setup/
  08_vpd_policies.sql  # VPD policies (đang dùng)
  06_ols_policy_setup.sql  # OLS config (không hoạt động)

utils/
  crypto_utils.py # Mã hóa/giải mã Fernet
  audit_utils.py  # Ghi audit log
```

---


