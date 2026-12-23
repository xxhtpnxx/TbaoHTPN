# TbaoHTPN

Gom thông báo trên màn hình khóa iOS 16 thành hàng icon theo từng app (jailbreak rootless).

- Tối đa 6 icon một hàng, 2 hàng, hàng cuối cân giữa. Nhiều hơn 12 app thì có ô "+N".
- Chạm icon để xem thông báo, chạm thẻ để mở, "Xóa" để dọn cả app.
- Hàng icon nằm dưới đồng hồ, thẻ có viền và tiêu đề theo màu icon app.
- Tin quá 6 giờ thì mờ viền; tin có mã OTP thì có nút copy (tự xóa khỏi clipboard sau 2 phút).
- Ẩn nội dung khi máy còn khóa.
- Chỉnh cỡ icon (60-100%), vị trí, bóng mờ trong Cài đặt > TbaoHTPN.

## Build

Mỗi lần push lên `main`, GitHub Actions tự build và đăng file .deb vào mục Releases.

Trên máy Mac có Theos: `make package FINALPACKAGE=1`.

## Xem log

Tìm `[TbaoHTPN]` trong log của SpringBoard. Dòng `THIẾU:` cho biết hàm nào không có trên bản iOS của máy.
