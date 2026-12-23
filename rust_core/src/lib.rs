#![allow(non_snake_case)]

use std::collections::HashSet;
use std::ffi::c_void;
use std::ptr;
use std::sync::atomic::{AtomicBool, AtomicU32, Ordering};
use std::thread;
use std::time::Duration;

const DEVMODE_SIZE: usize = 220;
const EDS_RAWMODE: u32 = 2;
const ENUM_CURRENT_SETTINGS: i32 = -1;
const CDS_UPDATEREGISTRY: u32 = 1;
const DISP_CHANGE_SUCCESSFUL: i32 = 0;

const DM_DISPLAYORIENTATION: u32 = 0x0000_0080;
const DM_PELSWIDTH: u32 = 0x0008_0000;
const DM_PELSHEIGHT: u32 = 0x0010_0000;

const SPI_GETLOGICALDPIOVERRIDE: u32 = 0x009E;
const SPI_SETLOGICALDPIOVERRIDE: u32 = 0x009F;
const SPIF_UPDATEINIFILE: u32 = 1;

const HWND_BROADCAST: isize = 0xFFFF;
const WM_SETTINGCHANGE: u32 = 0x001A;
const SMTO_ABORTIFHUNG: u32 = 2;

const HKEY_CURRENT_USER: isize = 0x8000_0001u32 as i32 as isize;
const KEY_READ: u32 = 0x20019;
const KEY_SET_VALUE: u32 = 0x0002;
const REG_DWORD: u32 = 4;

const MOD_ALT: u32 = 0x0001;
const MOD_CONTROL: u32 = 0x0002;
const MOD_NOREPEAT: u32 = 0x4000;
const VK_R: u32 = 0x52;
const WM_HOTKEY: u32 = 0x0312;

#[repr(C)]
struct MSG {
    hwnd: isize,
    message: u32,
    wparam: usize,
    lparam: isize,
    time: u32,
    pt_x: i32,
    pt_y: i32,
}

#[repr(C)]
pub struct DisplayState {
    pub width: u32,
    pub height: u32,
    pub orientation: u32, // 0 = landscape, 1 = portrait
    pub is_custom_dpi: u32,
    pub dpi_percent: u32,
}

const DISPLAY_DEVICE_ATTACHED_TO_DESKTOP: u32 = 0x0000_0001;
const DISPLAY_DEVICE_PRIMARY_DEVICE: u32 = 0x0000_0004;

#[repr(C)]
struct DisplayDeviceW {
    cb: u32,
    device_name: [u16; 32],
    device_string: [u16; 128],
    state_flags: u32,
    device_id: [u16; 128],
    device_key: [u16; 128],
}

#[link(name = "user32")]
extern "system" {
    fn EnumDisplayDevicesW(
        device: *const u16,
        dev_num: u32,
        display_device: *mut DisplayDeviceW,
        flags: u32,
    ) -> i32;
    fn EnumDisplaySettingsW(device_name: *const u16, mode_num: i32, dev_mode: *mut u8) -> i32;
    fn EnumDisplaySettingsExW(
        device_name: *const u16,
        mode_num: i32,
        dev_mode: *mut u8,
        flags: u32,
    ) -> i32;
    fn ChangeDisplaySettingsW(dev_mode: *mut u8, flags: u32) -> i32;
    fn ChangeDisplaySettingsExW(
        device_name: *const u16,
        dev_mode: *mut u8,
        hwnd: isize,
        flags: u32,
        lparam: *mut c_void,
    ) -> i32;
    fn SystemParametersInfoW(
        ui_action: u32,
        ui_param: u32,
        pv_param: *mut c_void,
        f_win_ini: u32,
    ) -> i32;
    fn SendMessageTimeoutW(
        hwnd: isize,
        msg: u32,
        wparam: usize,
        lparam: *const u16,
        flags: u32,
        timeout: u32,
        result: *mut usize,
    ) -> isize;
    fn GetDC(hwnd: isize) -> isize;
    fn ReleaseDC(hwnd: isize, hdc: isize) -> i32;
    fn RegisterHotKey(hwnd: isize, id: i32, modifiers: u32, vk: u32) -> i32;
    fn UnregisterHotKey(hwnd: isize, id: i32) -> i32;
    fn PeekMessageW(msg: *mut MSG, hwnd: isize, min: u32, max: u32, remove: u32) -> i32;
    fn FindWindowW(class_name: *const u16, window_name: *const u16) -> isize;
    fn ShowWindow(hwnd: isize, cmd_show: i32) -> i32;
    fn IsIconic(hwnd: isize) -> i32;
    fn IsWindowVisible(hwnd: isize) -> i32;
    fn SetForegroundWindow(hwnd: isize) -> i32;
}

