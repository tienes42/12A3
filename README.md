# A3 · 12A3

Ứng dụng Flutter cho lớp 12A3, năm học 2026–2027. A3 mở thẳng máy ảnh sau khi Firebase xác nhận tư cách thành viên.

<p>
  <img src="docs/login.png" width="29%" alt="Đăng nhập bằng họ tên và số báo danh">
  <img src="docs/camera.png" width="29%" alt="Camera và nút mở Ảnh chung">
  <img src="docs/review.png" width="29%" alt="Xem lại ảnh, thêm chú thích và xác nhận gửi">
</p>

Ảnh chụp màn hình trên Android Emulator. Khung cảnh trong máy ảnh là cảnh ảo dùng khi kiểm thử.

## Vào lớp

[Mở A3](https://a3-86a26.web.app/) · [Hướng dẫn iPhone](https://a3-86a26.web.app/cai-iphone.html) · [Tải cho Android](https://github.com/tienes42/12A3/releases/latest)

1. **Android** tải [A3-1.3.0.apk](https://github.com/tienes42/12A3/releases/download/v1.3.0/A3-1.3.0.apk) nếu chưa rõ loại máy. Cài đè lên bản cũ và giữ lại ứng dụng. **iPhone** mở A3 bằng Safari, chọn Chia sẻ → Thêm vào Màn hình chính → Thêm. Bật **Mở dưới dạng ứng dụng web** nếu có.
2. Chọn **Lần đầu vào lớp**, nhập họ tên và SBD gồm 8 chữ số. Tên có dấu hoặc không dấu đều được. Giữ số 0 ở đầu SBD. Số thứ tự trong lớp khác với SBD.
3. Nhấn **Tiếp tục**, tự đặt mật khẩu ít nhất 10 ký tự, gồm chữ và số. Khi cần đăng nhập lại, chọn **Đã có mật khẩu**. Vào **Cá nhân → Cài đặt** để đổi mật khẩu hoặc kiểm tra bản mới.

Lớp có 45 tài khoản được tạo sẵn. Người biết cả họ tên và SBD có thể đặt mật khẩu trước chủ tài khoản. Hãy giữ kín thông tin này và liên hệ trực tiếp quản trị lớp nếu bạn chưa đặt mật khẩu mà không thể vào. Đăng xuất khi dùng máy chung.

## Trong ứng dụng

- **Máy ảnh** có khung vuông, hẹn giờ, đổi camera, đèn flash và thu phóng tùy thiết bị. Chạm đúp để đổi ống kính. Vuốt lên để mở Ảnh chung. Khoảnh khắc xuất hiện trong 24 giờ và còn trong album đến khi bị gỡ.
- **Bảng tin** hỗ trợ bài viết, ảnh, cảm xúc, bình luận, lưu bài, báo cáo, ảnh chung và kỷ niệm theo ngày.
- **Clip** phát video dọc. **Tin nhắn** gồm nhóm lớp, trò chuyện riêng, ảnh, nhãn dán, trả lời và thu hồi. Có thể thu gọn phòng chat thành bong bóng trong A3.
- **Cá nhân** có hồ sơ, ảnh đại diện, danh sách lớp, bài đã lưu và đăng xuất.
- **Quản trị** có thể đăng và ghim thông báo, xử lý báo cáo, gỡ bài, sửa lịch thi. Chạm thẻ đếm ngược trên Bảng tin để cập nhật ngày và trạng thái dự kiến theo giờ Việt Nam.

## Ghép nhạc vào clip

1. Vào **Clip → Đăng clip**, quay video hoặc chọn từ **Thư viện**, rồi chạm **Thêm nhạc**.
2. A3 chọn một trong ba bài **Tan trường**, **Bắt nhịp** và **Mây giấy** theo nhịp và độ dài clip. Đổi bài, chạm **Tự ghép** để trở lại gợi ý, hoặc **Chọn nhạc từ máy** để dùng MP3, M4A, AAC hay WAV bạn có quyền sử dụng. Tệp nhạc dài từ 1 giây đến 5 phút, tối đa 16 MiB.
3. Kéo **Bắt đầu bài nhạc** để chọn đoạn. A3 cắt hoặc lặp phần từ mốc đó cho vừa clip. Chỉnh riêng **Tiếng gốc** và **Nhạc nền**. Trên web, chạm **Nghe thử** để bật tiếng.
4. Chọn **Dùng nhạc** để xem lại. Chạm tên bài để sửa hoặc dấu **×** cạnh tên bài để bỏ nhạc. A3 ghép ngay trên thiết bị và chỉ gửi clip khi bạn nhấn **Đăng**.

Trên trình duyệt, chọn MP4 hoặc MOV tương thích, tối đa 30 giây và 4,5 MiB. Clip sau khi ghép cũng phải vừa giới hạn này. MP4 dùng hình H.264 và tiếng AAC giúp nhiều máy xem được hơn.

## Nghe nhạc

Trong **Clip**, chạm biểu tượng **tai nghe**. Gõ tên bài rồi chọn **Spotify**, **YouTube** hoặc **YouTube Music** để tìm trên dịch vụ đó. Nếu đã có link chia sẻ, dán link rồi chạm **Nghe trong A3** để mở trình phát chính thức. Chạm **Đóng trình phát** để dừng.

Spotify có thể chỉ phát đoạn nghe thử. Một số video hạn chế phát nhúng. Khi đó, hãy chạm **Mở Spotify**, **Mở YouTube** hoặc **Mở YouTube Music**. Liên kết trực tuyến chỉ dùng để nghe. A3 không lấy âm thanh từ các dịch vụ này để ghép vào clip.

## Giới hạn của bản này

- Cần Internet để xác nhận tư cách thành viên và đồng bộ. Có thông báo trong ứng dụng. Android có thể hiển thị thông báo hệ thống và bong bóng khi đủ quyền. Chưa có dịch vụ gửi thông báo đẩy khi ứng dụng đã tắt.
- Firebase Auth xác thực tài khoản. Firestore lưu bài viết, tin nhắn và tệp đính kèm. Chưa dùng Cloud Storage. Một bài chứa tối đa 6 ảnh, mỗi ảnh tối đa 350 KiB sau nén. Clip dài tối đa 30 giây, dung lượng sau nén tối đa 4,5 MiB. Nên theo dõi mức sử dụng Firestore khi lớp đăng nhiều video.
- Tin nhắn riêng được giới hạn bằng quy tắc Firestore cho hai người tham gia. Chưa có mã hóa đầu cuối. Tránh gửi thông tin nhạy cảm qua ứng dụng.
- Mã nguồn gồm Android và iOS. Bản APK dùng trên Android. Cần macOS, Xcode và chữ ký Apple để phân phối cho iPhone.

## Phát triển và kiểm thử

Xem [hướng dẫn chạy ứng dụng](mobile/README.md) để thử bằng Firebase Emulator Suite, kiểm tra quyền hoặc đóng gói. Các tệp APK được phát hành qua GitHub Releases. Danh sách lớp, phiếu đăng nhập, tệp cấu hình cục bộ và khóa ký được lưu riêng.

| Thư mục hoặc tệp | Nội dung |
| --- | --- |
| [mobile/lib](mobile/lib) | Giao diện Flutter, camera, đồng bộ Firebase |
| [mobile/test](mobile/test) | Kiểm thử logic, giao diện, xử lý ảnh |
| [firestore.rules](firestore.rules) | Quyền truy cập và kiểm tra dữ liệu |
| [firestore.indexes.json](firestore.indexes.json) | Chỉ mục truy vấn bài đăng |
| [tools](tools) | Chuẩn bị cấu hình, cấp tài khoản, kiểm thử cục bộ |

Ứng dụng sử dụng phông chữ Be Vietnam Pro theo [SIL Open Font License](mobile/assets/fonts/OFL.txt).
