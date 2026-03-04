/*
 * Mock Data for Passport Application System
 * This script inserts sample data for testing
 */

-- Insert Roles
INSERT INTO Roles (role_id, name) VALUES (1, 'XT');
INSERT INTO Roles (role_id, name) VALUES (2, 'XD');
INSERT INTO Roles (role_id, name) VALUES (3, 'LT');
INSERT INTO Roles (role_id, name) VALUES (4, 'GS');

-- Insert Users
-- All passwords are 'password123' hashed with bcrypt
-- Hash: $2b$12$LQv3c1yqBWVHxkd0LHAkCOYz6TtxMQJqhN8/LewY5ek0jZEZqb9va

INSERT INTO Users (username, password_hash, role_id)
VALUES ('xt_user', '$2b$12$kKUX9kxnnlwpbrhc.hI9POEq2QgVrVPNm6ZwwJWlLtiBH/jhN/FE', 1);

INSERT INTO Users (username, password_hash, role_id)
VALUES ('xd_user', '$2b$12$kKUX9kxnnlwpbrhc.hI9POEq2QgVrVPNm6ZwwJWlLtiBH/jhN/FE', 2);

INSERT INTO Users (username, password_hash, role_id)
VALUES ('lt_user', '$2b$12$kKUX9kxnnlwpbrhc.hI9POEq2QgVrVPNm6ZwwJWlLtiBH/jhN/FE', 3);

INSERT INTO Users (username, password_hash, role_id)
VALUES ('gs_user', '$2b$12$kKUX9kxnnlwpbrhc.hI9POEq2QgVrVPNm6ZwwJWlLtiBH/jhN/FE', 4);

-- Insert Resident Data
INSERT INTO ResidentData (id_number, full_name, address, gender)
VALUES ('111111111111', 'Nguyen Van An', '123 Nguyen Hue Street, District 1, Ho Chi Minh City', 'Male');

INSERT INTO ResidentData (id_number, full_name, address, gender)
VALUES ('222222222222', 'Tran Thi Binh', '456 Le Loi Street, District 3, Ho Chi Minh City', 'Female');

INSERT INTO ResidentData (id_number, full_name, address, gender)
VALUES ('333333333333', 'Le Van Cuong', '789 Pasteur Street, District 1, Ho Chi Minh City', 'Male');

INSERT INTO ResidentData (id_number, full_name, address, gender)
VALUES ('444444444444', 'Pham Thi Dung', '321 Vo Van Tan Street, District 3, Ho Chi Minh City', 'Female');

INSERT INTO ResidentData (id_number, full_name, address, gender)
VALUES ('555555555555', 'Hoang Minh Duc', '789 Dong Khoi Street, District 1, Ho Chi Minh City', 'Male');

INSERT INTO ResidentData (id_number, full_name, address, gender)
VALUES ('666666666666', 'Bui Thi Lan', '234 Cach Mang Thang Tam, District 3, Ho Chi Minh City', 'Female');

INSERT INTO ResidentData (id_number, full_name, address, gender)
VALUES ('777777777777', 'Vu Van Hieu', '567 Truong Sa Street, District 1, Ho Chi Minh City', 'Male');

INSERT INTO ResidentData (id_number, full_name, address, gender)
VALUES ('888888888888', 'Do Thi Huong', '890 Ly Tu Trong Street, District 1, Ho Chi Minh City', 'Female');

INSERT INTO ResidentData (id_number, full_name, address, gender)
VALUES ('999999999999', 'Ngo Van Kien', '456 Nguyen Trai Street, District 5, Ho Chi Minh City', 'Male');

INSERT INTO ResidentData (id_number, full_name, address, gender)
VALUES ('101010101010', 'Pham Thi Kim Loan', '123 Cao Thang Street, District 3, Ho Chi Minh City', 'Female');

INSERT INTO ResidentData (id_number, full_name, address, gender)
VALUES ('111111111112', 'Tran Van Linh', '789 Hai Ba Trung Street, District 1, Ho Chi Minh City', 'Male');

INSERT INTO ResidentData (id_number, full_name, address, gender)
VALUES ('121212121212', 'Luong Thi Mai', '234 Tran Hung Dao, District 5, Ho Chi Minh City', 'Female');

INSERT INTO ResidentData (id_number, full_name, address, gender)
VALUES ('131313131313', 'Tran Minh Nam', '567 Nguyen Cong Tru, District 2, Ho Chi Minh City', 'Male');

INSERT INTO ResidentData (id_number, full_name, address, gender)
VALUES ('141414141414', 'Vu Thi Phuong', '890 Mac Dinh Chi Street, District 1, Ho Chi Minh City', 'Female');

INSERT INTO ResidentData (id_number, full_name, address, gender)
VALUES ('151515151515', 'Dang Van Quan', '123 Truong Chinh, Thanh Xuan, Ha Noi', 'Male');