#[link(name = "gdi32")]
extern "system" {
    fn GetDeviceCaps(hdc: isize, index: i32) -> i32;
}

#[link(name = "advapi32")]
extern "system" {
    fn RegOpenKeyExW(
        hkey: isize,
        subkey: *const u16,
        options: u32,
        sam_desired: u32,
        result: *mut isize,
    ) -> i32;
    fn RegQueryValueExW(
        hkey: isize,
        value_name: *const u16,
        reserved: *mut u32,
        value_type: *mut u32,
        data: *mut u8,
        data_len: *mut u32,
    ) -> i32;
    fn RegSetValueExW(
        hkey: isize,
        value_name: *const u16,
        reserved: u32,
        value_type: u32,
        data: *const u8,
        data_len: u32,
    ) -> i32;
    fn RegDeleteValueW(hkey: isize, value_name: *const u16) -> i32;
    fn RegCloseKey(hkey: isize) -> i32;
}

fn to_wide(s: &str) -> Vec<u16> {
    s.encode_utf16().chain(std::iter::once(0)).collect()
}

fn read_u32(buf: &[u8], offset: usize) -> u32 {
    u32::from_le_bytes([
        buf[offset],
        buf[offset + 1],
        buf[offset + 2],
        buf[offset + 3],
    ])
}

fn write_u16(buf: &mut [u8], offset: usize, val: u16) {
    buf[offset..offset + 2].copy_from_slice(&val.to_le_bytes());
}

fn write_u32(buf: &mut [u8], offset: usize, val: u32) {
    buf[offset..offset + 4].copy_from_slice(&val.to_le_bytes());
}

fn get_hardware_dpi_percent() -> u32 {
    unsafe {
        let hdc = GetDC(0);
        if hdc == 0 {
            return 100;
        }
        let log_pixels_y = GetDeviceCaps(hdc, 90); // LOGPIXELSY
        ReleaseDC(0, hdc);
        if log_pixels_y <= 0 {
            100
        } else {
            ((log_pixels_y as f64 / 96.0) * 100.0).round() as u32
        }
    }
}

fn read_reg_dword(subkey: &str, name: &str) -> Option<u32> {
    let subkey_w = to_wide(subkey);
    let name_w = to_wide(name);
    let mut hkey: isize = 0;
    unsafe {
        if RegOpenKeyExW(HKEY_CURRENT_USER, subkey_w.as_ptr(), 0, KEY_READ, &mut hkey) != 0 {
            return None;
        }
        let mut val: u32 = 0;
        let mut size: u32 = 4;
        let mut vtype: u32 = 0;
        let ok = RegQueryValueExW(
            hkey,
            name_w.as_ptr(),
            ptr::null_mut(),
            &mut vtype,
            (&mut val as *mut u32).cast::<u8>(),
            &mut size,
        );
        RegCloseKey(hkey);
        if ok == 0 && vtype == REG_DWORD {
            Some(val)
        } else {
            None
        }
    }
}

