import 'dart:convert';
import 'dart:ffi';
import 'dart:io';

final class DisplayStateStruct extends Struct {
  @Uint32()
  external int width;

  @Uint32()
  external int height;

  @Uint32()
  external int orientation; // 0 = landscape, 1 = portrait

  @Uint32()
  external int isCustomDpi;

  @Uint32()
  external int dpiPercent;
}

class MonitorInfo {
  final String device;
  final int index;
  final bool isPrimary;

  const MonitorInfo({
    required this.device,
    required this.index,
    required this.isPrimary,
  });
}

class DisplayState {
  final int width;
  final int height;
  final int orientation; // 0=Landscape, 1=Portrait, 2=Landscape Flipped, 3=Portrait Flipped
  final bool isCustomDpi;
  final int dpiPercent;

  const DisplayState({
    required this.width,
    required this.height,
    required this.orientation,
    required this.isCustomDpi,
    required this.dpiPercent,
  });

  bool get isPortrait => orientation == 1 || orientation == 3;
  String get resolutionString => '${width}x$height';
}

enum ApplyStatus {
  success,
  dpiClamped,
  signOutRecommended,
  modeNotFound,
  changeFailed,
  invalidCustomDpi,
  dllUnavailable,
}

class ApplyResult {
  final ApplyStatus status;
  final int appliedDpi;

  const ApplyResult(this.status, this.appliedDpi);
}

typedef _GetResNative = Int32 Function(Pointer<Uint8> buf, IntPtr bufLen);
typedef _GetResDart = int Function(Pointer<Uint8> buf, int bufLen);

typedef _GetStateNative = Int32 Function(Pointer<DisplayStateStruct> out);
typedef _GetStateDart = int Function(Pointer<DisplayStateStruct> out);

typedef _ApplyNative = Int32 Function(
  Uint32 baseW,
  Uint32 baseH,
  Uint32 targetOri,
  Uint32 isCustomDpi,
  Uint32 dpiPercent,
  Pointer<Uint32> outAppliedDpi,
);
typedef _ApplyDart = int Function(
  int baseW,
  int baseH,
  int targetOri,
  int isCustomDpi,
  int dpiPercent,
  Pointer<Uint32> outAppliedDpi,
);

typedef _GetMonitorsNative = Int32 Function(Pointer<Uint8> buf, IntPtr bufLen);
typedef _GetMonitorsDart = int Function(Pointer<Uint8> buf, int bufLen);

typedef _GetResForNative = Int32 Function(
  Pointer<Uint8> deviceUtf8,
  Pointer<Uint8> buf,
  IntPtr bufLen,
);
typedef _GetResForDart = int Function(
  Pointer<Uint8> deviceUtf8,
  Pointer<Uint8> buf,
  int bufLen,
);

typedef _GetStateForNative = Int32 Function(
  Pointer<Uint8> deviceUtf8,
  Pointer<DisplayStateStruct> out,
);
typedef _GetStateForDart = int Function(
  Pointer<Uint8> deviceUtf8,
  Pointer<DisplayStateStruct> out,
);

typedef _ApplyForNative = Int32 Function(
  Pointer<Uint8> deviceUtf8,
  Uint32 baseW,
  Uint32 baseH,
  Uint32 targetOri,
  Uint32 isCustomDpi,
  Uint32 dpiPercent,
  Pointer<Uint32> outAppliedDpi,
);
typedef _ApplyForDart = int Function(
  Pointer<Uint8> deviceUtf8,
  int baseW,
  int baseH,
  int targetOri,
  int isCustomDpi,
  int dpiPercent,
  Pointer<Uint32> outAppliedDpi,
);

typedef _NoArgNative = Int32 Function();
typedef _NoArgDart = int Function();

typedef _SetHotkeyNative = Int32 Function(Uint32 modifiers, Uint32 vk);
typedef _SetHotkeyDart = int Function(int modifiers, int vk);

typedef _MallocNative = Pointer<Void> Function(IntPtr size);
typedef _MallocDart = Pointer<Void> Function(int size);
typedef _FreeNative = Void Function(Pointer<Void> ptr);
typedef _FreeDart = void Function(Pointer<Void> ptr);

class RustDisplayCore {
  DynamicLibrary? _lib;
  _GetResDart? _getRes;
  _GetStateDart? _getState;
  _ApplyDart? _apply;
  _GetMonitorsDart? _getMonitors;
  _GetResForDart? _getResFor;
  _GetStateForDart? _getStateFor;
  _ApplyForDart? _applyFor;
  _NoArgDart? _startHotkey;
  _NoArgDart? _pollHotkey;
  _NoArgDart? _pollRotateHotkey;
  _SetHotkeyDart? _setHotkey;
  _SetHotkeyDart? _setRotateHotkey;

