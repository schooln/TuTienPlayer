# Tu Tiên

Ứng dụng Flutter cho Android TV với API Rust (Axum). Danh mục lấy từ trang chủ HHPanda, tìm kiếm trong danh mục hiện có. API lấy metadata, lưu cache trong RAM 10 phút. TV tải poster và phát iframe qua player.php trực tiếp. Không chuyển tiếp video qua Rust.

## Dùng bản desktop

Giải nén gói x64 phù hợp và mở TuTienServer (Windows chạy TuTienServer.exe, Linux cần GTK 3). Nếu Linux không giữ quyền chạy, dùng `chmod +x TuTienServer`. Kiểm tra địa chỉ IP của card mạng kết nối với TV, sửa nếu máy có nhiều card mạng. Nhấn **Bật máy chủ**, nhập URL có http:// hiển thị bên dưới vào **Cài đặt → Máy chủ danh mục** trên TV. Giữ cửa sổ chạy trong lúc xem. Nhấn **Dừng máy chủ** hoặc đóng cửa sổ khi dùng xong. Không chạy đồng thời bản dòng lệnh trên cùng IP và cổng. Chỉ dùng trong mạng riêng tin cậy.

Để tự build desktop dùng `cargo build --manifest-path backend/Cargo.toml --features desktop --release` với trình biên dịch C (Linux cần pkg-config và libgtk-3-dev, Windows dùng Rust GNU với MinGW-w64). Không bật feature desktop nếu cần chạy dòng lệnh.

## Danh mục và nguồn web

Danh mục có phân trang, Lịch chiếu chia theo 7 ngày. Nguồn web lưu trên thiết bị. Dùng đường dẫn HTTPS tin cậy, không nhập thông tin đăng nhập hoặc token. URL cố định mở ngay ở mục Nguồn web. Với mẫu như `https://example.org/{slug}/{episode}`, chọn một tập rồi chọn mẫu trong danh sách phiên bản. Với Tiên Nghịch 172, {slug} là tien-nghich, {chapter} là tap-172 và {episode} là 172. Website phải có quy tắc URL tương ứng, cho phép mở trong WebView và không yêu cầu điều hướng sang tên miền khác. Nguồn ngoài dùng con trỏ mặc định và không tự đồng bộ danh mục.

## Chạy dòng lệnh trên máy tính và TV cùng mạng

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

Tua cộng dồn sau mỗi lần nhấn. Sau 850 ms không bấm, ứng dụng thực hiện thay đổi. OK áp dụng ngay, Back hủy. WebView hiện đại nhận một lệnh tua. WebView cũ nhận các phím tắt sau khi chốt (tối đa 5 phút một lượt), độ dài bước phụ thuộc player.

Thanh điều khiển tự ẩn sau 6,5 giây. Dùng trái/phải để di chuyển, OK chọn, Back đóng. Danh sách tập và nguồn tự ẩn sau 18 giây. Có thể bật/tắt tiếng, chọn tập trước/sau, tải lại video và bật con trỏ. Trong chế độ con trỏ, bốn phím di chuyển và OK nhấn vào vị trí con trỏ. Trên WebView hỗ trợ chạy script lúc tải tài liệu có thêm tùy chọn tốc độ phát.

Nếu không muốn tự mở player khi chọn tập, vào **Cài đặt → Xác nhận nguồn trước khi mở**. Nguồn đã lưu vẫn được đánh dấu. Nếu trang không cho phép phát, có thể chọn nguồn khác.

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

- `/categories` trả các danh mục và lịch chiếu.
- `/categories/tu-tien/1` trả trang đầu của thể loại Tu Tiên. Số trang nằm ở trường pages của phần tử đầu.

- `/movies` trả slug, tên phim và poster.
- `/movies/tien-nghich` trả các tập kèm server.
- `/movies/tien-nghich/tap-172/1` trả các phiên bản player của tập 172 trên SV1.

URL và cấu trúc HTML nguồn có thể thay đổi. HTTP 502 khi nguồn lỗi hoặc không tìm thấy dữ liệu. Không có endpoint tải playlist HLS.

### APK cho máy chiếu Android 9

Để thử với trình cài đặt cũ, tạo APK có thêm chữ ký JAR và giải nén thư viện native khi cài. Thao tác này cần dung lượng trống cho cả APK lẫn thư viện. Dùng cùng khóa ký với bản đang cài để giữ dữ liệu khi cập nhật.

```bash
ORG_GRADLE_PROJECT_projectorCompat=true flutter build apk --release
cp build/app/outputs/flutter-apk/app-release.apk TuTien-Android9.apk
```

Nếu máy dùng ARM 32-bit, có thể thêm `--target-platform android-arm` vào lệnh build để giảm kích thước. Chép APK vào bộ nhớ trong trước khi mở. Nếu trình cài thoát, kết nối ADB với máy chiếu rồi chạy `adb install -r TuTien-Android9.apk` và ghi lại mã lỗi. Không gỡ bản cũ khi chưa sao lưu dữ liệu.

### Tu Tiên Server cho điện thoại Android

Cài APK máy chủ riêng trên điện thoại Android 7 trở lên. Kết nối Wi-Fi riêng cùng TV, mở ứng dụng và chọn **Bật máy chủ**. Nhập URL hiện trên màn hình vào **Cài đặt → Máy chủ danh mục** của TV. API không yêu cầu mật khẩu. Dừng bằng nút trong ứng dụng hoặc thanh thông báo. Nếu đổi IP, bật lại máy chủ và cập nhật URL trên TV.

Build trên Linux với JDK 21, SDK 36 và NDK 28.2.13676358. Bản cài nội bộ dùng khóa debug của máy build.

```bash
rustup target add aarch64-linux-android armv7-linux-androideabi x86_64-linux-android
bash server-android/build.sh
# server-android/build/outputs/apk/release/TuTienServer-release.apk
```