fn write_reg_dword(subkey: &str, name: &str, val: u32) -> bool {
    let subkey_w = to_wide(subkey);
    let name_w = to_wide(name);
    let mut hkey: isize = 0;
    unsafe {
        if RegOpenKeyExW(
            HKEY_CURRENT_USER,
            subkey_w.as_ptr(),
            0,
            KEY_SET_VALUE,
            &mut hkey,
        ) != 0
        {
            return false;
        }
        let ok = RegSetValueExW(
            hkey,
            name_w.as_ptr(),
            0,
            REG_DWORD,
            (&val as *const u32).cast::<u8>(),
            4,
        );
        RegCloseKey(hkey);
        ok == 0
    }
}

fn delete_reg_value(subkey: &str, name: &str) {
    let subkey_w = to_wide(subkey);
    let name_w = to_wide(name);
    let mut hkey: isize = 0;
    unsafe {
        if RegOpenKeyExW(
            HKEY_CURRENT_USER,
            subkey_w.as_ptr(),
            0,
            KEY_SET_VALUE,
            &mut hkey,
        ) == 0
        {
            RegDeleteValueW(hkey, name_w.as_ptr());
            RegCloseKey(hkey);
        }
    }
}

fn get_dpi_level_index(percent: u32) -> i32 {
    const LEVELS: [u32; 12] = [100, 125, 150, 175, 200, 225, 250, 300, 350, 400, 450, 500];
    for (idx, val) in LEVELS.iter().enumerate() {
        if *val == percent {
            return idx as i32;
        }
    }
    0
}

fn broadcast_env_change() {
    let env_w = to_wide("Environment");
    let mut result: usize = 0;
    unsafe {
        SendMessageTimeoutW(
            HWND_BROADCAST,
            WM_SETTINGCHANGE,
            0,
            env_w.as_ptr(),
            SMTO_ABORTIFHUNG,
            500,
            &mut result,
        );
    }
}

fn c_utf8_to_wide_opt(ptr_utf8: *const u8) -> Option<Vec<u16>> {
    if ptr_utf8.is_null() {
        return None;
    }
    unsafe {
        let mut len = 0;
        while *ptr_utf8.add(len) != 0 {
            len += 1;
        }
        if len == 0 {
            return None;
        }
        let slice = std::slice::from_raw_parts(ptr_utf8, len);
        let s = std::str::from_utf8(slice).ok()?;
        Some(to_wide(s))
    }
}

