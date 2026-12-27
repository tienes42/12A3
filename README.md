# A3 · 12A3

Ứng dụng Flutter cho lớp 12A3, năm học 2026–2027. A3 mở thẳng máy ảnh sau khi Firebase xác nhận tư cách thành viên.

<p>
  <img src="docs/login.png" width="29%" alt="Đăng nhập bằng họ tên và số báo danh">
  <img src="docs/camera.png" width="29%" alt="Camera và nút mở Ảnh chung">
  <img src="docs/review.png" width="29%" alt="Xem lại ảnh, thêm chú thích và xác nhận gửi">
</p>

Ảnh chụp màn hình trên Android Emulator. Khung cảnh trong máy ảnh là cảnh ảo dùng khi kiểm thử.

## Vào lớp

1. Cài bản Android **1.0.1** hoặc mới hơn. Nếu đang dùng 1.0.0, hãy cài bản cập nhật cùng chữ ký.
2. Nhập **họ tên đầy đủ** và **SBD gồm 8 chữ số** trong danh sách lớp. Tên có dấu hay không dấu đều được. Giữ mọi số 0 ở đầu SBD. Số thứ tự trong lớp khác với SBD.
3. Nhấn **Vào lớp**. Cho phép dùng máy ảnh để chụp hoặc chọn ảnh từ thư viện. Ảnh chỉ được gửi khi bạn xác nhận.

Tài khoản dành cho 45 thành viên đã được cấp quyền. Không có đăng ký tự do. Ai biết cả tên và SBD đều có thể đăng nhập thay người đó, kể cả quản trị viên. Hãy giữ kín SBD, chỉ gửi hướng dẫn cho đúng từng người và đăng xuất khi dùng máy chung.

## Trong ứng dụng

- **Máy ảnh** có khung vuông, hẹn giờ, đổi camera, đèn flash và thu phóng tùy thiết bị. Chạm đúp để đổi ống kính. Vuốt lên để mở Ảnh chung. Khoảnh khắc xuất hiện trong 24 giờ và còn trong album đến khi bị gỡ.
- **Bảng tin** hỗ trợ bài viết, ảnh, cảm xúc, bình luận, lưu bài, báo cáo, ảnh chung và kỷ niệm theo ngày.
- **Clip** phát video dọc. **Tin nhắn** gồm nhóm lớp, trò chuyện riêng, ảnh, trả lời và thu hồi.
- **Cá nhân** có hồ sơ, ảnh đại diện, danh sách lớp, bài đã lưu và đăng xuất.
- **Quản trị** có thể đăng và ghim thông báo, xử lý báo cáo, gỡ bài, sửa lịch thi. Chạm thẻ đếm ngược trên Bảng tin để cập nhật ngày và trạng thái dự kiến theo giờ Việt Nam.

## Giới hạn của bản này

- Cần Internet để xác nhận tư cách thành viên và đồng bộ. Thông báo hiển thị trong ứng dụng, chưa có thông báo đẩy khi đóng app.
- Firebase Auth xác thực tài khoản. Firestore lưu bài viết, tin nhắn và tệp đính kèm. Chưa dùng Cloud Storage. Một bài chứa tối đa 6 ảnh, mỗi ảnh tối đa 350 KiB sau nén. Clip dài tối đa 30 giây, dung lượng sau nén tối đa 4,5 MiB. Nên theo dõi mức sử dụng Firestore khi lớp đăng nhiều video.
- Tin nhắn riêng được giới hạn bằng quy tắc Firestore cho hai người tham gia. Chưa có mã hóa đầu cuối. Tránh gửi thông tin nhạy cảm qua ứng dụng.
- Mã nguồn gồm Android và iOS. Bản APK dùng trên Android. Cần macOS, Xcode và chữ ký Apple để phân phối cho iPhone.

## Phát triển và kiểm thử

Xem [hướng dẫn chạy ứng dụng](mobile/README.md) để thử bằng Firebase Emulator Suite, kiểm tra quyền hoặc đóng gói. Kho mã công khai không chứa danh sách thật, phiếu đăng nhập, cấu hình Firebase của lớp, khóa ký hay tệp cài đặt.

| Thư mục hoặc tệp | Nội dung |
| --- | --- |
| [mobile/lib](mobile/lib) | Giao diện Flutter, camera, đồng bộ Firebase |
| [mobile/test](mobile/test) | Kiểm thử logic, giao diện, xử lý ảnh |
| [firestore.rules](firestore.rules) | Quyền truy cập và kiểm tra dữ liệu |
| [firestore.indexes.json](firestore.indexes.json) | Chỉ mục truy vấn bài đăng |
| [tools](tools) | Chuẩn bị cấu hình, cấp tài khoản, kiểm thử cục bộ |

Ứng dụng sử dụng phông chữ Be Vietnam Pro theo [SIL Open Font License](mobile/assets/fonts/OFL.txt).
