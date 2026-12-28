# TbaoHTPN

Gom thông báo trên màn hình khóa iOS 16 thành hàng icon theo từng app (jailbreak rootless).

- 6 hoặc 7 icon một hàng (tối đa 2 hàng, dư thì có ô "+N"), hoặc một hàng vuốt ngang.
- Nhấn giữ icon (hoặc bấm "⋯") để ghim app ưu tiên lên đầu, đổi thứ tự, xóa. App ghim luôn hiện, không có tin thì chạm để mở app. App không ghim xếp theo tin mới nhất.
- Gộp tin cùng người gửi vào một thẻ.
- Chạm icon để xem thông báo, chạm thẻ để mở app.
- Hàng icon nằm dưới đồng hồ, thẻ có viền và tiêu đề theo màu icon app.
- Nền thẻ: đặc, kính tối, kính sáng; chỉnh độ đậm; màu nền theo app, màu tùy ý hoặc dải chuyển màu.
- Kính lỏng nhẹ hoặc thật (bẻ cong hình nền ở mép), chỉnh khúc xạ, độ mờ, độ tối, viền sáng; dùng riêng hoặc cho mọi kiểu thẻ.
- 6 kiểu thẻ: Đường kẻ, Dải nền, Nhuộm màu, Cột icon, Bong bóng, Kính lỏng. Viền sáng tối theo tin mới cũ.
- Bộ lọc tin nhóm (tiêu đề "Cộng đồng:"): gom lại thành một thẻ, ẩn, hoặc chặn hẳn; đặt chung hoặc riêng từng nhóm bằng cách nhấn giữ thẻ; tin có từ khóa trong nội dung vẫn báo, dùng danh sách chung hoặc riêng từng nhóm.
- Vuốt thẻ sang trái để xóa một thông báo.
- Tin có mã OTP thì có nút copy (tự xóa khỏi clipboard sau 2 phút).
- Danh sách chung của mọi app khi chưa bấm icon: ẩn, một dòng hoặc thẻ đầy đủ.
- Bố cục đồng hồ gọn: giờ giữa với ngày và âm lịch hai bên, một dòng bên dưới, hoặc giờ bên trái, nhường chỗ cho thông báo; có thể đặt trên kính lỏng.
- Ít tin thì các khoảng cách tự giãn ra, nhiều tin thì khít lại.
- Nút tròn mở màn hình nhập mật mã của iOS.
- Đồng hồ: đổi font (thêm font .ttf/.otf ngay trong Cài đặt > TbaoHTPN > Font đồng hồ), cỡ, vị trí; thêm âm lịch Việt Nam.
- Đổi màu chữ tiêu đề: theo app, 9 màu có sẵn hoặc tự nhập mã màu.
- Hiện nội dung luôn luôn hoặc chỉ khi mở khóa. Tin dài có nút "Xem thêm".
- Chỉnh cỡ icon (60-100%), vị trí, bóng mờ trong Cài đặt > TbaoHTPN.

## Build

Mỗi lần push lên `main`, GitHub Actions tự build và đăng file .deb vào mục Releases.

Trên máy Mac có Theos: `make package FINALPACKAGE=1`.

## Xem log

Tìm `[TbaoHTPN]` trong log của SpringBoard. Dòng `THIẾU:` cho biết hàm nào không có trên bản iOS của máy.