#[no_mangle]
pub extern "C" fn res_get_monitors(buf: *mut u8, buf_len: usize) -> i32 {
    if buf.is_null() || buf_len == 0 {
        return -1;
    }

    let mut json = String::from("[");
    let mut dev_num: u32 = 0;
    let mut count: usize = 0;

    unsafe {
        loop {
            let mut dd: DisplayDeviceW = std::mem::zeroed();
            dd.cb = std::mem::size_of::<DisplayDeviceW>() as u32;
            if EnumDisplayDevicesW(ptr::null(), dev_num, &mut dd, 0) == 0 {
                break;
            }
            if (dd.state_flags & DISPLAY_DEVICE_ATTACHED_TO_DESKTOP) != 0 {
                let end = dd
                    .device_name
                    .iter()
                    .position(|&c| c == 0)
                    .unwrap_or(dd.device_name.len());
                let name = String::from_utf16_lossy(&dd.device_name[..end]);
                let is_primary = (dd.state_flags & DISPLAY_DEVICE_PRIMARY_DEVICE) != 0;
                let escaped = name.replace('\\', "\\\\");
                if count > 0 {
                    json.push(',');
                }
                count += 1;
                json.push_str(&format!(
                    r#"{{"device":"{}","index":{},"primary":{}}}"#,
                    escaped,
                    count,
                    if is_primary { "true" } else { "false" }
                ));
            }
            dev_num += 1;
        }
    }

    if count == 0 {
        json.push_str(r#"{"device":"","index":1,"primary":true}"#);
    }
    json.push(']');

    let bytes = json.as_bytes();
    if bytes.len() >= buf_len {
        return -(bytes.len() as i32);
    }
    unsafe {
        ptr::copy_nonoverlapping(bytes.as_ptr(), buf, bytes.len());
        *buf.add(bytes.len()) = 0;
    }
    bytes.len() as i32
}

#[no_mangle]
pub extern "C" fn res_get_supported_resolutions(buf: *mut u8, buf_len: usize) -> i32 {
    res_get_supported_resolutions_for(ptr::null(), buf, buf_len)
}

#[no_mangle]
pub extern "C" fn res_get_supported_resolutions_for(
    device_name_utf8: *const u8,
    buf: *mut u8,
    buf_len: usize,
) -> i32 {
    if buf.is_null() || buf_len == 0 {
        return -1;
    }

    let device_w = c_utf8_to_wide_opt(device_name_utf8);
    let device_ptr = device_w.as_ref().map_or(ptr::null(), |v| v.as_ptr());

    let mut unique = HashSet::new();
    let mut list: Vec<(u32, u32)> = Vec::new();
    let mut dev_mode = [0u8; DEVMODE_SIZE];
    let mut i: i32 = 0;

    unsafe {
        loop {
            write_u16(&mut dev_mode, 68, DEVMODE_SIZE as u16);
            if EnumDisplaySettingsExW(device_ptr, i, dev_mode.as_mut_ptr(), EDS_RAWMODE) == 0 {
                break;
            }
            let mut w = read_u32(&dev_mode, 172);
            let mut h = read_u32(&dev_mode, 176);
            if w > 0 && h > 0 {
                if w < h {
                    std::mem::swap(&mut w, &mut h);
                }
                if unique.insert((w, h)) {
                    list.push((w, h));
                }
            }
            i += 1;
        }
    }

    if list.is_empty() {
        list = vec![(1920, 1080), (1600, 900), (1366, 768)];
    }

    list.sort_by(|a, b| {
        let area_a = (a.0 as u64) * (a.1 as u64);
        let area_b = (b.0 as u64) * (b.1 as u64);
        area_b.cmp(&area_a).then_with(|| b.0.cmp(&a.0))
    });

    let mut json = String::from("[");
    for (idx, (w, h)) in list.iter().enumerate() {
        if idx > 0 {
            json.push(',');
        }
        json.push('"');
        json.push_str(&format!("{}x{}", w, h));
        json.push('"');
    }
    json.push(']');

    let bytes = json.as_bytes();
    if bytes.len() >= buf_len {
        return -(bytes.len() as i32);
    }
    unsafe {
        ptr::copy_nonoverlapping(bytes.as_ptr(), buf, bytes.len());
        *buf.add(bytes.len()) = 0;
    }
    bytes.len() as i32
}

#[no_mangle]
pub extern "C" fn res_get_current_state(out_state: *mut DisplayState) -> i32 {
    res_get_current_state_for(ptr::null(), out_state)
}

#[no_mangle]
pub extern "C" fn res_get_current_state_for(
    device_name_utf8: *const u8,
    out_state: *mut DisplayState,
) -> i32 {
    if out_state.is_null() {
        return -1;
    }
    let device_w = c_utf8_to_wide_opt(device_name_utf8);
    let device_ptr = device_w.as_ref().map_or(ptr::null(), |v| v.as_ptr());

    let mut dev_mode = [0u8; DEVMODE_SIZE];
    write_u16(&mut dev_mode, 68, DEVMODE_SIZE as u16);

    unsafe {
        if EnumDisplaySettingsW(device_ptr, ENUM_CURRENT_SETTINGS, dev_mode.as_mut_ptr()) == 0 {
            return -2;
        }
    }

    let current_ori = read_u32(&dev_mode, 84);
    let mut w = read_u32(&dev_mode, 172);
    let mut h = read_u32(&dev_mode, 176);
    let is_portrait = current_ori == 1 || current_ori == 3;
    if is_portrait {
        std::mem::swap(&mut w, &mut h);
    }

    let desktop_key = r"Control Panel\Desktop";
    let is_custom = read_reg_dword(desktop_key, "Win8DpiScaling").unwrap_or(0) == 1;
    let dpi_percent = if is_custom {
        read_reg_dword(desktop_key, "LogPixels")
            .map(|lp| ((lp as f64 / 96.0) * 100.0).round() as u32)
            .unwrap_or_else(get_hardware_dpi_percent)
    } else {
        get_hardware_dpi_percent()
    };

    unsafe {
        (*out_state) = DisplayState {
            width: w,
            height: h,
            orientation: current_ori % 4,
            is_custom_dpi: if is_custom { 1 } else { 0 },
            dpi_percent,
        };
    }
    0
}

#[no_mangle]
pub extern "C" fn res_apply_settings(
    base_w: u32,
    base_h: u32,
    target_ori: u32,
    is_custom_dpi: u32,
    dpi_percent: u32,
    out_applied_dpi: *mut u32,
) -> i32 {
    res_apply_settings_for(
        ptr::null(),
        base_w,
        base_h,
        target_ori,
        is_custom_dpi,
        dpi_percent,
        out_applied_dpi,
    )
}

#[no_mangle]
pub extern "C" fn res_apply_settings_for(
    device_name_utf8: *const u8,
    base_w: u32,
    base_h: u32,
    target_ori: u32,
    is_custom_dpi: u32,
    dpi_percent: u32,
    out_applied_dpi: *mut u32,
) -> i32 {
    if is_custom_dpi == 1 && !(20..=500).contains(&dpi_percent) {
        return -3;
    }

    let device_w = c_utf8_to_wide_opt(device_name_utf8);
    let device_ptr = device_w.as_ref().map_or(ptr::null(), |v| v.as_ptr());

    let mut dev_mode = [0u8; DEVMODE_SIZE];
    let mut best_index: i32 = -1;
    let mut best_freq: u32 = 0;
    let mut best_bits: u32 = 0;
    let mut i: i32 = 0;

    unsafe {
        loop {
            write_u16(&mut dev_mode, 68, DEVMODE_SIZE as u16);
            if EnumDisplaySettingsExW(device_ptr, i, dev_mode.as_mut_ptr(), EDS_RAWMODE) == 0 {
                break;
            }
            let mut w = read_u32(&dev_mode, 172);
            let mut h = read_u32(&dev_mode, 176);
            let bits = read_u32(&dev_mode, 168);
            let freq = read_u32(&dev_mode, 184);

            if w < h {
                std::mem::swap(&mut w, &mut h);
            }
            if w == base_w && h == base_h {
                if bits > best_bits || (bits == best_bits && freq > best_freq) {
                    best_bits = bits;
                    best_freq = freq;
                    best_index = i;
                }
            }
            i += 1;
        }
    }

    if best_index == -1 {
        return -1;
    }

    let mut final_dev_mode = [0u8; DEVMODE_SIZE];
    write_u16(&mut final_dev_mode, 68, DEVMODE_SIZE as u16);
    unsafe {
        EnumDisplaySettingsExW(
            device_ptr,
            best_index,
            final_dev_mode.as_mut_ptr(),
            EDS_RAWMODE,
        );
    }

    let current_fields = read_u32(&final_dev_mode, 72);
    write_u32(
        &mut final_dev_mode,
        72,
        current_fields | DM_DISPLAYORIENTATION | DM_PELSWIDTH | DM_PELSHEIGHT,
    );

    let ori = target_ori % 4;
    if ori == 1 || ori == 3 {
        write_u32(&mut final_dev_mode, 84, ori);
        write_u32(&mut final_dev_mode, 172, base_h);
        write_u32(&mut final_dev_mode, 176, base_w);
    } else {
        write_u32(&mut final_dev_mode, 84, ori);
        write_u32(&mut final_dev_mode, 172, base_w);
        write_u32(&mut final_dev_mode, 176, base_h);
    }

    let status = unsafe {
        if device_ptr.is_null() {
            ChangeDisplaySettingsW(final_dev_mode.as_mut_ptr(), CDS_UPDATEREGISTRY)
        } else {
            ChangeDisplaySettingsExW(
                device_ptr,
                final_dev_mode.as_mut_ptr(),
                0,
                CDS_UPDATEREGISTRY,
                ptr::null_mut(),
            )
        }
    };
    if status != DISP_CHANGE_SUCCESSFUL {
        return -2;
    }

    thread::sleep(Duration::from_millis(200));

    let desktop_key = r"Control Panel\Desktop";
    let base_h_landscape = base_w.min(base_h);
    let mut target_dpi = dpi_percent;
    let mut result_code = 0;

    if is_custom_dpi == 0 {
        let mut max_valid_dpi = (base_h_landscape / 150) * 25;
        if max_valid_dpi < 100 {
            max_valid_dpi = 100;
        }
        if target_dpi > max_valid_dpi {
            target_dpi = max_valid_dpi;
            result_code = 1;
        }

        write_reg_dword(desktop_key, "Win8DpiScaling", 0);
        delete_reg_value(desktop_key, "LogPixels");

        let current_dpi = get_hardware_dpi_percent();
        if target_dpi != current_dpi {
            let mut rel_index: i32 = 0;
            unsafe {
                SystemParametersInfoW(
                    SPI_GETLOGICALDPIOVERRIDE,
                    0,
                    (&mut rel_index as *mut i32).cast::<c_void>(),
                    0,
                );
                let step_diff = get_dpi_level_index(target_dpi) - get_dpi_level_index(current_dpi);
                let target_rel_index = rel_index + step_diff;
                SystemParametersInfoW(
                    SPI_SETLOGICALDPIOVERRIDE,
                    target_rel_index as u32,
                    ptr::null_mut(),
                    SPIF_UPDATEINIFILE,
                );
            }
        }
    } else {
        let log_pixels = (96.0 * (target_dpi as f64 / 100.0)).round() as u32;
        write_reg_dword(desktop_key, "Win8DpiScaling", 1);
        write_reg_dword(desktop_key, "LogPixels", log_pixels);
        result_code = 2;
    }

    if !out_applied_dpi.is_null() {
        unsafe {
            *out_applied_dpi = target_dpi;
        }
    }

    broadcast_env_change();

    if is_custom_dpi == 1 || target_dpi < 100 {
        result_code = 2;
    }

    result_code
}

static HOTKEY_TRIGGERED: AtomicBool = AtomicBool::new(false);
static HOTKEY_ROTATE_COUNT: AtomicU32 = AtomicU32::new(0);
static HOTKEY_STARTED: AtomicBool = AtomicBool::new(false);
static HOTKEY_UPDATE_PENDING: AtomicBool = AtomicBool::new(false);

const VK_E: u32 = 0x45;
static HOTKEY_MODS: AtomicU32 = AtomicU32::new(MOD_CONTROL | MOD_ALT);
static HOTKEY_VK: AtomicU32 = AtomicU32::new(VK_E);
static ROTATE_HOTKEY_MODS: AtomicU32 = AtomicU32::new(MOD_CONTROL | MOD_ALT);
static ROTATE_HOTKEY_VK: AtomicU32 = AtomicU32::new(VK_R);

const SW_HIDE: i32 = 0;
const SW_RESTORE: i32 = 9;
const SW_SHOW: i32 = 5;

fn toggle_app_visibility_internal() -> i32 {
    let title = to_wide("Tùy Chỉnh Màn Hình Cao Cấp");
    unsafe {
        let hwnd = FindWindowW(ptr::null(), title.as_ptr());
        if hwnd == 0 {
            return 0;
        }
        let visible = IsWindowVisible(hwnd) != 0 && IsIconic(hwnd) == 0;
        if visible {
            ShowWindow(hwnd, SW_HIDE);
            0
        } else {
            if IsIconic(hwnd) != 0 {
                ShowWindow(hwnd, SW_RESTORE);
            } else {
                ShowWindow(hwnd, SW_SHOW);
            }
            SetForegroundWindow(hwnd);
            1
        }
    }
}

fn bring_app_to_front_internal() -> i32 {
    let title = to_wide("Tùy Chỉnh Màn Hình Cao Cấp");
    unsafe {
        let hwnd = FindWindowW(ptr::null(), title.as_ptr());
        if hwnd == 0 {
            return 0;
        }
        if IsIconic(hwnd) != 0 {
            ShowWindow(hwnd, SW_RESTORE);
        } else {
            ShowWindow(hwnd, SW_SHOW);
        }
        SetForegroundWindow(hwnd);
        1
    }
}

#[no_mangle]
pub extern "C" fn res_bring_window_to_front() -> i32 {
    bring_app_to_front_internal()
}

#[no_mangle]
pub extern "C" fn res_set_hotkey(modifiers: u32, vk: u32) -> i32 {
    HOTKEY_MODS.store(modifiers, Ordering::SeqCst);
    HOTKEY_VK.store(vk, Ordering::SeqCst);
    HOTKEY_UPDATE_PENDING.store(true, Ordering::SeqCst);
    if !HOTKEY_STARTED.load(Ordering::SeqCst) {
        return res_start_hotkey_listener();
    }
    1
}

#[no_mangle]
pub extern "C" fn res_set_rotate_hotkey(modifiers: u32, vk: u32) -> i32 {
    ROTATE_HOTKEY_MODS.store(modifiers, Ordering::SeqCst);
    ROTATE_HOTKEY_VK.store(vk, Ordering::SeqCst);
    HOTKEY_UPDATE_PENDING.store(true, Ordering::SeqCst);
    if !HOTKEY_STARTED.load(Ordering::SeqCst) {
        return res_start_hotkey_listener();
    }
    1
}

#[no_mangle]
pub extern "C" fn res_start_hotkey_listener() -> i32 {
    if HOTKEY_STARTED.swap(true, Ordering::SeqCst) {
        return 0;
    }
    thread::spawn(|| unsafe {
        let register_all = || {
            UnregisterHotKey(0, 1);
            UnregisterHotKey(0, 2);
            let mods1 = HOTKEY_MODS.load(Ordering::SeqCst) | MOD_NOREPEAT;
            let vk1 = HOTKEY_VK.load(Ordering::SeqCst);
            RegisterHotKey(0, 1, mods1, vk1);

            // Do NOT set MOD_NOREPEAT on rotate so consecutive presses while holding Ctrl+Alt work seamlessly
            let mods2 = ROTATE_HOTKEY_MODS.load(Ordering::SeqCst);
            let vk2 = ROTATE_HOTKEY_VK.load(Ordering::SeqCst);
            RegisterHotKey(0, 2, mods2, vk2);
        };

        register_all();

        let mut msg = MSG {
            hwnd: 0,
            message: 0,
            wparam: 0,
            lparam: 0,
            time: 0,
            pt_x: 0,
            pt_y: 0,
        };
        loop {
            if HOTKEY_UPDATE_PENDING.swap(false, Ordering::SeqCst) {
                register_all();
            }
            while PeekMessageW(&mut msg, 0, 0, 0, 1) != 0 {
                if msg.message == WM_HOTKEY {
                    if msg.wparam == 1 {
                        let shown = toggle_app_visibility_internal();
                        if shown == 1 {
                            HOTKEY_TRIGGERED.store(true, Ordering::SeqCst);
                        }
                    } else if msg.wparam == 2 {
                        HOTKEY_ROTATE_COUNT.fetch_add(1, Ordering::SeqCst);
                    }
                }
            }
            thread::sleep(Duration::from_millis(60));
        }
        #[allow(unreachable_code)]
        {
            UnregisterHotKey(0, 1);
            UnregisterHotKey(0, 2);
        }
    });
    1
}

#[no_mangle]
pub extern "C" fn res_poll_hotkey() -> i32 {
    if HOTKEY_TRIGGERED.swap(false, Ordering::SeqCst) {
        1
    } else {
        0
    }
}

#[no_mangle]
pub extern "C" fn res_poll_rotate_hotkey() -> i32 {
    HOTKEY_ROTATE_COUNT.swap(0, Ordering::SeqCst) as i32
}
