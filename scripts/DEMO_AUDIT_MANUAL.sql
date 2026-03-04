/*
================================================================================
SCRIPT DEMO CẤU HÌNH AUDIT THỦ CÔNG (DÙNG CHO BÁO CÁO)
Người thực hiện: Admin Bảo mật
Công cụ: Oracle SQL Developer
Lưu ý: Chạy từng khối lệnh (Block) bôi đen và nhấn F9 (Run Statement) hoặc F5 (Run Script)
================================================================================
*/

-- =============================================================================
-- PHẦN 1: KIỂM TRA TRẠNG THÁI MÔI TRƯỜNG
-- =============================================================================

-- 1.1 Kiểm tra xem Unified Auditing đã được bật chưa
SELECT VALUE as UNIFIED_AUDIT_STATUS
FROM V$OPTION 
WHERE PARAMETER = 'Unified Auditing';

-- 1.2 Dọn dẹp các policy cũ (nếu có) để demo từ đầu
-- (Chạy bằng user SYS hoặc PP_AUDIT_ADMIN)
-- Phải disable cho cụ thể user nếu đã enable BY USER
NOAUDIT POLICY PP_PASSPORT_APP_ACTIVITY BY PASSPORT_APP;
NOAUDIT POLICY PP_ALL_DML_POLICY BY PASSPORT_APP;
-- Disable nếu enable cho tất cả user (dự phòng)
NOAUDIT POLICY PP_PASSPORT_APP_ACTIVITY;
NOAUDIT POLICY PP_ALL_DML_POLICY;

DROP AUDIT POLICY PP_PASSPORT_APP_ACTIVITY;
DROP AUDIT POLICY PP_ALL_DML_POLICY;
-- Lưu ý: Lệnh DROP sẽ lỗi nếu Policy chưa tồn tại -> Có thể bỏ qua lỗi này.

-- =============================================================================
-- PHẦN 2: TẠO CHÍNH SÁCH AUDIT (AUDIT POLICIES)
-- =============================================================================
-- [QUAN TRỌNG] THỰC HIỆN TRÊN KẾT NỐI: SYS (SYSDBA) HOẶC PP_AUDIT_ADMIN

-- 2.1 Tạo chính sách giám sát toàn bộ hành động của ứng dụng (Service Account)
-- Kết nối: SYS/PP_AUDIT_ADMIN
-- Mục đích: Ghi lại ai làm gì trên các bảng quan trọng
CREATE AUDIT POLICY PP_PASSPORT_APP_ACTIVITY
ACTIONS 
    ALL ON PASSPORT_APP.APPLICATIONS, -- Giám sát bảng hồ sơ
    ALL ON PASSPORT_APP.RESIDENTDATA, -- Giám sát bảng dữ liệu công dân
    INSERT ON PASSPORT_APP.AUDITLOG   -- Giám sát log ứng dụng
;

-- 2.2 Tạo chính sách giám sát DML chung (Insert/Update/Delete)
-- Kết nối: SYS/PP_AUDIT_ADMIN
CREATE AUDIT POLICY PP_ALL_DML_POLICY
ACTIONS INSERT, UPDATE, DELETE ON PASSPORT_APP.APPLICATIONS;

-- 2.3 Kích hoạt chính sách (Enable Policy)
-- Kết nối: SYS/PP_AUDIT_ADMIN
-- Quan trọng: Enable cho user PASSPORT_APP vì mọi kết nối từ Web đều qua user này
AUDIT POLICY PP_PASSPORT_APP_ACTIVITY BY PASSPORT_APP;
AUDIT POLICY PP_ALL_DML_POLICY BY PASSPORT_APP;

-- 2.4 Kiểm tra các Policy đã kích hoạt
-- Kết nối: SYS/PP_AUDIT_ADMIN
SELECT POLICY_NAME, ENTITY_NAME, ENABLED_OPTION, SUCCESS, FAILURE 
FROM AUDIT_UNIFIED_ENABLED_POLICIES;

