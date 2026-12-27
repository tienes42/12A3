# A3 · Hướng dẫn chạy và đóng gói

Chạy lệnh từ thư mục gốc của kho mã, trừ nơi ghi khác. Môi trường đã dùng gồm Flutter 3.47.6, Dart 3.13.5, Node.js 24, Firebase CLI 16 và Android SDK. Cần JDK tương thích với Gradle và Firestore Emulator. Mã nguồn Android và iOS nằm trong `mobile`.

## Chạy thử không cần danh sách thật

Cài thư viện và khởi động hai dịch vụ giả lập trong cửa sổ thứ nhất.

```sh
npm ci --prefix tools
cd mobile
flutter pub get
cd ..
npx --prefix tools firebase emulators:start --only auth,firestore --project demo-lop12a3
```

Khi các dịch vụ đã sẵn sàng, chạy trong cửa sổ thứ hai.

```sh
npm --prefix tools test
node tools/emulator.cjs
node --test tools/auth-emulator.test.cjs
cd mobile
dart format --output=none --set-exit-if-changed lib test
flutter analyze
flutter test
flutter run --dart-define=A3_EMULATOR=10.0.2.2
```

- Android Emulator dùng `10.0.2.2`. iOS Simulator và trình duyệt trên máy phát triển dùng `127.0.0.1`. Có thể thử bằng `flutter run -d chrome --dart-define=A3_EMULATOR=127.0.0.1`.
- Chỉ dùng **Dùng tài khoản thử** hoặc một trong ba cặp dưới đây. Tên có thể nhập không dấu.
- Kiểm thử quy tắc chỉ đặt lại dự án giả lập `demo-lop12a3-rules`. Lệnh tạo dữ liệu mẫu đặt lại Auth và Firestore **cục bộ** trong `demo-lop12a3`. Hãy tắt app thử trước khi chạy lại lệnh này.
- Để thêm clip mẫu của bạn, chạy `node tools/emulator.cjs --video=duong-dan-den-clip.mp4`. Dùng MP4 ngắn tối đa 4,5 MiB.
- Bản Android giả lập dùng hậu tố `.demo`, có thể cài cùng bản lớp thật. Auth chạy tại cổng 9099 và Firestore tại cổng 8180 trên máy phát triển.

| Tên thử | SBD thử | Quyền |
| --- | --- | --- |
| Bạn Thử Nghiệm | `00000000` | Thành viên |
| Thành Viên Hai | `00000001` | Thành viên |
| Quản Trị Thử | `00000002` | Quản trị |

## Dự án Firebase riêng

1. Đăng ký ứng dụng Android và iOS có định danh `com.tienes.lop12a3`. Lưu tệp Android ở `mobile/android/app/google-services.json` và tệp iOS ở `mobile/ios/Runner/GoogleService-Info.plist`. Nếu thử web, lưu đối tượng cấu hình Web ở `.private/firebase-web.json` theo định dạng JSON.
2. Chạy `python tools/configure.py`. Công cụ kiểm tra định danh và tạo `.private/firebase.local.json` chứa tham số biên dịch cho các nền tảng có sẵn.
3. Bật Email/Password và khóa đăng ký, xóa tài khoản từ client. Tạo Firestore `(default)`. Đăng nhập bằng `npx --prefix tools firebase login` rồi triển khai quy tắc và chỉ mục bằng lệnh dưới đây. Kiểm tra đúng dự án trước khi triển khai. Thay `PROJECT_ID` bằng mã dự án của bạn.
4. Chỉ khi khởi tạo lớp trên dự án riêng, tạo tệp UTF-8 `.private/danh-sach.csv` có dòng đầu `STT,SBD,HoTen` và đúng 45 dòng. STT liên tiếp từ 1 tới 45. Ghi SBD bằng văn bản đủ 8 số, không bỏ số 0 đầu. Không đặt dấu phẩy trong tên.
5. Chạy lệnh cấp quyền với `ADMIN_ROW` là số thứ tự duy nhất làm quản trị. Công cụ dừng nếu danh sách hoặc quyền không khớp dữ liệu đã cấp.

```sh
npx --prefix tools firebase deploy --only firestore:rules,firestore:indexes --project PROJECT_ID
node tools/provision.cjs PROJECT_ID ADMIN_ROW
```

Giữ bản sao được bảo vệ của `.private/accounts.local.json` để bảo toàn liên kết UID. Các tệp riêng từng bạn nằm trong `.private/phieu-rieng/`. Không gửi cả thư mục cho lớp. Đừng chạy lại công cụ cấp tài khoản chỉ để thử ứng dụng.

Việc đăng nhập dùng hai giá trị do người dùng nhập. `tools/login.cjs` và `lib/core.dart` cùng chuẩn hóa tên và tạo thông tin xác thực Firebase từ cặp tên và SBD. Cách xử lý này không cung cấp thêm yếu tố xác thực. Dữ liệu vào lớp chỉ an toàn khi SBD được giữ kín. Nếu cần dừng quyền truy cập, người quản lý Firebase có thể chuyển `access/{uid}.enabled` về `false` và vô hiệu hóa tài khoản trong Authentication. Đừng xóa hồ sơ chỉ để khóa tạm.

## Bản cài Android

Để ký bản phân phối, tạo `mobile/android/key.properties` với các thuộc tính `storeFile`, `storePassword`, `keyAlias`, `keyPassword`. Đường dẫn tương đối của `storeFile` được tính từ thư mục `mobile/android`. Giữ riêng khóa ký và mật khẩu. Cài đè bản cũ cần cùng khóa ký và số bản dựng cao hơn.

```sh
cd mobile
flutter build apk --release --dart-define-from-file=../.private/firebase.local.json
```

Kiểm tra chữ ký của `build/app/outputs/flutter-apk/app-release.apk` bằng `apksigner verify --verbose` trước khi chia sẻ. Đừng phân phối bản dùng `A3_EMULATOR` hoặc bản chưa ký.

## iOS

Mở `mobile/ios/Runner.xcworkspace` trong Xcode trên macOS. Chọn đúng Apple Team và kiểm tra Signing & Capabilities cho Runner. Giữ bundle ID trùng với cấu hình iOS. Mục tiêu triển khai là iOS 15 trở lên. Chạy lệnh từ thư mục `mobile`.

```sh
flutter pub get
flutter build ipa --release --dart-define-from-file=../.private/firebase.local.json
```

Trước khi phân phối, kiểm tra trên iPhone quyền camera và thư viện, chụp trước/sau, đăng nhập lại, âm thanh của video, tin nhắn và xử lý khi đưa ứng dụng xuống nền. Windows không thể ký và kiểm chứng bản iPhone này.

## Dữ liệu cần giữ riêng

Không đưa tệp lớp, thông tin ký, mã truy cập dịch vụ, cấu hình Firebase đã tải hoặc ảnh chụp có dữ liệu học sinh vào Git. Kiểm tra `git diff --cached --stat` và `git status` trước khi đẩy thay đổi. Đăng bài hoặc gửi tin khi dùng cấu hình thật sẽ ghi vào dữ liệu chung.
