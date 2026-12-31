# Dock Studio cho Ubuntu

Bản Dock Studio cho GNOME Shell 46 (Ubuntu 24.04), viết lại dưới dạng extension. Công thức vẽ cảnh, thú và âm lịch chuyển từ bản macOS trong `Sources/`; hình thú dùng chung thư mục `Assets/`.

## Cài

```bash
./linux/install.sh --enable
```

Không cần `sudo`. Trên Wayland, đăng xuất rồi đăng nhập lại để dock hiện ra. Chỉnh giao diện, tiện ích và thú trong phần cài đặt của extension:

```bash
gnome-extensions prefs dock-studio@vodinhht20.github.io
```

## Có gì

- **Dock:** dùng chung danh sách app ghim với GNOME, hiện app đang chạy, kéo để đổi chỗ, phóng to khi rê chuột, thùng rác, nút mọi ứng dụng. Bấm giữa hoặc Ctrl + bấm để mở cửa sổ mới.
- **Ẩn hiện:** né cửa sổ, luôn hiện, tự ẩn.
- **Giao diện:** Cầu Rồng, Hồ Gươm, Mực.
- **Tiện ích:** đồng hồ kèm âm lịch, nhạc, thời tiết, tình trạng máy, hẹn giờ tập trung.
- **Thú nuôi:** tám loài, nuôi tối đa ba con. Bấm để vuốt ve, chuột phải để cho ăn và cho ngủ.

Chưa có so với bản macOS: các giao diện khác, trò chơi của thú, bảng nhớ tạm, hạn mức AI, không gian làm việc, số thông báo, chụp màn hình và tự cập nhật.

## Ubuntu Dock

Dock Studio chỉ tạm dừng Ubuntu Dock trong bộ nhớ, không sửa thiết lập của nó. Tắt hoặc gỡ Dock Studio, hay khi dock gặp lỗi, Ubuntu Dock tự hiện lại. Nếu lần trước dock không chạy êm được một phút, lần sau nó mở ở chế độ nhẹ: giao diện Mực, không thú.

## Gỡ

```bash
./linux/uninstall.sh
```

Thêm `--purge` để xoá cả thiết lập và thú nuôi. Nếu không vào được màn hình làm việc, mở `Ctrl+Alt+F3`, đăng nhập rồi xoá thư mục `~/.local/share/gnome-shell/extensions/dock-studio@vodinhht20.github.io`.

## Dữ liệu gửi ra ngoài

Chỉ có tiện ích thời tiết gọi mạng: gửi toạ độ thành phố đã chọn tới Open-Meteo 30 phút một lần, và tên thành phố khi tìm trong Cài đặt. Tắt tiện ích thời tiết thì không còn yêu cầu nào.

## Phát triển

`tools/smoke.sh` chạy extension trong một GNOME Shell riêng, không đụng phiên đang dùng:

```bash
linux/tools/smoke.sh /tmp/ds hide,click 1920x1080
```

Tham số lần lượt là thư mục kết quả, các kịch bản, rồi kích thước từng màn hình ảo. Kịch bản nằm trong `tools/harness/extension.js`: `basic`, `cycle`, `manager`, `lock`, `fault`, `light`, `hide`, `click`, `monitors`, `widgets`, `pets`, `prefs`, `scene`, `sheet`, `hung`, `perf`, `prof`, `soak`; `control` và `idle` là bài đối chứng.

| Thư mục | Nội dung |
| --- | --- |
| `lib/safety.js` | Gom timer và tín hiệu, tự tắt phần bị lỗi, trả Ubuntu Dock |
| `lib/dock.js`, `lib/items.js` | Khung dock, ẩn hiện, biểu tượng, kéo thả |
| `lib/scene/` | Bộ vẽ Cairo và ba cảnh |
| `lib/pets/`, `lib/widgets/` | Thú nuôi, tiện ích |

GNOME phải duyệt mọi actor ở mỗi lượt vẽ, nên phần tĩnh gộp vào một tấm ảnh, vật nhiều khung hình dùng `Strip` để trượt một dải ảnh có sẵn. Tránh `show`/`hide` hay thêm actor trong lúc cảnh đang chạy.
