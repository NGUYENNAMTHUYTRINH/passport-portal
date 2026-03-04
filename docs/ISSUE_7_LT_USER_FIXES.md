# Issue #7: LT User Security Improvements

## Tổng quan

Document này ghi lại các thay đổi đã thực hiện để fix các vấn đề liên quan đến LT_USER trong hệ thống Passport Portal.

**Ngày thực hiện:** 28/12/2025

**Các vấn đề đã giải quyết:**
1. LT_USER không thấy REJECTED applications trong dashboard
2. Email notification không gửi được dù UI báo thành công
3. Database user passwords không đồng bộ với application logic

---

## 📋 Mục lục

1. [Vấn đề 1: LT Dashboard không hiển thị REJECTED apps](#vấn-đề-1-lt-dashboard-không-hiển-thị-rejected-apps)
2. [Vấn đề 2: Email Notification không hoạt động](#vấn-đề-2-email-notification-không-hoạt-động)
3. [Các file đã thay đổi](#các-file-đã-thay-đổi)
4. [Hướng dẫn áp dụng fix](#hướng-dẫn-áp-dụng-fix)
5. [Testing](#testing)

---

## Vấn đề 1: LT Dashboard không hiển thị REJECTED apps

### 🔍 Triệu chứng

- XD_USER reject application thành công
- Vào LT dashboard không thấy application vừa bị reject
- Không có error message nào được hiển thị

### 🔬 Nguyên nhân gốc

**Oracle Label Security (OLS) Policy chặn truy cập**

Hệ thống sử dụng OLS với các label levels:

| OLS_LABEL | Level Name | Mô tả | User có quyền đọc |
|-----------|------------|-------|-------------------|
| 1000 | UC (Unclassified) | APPROVED, REJECTED | LT_USER, GS_USER |
| 2000 | C:PI (Confidential) | SUBMITTED | XT_USER, XD_USER, LT_USER, GS_USER |
| 3000 | S:PI,AD (Secret) | VERIFIED | XD_USER, GS_USER |

**Vấn đề:** Khi XD reject application, code chỉ update `status` mà **KHÔNG update `OLS_LABEL`**:

```sql
-- Code CŨ (SAI)
UPDATE APPLICATIONS
SET status = 'REJECTED', 
    approved_by = :1, 
    approved_at = SYSDATE,
    rejection_reason = :2
WHERE app_id = :3 AND status = 'VERIFIED'
```

**Kết quả:**
- Application có `status = 'REJECTED'` 
- Nhưng `OLS_LABEL = 3000` (giữ nguyên từ trạng thái VERIFIED)
- LT_USER có `max_read_label = C:PI,AD` (tương đương 2000)
- OLS policy chặn LT_USER đọc records có `OLS_LABEL > 2000`

### ✅ Giải pháp

#### 1. Sửa code `api/applications.py`

**File:** `api/applications.py`

**Thay đổi 1: Function `approve_application` (line ~446)**

```python
# Code CŨ
def approve_application(app_id, current_user):
    """Approve application (XD only)
    
    Role-based access enforced by @require_role decorator.
    Uses service account to bypass VPD check option conflicts.
    """
    query = """
        UPDATE APPLICATIONS
        SET status = 'APPROVED', approved_by = :1, approved_at = SYSDATE
        WHERE app_id = :2 AND status = 'VERIFIED'
    """
```

```python
# Code MỚI
def approve_application(app_id, current_user):
    """Approve application (XD only)
    
    Role-based access enforced by @require_role decorator.
    Uses service account to bypass VPD check option conflicts.
    Updates OLS_LABEL to UC (1000) so LT can see and archive.
    """
    query = """
        UPDATE APPLICATIONS
        SET status = 'APPROVED', 
            approved_by = :1, 
            approved_at = SYSDATE,
            OLS_LABEL = CHAR_TO_LABEL('PASSPORT_POLICY', 'UC')
        WHERE app_id = :2 AND status = 'VERIFIED'
    """
```

**Thay đổi 2: Function `reject_application` (line ~477)**

```python
# Code CŨ
def reject_application(app_id, current_user):
    """Reject application (XD only)
    
    Role-based access enforced by @require_role decorator.
    Uses service account to bypass VPD check option conflicts.
    Records rejection reason in the application record.
    """
    data = request.get_json() or {}
    reason = data.get('reason', '').strip()
    
    if not reason:
        return jsonify({'error': 'Rejection reason is required'}), 400
    
    query = """
        UPDATE APPLICATIONS
        SET status = 'REJECTED', 
            approved_by = :1, 
            approved_at = SYSDATE,
            rejection_reason = :2
        WHERE app_id = :3 AND status = 'VERIFIED'
    """
```

```python
# Code MỚI
def reject_application(app_id, current_user):
    """Reject application (XD only)
    
    Role-based access enforced by @require_role decorator.
    Uses service account to bypass VPD check option conflicts.
    Records rejection reason in the application record.
    Updates OLS_LABEL to UC (1000) so LT can see and archive.
    """
    data = request.get_json() or {}
    reason = data.get('reason', '').strip()
    
    if not reason:
        return jsonify({'error': 'Rejection reason is required'}), 400
    
    query = """
        UPDATE APPLICATIONS
        SET status = 'REJECTED', 
            approved_by = :1, 
            approved_at = SYSDATE,
            rejection_reason = :2,
            OLS_LABEL = CHAR_TO_LABEL('PASSPORT_POLICY', 'UC')
        WHERE app_id = :3 AND status = 'VERIFIED'
    """
```

#### 2. Fix dữ liệu hiện có trong database

Chạy SQL sau để fix các records đã bị reject/approve nhưng chưa có OLS_LABEL đúng:

```sql
-- Kết nối với quyền SYS
sqlplus / as sysdba

-- Chuyển sang PDB
ALTER SESSION SET CONTAINER=FREEPDB1;

-- Fix OLS_LABEL cho REJECTED/APPROVED apps
UPDATE PASSPORT_APP.APPLICATIONS 
SET OLS_LABEL = CHAR_TO_LABEL('PASSPORT_POLICY', 'UC') 
WHERE status IN ('REJECTED', 'APPROVED') AND OLS_LABEL != 1000;

COMMIT;

-- Verify fix
SELECT app_id, status, OLS_LABEL, archived_at 
FROM PASSPORT_APP.APPLICATIONS 
ORDER BY app_id;
```

**Kết quả mong đợi:**
```
APP_ID STATUS     OLS_LABEL ARCHIVED_AT
------ ---------- --------- -----------
     3 APPROVED        1000
     6 APPROVED        1000
     7 REJECTED        1000 27-DEC-25
     9 REJECTED        1000
    10 REJECTED        1000
    11 REJECTED        1000
    21 REJECTED        1000
```

---

## Vấn đề 2: Email Notification không hoạt động

### 🔍 Triệu chứng

- Archive application thành công
- UI hiển thị "Email sent successfully"
- Nhưng email không thực sự được gửi đến inbox

### 🔬 Nguyên nhân gốc

**Database user passwords không khớp với application logic**

Trong `api/auth.py`, khi tạo JWT token:

```python
# api/auth.py - Line 55-67
db_username_map = {
    'xt_user': 'XT_USER',
    'xd_user': 'XD_USER',
    'lt_user': 'LT_USER',
    'gs_user': 'GS_USER'
}

db_username = db_username_map.get(stored_username.lower(), ...)
db_password = db_username  # Password = Username (VD: LT_USER)
```

**Vấn đề:** Database users có password khác với username (do đã bị thay đổi trong quá trình test), dẫn đến:

1. User login web với `lt_user` / `password123` → ✅ OK (bcrypt check trong bảng USERS)
2. JWT được tạo với `db_username=LT_USER`, `db_password=LT_USER`
3. API call kết nối Oracle với `LT_USER` / `LT_USER` → ❌ ORA-01017 (password sai)
4. Request fail trước khi đến phần gửi email

### ✅ Giải pháp

#### Reset database user passwords

```sql
-- Kết nối với quyền SYS
sqlplus / as sysdba

-- Chuyển sang PDB
ALTER SESSION SET CONTAINER=FREEPDB1;

-- Reset passwords to match auth.py logic (password = username)
ALTER USER XT_USER IDENTIFIED BY XT_USER;
ALTER USER XD_USER IDENTIFIED BY XD_USER;
ALTER USER LT_USER IDENTIFIED BY LT_USER;
ALTER USER GS_USER IDENTIFIED BY GS_USER;

COMMIT;
```

#### Cấu hình Email (Gmail SMTP)

Đảm bảo file `docker/.env` có cấu hình email:

```env
# Email Configuration (Gmail SMTP)
SMTP_EMAIL=your-email@gmail.com
SMTP_PASSWORD=your-16-char-app-password
SMTP_SERVER=smtp.gmail.com
SMTP_PORT=587
```

**Lưu ý:** 
- Phải sử dụng **App Password**, không phải password Gmail thông thường
- Tạo App Password tại: https://myaccount.google.com/apppasswords
- Cần bật 2FA trên tài khoản Gmail trước

---

## Các file đã thay đổi

| File | Thay đổi | Mô tả |
|------|----------|-------|
| `api/applications.py` | Modified | Thêm `OLS_LABEL = CHAR_TO_LABEL('PASSPORT_POLICY', 'UC')` vào queries approve/reject |
| `docker/.env.example` | Modified | Sửa `SENDER_EMAIL` → `SMTP_EMAIL`, `SENDER_PASSWORD` → `SMTP_PASSWORD` |

---

## Hướng dẫn áp dụng fix

### Bước 1: Update code

```powershell
# Pull latest code (nếu dùng git)
git pull origin main
```

### Bước 2: Rebuild Flask container

```powershell
cd docker
docker compose up -d --build flask
```

### Bước 3: Fix database

```powershell
# Option 1: Dùng script SQL
$sql = @"
ALTER SESSION SET CONTAINER=FREEPDB1;

-- Fix OLS_LABEL
UPDATE PASSPORT_APP.APPLICATIONS 
SET OLS_LABEL = CHAR_TO_LABEL('PASSPORT_POLICY', 'UC') 
WHERE status IN ('REJECTED', 'APPROVED') AND OLS_LABEL != 1000;

-- Reset user passwords
ALTER USER XT_USER IDENTIFIED BY XT_USER;
ALTER USER XD_USER IDENTIFIED BY XD_USER;
ALTER USER LT_USER IDENTIFIED BY LT_USER;
ALTER USER GS_USER IDENTIFIED BY GS_USER;

COMMIT;
EXIT;
"@

$sql | docker exec -i passport_oracle sqlplus -S sys/xuanquang@localhost:1521/FREEPDB1 as sysdba
```

### Bước 4: Verify fix

```powershell
# Test LT_USER có thể thấy REJECTED apps
$body = @{username="lt_user"; password="password123"} | ConvertTo-Json
$response = Invoke-RestMethod -Uri "http://localhost:5555/api/auth/login" -Method Post -ContentType "application/json" -Body $body
$token = $response.token
$headers = @{Authorization="Bearer $token"}

# Get REJECTED apps
$apps = Invoke-RestMethod -Uri "http://localhost:5555/api/applications?status=REJECTED" -Method Get -Headers $headers
Write-Host "REJECTED apps found:" $apps.applications.Count
```

---

## Testing

### Test Case 1: LT_USER xem REJECTED apps

**Preconditions:**
- Có ít nhất 1 application với status = REJECTED
- OLS_LABEL của application = 1000 (UC)

**Steps:**
1. Login với `lt_user` / `password123`
2. Vào `/lt/dashboard`
3. Check tab "Rejected"

**Expected:** Hiển thị danh sách các REJECTED applications

### Test Case 2: Archive và gửi email

**Preconditions:**
- Có REJECTED application chưa archive
- Email configuration đã setup trong `.env`

**Steps:**
1. Login với `lt_user` / `password123`
2. Vào `/lt/dashboard`
3. Click Archive trên một REJECTED application

**Expected:** 
- Application được archive thành công
- Response chứa `"email_sent": true`
- Email được gửi đến địa chỉ của applicant

### Test Case 3: Full workflow (End-to-End)

**Steps:**
1. Submit application mới (Guest)
2. Login XT_USER → Verify application
3. Login XD_USER → Reject application
4. Login LT_USER → Thấy REJECTED app → Archive

**Expected:** Tất cả steps thành công, email được gửi khi archive

---

## 📊 Sơ đồ luồng OLS

```
┌─────────────────────────────────────────────────────────────────┐
│                    APPLICATION WORKFLOW                          │
├─────────────────────────────────────────────────────────────────┤
│                                                                  │
│  ┌──────────┐     ┌──────────┐     ┌──────────┐     ┌─────────┐│
│  │SUBMITTED │────►│ VERIFIED │────►│APPROVED/ │────►│ARCHIVED ││
│  │          │     │          │     │REJECTED  │     │         ││
│  └──────────┘     └──────────┘     └──────────┘     └─────────┘│
│       │                │                │                │      │
│       ▼                ▼                ▼                ▼      │
│  OLS_LABEL=2000   OLS_LABEL=3000   OLS_LABEL=1000   OLS_LABEL=1000
│  (C:PI)           (S:PI,AD)        (UC) ← FIX!      (UC)        │
│       │                │                │                │      │
│       ▼                ▼                ▼                ▼      │
│  XT_USER can see  XD_USER can see  LT_USER can see  LT_USER     │
│                                    ← NOW WORKS!     archives    │
│                                                                  │
└─────────────────────────────────────────────────────────────────┘
```

---

## 🔐 Security Notes

1. **Database passwords:** Trong production, KHÔNG nên set password = username. Sử dụng strong passwords và update `auth.py` để đọc từ environment variables.

2. **Email App Password:** Lưu trữ trong `.env` file, KHÔNG commit vào git.

3. **OLS Policy:** Đảm bảo chỉ có authorized users mới có thể update OLS_LABEL.

---

## 📝 Changelog

| Version | Date | Changes |
|---------|------|---------|
| 1.0 | 28/12/2025 | Initial fix for LT_USER visibility and email notification |

---

## 👥 Contributors

- GitHub Copilot (AI Assistant)
- Development Team

