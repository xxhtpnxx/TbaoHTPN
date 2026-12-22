# TbaoHTPN

Gom thông báo trên màn hình khóa iOS 16 thành hàng icon theo từng app (jailbreak rootless).

- Tối đa 6 icon một hàng, 2 hàng, hàng cuối cân giữa. Nhiều hơn 12 app thì có ô "+N".
- Chạm icon để xem thông báo, chạm thẻ để mở, "Xóa" để dọn cả app.
- Ẩn nội dung khi máy còn khóa.
- Chỉnh cỡ icon (60-100%), vị trí, bóng mờ trong Cài đặt > TbaoHTPN.

## Build

Mỗi lần push, GitHub Actions tự build. Vào tab Actions, mở lần chạy mới nhất, tải một trong hai file `TbaoHTPN-deb-...`.

Trên máy Mac có Theos: `make package FINALPACKAGE=1`.

## Xem log

Tìm `[TbaoHTPN]` trong log của SpringBoard. Dòng `THIẾU:` cho biết hàm nào không có trên bản iOS của máy.
