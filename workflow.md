# Workflow — Resolution GMTPC (Flutter Windows + Rust Core)

## 1. Thông tin Repository
- **Repo**: `https://github.com/ghostminhtoan/resolution.GMTPC/`
- **Git User**: `ghostminhtoan`
- **Git Email**: `ghostminhtoan@gmail.com`
- **Release Beta Tag**: `beta-flutter` (Title: `beta flutter`)

## 2. Kiến trúc dự án
- **Rust Core (`rust_core/`)**: `cdylib` thuần Win32 API (không phụ thuộc crate ngoài), xuất `rust_core.dll`:
  - `res_get_monitors` — liệt kê màn hình active qua `EnumDisplayDevicesW`.
  - `res_get_supported_resolutions_for` — quét độ phân giải theo từng màn hình qua `EnumDisplaySettingsExW`.
  - `res_get_current_state_for` — đọc độ phân giải, 4 hướng xoay (`0..3`), Standard/Custom DPI từ Registry & `GetDeviceCaps`.
  - `res_apply_settings_for` — áp dụng mode tốt nhất (bits/pixel & refresh rate cao nhất) qua `ChangeDisplaySettingsExW`, đặt DPI & broadcast `WM_SETTINGCHANGE`.
  - `res_set_hotkey` / `res_poll_hotkey` — phím tắt Toggle Show/Hide app (mặc định `Ctrl + Alt + E`).
  - `res_set_rotate_hotkey` / `res_poll_rotate_hotkey` — phím tắt Rotate Screen 4 hướng (mặc định `Ctrl + Alt + R`, hỗ trợ xoay liên tiếp khi giữ `Ctrl + Alt`).
- **Windows Runner (`windows/runner/`)**:
  - Cửa sổ 2 cột `920 x 680`, tiêu đề `Tùy Chỉnh Màn Hình Cao Cấp`.
  - System Tray (`Shell_NotifyIconW`) + chặn `WM_CLOSE` gửi về Flutter qua `MethodChannel("resolution_gmtpc/window")`.
- **Flutter UI (`lib/`)**:
  - `rust_bridge.dart`: FFI trực tiếp tới `rust_core.dll`.
  - `hotkey_config.dart`: cấu hình & lưu `%APPDATA%\resolution_gmtpc\settings.json`.
  - `app_l10n.dart`: chuẩn hóa song ngữ **VI / EN**.
  - `app_theme.dart`: **Dark theme** (coral → teal) & **Light theme** (cyan → violet/magenta).
  - `main.dart`: bố cục 2 cột, Đơn/Đa màn hình, Keep/Revert (`Enter` = Keep, `Esc` = Revert), tự focus ô nhập nhanh, nút **Update Beta** tự động tải về và cập nhật tại chỗ.

## 3. Tiêu chuẩn giao diện & UX
- Luôn giữ song ngữ **Eng–Vi** đầy đủ cho mọi nhãn, nút bấm, dialog và thông báo lỗi.
- Luôn tự động focus vào ô nhập nhanh sau khi mở app, sau khi toggle hiện app, sau khi xoay màn hình, và sau khi đóng các dialog.
- Chỉ nhập `L`/`P` trong ô nhanh mới dùng 2 hướng (`Landscape` / `Portrait`); phím tắt Rotate mới xoay vòng 4 hướng (kèm `Flipped`) theo lựa chọn `Clockwise` / `Counter-clockwise`.
- Phải đạt **0 Error, 0 Warning** khi chạy `cargo build --release` và `flutter analyze`.

## 4. Quy trình Build & Release (BẮT BUỘC)
- **Luật bắt buộc**: Sau khi code hoặc sửa bug xong, Agent BẮT BUỘC gọi trực tiếp 2 script sau:
  1. [build.bat](build.bat) — chạy build `rust_core` release (`rust_core.dll`), `flutter analyze`, `flutter build windows --release`, copy `rust_core.dll`, và đóng gói thành **1 file single standalone `.exe`** tại `publish\Resolution-GMTPC.exe`.
  2. [upload beta.bat](upload%20beta.bat) — tự động upload `publish\Resolution-GMTPC.exe` lên GitHub Release **`beta flutter`** (`beta-flutter`) qua Edge S3 (`uploads.github.com`), trace tốc độ real-time (Mbps). Nếu peak `> 7 Mbps` thì không retry; nếu `<= 7 Mbps` thì retry tối đa 20 lần; lần thứ 21 upload đến khi xong.
  3. Commit local (chỉ push GitHub khi người dùng yêu cầu).
