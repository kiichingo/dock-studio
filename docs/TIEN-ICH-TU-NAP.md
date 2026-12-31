# Tiện ích tự nạp

Mỗi tệp trong `~/Library/Application Support/Ben/widgets` là một thẻ. Mở thư mục này từ Cài đặt, mục Tiện ích, nút **Mở thư mục** ở cuối trang. Nút **Thêm mẫu** chép vào hai tệp ví dụ.

Tệp mới hiện trong bảng chọn sau vài giây. Kéo thẻ xuống dock như mọi tiện ích khác, hoặc bấm chuột phải vào chỗ trống trên dock, chọn **Thêm tiện ích**.

## Hai loại tệp

- **`.json`**: app đọc lại mỗi khi tệp đổi. Chương trình nào ghi được tệp này đều cập nhật được thẻ.
- **Script**: tệp có quyền chạy (`chmod +x`) và dòng `#!` ở đầu. App chạy định kỳ rồi đọc thứ nó in ra.

Script in ra JSON như dưới đây, hoặc chữ thường: dòng đầu là giá trị, dòng hai là ghi chú.

```json
{
  "title": "Đơn hàng",
  "icon": "shippingbox",
  "color": "#F2B544",
  "value": "42",
  "note": "Hôm nay",
  "progress": 0.7,
  "rows": [
    { "label": "Đã giao", "value": "30", "progress": 0.71 },
    { "label": "Đang giao", "value": "12" }
  ],
  "open": "https://example.com",
  "every": 60
}
```

| Khoá | Ý nghĩa |
|---|---|
| `title` | Tên thẻ. Để trống thì lấy tên tệp |
| `icon` | Tên biểu tượng SF Symbols, hoặc một emoji |
| `color` | Màu nhấn dạng `#RRGGBB` |
| `value`, `note` | Chữ lớn và chữ nhỏ trên thẻ |
| `progress` | Từ 0 tới 1, vẽ thành vòng trên thẻ và thanh trong bảng |
| `rows` | Tối đa 12 dòng trong bảng bấm mở. Thẻ 4×1 hiện hai dòng đầu |
| `open` | Trang web `http(s)` hoặc đường dẫn tệp có thật, mở bằng nút trong bảng |
| `every` | Số giây giữa hai lần chạy script, từ 5 tới 86400, mặc định 60 |

Khoá nào cũng bỏ trống được.

## Cần biết

- Script chạy với đúng quyền của bạn, không bị giới hạn gì. Chỉ bỏ vào đây tệp bạn đã đọc và tin.
- Script chỉ chạy khi thẻ của nó nằm trên dock ở không gian đang dùng.
- Mỗi lần chạy tối đa 20 giây. App chỉ đọc 64 KB đầu.
- `PATH` gồm `~/.local/bin`, Homebrew và các thư mục hệ thống. App không nạp `.zshrc`.
- Script lỗi thì thẻ giữ số cũ, hiện dấu chấm than đỏ. Bấm vào thẻ để xem dòng lỗi cuối.
- Đừng ghi mật khẩu hay khoá API thẳng vào tệp; để script đọc từ trình quản lý mật khẩu.
- Đổi tên tệp thì phải thêm lại thẻ.

## Thêm dịch vụ vào thẻ Hạn mức AI

Bấm thẻ Hạn mức AI, rồi bấm nút thanh trượt ở góc dưới để chọn dịch vụ và đổi thứ tự. Có sẵn Claude, Codex, Antigravity (qua `agy`) và GitHub Copilot (qua `omp`).

Dịch vụ khác: đặt một script chạy được (`chmod +x`) vào `~/Library/Application Support/Ben/quota`, in ra JSON như sau, rồi tích chọn nó trong danh sách.

```json
{
  "title": "Tên dịch vụ",
  "color": "#E3BC55",
  "page": "https://example.com/usage",
  "windows": [
    { "name": "Phiên 5 giờ", "used": 35, "resets": "2027-01-01T03:00:00Z" },
    { "name": "Tuần này", "used": 60, "resets": 1798761600 }
  ]
}
```

- `used` là phần trăm **đã dùng**, từ 0 tới 100.
- `resets` là giờ làm mới, dạng ISO 8601 hoặc số giây Unix. Bỏ trống được.
- Script chỉ chạy khi dịch vụ được chọn, mười phút một lần. Các lưu ý về quyền, `PATH` và 20 giây ở trên cũng áp dụng ở đây.