INSERT INTO ResidentData (id_number, full_name, address, gender)
VALUES ('161616161616', 'Nguyen Thi Thu', '456 Kim Lien, Dong Da, Ha Noi', 'Female');

INSERT INTO ResidentData (id_number, full_name, address, gender)
VALUES ('171717171717', 'Le Van Thanh', '789 Thong Nhat, Ba Dinh, Ha Noi', 'Male');

INSERT INTO ResidentData (id_number, full_name, address, gender)
VALUES ('181818181818', 'Pham Thi Xuan', '234 Hoang Hoa Tham, Tay Ho, Ha Noi', 'Female');

INSERT INTO ResidentData (id_number, full_name, address, gender)
VALUES ('191919191919', 'Vu Anh Tuan', '567 Dai Co Viet, Hai Ba Trung, Ha Noi', 'Male');

INSERT INTO ResidentData (id_number, full_name, address, gender)
VALUES ('202020202020', 'Tran Thi Huyen', '123 Giap Bat Street, Hai Ba Trung, Ha Noi', 'Female');

INSERT INTO ResidentData (id_number, full_name, address, gender)
VALUES ('212121212121', 'Le Minh Khoa', '456 Pho Hue, Hoan Kiem, Ha Noi', 'Male');

INSERT INTO ResidentData (id_number, full_name, address, gender)
VALUES ('222121212121', 'Pham Thi Linh', '789 Tran Phu Street, Da Nang', 'Female');

INSERT INTO ResidentData (id_number, full_name, address, gender)
VALUES ('232121212121', 'Nguyen Van Tien', '234 Ong Ich Khiem, Da Nang', 'Male');

INSERT INTO ResidentData (id_number, full_name, address, gender)
VALUES ('242121212121', 'Hoang Thi Lan', '567 Pham Chu Trinh, Da Nang', 'Female');

INSERT INTO ResidentData (id_number, full_name, address, gender)
VALUES ('252121212121', 'Tran Van Long', '890 Bau Cay Street, Hai Phong', 'Male');

INSERT INTO ResidentData (id_number, full_name, address, gender)
VALUES ('262121212121', 'Bui Thi Hoa', '123 Cat Linh, Hai Phong', 'Female');

INSERT INTO ResidentData (id_number, full_name, address, gender)
VALUES ('272121212121', 'Le Van Huy', '456 Hoang Van Thu, Hai Phong', 'Male');

INSERT INTO ResidentData (id_number, full_name, address, gender)
VALUES ('282121212121', 'Vu Thi Nga', '789 Ben Binh, Ho Chi Minh City', 'Female');

INSERT INTO ResidentData (id_number, full_name, address, gender)
VALUES ('292121212121', 'Pham Van Dung', '234 Nguyen Sieu Street, District 1, Ho Chi Minh City', 'Male');

INSERT INTO ResidentData (id_number, full_name, address, gender)
VALUES ('303030303030', 'Tran Thi Van', '567 Bui Vien, District 1, Ho Chi Minh City', 'Female');

INSERT INTO ResidentData (id_number, full_name, address, gender)
VALUES ('313131313131', 'Nguyen Van Loc', '890 Ton Duc Thang, District 1, Ho Chi Minh City', 'Male');

INSERT INTO ResidentData (id_number, full_name, address, gender)
VALUES ('323232323232', 'Hoang Thi Mai', '123 Pham Ngu Lao, District 1, Ho Chi Minh City', 'Female');

INSERT INTO ResidentData (id_number, full_name, address, gender)
VALUES ('333131313131', 'Le Van Tuan', '456 Mac Thi Buoi, District 1, Ho Chi Minh City', 'Male');

INSERT INTO ResidentData (id_number, full_name, address, gender)
VALUES ('343434343434', 'Bui Thi Thanh', '789 Nguyen Hue Boulevard, District 1, Ho Chi Minh City', 'Female');

INSERT INTO ResidentData (id_number, full_name, address, gender)
VALUES ('353535353535', 'Vu Van Hieu', '234 Tran Nhat Duat, District 1, Ho Chi Minh City', 'Male');

INSERT INTO ResidentData (id_number, full_name, address, gender)
VALUES ('363636363636', 'Pham Thi Loan', '567 Hoang Dieu, District 4, Ho Chi Minh City', 'Female');

INSERT INTO ResidentData (id_number, full_name, address, gender)
VALUES ('373737373737', 'Tran Van Hao', '890 Duong Quang Tram, District 5, Ho Chi Minh City', 'Male');

INSERT INTO ResidentData (id_number, full_name, address, gender)
VALUES ('383838383838', 'Nguyen Thi Thuy', '123 Luong Huu Khanh, District 5, Ho Chi Minh City', 'Female');

-- Note: Applications with encrypted data will be inserted by Python script
-- because we need to encrypt data using the encryption key

COMMIT;

-- Display success message
SELECT 'Mock data inserted successfully!' AS message FROM DUAL;
