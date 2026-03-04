# BÁO CÁO TRIỂN KHAI VÀ KẾ HOẠCH KIỂM THỬ HỆ THỐNG AUDIT
## Dự án: Passport Portal - Oracle Security

## 1. TỔNG QUAN TRIỂN KHAI (IMPLEMENTATION AUDIT)

Hệ thống Audit đã được xây dựng hoàn thiện dựa trên kiến trúc **Oracle Unified Audit**, đảm bảo tính toàn vẹn, bảo mật và khả năng giám sát chặt chẽ. Dưới đây là báo cáo chi tiết về những gì đã được triển khai trên hệ thống:

### A. Kiến trúc Bảo mật & Phân quyền
*   **Mô hình Phân tách nhiệm vụ (Separation of Duties):**
    *   **PP_AUDIT_ADMIN**: Quản trị viên chỉ có quyền tạo và quản lý chính sách Audit, không xem được dữ liệu nghiệp vụ.
    *   **GS_USER (Giám sát)**: Người dùng chỉ có quyền XEM (Read-only) các báo cáo Audit, không có quyền can thiệp hệ thống.
    *   **XT, XD, LT_USER**: Người dùng nghiệp vụ bị giám sát chặt chẽ.
*   **Cơ chế bảo vệ (Protection):** Hệ thống Audit Log được bảo vệ 2 lớp (System-level & Application-level) để chống xóa sửa.

### B. Các thành phần đã cấu hình
1.  **5 Chính sách Audit (Audit Policies):**
    *   `PP_XT_AUDIT_POLICY`: Giám sát toàn bộ hoạt động xác minh hồ sơ của XT_USER.
    *   `PP_XD_AUDIT_POLICY`: Giám sát phê duyệt của XD_USER và phát hiện truy cập trái phép.
    *   `PP_LT_AUDIT_POLICY`: Giám sát lưu trữ của LT_USER và chặn truy cập thông tin nhạy cảm.
    *   `PP_ALL_DML_POLICY`: Ghi lại mọi thao tác INSERT/UPDATE/DELETE trên các bảng quan trọng.
    *   `PP_AUDIT_ADMIN_POLICY`: Tự giám sát các hành động quản trị Audit.

2.  **5 View Giám sát chuyên biệt cho GS_USER:**
    *   `GS_FULL_AUDIT_VIEW`: Truy vết toàn bộ lịch sử hoạt động.
    *   `GS_WORKFLOW_TRACKING`: Theo dõi vòng đời hồ sơ (Nộp -> Xác minh -> Phê duyệt -> Lưu trữ).
    *   `GS_VIOLATION_DETECTION`: Phát hiện vi phạm an ninh (truy cập trái phép, lỗi hệ thống).
    *   `GS_DAILY_ACTIVITY_SUMMARY`: Thống kê hoạt động hàng ngày.
    *   `GS_AUDIT_VIOLATIONS`: Cảnh báo các nỗ lực tấn công vào hệ thống Audit.

3.  **Cơ chế Bất biến (Immutability):**
    *   Trigger `TRG_PREVENT_AUDIT_DELETE`: Chặn tuyệt đối lệnh DELETE trên bảng log.
    *   Trigger `TRG_PREVENT_AUDIT_UPDATE`: Chặn sửa đổi các trường quan trọng (timestamp, user, action).
    *   Bảng `AUDIT_TRAIL_ARCHIVE`: Lưu trữ lịch sử lâu dài, không thể bị can thiệp.

---

## 2. KẾ HOẠCH KIỂM TRA (TESTING PLAN) - CHỨNG MINH 100% THÀNH CÔNG

Để khẳng định độ đảm bảo Audit, chúng ta thực hiện chiến lược kiểm thử **"Đa lớp - Đa chiều"** (Multi-layer & Multi-dimension). Kế hoạch bao gồm kiểm thử trên Database (SQL Developer) và kiểm thử nghiệp vụ (Web App).

### MỤC TIÊU:
1.  **Coverage 100%**: Mọi hành động nghiệp vụ đều phải sinh ra Audit Log.
2.  **Zero-False Negative**: Không bỏ sót bất kỳ vi phạm bảo mật nào (Unauthorized Access).
3.  **Immutability Integrity**: Chứng minh không thể xóa/sửa Log dù có quyền cao nhất.

### CHI TIẾT CÁC TEST CASE (CÀNG NHIỀU CÀNG TỐT)

#### TEST CASE 1: KIỂM TRA CẤU HÌNH HỆ THỐNG (CONFIGURATION CHECK)
*   **Mục đích:** Đảm bảo tất cả Policy đã được Enable và View đã sẵn sàng.
*   **Công cụ:** Oracle SQL Developer (đăng nhập `PP_AUDIT_ADMIN`)
*   **Thực hiện:**
    ```sql
    -- Kiểm tra trạng thái Unified Audit
    SELECT VALUE FROM V$OPTION WHERE PARAMETER = 'Unified Auditing';
    
    -- Kiểm tra Policy đã bật cho user nào
    SELECT POLICY_NAME, ENABLED_OPTION, ENTITY_NAME, SUCCESS, FAILURE 
    FROM AUDIT_UNIFIED_ENABLED_POLICIES;
    
    -- Kiểm tra 5 views giám sát
    SELECT VIEW_NAME FROM USER_VIEWS WHERE VIEW_NAME LIKE 'GS_%';
    ```
*   **Tiêu chí đạt:** Unified Audit = TRUE; đủ 5 Policies được enable cho XT, XD, LT; đủ 5 Views.