-- =============================================================================
-- PHẦN 3: CẤU HÌNH VIEWS GIÁM SÁT (MONITORING VIEWS)
-- =============================================================================
-- [QUAN TRỌNG] THỰC HIỆN TRÊN KẾT NỐI: SYS (SYSDBA) HOẶC PP_AUDIT_ADMIN

-- 3.1 Cấp quyền cần thiết cho Admin Audit
-- Kết nối: SYS/PP_AUDIT_ADMIN
GRANT SELECT ON PASSPORT_APP.APPLICATIONS TO PP_AUDIT_ADMIN WITH GRANT OPTION;
GRANT SELECT ON PASSPORT_APP.USERS TO PP_AUDIT_ADMIN WITH GRANT OPTION;

-- 3.2 Tạo View Tổng Quát (GS_FULL_AUDIT_VIEW)
-- Kết nối: SYS/PP_AUDIT_ADMIN
-- Logic: Kết hợp CLIENT_IDENTIFIER để biết chính xác là xt_user hay xd_user
CREATE OR REPLACE VIEW PP_AUDIT_ADMIN.GS_FULL_AUDIT_VIEW AS
SELECT 
    EVENT_TIMESTAMP,
    NVL(CLIENT_IDENTIFIER, DBUSERNAME) AS USERNAME, -- Key logic here
    ACTION_NAME,
    OBJECT_SCHEMA,
    OBJECT_NAME,
    SQL_TEXT,
    RETURN_CODE,
    CASE 
        WHEN RETURN_CODE = 0 THEN 'SUCCESS'
        ELSE 'ERROR: ' || RETURN_CODE
    END AS STATUS
FROM AUDSYS.UNIFIED_AUDIT_TRAIL
WHERE (DBUSERNAME = 'PASSPORT_APP' AND OBJECT_SCHEMA = 'PASSPORT_APP')
   OR DBUSERNAME IN ('XT_USER', 'XD_USER', 'LT_USER', 'PP_AUDIT_ADMIN')
ORDER BY EVENT_TIMESTAMP DESC;

-- 3.3 Cấp quyền xem View cho GS_USER (Giám sát viên)
-- Kết nối: SYS/PP_AUDIT_ADMIN
GRANT SELECT ON PP_AUDIT_ADMIN.GS_FULL_AUDIT_VIEW TO GS_USER;
CREATE OR REPLACE SYNONYM GS_USER.GS_FULL_AUDIT_VIEW FOR PP_AUDIT_ADMIN.GS_FULL_AUDIT_VIEW;

-- =============================================================================
-- PHẦN 4: DEMO KIỂM TRA (VERIFICATION)
-- =============================================================================

-- 4.1 Thực hiện một hành động (Ví dụ select bảng APPLICATIONS)
-- (Bạn nên thực hiện trên Web App)

-- 4.2 Ép đẩy log từ bộ nhớ xuống đĩa (Flush Audit Trail)
-- [QUAN TRỌNG] THỰC HIỆN TRÊN KẾT NỐI: SYS (SYSDBA)
BEGIN
    DBMS_AUDIT_MGMT.FLUSH_UNIFIED_AUDIT_TRAIL;
EXCEPTION 
    WHEN OTHERS THEN NULL; -- Bỏ qua nếu lỗi quyền execution
END;
/

-- 4.3 Xem kết quả Audit
-- [QUAN TRỌNG] THỰC HIỆN TRÊN KẾT NỐI: GS_USER
SELECT * FROM GS_USER.GS_FULL_AUDIT_VIEW 
ORDER BY EVENT_TIMESTAMP DESC 
FETCH FIRST 10 ROWS ONLY;

/*
KẾT QUẢ MONG ĐỢI:
- Thấy dòng log mới nhất.
- Cột USERNAME hiển thị 'test_demo_user' (hoặc user từ Web).
- Cột ACTION_NAME là 'SELECT'.
- STATUS là 'SUCCESS'.
*/