  late final _MallocDart _malloc;
  late final _FreeDart _free;

  bool get isLoaded => _lib != null;

  RustDisplayCore() {
    final crt = DynamicLibrary.open('ucrtbase.dll');
    _malloc = crt.lookupFunction<_MallocNative, _MallocDart>('malloc');
    _free = crt.lookupFunction<_FreeNative, _FreeDart>('free');
    _tryLoadDll();
  }

  void _tryLoadDll() {
    final exeDir = File(Platform.resolvedExecutable).parent.path;
    final candidates = <String>[
      '$exeDir\\rust_core.dll',
      'rust_core.dll',
      'rust_core\\target\\release\\rust_core.dll',
    ];

    for (final path in candidates) {
      if (File(path).existsSync()) {
        try {
          final lib = DynamicLibrary.open(path);
          _getRes = lib.lookupFunction<_GetResNative, _GetResDart>(
            'res_get_supported_resolutions',
          );
          _getState = lib.lookupFunction<_GetStateNative, _GetStateDart>(
            'res_get_current_state',
          );
          _apply = lib.lookupFunction<_ApplyNative, _ApplyDart>(
            'res_apply_settings',
          );
          _getMonitors = lib.lookupFunction<_GetMonitorsNative, _GetMonitorsDart>(
            'res_get_monitors',
          );
          _getResFor = lib.lookupFunction<_GetResForNative, _GetResForDart>(
            'res_get_supported_resolutions_for',
          );
          _getStateFor = lib.lookupFunction<_GetStateForNative, _GetStateForDart>(
            'res_get_current_state_for',
          );
          _applyFor = lib.lookupFunction<_ApplyForNative, _ApplyForDart>(
            'res_apply_settings_for',
          );
          _startHotkey = lib.lookupFunction<_NoArgNative, _NoArgDart>(
            'res_start_hotkey_listener',
          );
          _pollHotkey = lib.lookupFunction<_NoArgNative, _NoArgDart>(
            'res_poll_hotkey',
          );
          _pollRotateHotkey = lib.lookupFunction<_NoArgNative, _NoArgDart>(
            'res_poll_rotate_hotkey',
          );
          _setHotkey = lib.lookupFunction<_SetHotkeyNative, _SetHotkeyDart>(
            'res_set_hotkey',
          );
          _setRotateHotkey = lib.lookupFunction<_SetHotkeyNative, _SetHotkeyDart>(
            'res_set_rotate_hotkey',
          );
          _lib = lib;
          return;
        } catch (_) {
          // Try next candidate
        }
      }
    }
  }

  Pointer<Uint8> _allocCString(String? str) {
    if (str == null || str.isEmpty) return nullptr;
    final bytes = utf8.encode(str);
    final ptr = _malloc(bytes.length + 1).cast<Uint8>();
    final view = ptr.asTypedList(bytes.length + 1);
    view.setAll(0, bytes);
    view[bytes.length] = 0;
    return ptr;
  }

  List<MonitorInfo> getMonitors() {
    final fn = _getMonitors;
    if (fn == null) {
      return const [MonitorInfo(device: '', index: 1, isPrimary: true)];
    }
    const bufSize = 4096;
    final buf = _malloc(bufSize).cast<Uint8>();
    try {
      final written = fn(buf, bufSize);
      if (written <= 0) {
        return const [MonitorInfo(device: '', index: 1, isPrimary: true)];
      }
      final jsonStr = utf8.decode(buf.asTypedList(written));
      final decoded = jsonDecode(jsonStr) as List<dynamic>;
      return decoded.map((e) {
        final m = e as Map<String, dynamic>;
        return MonitorInfo(
          device: m['device'] as String? ?? '',
          index: m['index'] as int? ?? 1,
          isPrimary: m['primary'] as bool? ?? false,
        );
      }).toList(growable: false);
    } finally {
      _free(buf.cast<Void>());
    }
  }

  List<String> getSupportedResolutions({String? device}) {
    final fnFor = _getResFor;
    if (fnFor != null && device != null && device.isNotEmpty) {
      final devPtr = _allocCString(device);
      const bufSize = 8192;
      final buf = _malloc(bufSize).cast<Uint8>();
      try {
        final written = fnFor(devPtr, buf, bufSize);
        if (written > 0) {
          final jsonStr = utf8.decode(buf.asTypedList(written));
          final decoded = jsonDecode(jsonStr) as List<dynamic>;
          return decoded.map((e) => e.toString()).toList(growable: false);
        }
      } finally {
        _free(devPtr.cast<Void>());
        _free(buf.cast<Void>());
      }
    }
    final fn = _getRes;
    if (fn == null) {
      return const [
        '1920x1080',
        '1600x900',
        '1440x900',
        '1366x768',
        '1360x768',
        '1280x800',
        '1152x864',
        '1280x768',
        '1280x720',
        '1024x768',
        '1176x664',
        '800x600',
        '720x576',
        '720x480',
        '640x480',
      ];
    }

    const bufSize = 8192;
    final buf = _malloc(bufSize).cast<Uint8>();
    try {
      final written = fn(buf, bufSize);
      if (written <= 0) {
        return const ['1920x1080', '1600x900', '1366x768'];
      }
      final bytes = buf.asTypedList(written);
      final jsonStr = utf8.decode(bytes);
      final decoded = jsonDecode(jsonStr) as List<dynamic>;
      return decoded.map((e) => e.toString()).toList(growable: false);
    } finally {
      _free(buf.cast<Void>());
    }
  }

