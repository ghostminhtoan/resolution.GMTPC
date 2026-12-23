import 'dart:convert';
import 'dart:io';

class HotkeyOption {
  final String label;
  final int vk;
  const HotkeyOption(this.label, this.vk);
}

class HotkeyConfig {
  final bool ctrl;
  final bool shift;
  final bool alt;
  final bool win;
  final int vk;

  const HotkeyConfig({
    this.ctrl = true,
    this.shift = false,
    this.alt = true,
    this.win = false,
    this.vk = 0x45, // E
  });

  static const defaultToggle = HotkeyConfig(ctrl: true, alt: true, vk: 0x45); // Ctrl+Alt+E
  static const defaultRotate = HotkeyConfig(ctrl: true, alt: true, vk: 0x52); // Ctrl+Alt+R

  // Win32 MOD_* flags
  int get modifiers {
    var m = 0;
    if (alt) m |= 0x0001;
    if (ctrl) m |= 0x0002;
    if (shift) m |= 0x0004;
    if (win) m |= 0x0008;
    return m;
  }

  String get keyLabel {
    for (final opt in availableKeys) {
      if (opt.vk == vk) return opt.label;
    }
    return 'E';
  }

  String format() {
    final parts = <String>[];
    if (ctrl) parts.add('Ctrl');
    if (shift) parts.add('Shift');
    if (alt) parts.add('Alt');
    if (win) parts.add('Win');
    parts.add(keyLabel);
    return parts.join(' + ');
  }

  Map<String, dynamic> toJson() => {
        'ctrl': ctrl,
        'shift': shift,
        'alt': alt,
        'win': win,
        'vk': vk,
      };

  static HotkeyConfig fromJson(Map<String, dynamic> json, HotkeyConfig fallback) {
    return HotkeyConfig(
      ctrl: json['ctrl'] as bool? ?? fallback.ctrl,
      shift: json['shift'] as bool? ?? fallback.shift,
      alt: json['alt'] as bool? ?? fallback.alt,
      win: json['win'] as bool? ?? fallback.win,
      vk: json['vk'] as int? ?? fallback.vk,
    );
  }

  static const List<HotkeyOption> availableKeys = [
    // Digits 0-9
    HotkeyOption('0', 0x30),
    HotkeyOption('1', 0x31),
    HotkeyOption('2', 0x32),
    HotkeyOption('3', 0x33),
    HotkeyOption('4', 0x34),
    HotkeyOption('5', 0x35),
    HotkeyOption('6', 0x36),
    HotkeyOption('7', 0x37),
    HotkeyOption('8', 0x38),
    HotkeyOption('9', 0x39),
    // Letters A-Z
    HotkeyOption('A', 0x41),
    HotkeyOption('B', 0x42),
    HotkeyOption('C', 0x43),
    HotkeyOption('D', 0x44),
    HotkeyOption('E', 0x45),
    HotkeyOption('F', 0x46),
    HotkeyOption('G', 0x47),
    HotkeyOption('H', 0x48),
    HotkeyOption('I', 0x49),
    HotkeyOption('J', 0x4A),
    HotkeyOption('K', 0x4B),
    HotkeyOption('L', 0x4C),
    HotkeyOption('M', 0x4D),
    HotkeyOption('N', 0x4E),
    HotkeyOption('O', 0x4F),
    HotkeyOption('P', 0x50),
    HotkeyOption('Q', 0x51),
    HotkeyOption('R', 0x52),
    HotkeyOption('S', 0x53),
    HotkeyOption('T', 0x54),
    HotkeyOption('U', 0x55),
    HotkeyOption('V', 0x56),
    HotkeyOption('W', 0x57),
    HotkeyOption('X', 0x58),
    HotkeyOption('Y', 0x59),
    HotkeyOption('Z', 0x5A),
    // Punctuation
    HotkeyOption(';', 0xBA),
    HotkeyOption('=', 0xBB),
    HotkeyOption(',', 0xBC),
    HotkeyOption('-', 0xBD),
    HotkeyOption('.', 0xBE),
    HotkeyOption('/', 0xBF),
    HotkeyOption('`', 0xC0),
    HotkeyOption('[', 0xDB),
    HotkeyOption('\\', 0xDC),
    HotkeyOption(']', 0xDD),
    HotkeyOption("'", 0xDE),
    // Navigation & Edit keys
    HotkeyOption('Insert', 0x2D),
    HotkeyOption('Delete', 0x2E),
    HotkeyOption('Home', 0x24),
    HotkeyOption('End', 0x23),
    HotkeyOption('Page Up', 0x21),
    HotkeyOption('Page Down', 0x22),
  ];
}

class HotkeySettings {
  final HotkeyConfig toggle;
  final HotkeyConfig rotate;
  final bool rotateClockwise;

  const HotkeySettings({
    this.toggle = HotkeyConfig.defaultToggle,
    this.rotate = HotkeyConfig.defaultRotate,
    this.rotateClockwise = true,
  });

  static File _configFile() {
    final appData = Platform.environment['APPDATA'];
    if (appData != null && appData.isNotEmpty) {
      return File('$appData\\resolution_gmtpc\\settings.json');
    }
    final exeDir = File(Platform.resolvedExecutable).parent.path;
    return File('$exeDir\\settings.json');
  }

  static HotkeySettings load() {
    try {
      final file = _configFile();
      if (!file.existsSync()) return const HotkeySettings();
      final map = jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
      final toggleMap = map['toggle'] as Map<String, dynamic>?;
      final rotateMap = map['rotate'] as Map<String, dynamic>?;
      return HotkeySettings(
        toggle: toggleMap != null
            ? HotkeyConfig.fromJson(toggleMap, HotkeyConfig.defaultToggle)
            : HotkeyConfig.defaultToggle,
        rotate: rotateMap != null
            ? HotkeyConfig.fromJson(rotateMap, HotkeyConfig.defaultRotate)
            : HotkeyConfig.defaultRotate,
        rotateClockwise: map['rotateClockwise'] as bool? ?? true,
      );
    } catch (_) {
      return const HotkeySettings();
    }
  }

  void save() {
    try {
      final file = _configFile();
      file.parent.createSync(recursive: true);
      file.writeAsStringSync(jsonEncode({
        'toggle': toggle.toJson(),
        'rotate': rotate.toJson(),
        'rotateClockwise': rotateClockwise,
      }));
    } catch (_) {
      // Ignore write errors
    }
  }
}
