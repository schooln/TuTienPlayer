# Tu Tiên TV

PoC Flutter cho Android TV 9, thử Tiên Nghịch tập 172 (1080p V1).
Hai URL cố định nằm trong PlayerActivity. Không cần backend để chạy thử.

## Chạy

Cài Flutter stable, Android SDK và JDK 21. Kết nối thiết bị hoặc mở giả lập Android TV.

```sh
flutter pub get
flutter analyze
flutter test
flutter run
```

Để cài thử trên TV, chạy `flutter build apk --release` rồi
`adb install -r build/app/outputs/flutter-apk/app-release.apk`.
Bản thử dùng khóa debug, không dùng để phát hành.

## Kiểm tra bằng remote

1. Chọn “Phát riêng iframe · HHPanda”. Đợi nút Play hiện ra rồi nhấn OK.
2. Dùng D-pad để di chuyển con trỏ, giữ để đi nhanh. Con trỏ ẩn sau 3 giây.
3. Iframe đã phủ màn hình. Nhấn Back để trở về menu.
4. Lựa chọn thứ hai mở riêng Streamfree để so sánh. Khi lỗi HTTP, có thể quay lại hoặc mở iframe.

WebView mở trực tiếp `/player/player.php` của HHPanda. Phản hồi thử nghiệm chỉ chứa iframe Streamfree. App chỉnh kích thước iframe bằng CSS, không tải trang chi tiết tập phim. Tài nguyên bên trong player vẫn do Streamfree quản lý.

Trên giả lập Android 9 x86_64 với WebView Chrome 69, iframe phát được hình và phụ đề. Mở URL Streamfree ngoài iframe trả HTTP 400. Chưa xác minh âm thanh, tua và thiết bị TV thật.

Menu do Flutter xử lý. Trong WebView, điều khiển phát phụ thuộc trang web.
Ứng dụng không tự cấp token hay thay đổi Referer. URL và chính sách nhúng có thể thay đổi.
Test widget chỉ kiểm tra điều hướng và lệnh gửi sang Android.
