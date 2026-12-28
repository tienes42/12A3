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
node --test tools/auth-emulator.test.cjs tools/recovery-emulator.test.cjs
node tools/emulator.cjs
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

## Ghép nhạc và trình phát

Khi chạy `npm ci --prefix tools`, bước `postinstall` đóng gói các thư viện trong tệp khóa vào `mobile/web/audio-lib/`. Thư mục này nằm ngoài Git. Nếu đã cài thư viện hoặc tắt script lúc cài, chạy `npm --prefix tools run web-audio` trước khi biên dịch web. Kiểm tra có đủ `mediabunny.js`, `decode.js`, `aac.js` và `licenses.txt` trong thư mục web đầu ra. Trình duyệt chỉ tải bộ xử lý khi cần.

- Ba bài gốc nằm ở `mobile/assets/music/`. Chỉ chạy `python tools/compose-music.py` khi cần tạo lại chúng. Cần NumPy, SciPy và FFmpeg. Nếu đổi bài, cập nhật cả BPM và thời lượng trong `music_model.dart`.
- Tự ghép chọn nhịp có điểm kết ô nhịp gần cuối clip, ưu tiên bắt đầu ở nửa sau bài nếu còn đủ thời gian. Người dùng có thể chọn lại điểm đầu. Tệp nhạc riêng được xử lý cục bộ, dài 1–300 giây, tối đa 16 MiB. Video dài tối đa 30 giây và tệp đăng tối đa 4,5 MiB. Trên web, giới hạn dung lượng cũng áp dụng cho tệp đầu vào.
- Android dùng Media3 Transformer, iOS dùng AVFoundation. Web giữ nguyên khung hình, trộn âm thanh bằng Web Audio hoặc worker rồi mã hóa AAC. Web nhận MP4 và đóng gói lại MOV dùng H.264 hoặc HEVC với tiếng AAC hoặc không có tiếng. Cần thiết bị hỗ trợ phát loại video đã chọn. HEVC có thể không phát được trên một số máy.
- Kiểm tra luồng xem trước, đổi bài nhanh, đóng rồi mở lại, bỏ nhạc và đăng trên Emulator. Dùng **Clip → Nghe nhạc** để thử link Spotify, YouTube và YouTube Music. Kiểm tra link chỉ tạo khung phát khi bấm nghe và đóng khung sẽ dừng phát. Tìm bằng tên bài mở dịch vụ bên ngoài.

Để kiểm thử riêng bộ ghép web, cần Python, NumPy, Playwright, FFmpeg và FFprobe trong PATH. Chạy từ thư mục gốc.

```sh
python -m pip install numpy playwright==1.66.1
python -m playwright install chromium webkit
python tools/test-web-mix.py chromium webkit
```

Thêm `chrome` vào cuối lệnh khi máy có Google Chrome. Kiểm thử tạo tín hiệu cục bộ, đối chiếu luồng hình, chiều xoay, âm lượng, điểm bắt đầu và đoạn lặp trên đầu ra. Trên Windows, bản WebKit đi kèm Playwright 1.62 có thể đóng trang khi chạy nhiều lượt nhập MOV. Bộ kiểm thử đã qua với WebKit 27.2 trên Playwright 1.66.1. Khả năng phát H.264 của WebKit trên Windows phụ thuộc vào môi trường. Hãy thử cả xem trước có tiếng trên Safari iPhone khi có thiết bị.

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

Lần đầu, ứng dụng chuẩn hóa họ tên và SBD để vào bước đặt mật khẩu. Firebase Authentication quản lý mật khẩu cá nhân. Firestore kiểm tra quyền thành viên và thời điểm xác thực trước khi mở dữ liệu. Người biết tên và SBD có thể nhận tài khoản trước chủ tài khoản. Thao tác đặt lại cũng mở lại bước này. Trên máy quản lý, chạy `node tools/recovery.cjs --check` để đối chiếu, hoặc `node tools/recovery.cjs` để khóa hay đặt lại riêng từng bạn sau khi xác nhận trực tiếp.

## Bản cài Android

Để ký bản phân phối, tạo `mobile/android/key.properties` với các thuộc tính `storeFile`, `storePassword`, `keyAlias`, `keyPassword`. Đường dẫn tương đối của `storeFile` được tính từ thư mục `mobile/android`. Giữ riêng khóa ký và mật khẩu. Cài đè bản cũ cần cùng khóa ký và số bản dựng cao hơn.

```sh
cd mobile
flutter build apk --release --split-per-abi --dart-define-from-file=../.private/firebase.local.json
flutter build apk --release --dart-define-from-file=../.private/firebase.local.json
```

Kiểm tra chữ ký của `build/app/outputs/flutter-apk/app-release.apk` bằng `apksigner verify --verbose` trước khi chia sẻ. Đừng phân phối bản dùng `A3_EMULATOR` hoặc bản chưa ký.

## Phát hành cập nhật

Tăng phiên bản và số bản dựng ở `pubspec.yaml` và `lib/core.dart` cùng lúc. Biên dịch các APK ở trên. Kiểm tra đúng phiên bản, cùng chữ ký với bản trước và đúng kiến trúc. Đóng gói bằng `python tools/make-release.py "Ghi chú bản mới"` từ thư mục gốc. Chạy ở chế độ không đặt biến môi trường `GH_TOKEN` hoặc `GITHUB_TOKEN` nếu muốn tự tải tệp lên GitHub. Công cụ có thể ghi đè tệp cùng tên trên Releases khi có các biến này.

Tạo bản nháp GitHub Releases với thẻ `vX.Y.Z` trỏ đúng commit. Đưa đủ ba APK từ `output/release-vX.Y.Z` lên, so kích thước và mã SHA-256 với `mobile/web/update.json` rồi công bố. Kiểm tra lại các liên kết tải công khai trước khi triển khai trang web. Cập nhật đường tải trong trang hướng dẫn nếu thay phiên bản.

```sh
cd mobile
flutter build web --release --no-web-resources-cdn --dart-define-from-file=../.private/firebase.local.json --output=build/web-live
cd ..
npx --prefix tools firebase deploy --only hosting --project PROJECT_ID
```

Kiểm tra `/version.json` và `/update.json` trên trang thật. Chỉ triển khai thư mục web đã kiểm tra. APK nằm trên GitHub Releases. iPhone dùng bản web từ Safari. Cơ chế tải APK chỉ áp dụng cho Android.

## iOS

Mở `mobile/ios/Runner.xcworkspace` trong Xcode trên macOS. Chọn đúng Apple Team và kiểm tra Signing & Capabilities cho Runner. Giữ bundle ID trùng với cấu hình iOS. Mục tiêu triển khai là iOS 15 trở lên. Chạy lệnh từ thư mục `mobile`.

```sh
flutter pub get
flutter build ipa --release --dart-define-from-file=../.private/firebase.local.json
```

Trước khi phân phối, kiểm tra trên iPhone quyền camera và thư viện, chụp trước/sau, đăng nhập lại, âm thanh của video, tin nhắn và xử lý khi đưa ứng dụng xuống nền. Windows không thể ký và kiểm chứng bản iPhone này.

## Dữ liệu cần giữ riêng

Không đưa tệp lớp, thông tin ký, mã truy cập dịch vụ, cấu hình Firebase đã tải hoặc ảnh chụp có dữ liệu học sinh vào Git. Kiểm tra `git diff --cached --stat` và `git status` trước khi đẩy thay đổi. Đăng bài hoặc gửi tin khi dùng cấu hình thật sẽ ghi vào dữ liệu chung.
