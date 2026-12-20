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

Để cài thử trên TV, chạy `flutter build apk --debug` rồi
`adb install -r build/app/outputs/flutter-apk/app-debug.apk`.
Bản thử dùng khóa debug, không dùng để phát hành.

## Kiểm tra bằng remote

1. Nhấn OK để mở trang HHPanda. Đợi player hiện ra rồi nhấn OK trong vùng video để phát.
2. Dùng D-pad để di chuyển con trỏ, giữ để đi nhanh. Con trỏ ẩn sau 3 giây.
3. Nhấn OK để hiện điều khiển. Chọn biểu tượng toàn màn hình ở góc dưới bên phải player rồi nhấn OK. Nếu thanh điều khiển ẩn, nhấn OK để hiện lại.
4. Nhấn Back để thoát toàn màn hình, nhấn tiếp để trở về menu.
5. Lựa chọn thứ hai mở riêng Streamfree để so sánh. Khi lỗi HTTP, có thể quay lại hoặc mở trang HHPanda.

Trên giả lập Android 9 x86_64 với WebView Chrome 69, trang HHPanda phát được hình và phụ đề, toàn màn hình và Back hoạt động. Embed độc lập trả HTTP 400. Chưa xác minh âm thanh, tua và thiết bị TV thật.

Menu do Flutter xử lý. Trong WebView, điều khiển phát phụ thuộc trang web.
Ứng dụng không tự cấp token hay thay đổi Referer. URL và chính sách nhúng có thể thay đổi.
Test widget chỉ kiểm tra điều hướng và lệnh gửi sang Android.
