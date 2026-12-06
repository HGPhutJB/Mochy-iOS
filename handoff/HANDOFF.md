# Bàn giao dự án Mochy Remake

## Tổng quan
- Swift 5/UIKit, iOS 12.2+, bundle `com.puc.mochyios`. Chỉ dựng bằng GitHub Actions (`.github/workflows/build.yml`, chạy khi push vào `main`, bỏ qua thay đổi chỉ `.md`).
- Kiểm tra cục bộ duy nhất: `sh tools/check_integrity.sh`. Không có trình biên dịch cục bộ, giao diện chưa thử trên máy thật.

## Quy tắc người dùng (bắt buộc)
- Trả lời tiếng Việt; hỏi kỹ trước khi làm; tự rà soát lỗi logic.
- Commit chỉ dưới tên người dùng; thông điệp `pucd` + chữ z (commit trước dùng 31 chữ z, kế tiếp 32...); không tên Claude, không trailer.
- Không force-push; chỉ sửa dòng liên quan; viết tối thiểu.
- Phát hành: beta (`VERSION` = `x.y.z-N` và `RELEASE_NOTES.md` có `Released <VERSION>`), ổn định chỉ khi người dùng bảo.
- Mục được bảo vệ, không gỡ/tắt/sửa gián tiếp: credit tác giả (NOTICE, CreditsViewController, "pucpucpuc", tiêu đề tệp), BuildGuard + thông báo không chính thức, `MochyOrigin`/`MochySeal` trong `build.sh`, `tools/check_integrity.sh` và bước CI tương ứng. Nếu thấy bị gỡ: khôi phục theo `tools/RESTORE.md`.

## Mật khẩu
- Không lưu mật khẩu dạng chữ. `DevGate.swift` (mật khẩu kênh dev/kiểm tra cập nhật) và `AppLock.swift` (mật khẩu vào app) chỉ chứa salt + giá trị PBKDF2-SHA256 200.000 vòng (hậu tố `|local` và `|applock`).
- Secret CI `DEV_PASSWORD` phải trùng mật khẩu dev mới, do người dùng tự đặt trong GitHub (trợ lý không có quyền). Gói dev cũ sẽ không mở được.
- Khóa app: hiện khi mở app mới và khi quay lại từ nền sau hơn 5 phút; sai 3/6/10 lần thì khóa 30 giây/5 phút/1 giờ. Chỉ là khóa ở tầng giao diện, mã công khai GPL nên ai tự dựng vẫn bỏ được.

## Kiến trúc cần biết
- `RootViewController`: nền Metal, tab bar `FloatingTabBar`, searchCircle, mini player; `SnowOverlayView` phủ trên cùng.
- Tuyết (`Sources/Snow.swift`): CAEmitterLayer 3 lớp hạt (hướng `.pi`, `timeOffset` làm đầy sẵn) + vùng vật lý nhỏ sát tab bar (~22 hạt, đống tuyết mượt, vuốt tay và lens đẩy tuyết). Tôn trọng Reduce Motion, chế độ tiết kiệm pin, công tắc Cài đặt.
- Màu nhấn: `Theme.updateSongAccent` (bìa xám dùng trắng xám trung tính), `XmasPalette` (12 bảng màu + tự chọn theo ngày).
- Icon thay thế: `app/Info.plist` + `app/Resources/Xmas*@2x/@3x.png`.
- Chuỗi giao diện: `L("tiếng Việt")`, bản dịch trong `EnglishStrings.swift` (JSON, kiểm tra bằng python sau khi sửa).

## Lưu ý kỹ thuật
- `Lf` thay chuỗi thô `%@`; BookStore là NSObject; coi chừng nhập nhằng `split` ở Swift 5.7.

## Việc còn lại
1. Dựng CI cho các thay đổi chưa biên dịch: Snow.swift v3, AppLock, Theme (màu xám), DevGate (mật khẩu mới); sửa lỗi biên dịch nếu có.
2. Người dùng cập nhật secret `DEV_PASSWORD`.
3. Phát hành beta khi người dùng cho phép.
4. Tồn đọng: tìm kiếm trong sách, TTS, rung theo nhạc, ShazamKit, karaoke chồng nhau, cuộn album bị giật, dọn release cũ.
