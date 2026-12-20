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

1. Nhấn OK để mở riêng iframe Streamfree dưới dạng trang cấp cao nhất.
2. Nhấn Back để thoát chế độ toàn màn hình của video hoặc trở về menu.
3. Nhấn xuống rồi OK để so sánh với trang HHPanda đầy đủ.
4. Kiểm tra hình, tiếng, tua, tạm dừng và Back trên từng đường phát. Ghi lại phiên bản WebView bằng `adb shell dumpsys webviewupdate`.

Menu do Flutter xử lý. Trong WebView, điều khiển phát phụ thuộc trang web.
Ứng dụng không tự cấp token hay thay đổi Referer. URL và chính sách nhúng có thể thay đổi.
Test widget chỉ kiểm tra điều hướng và lệnh gửi sang Android.