  DisplayState getCurrentState({String? device}) {
    final fnFor = _getStateFor;
    if (fnFor != null && device != null && device.isNotEmpty) {
      final devPtr = _allocCString(device);
      final out = _malloc(sizeOf<DisplayStateStruct>()).cast<DisplayStateStruct>();
      try {
        if (fnFor(devPtr, out) == 0) {
          final s = out.ref;
          return DisplayState(
            width: s.width,
            height: s.height,
            orientation: s.orientation % 4,
            isCustomDpi: s.isCustomDpi == 1,
            dpiPercent: s.dpiPercent,
          );
        }
      } finally {
        _free(devPtr.cast<Void>());
        _free(out.cast<Void>());
      }
    }
    final fn = _getState;
    if (fn == null) {
      return const DisplayState(
        width: 1920,
        height: 1080,
        orientation: 0,
        isCustomDpi: false,
        dpiPercent: 100,
      );
    }

    final out = _malloc(sizeOf<DisplayStateStruct>()).cast<DisplayStateStruct>();
    try {
      final rc = fn(out);
      if (rc != 0) {
        return const DisplayState(
          width: 1920,
          height: 1080,
          orientation: 0,
          isCustomDpi: false,
          dpiPercent: 100,
        );
      }
      final s = out.ref;
      return DisplayState(
        width: s.width,
        height: s.height,
        orientation: s.orientation % 4,
        isCustomDpi: s.isCustomDpi == 1,
        dpiPercent: s.dpiPercent,
      );
    } finally {
      _free(out.cast<Void>());
    }
  }

  ApplyResult applySettings({
    String? device,
    required int baseWidth,
    required int baseHeight,
    required bool isPortrait,
    int? orientationOverride,
    required bool isCustomDpi,
    required int dpiPercent,
  }) {
    final fnFor = _applyFor;
    final fn = _apply;
    if (fnFor == null && fn == null) {
      return ApplyResult(ApplyStatus.dllUnavailable, dpiPercent);
    }

    final targetOri = (orientationOverride ?? (isPortrait ? 1 : 0)) % 4;
    final devPtr = (device != null && device.isNotEmpty)
        ? _allocCString(device)
        : nullptr;
    final outDpi = _malloc(sizeOf<Uint32>()).cast<Uint32>();
    outDpi.value = dpiPercent;
    try {
      final rc = fnFor != null
          ? fnFor(
              devPtr,
              baseWidth,
              baseHeight,
              targetOri,
              isCustomDpi ? 1 : 0,
              dpiPercent,
              outDpi,
            )
          : fn!(
              baseWidth,
              baseHeight,
              targetOri,
              isCustomDpi ? 1 : 0,
              dpiPercent,
              outDpi,
            );
      final applied = outDpi.value;
      switch (rc) {
        case 0:
          return ApplyResult(ApplyStatus.success, applied);
        case 1:
          return ApplyResult(ApplyStatus.dpiClamped, applied);
        case 2:
          return ApplyResult(ApplyStatus.signOutRecommended, applied);
        case -1:
          return ApplyResult(ApplyStatus.modeNotFound, applied);
        case -2:
          return ApplyResult(ApplyStatus.changeFailed, applied);
        case -3:
          return ApplyResult(ApplyStatus.invalidCustomDpi, applied);
        default:
          return ApplyResult(ApplyStatus.changeFailed, applied);
      }
    } finally {
      if (devPtr != nullptr) {
        _free(devPtr.cast<Void>());
      }
      _free(outDpi.cast<Void>());
    }
  }

  void startHotkeyListener() {
    _startHotkey?.call();
  }

  void setHotkey(int modifiers, int vk) {
    _setHotkey?.call(modifiers, vk);
  }

  void setRotateHotkey(int modifiers, int vk) {
    _setRotateHotkey?.call(modifiers, vk);
  }

  bool pollHotkey() {
    return (_pollHotkey?.call() ?? 0) == 1;
  }

  int pollRotateHotkey() {
    return _pollRotateHotkey?.call() ?? 0;
  }
}
