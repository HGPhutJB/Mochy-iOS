# Mochy iOS

> Bản chuyển Mochy Music sang iOS 12+ (Swift + UIKit). Dựa trên **Mochy Music** của realidkroo
> (https://github.com/realidkroo/mochy-music, GPL-3.0).

Trình nghe nhạc cho iPhone đời cũ: tìm bài từ YouTube Music, phát nền, điều khiển ở màn hình khoá.

- Gói cài: `.deb` cho máy jailbreak (rootful, Chimera/Sileo) và `.ipa` chưa ký cho ESign / Sideloadly / AltStore
- Bundle id: `com.puc.mochyios`, iOS 12.2 trở lên (arm64)
- Giấy phép: GPL-3.0 (xem `LICENSE`)

## Tải về

Vào [Releases](../../releases): bản **ổn định** (`v…`) và bản **thử nghiệm** (`dev`, ghi đè sau mỗi lần cập nhật mã).
Máy jailbreak cũng có thể thêm nguồn Sileo `https://hgphutjb.github.io/repo/` và cài `Mochy iOS` từ đó (chỉ có bản ổn định).

## Cập nhật trong app

Tab **Cài đặt** có:

- Tự động kiểm tra cập nhật (tối đa 6 giờ một lần, tắt được)
- Kênh **Ổn định** hoặc **Nhà phát triển**
- Nút "Kiểm tra cập nhật ngay"; khi có bản mới, tải về, app xác minh rồi mở tệp bằng Sileo / ESign

## Ghi công

Danh sách đầy đủ nằm trong [`NOTICE`](NOTICE):

- Mochy Music (realidkroo): nguồn cảm hứng, luồng gọi YouTube Music và thông số client
- ViviMusic (vivizzz007Z) và Metrolist (Mostafa Alagamy): nền mà Mochy Music xây lên
- LRCLIB, SimpMusic, LyricsPlus, Better Lyrics API, Monochrome Music, AutoEq: dịch vụ sẽ dùng ở mốc sau

Mochy iOS là dự án không chính thức, không liên kết với YouTube, Google hay Apple, và không lưu trữ hay phân phối nhạc.
