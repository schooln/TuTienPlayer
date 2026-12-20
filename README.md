# Tu Tiên

Ứng dụng Flutter cho Android TV với API Rust (Axum). Danh mục lấy từ trang chủ HHPanda, tìm kiếm trong danh mục hiện có. API lấy metadata, lưu cache trong RAM 10 phút. TV tải poster và phát iframe qua player.php trực tiếp. Không chuyển tiếp video qua Rust.

## Chạy trên máy tính và TV cùng mạng

Cần Rust stable (edition 2024), Flutter stable, Android SDK và JDK 21 nếu tự build APK.

1. Thay 192.168.1.20 bằng IP LAN của máy chạy Rust. Trong thư mục dự án chạy:

```sh
TUTIEN_BIND=192.168.1.20:8787 cargo run --manifest-path backend/Cargo.toml
```

2. Giữ tiến trình chạy. Chỉ cho phép cổng 8787 trên mạng riêng tin cậy. Bản này dùng HTTP và chưa có xác thực, không mở cổng ra Internet.
3. Cài APK lên TV, chọn **Cài đặt → Máy chủ danh mục** rồi nhập `http://192.168.1.20:8787` với địa chỉ đã thay ở bước 1. App lưu địa chỉ trên TV.
4. Dùng D-pad chọn phim → tập và server (SV) → phiên bản. Đợi player hiện nút Play rồi nhấn OK.

## Remote khi đang xem

| Phím | Thao tác |
| --- | --- |
| Trái / phải | Lùi / tiến 10 giây, giữ để tua liên tục |
| OK hoặc Play/Pause | Phát hoặc tạm dừng |
| Lên, Menu | Mở menu tại Danh sách tập |
| Xuống | Mở menu tại Đổi server / chất lượng |
| Back | Đóng menu, thoát chế độ con trỏ hoặc rời player |

Menu nhanh tự ẩn sau 8 giây, danh sách sau 18 giây. Có thể bật/tắt tiếng, chọn tập trước/sau, hiện/ẩn thanh điều khiển, tải lại video và bật con trỏ. Trong chế độ con trỏ, bốn phím di chuyển và OK nhấn vào vị trí con trỏ. Trên WebView hỗ trợ chạy script lúc tải tài liệu có thêm tùy chọn tốc độ phát.

Đổi tập hoặc nguồn sẽ tải lại player, có thể cần nhấn OK để phát. Không đảm bảo giữ thời điểm xem. Đổi nguồn trong menu chỉ áp dụng cho phiên xem, không ghi đè mặc định. Danh sách tập và nguồn cần kết nối tới API Rust.

Từ thanh bên, chọn **Cài đặt → Nguồn** để lưu server và phiên bản phát trên TV. Màn hình chi tiết gộp các tập trùng và chia nhóm 50 tập. Chọn SV để đổi server riêng cho phim. Nếu một tập chỉ có trên server khác, tên server sẽ hiện cạnh tập đó. Dấu ✓ đánh dấu các tập có trong lịch sử mở.

Khi chọn một tập, app tự mở phiên bản đã lưu nếu có trên server của tập đó. Nếu phát lỗi, nhấn Back rồi chọn **Nguồn** để đổi mặc định hoặc chọn một phiên bản trên lưới để thử riêng lần này. Chọn **Chọn mỗi lần** để tắt tự mở.

Mục Đã mở lưu 30 tập gần nhất trên thiết bị, kể cả khi player không phát được. Không lưu vị trí tua. Yêu thích lưu trên TV và lọc trong danh mục hiện tại. Nếu API ngoại tuyến vẫn có thể thử Tiên Nghịch tập 172 hoặc mở lại từ lịch sử khi TV có Internet.

## Build và kiểm tra

```sh
cargo test --manifest-path backend/Cargo.toml
flutter pub get
flutter analyze
flutter test
flutter build apk --release
adb install -r build/app/outputs/flutter-apk/app-release.apk
```

APK release dùng khóa debug để cài thử. Có thể đặt API mặc định khi build bằng `--dart-define=API_URL=http://192.168.1.20:8787`.

Khi dùng giả lập hoặc USB, chạy API với địa chỉ mặc định bằng `cargo run --manifest-path backend/Cargo.toml`, sau đó `adb reverse tcp:8787 tcp:8787`. App mặc định kết nối `http://127.0.0.1:8787`.

## API GET

- `/movies` trả slug, tên phim và poster.
- `/movies/tien-nghich` trả các tập kèm server.
- `/movies/tien-nghich/tap-172/1` trả các phiên bản player của tập 172 trên SV1.

URL và cấu trúc HTML nguồn có thể thay đổi. HTTP 502 khi nguồn lỗi hoặc không tìm thấy dữ liệu. Không có endpoint tải playlist HLS.
