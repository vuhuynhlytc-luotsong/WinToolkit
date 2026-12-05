# PC Toolkit Kỹ Thuật

Bộ công cụ cho kỹ thuật viên máy tính trên Windows 10/11. **Tác giả: Huỳnh Vũ**

Phiên bản hiện tại: **v2.2** (cập nhật 05/12/2026)

## Tính năng

| Mục | Làm được gì |
|---|---|
| Kiểm tra máy | CPU, RAM, ổ cứng (sức khỏe, hao mòn SSD), pin (độ chai), bản quyền Windows/Office, TPM, Secure Boot. In phiếu kỹ thuật A4 cho khách |
| Test thiết bị | Bàn phím, chuột, màn hình (điểm chết), loa trái/phải, micro, webcam, USB, Wifi, pin |
| Driver | Tìm thiết bị thiếu driver, cập nhật driver qua Windows Update, sao lưu driver |
| Gỡ app rác | Gỡ app quảng cáo cài sẵn, chặn Windows tự cài lại, gỡ phần mềm Win32 |
| Mạng & IP | Đổi IP/DNS có hoàn tác, quét IP trong LAN, xem mật khẩu Wifi, sửa nhanh mạng |
| Máy in | Sửa lỗi 0x0000011b, 0x00000709, 0x00000bcb, chia sẻ máy in, thêm máy in qua Local Port / IP |
| Tường lửa | Bật/tắt, cho phép nhanh chia sẻ / Remote Desktop / Ping, mở cổng, chặn phần mềm |

## Tải về và chạy

1. Tải bản mới nhất: **[Download ZIP](https://github.com/vuhuynhlytc-luotsong/WinToolkit/archive/refs/heads/main.zip)**
2. Giải nén, bấm đúp `Chay-PCToolkit.bat`, bấm **Yes** khi Windows hỏi quyền Administrator.
3. Không mở được thì chạy `Chay-Che-Do-Kiem-Loi.bat` để xem lỗi.

## Cập nhật

Trong tool bấm **Kiểm tra cập nhật** (góc trên bên phải, hoặc mục *An toàn & SHA-256*). Tool sẽ:

1. Đọc `version.json` trên GitHub, so với phiên bản đang dùng.
2. Có bản mới thì hiện ghi chú thay đổi và hỏi bạn.
3. Tải `PCToolkit.ps1` mới, **kiểm tra mã SHA-256** khớp với `version.json`. Không khớp thì hủy.
4. Sao lưu bản cũ vào `C:\ProgramData\PCToolkit\Backup`, thay file, tự khởi động lại.
5. Muốn quay lại: bấm **Quay lại bản trước**.

## Phát hành bản mới (cho tác giả)

**Cách nhanh (tự đẩy lên GitHub):**

1. Sửa `PCToolkit.ps1` trong thư mục repo trên máy.
2. Bấm đúp `tools\Phat-Hanh-GitHub.bat` (hoặc chạy `.\tools\Phat-Hanh-GitHub.ps1` trong PowerShell).
3. Nhập số phiên bản (Enter để dùng số gợi ý) và ghi chú thay đổi, bấm `y`.

Script tự đổi số phiên bản + ngày, tính SHA-256, ghi `version.json`, `SHA256.txt`, rồi `git commit` + `git push`.
Lần đầu cần cài Git và đăng nhập GitHub (cửa sổ đăng nhập tự hiện).

Chạy không cần hỏi: `.\tools\Phat-Hanh-GitHub.ps1 -Version 2.3 -Notes "Sửa lỗi A","Thêm B" -Yes`

**Cách tay:** chạy `tools\Tao-Version-Json.ps1`, rồi tải `PCToolkit.ps1`, `version.json`, `SHA256.txt` lên GitHub.

GitHub lưu đệm khoảng 5 phút, nên các máy sẽ thấy bản mới sau vài phút.

## An toàn

- Toàn bộ tool là file chữ, đọc được bằng Notepad, không có file .exe.
- Chỉ kết nối Internet khi bạn bấm **Kiểm tra cập nhật** (GitHub) hoặc **Tìm driver** (Windows Update).
- Không gửi dữ liệu đi đâu, không cài dịch vụ, không chạy ngầm.
- Mọi thay đổi registry / IP / tường lửa đều được sao lưu để hoàn tác.
- Kiểm tra file: `Get-FileHash .\PCToolkit.ps1 -Algorithm SHA256`, so với `SHA256.txt`.
