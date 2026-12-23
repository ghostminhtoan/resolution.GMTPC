enum AppLang { vi, en }

class AppStrings {
  final AppLang lang;
  const AppStrings(this.lang);

  bool get isVi => lang == AppLang.vi;

  String get appTitle =>
      isVi ? 'Tùy Chỉnh Màn Hình Cao Cấp' : 'Advanced Display Settings';
  String get panelResolution =>
      isVi ? 'PANEL ĐỘ PHÂN GIẢI' : 'RESOLUTION PANEL';
  String get quickInputLabel => isVi
      ? 'Nhập nhanh phím tắt (VD: 1L, 2P, 3l) & Enter:'
      : 'Quick shortcut input (e.g. 1L, 2P, 3l) & Enter:';
  String get quickInputHint => isVi ? 'VD: 1L, 2P...' : 'e.g. 1L, 2P...';
  String get selectResLabel => isVi
      ? 'Hoặc Chọn Bảng Độ phân giải (Chuột):'
      : 'Or Select Resolution List (Mouse):';
  String get orientationLabel =>
      isVi ? 'Chọn Hướng (Orientation):' : 'Select Orientation:';
  String get landscape =>
      isVi ? 'L. Landscape (Ngang)' : 'L. Landscape';
  String get portrait =>
      isVi ? 'P. Portrait (Dọc)' : 'P. Portrait';
  String get panelDpi => isVi ? 'PANEL DPI' : 'DPI PANEL';
  String get standardDpi =>
      isVi ? '1. Mặc định Windows (Standard DPI)' : '1. Windows Standard DPI';
  String get customDpi => isVi
      ? '2. Custom DPI (Tự do/Nhỏ hơn 100%)'
      : '2. Custom DPI (Free / Below 100%)';
  String get applyButton => isVi ? 'Áp dụng (Apply)' : 'Apply Settings';
  String get langTooltip => isVi ? 'Switch to English' : 'Chuyển sang Tiếng Việt';
  String get themeTooltip => isVi ? 'Đổi giao diện Sáng/Tối' : 'Toggle Light/Dark theme';
  String get refreshTooltip => isVi ? 'Làm mới thông số màn hình' : 'Refresh display info';
  String get hotkeyHint =>
      isVi ? 'Phím tắt toàn cục: Ctrl + Alt + R' : 'Global hotkey: Ctrl + Alt + R';
  String get hotkeyTitle =>
      isVi ? 'Phím tắt mở ứng dụng' : 'Global Open Shortcut';
  String get hotkeyTooltip =>
      isVi ? 'Cài đặt phím tắt toàn cục' : 'Configure global shortcut';
  String get hotkeySave => isVi ? 'Lưu' : 'Save';
  String get hotkeyCancel => isVi ? 'Hủy' : 'Cancel';
  String get hotkeyKeyLabel => isVi ? 'Phím chính:' : 'Trigger key:';
  String get hotkeyCurrentLabel => isVi ? 'Hiện tại:' : 'Current:';
  String get hotkeyNeedModifier => isVi
      ? 'Hãy chọn ít nhất 1 phím bổ trợ (Ctrl / Shift / Alt / Win).'
      : 'Please select at least 1 modifier (Ctrl / Shift / Alt / Win).';
  String msgHotkeySaved(String combo) =>
      isVi ? 'Đã lưu phím tắt: $combo' : 'Shortcut saved: $combo';

  String get errSyntaxTitle => isVi ? 'Lỗi Cú Pháp' : 'Syntax Error';
  String get errSyntaxBody => isVi
      ? 'Cú pháp không đúng. Nhập: Số thứ tự + L hoặc P (VD: 1L, 2p).'
      : 'Invalid syntax. Enter: Index + L or P (e.g. 1L, 2p).';
  String errIndexOutOfRange(int idx) => isVi
      ? 'Số thứ tự độ phân giải ($idx) không tồn tại!'
      : 'Resolution index ($idx) does not exist!';
  String get errNoResSelected => isVi
      ? 'Vui lòng chọn một độ phân giải trong danh sách!'
      : 'Please select a resolution from the list!';
  String get errInvalidCustomDpi => isVi
      ? 'Mức DPI Custom không hợp lệ (20-500).'
      : 'Invalid Custom DPI value (20-500).';
  String get errModeNotFound => isVi
      ? 'Không tìm thấy cấu hình hỗ trợ.'
      : 'Supported display mode not found.';
  String get errChangeFailed => isVi
      ? 'Không thể thay đổi độ phân giải màn hình.'
      : 'Failed to change display resolution.';
  String get errDllMissing => isVi
      ? 'Không tìm thấy rust_core.dll!'
      : 'rust_core.dll not found!';
  String msgDpiClamped(int dpi) => isVi
      ? 'Lưu ý: Mức DPI đã được hạ xuống $dpi% vì độ phân giải mới không hỗ trợ mức cao hơn.'
      : 'Note: DPI was lowered to $dpi% because the new resolution does not support higher scaling.';
  String get msgSignOut => isVi
      ? 'Đã áp dụng! Vui lòng SIGN-OUT hoặc khởi động lại để DPI Custom hiển thị đẹp nhất.'
      : 'Applied! Please sign out or restart for Custom DPI to render best.';
  String msgApplied(String res, bool portrait, int dpi) => isVi
      ? 'Đã áp dụng: $res • ${portrait ? "Dọc" : "Ngang"} • DPI $dpi%'
      : 'Applied: $res • ${portrait ? "Portrait" : "Landscape"} • DPI $dpi%';

