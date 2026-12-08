# PC Toolkit Kỹ Thuật

Bộ công cụ miễn phí cho kỹ thuật viên máy tính trên Windows 10/11. **Tác giả: Huỳnh Vũ**

Phiên bản hiện tại: **v3.0** (cập nhật 08/12/2026)

> **Miễn trừ trách nhiệm:** Phần mềm được cung cấp miễn phí, **nguyên trạng (AS IS), không kèm bất kỳ bảo hành nào**. Tool thực hiện thay đổi hệ thống (registry, mạng, tường lửa, máy in, driver, gỡ phần mềm). Người dùng tự chịu trách nhiệm khi sử dụng và nên sao lưu dữ liệu quan trọng trước. Tác giả không chịu trách nhiệm về bất kỳ mất mát dữ liệu hay thiệt hại nào phát sinh. Xem đầy đủ trong [LICENSE](LICENSE).

## Tính năng

| Mục | Làm được gì |
|---|---|
| Kiểm tra máy | CPU, RAM, ổ cứng (% sức khỏe, tổng dữ liệu đã ghi, số giờ chạy, số lần bật/tắt - đọc SMART trực tiếp), pin (độ chai), bản quyền Windows/Office, TPM, Secure Boot |
| Test thiết bị | Bàn phím, chuột, màn hình (điểm chết), loa trái/phải, micro, webcam, USB, Wifi, pin; sao chép kết quả gửi qua Zalo |
| Driver | Tìm thiết bị thiếu driver, cập nhật driver qua Windows Update, sao lưu driver |
| Gỡ ứng dụng | Gỡ app cài sẵn, chặn Windows tự cài app gợi ý, gỡ phần mềm thường cài kèm, dọn sạch phần còn sót (có vùng cách ly) |
| Mạng & IP | Đổi IP/DNS có hoàn tác, quét IP trong LAN, xem mật khẩu Wifi, sửa nhanh mạng |
| Máy in | Sửa lỗi 0x0000011b, 0x00000709, 0x00000bcb, chia sẻ máy in, thêm máy in qua Local Port / IP |
| Tường lửa | Bật/tắt, cho phép nhanh chia sẻ / Remote Desktop / Ping, mở cổng, chặn phần mềm |

## Tải về và chạy

1. Tải bản mới nhất: **[Download ZIP](https://github.com/vuhuynhlytc-luotsong/WinToolkit/archive/refs/heads/main.zip)**
2. Giải nén, bấm đúp `Chay-PCToolkit.bat`, bấm **Yes** khi Windows hỏi quyền Administrator.
3. Lần chạy đầu tiên: đọc giấy phép và miễn trừ trách nhiệm, tick đồng ý để tiếp tục.
4. Không mở được thì chạy `Chay-Che-Do-Kiem-Loi.bat` để xem lỗi.

Chỉ tải tool từ trang GitHub chính thức này. Không dùng bản do người lạ gửi qua mạng xã hội.

## Cập nhật

Trong tool bấm **Kiểm tra cập nhật** (góc trên bên phải, hoặc mục *An toàn & SHA-256*). Tool sẽ:

1. Đọc `version.json` trên GitHub, so với phiên bản đang dùng.
2. Có bản mới thì hiện ghi chú thay đổi và hỏi bạn.
3. Tải `PCToolkit.ps1` mới, **kiểm tra mã SHA-256** khớp với `version.json`. Không khớp thì hủy.
4. Sao lưu bản cũ vào `C:\ProgramData\PCToolkit\Backup`, thay file, tự khởi động lại.
5. Muốn quay lại: bấm **Quay lại bản trước**.

## An toàn và quyền riêng tư

- Toàn bộ tool là file chữ, đọc được bằng Notepad, không có file .exe, không mã ẩn.
- Chỉ kết nối Internet khi bạn bấm **Kiểm tra cập nhật** (GitHub) hoặc **Tìm driver** (Windows Update).
- Không gửi dữ liệu đi đâu, không cài dịch vụ, không chạy ngầm.
- **Không lưu thông tin khách hàng.** Mật khẩu Wifi chỉ hiện trên màn hình, không ghi vào nhật ký.
- Thư mục dữ liệu `C:\ProgramData\PCToolkit` (sao lưu, nhật ký, vùng cách ly) chỉ tài khoản Administrator đọc được.
- Mọi thay đổi registry / IP / tường lửa / phần mềm đều được sao lưu để hoàn tác.
- Kiểm tra file: `Get-FileHash .\PCToolkit.ps1 -Algorithm SHA256`, so với `SHA256.txt`.

Ghi chú như "thường cài kèm" hay "bị xếp loại PUP" trong mục Gỡ ứng dụng chỉ để kỹ thuật viên tham khảo, không phải đánh giá chính thức về sản phẩm của các hãng.

## Giấy phép

Bản quyền (c) 2026 Huỳnh Vũ. Bảo lưu mọi quyền. Phần mềm **miễn phí sử dụng** (kể cả khi sửa máy cho khách), được chia sẻ lại **bản gốc nguyên vẹn** kèm file LICENSE. **Không được** chỉnh sửa rồi phát tán, bán, đổi tên hay xóa thông tin tác giả. Chi tiết: [LICENSE](LICENSE).

## Phát hành bản mới (cho tác giả)

1. Sửa `PCToolkit.ps1` trong thư mục repo trên máy.
2. Bấm đúp `tools\Phat-Hanh-GitHub.bat`, nhập số phiên bản (Enter để dùng số gợi ý) và ghi chú thay đổi, bấm `y`.

Script tự đổi số phiên bản + ngày, tính SHA-256, ghi `version.json`, `SHA256.txt`, rồi `git commit` + `git push`.
