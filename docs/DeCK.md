# BẢO MẬT CƠ SỞ DỮ LIỆU

## Quy định chung

- Ngôn ngữ lập trình sử dụng trong các bài tập: **Python**
- Hệ quản trị cơ sở dữ liệu: **Oracle**

---

## ĐỀ 3: Xây dựng một ứng dụng website cho quy trình cấp hộ chiếu lần đầu

### 1. Mô tả chung quy trình

Thông tin để người sử dụng đăng ký cấp hộ chiếu bao gồm:

- Họ và tên  
- Địa chỉ thường trú  
- Phái  
- CMND  
- Điện thoại  
- Email  

Quy trình:

1. Người đăng ký điền thông tin vào **form online**.
2. Form được gửi đến **bộ phận xác thực (XT)** và được lưu vào **Passport Data**.
3. Bộ phận XT:
   - Đối chiếu và kiểm chứng thông tin như CMND, hộ khẩu, …
   - Giả sử các thông tin liên quan đến người đăng ký dùng để đối chiếu được lưu trong một database chung gọi là **Resident Data**.
   - Sau khi xác thực, XT gửi các yêu cầu đăng ký này cho **bộ phận xét duyệt (XD)**.
4. Bộ phận XD:
   - Xét duyệt yêu cầu cấp hộ chiếu.
   - Các yêu cầu đăng ký sau khi được phê duyệt sẽ được gửi đến **bộ phận lưu trữ (LT)**.
   - Thông báo kết quả cho người đăng ký.
5. Song song đó, **bộ phận giám sát (GS)** chịu trách nhiệm theo dõi và giám sát các hoạt động trên.

---

### 2. Quyền hạn của các bộ phận

- **[XT] Bộ phận xác thực**
  - Được quyền xem:
    - Thông tin từ form đăng ký.
    - Thông tin liên quan đến người đăng ký trong **Resident Database**.

- **[XD] Bộ phận xét duyệt**
  - Có quyền:
    - Xem tất cả các thông tin quy định cấp hộ chiếu.
    - Chỉ được xem thông tin trên form đăng ký.
  - **Không được xem** thông tin trong **Resident Database**.

- **[LT] Bộ phận lưu trữ**
  - Chỉ được xem:
    - Các thông tin được phê duyệt (đồng ý hay không đồng ý cấp hộ chiếu).
  - **Không được xem**:
    - Thông tin cá nhân.
    - Các dữ liệu liên quan khác.

- **[GS] Bộ phận giám sát**
  - Giám sát **tất cả các hoạt động** của các user thuộc các nhóm:
    - [XT]
    - [XD]
    - [LT]
  - Phạm vi giám sát:
    - Từ khi gửi yêu cầu cấp hộ chiếu đến khi nhận kết quả.

---

### 3. Ghi chú

- **Dữ liệu mẫu** cho quy trình này:
  - Sinh viên tự thiết kế.
  - Nộp kèm theo kết quả xây dựng được.
- Sinh viên phải sử dụng:
  - Các kỹ thuật bảo mật trong nội dung thực hành **hoặc**
  - Các công nghệ khác liên quan đến **bảo mật cơ sở dữ liệu** được hệ quản trị cơ sở dữ liệu hỗ trợ  
  → để hiện thực các **chính sách và yêu cầu** cho quy trình trên.