  // Multi-monitor & Status
  String get panelDisplayMode =>
      isVi ? 'CHẾ ĐỘ MÀN HÌNH' : 'DISPLAY MODE';
  String get singleMonitor => isVi ? 'Đơn màn hình' : 'Single Monitor';
  String get multiMonitor => isVi ? 'Đa màn hình' : 'Multi-Monitor';
  String get selectMonitorLabel =>
      isVi ? 'Chọn màn hình áp dụng:' : 'Select target monitor:';
  String monitorChipLabel(int index, bool primary) {
    if (isVi) {
      return primary ? 'Màn $index (Chính)' : 'Màn $index';
    }
    return primary ? 'Display $index (Primary)' : 'Display $index';
  }
  String get statusPanelTitle =>
      isVi ? 'Trạng thái & Tóm tắt' : 'Status & Summary';
  String statusReady(int monitorIndex, String res, bool portrait, int dpi) =>
      isVi
          ? 'Màn $monitorIndex • $res • ${portrait ? "Dọc" : "Ngang"} • DPI $dpi%'
          : 'Display $monitorIndex • $res • ${portrait ? "Portrait" : "Landscape"} • DPI $dpi%';
  String msgAppliedMonitor(int monitorIndex, String res, bool portrait, int dpi) =>
      isVi
          ? 'Đã áp dụng: Màn $monitorIndex • $res • ${portrait ? "Dọc" : "Ngang"} • DPI $dpi%'
          : 'Applied: Display $monitorIndex • $res • ${portrait ? "Portrait" : "Landscape"} • DPI $dpi%';

  // Close to tray dialog
  String get closeDialogTitle =>
      isVi ? 'Đóng ứng dụng' : 'Close Application';
  String get closeDialogBody => isVi
      ? 'Bạn muốn thu nhỏ ứng dụng xuống khay hệ thống (System Tray) để dùng phím tắt toàn cục, hay thoát hoàn toàn?'
      : 'Would you like to minimize to the System Tray to keep the global hotkey active, or quit completely?';
  String get closeToTrayBtn =>
      isVi ? 'Thu nhỏ xuống khay' : 'Close to Tray';
  String get quitAppBtn => isVi ? 'Thoát hoàn toàn' : 'Quit';
  String get cancelBtn => isVi ? 'Hủy' : 'Cancel';

  // Dual hotkey labels
  String get hotkeyToggleTab =>
      isVi ? 'Ẩn / Hiện App' : 'Toggle Show / Hide';
  String get hotkeyRotateTab =>
      isVi ? 'Xoay màn hình' : 'Rotate Screen';
  String get rotateDirectionLabel =>
      isVi ? 'Chiều xoay:' : 'Rotation direction:';
  String get rotateClockwise =>
      isVi ? 'Theo chiều kim đồng hồ' : 'Clockwise';
  String get rotateCounterClockwise =>
      isVi ? 'Ngược chiều kim đồng hồ' : 'Counter-clockwise';
  String orientationName(int ori) {
    switch (ori % 4) {
      case 1:
        return isVi ? 'Dọc (Portrait)' : 'Portrait';
      case 2:
        return isVi ? 'Ngang đảo ngược (Landscape Flipped)' : 'Landscape (Flipped)';
      case 3:
        return isVi ? 'Dọc đảo ngược (Portrait Flipped)' : 'Portrait (Flipped)';
      default:
        return isVi ? 'Ngang (Landscape)' : 'Landscape';
    }
  }
  String msgRotatedOri(int monitorIndex, int ori) => isVi
      ? 'Đã xoay Màn $monitorIndex sang ${orientationName(ori)}'
      : 'Rotated Display $monitorIndex to ${orientationName(ori)}';

  // Keep / Revert confirmation dialog
  String get keepRevertTitle =>
      isVi ? 'Giữ thay đổi hiển thị?' : 'Keep Display Changes?';
  String get keepRevertBody => isVi
      ? 'Nhấn Enter để giữ lại cài đặt mới, hoặc nhấn Escape để quay về cài đặt cũ.'
      : 'Press Enter to keep the new settings, or press Escape to revert to the previous settings.';
  String get keepBtn => isVi ? 'Giữ lại (Enter)' : 'Keep (Enter)';
  String get revertBtn => isVi ? 'Hoàn tác (Esc)' : 'Revert (Esc)';
  String get msgReverted =>
      isVi ? 'Đã hoàn tác về cài đặt trước đó.' : 'Reverted to previous display settings.';

  // Update Beta
  String get updateBetaTooltip =>
      isVi ? 'Tự động tải & cập nhật bản Beta' : 'Auto-download & install Beta update';
  String get updateBetaBtn => isVi ? 'Update Beta' : 'Update Beta';
  String msgUpdateChecking() =>
      isVi ? 'Đang kiểm tra bản beta flutter...' : 'Checking beta flutter release...';
  String msgUpdateFailed(String err) =>
      isVi ? 'Cập nhật thất bại: $err' : 'Update failed: $err';
}