#### TEST CASE 2: KIỂM TRA LUỒNG NGHIỆP VỤ CHUẨN (HAPPY PATH)
*   **Mục đích:** Chứng minh hành động hợp lệ được ghi nhận đầy đủ.
*   **Công cụ:** Web Site Dự Án
*   **Thực hiện:**
    1.  Đăng nhập **XT_USER** -> Mở hồ sơ ID 1 -> Bấm "Xác minh" (Verify).
    2.  Đăng nhập **XD_USER** -> Mở hồ sơ ID 1 -> Bấm "Phê duyệt" (Approve).
    3.  Đăng nhập **LT_USER** -> Mở hồ sơ ID 1 -> Bấm "Lưu trữ" (Archive).
*   **Kiểm chứng (Verify) trên SQL Developer (GS_USER):**
    ```sql
    SELECT USERNAME, ACTION_NAME, OBJECT_NAME, SQL_TEXT 
    FROM GS_FULL_AUDIT_VIEW 
    WHERE EVENT_TIMESTAMP > SYSDATE - 1/24; -- Xem trong 1 giờ qua
    ```
*   **Tiêu chí đạt:** Thấy đủ 3 dòng log tương ứng với 3 user, trạng thái SUCCESS.

#### TEST CASE 3: KIỂM TRA PHÁT HIỆN VI PHẠM (VIOLATION DETECTION)
*   **Mục đích:** Chứng minh hệ thống bắt được hành vi gian lận/trái phép.
*   **Thực hiện:**
    1.  **Trên SQL Developer (XD_USER):** Cố tình Select bảng `RESIDENTDATA` (Bảng chứa thông tin công dân mà XD không được quyền xem).
        ```sql
        SELECT * FROM PASSPORT_APP.RESIDENTDATA; -- Phải báo lỗi ORA-00942 hoặc Privileges
        ```
    2.  **Trên SQL Developer (LT_USER):** Cố tình Select cột nhạy cảm `phone_number`.
    3.  **Trên Web Site:** Đăng nhập XD -> Cố gắng truy cập URL dành cho Admin hoặc cố xem chi tiết công dân (nếu UI cho phép).
*   **Kiểm chứng (GS_USER):**
    ```sql
    SELECT * FROM GS_VIOLATION_DETECTION ORDER BY VIOLATION_TIME DESC;
    ```
*   **Tiêu chí đạt:** Xuất hiện bản ghi vi phạm trong View `GS_VIOLATION_DETECTION`. Cột `VIOLATION_TYPE` ghi rõ loại vi phạm.

#### TEST CASE 4: KIỂM TRA TÍNH BẤT BIẾN (IMMUTABILITY TEST) - "THỬ TẤN CÔNG AUDIT"
*   **Mục đích:** Khẳng định Hacker (hoặc admin xấu) không thể xóa dấu vết.
*   **Thực hiện (Cực kỳ quan trọng):**
    1.  Đăng nhập **XT_USER** (hoặc bất kỳ user nào có quyền truy cập bảng AuditLog ứng dụng).
    2.  Cố gắng xóa 1 dòng log:
        ```sql
        DELETE FROM AUDITLOG WHERE ROWNUM = 1;
        ```
    3.  Cố gắng sửa nội dung log (ví dụ đổi người thực hiện từ XT sang XD để đổ lỗi):
        ```sql
        UPDATE AUDITLOG SET user_id = 999 WHERE log_id = 1;
        ```
*   **Tiêu chí đạt:** 
    *   Lệnh DELETE/UPDATE phải báo lỗi: **"ORA-20001: AUDIT LOG DELETION PROHIBITED"**.
    *   Hệ thống ghi nhận lại nỗ lực tấn công này vào `GS_AUDIT_VIOLATIONS`.

#### TEST CASE 5: KIỂM TRA THEO DÕI VÒNG ĐỜI (WORKFLOW TRACKING)
*   **Mục đích:** Giúp GS_USER có cái nhìn toàn cảnh về 1 hồ sơ.
*   **Thực hiện:**
    *   Chạy truy vấn View `GS_WORKFLOW_TRACKING` cho 1 `APP_ID` cụ thể.
*   **Tiêu chí đạt:** Kết quả trả về phải là một chuỗi thời gian liên tục:
    *   User A nộp hồ sơ -> User XT xác minh -> User XD duyệt -> User LT lưu.
    *   Không được đứt quãng.

#### TEST CASE 6: KIỂM TRA LƯU TRỮ DÀI HẠN (ARCHIVING)
*   **Mục đích:** Đảm bảo dữ liệu cũ được lưu an toàn.
*   **Thực hiện:**
    1.  Chạy thủ tục Archive (với tư cách Admin): `EXEC ARCHIVE_AUDIT_TRAIL(0);` (Archive dữ liệu hôm nay).
    2.  Kiểm tra bảng `AUDIT_TRAIL_ARCHIVE`.
*   **Tiêu chí đạt:** Dữ liệu từ bảng chính được chuyển sang bảng Archive an toàn, không mất mát.

---

## 3. TÀI LIỆU MINH CHỨNG (DVIDENCE)

Sau khi chạy các Test Case trên, bạn có thể xuất các báo cáo sau để nộp làm bằng chứng:

1.  **Ảnh chụp màn hình "Access Denied"** của Test Case 4 (Chứng minh không xóa được log).
2.  **Bảng xuất Excel từ View `GS_VIOLATION_DETECTION`** (Chứng minh bắt được vi phạm).
3.  **Biểu đồ hoạt động** từ View `GS_DAILY_ACTIVITY_SUMMARY` (Chứng minh giám sát liên tục).

Việc hoàn thành bộ Test này sẽ đảm bảo Audit thành công 100% và sẵn sàng cho môi trường Production.
