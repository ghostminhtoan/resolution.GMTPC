import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'app_l10n.dart';
import 'app_theme.dart';
import 'beta_updater.dart';
import 'hotkey_config.dart';
import 'rust_bridge.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const ResolutionApp());
}

class ResolutionApp extends StatefulWidget {
  const ResolutionApp({super.key});

  @override
  State<ResolutionApp> createState() => _ResolutionAppState();
}

class _ResolutionAppState extends State<ResolutionApp> {
  bool _isDark = false;
  AppLang _lang = AppLang.vi;

  @override
  Widget build(BuildContext context) {
    final palette = _isDark ? AppPalette.dark : AppPalette.light;
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: AppStrings(_lang).appTitle,
      theme: ThemeData(
        brightness: _isDark ? Brightness.dark : Brightness.light,
        fontFamily: 'Segoe UI',
        scaffoldBackgroundColor: palette.bgTop,
        useMaterial3: true,
      ),
      home: ResolutionHomePage(
        palette: palette,
        strings: AppStrings(_lang),
        onToggleTheme: () => setState(() => _isDark = !_isDark),
        onToggleLang: () => setState(
          () => _lang = _lang == AppLang.vi ? AppLang.en : AppLang.vi,
        ),
      ),
    );
  }
}

class ResolutionHomePage extends StatefulWidget {
  final AppPalette palette;
  final AppStrings strings;
  final VoidCallback onToggleTheme;
  final VoidCallback onToggleLang;

  const ResolutionHomePage({
    super.key,
    required this.palette,
    required this.strings,
    required this.onToggleTheme,
    required this.onToggleLang,
  });

  @override
  State<ResolutionHomePage> createState() => _ResolutionHomePageState();
}

class _ResolutionHomePageState extends State<ResolutionHomePage> {
  static const _windowChannel = MethodChannel('resolution_gmtpc/window');

  final _core = RustDisplayCore();
  final _quickCtrl = TextEditingController();
  final _quickFocusNode = FocusNode();
  final _customDpiCtrl = TextEditingController(text: '80');
  final _scrollCtrl = ScrollController();

  HotkeySettings _hotkeys = HotkeySettings.load();
  List<MonitorInfo> _monitors = const [
    MonitorInfo(device: '', index: 1, isPrimary: true),
  ];
  bool _isMultiMonitor = false;
  int _selectedMonitorIdx = 0;

  List<String> _resolutions = [];
  int _selectedResIndex = 0;
  bool _isPortrait = false;
  bool _isCustomDpi = false;
  List<int> _stdDpiList = [100];
  int _selectedStdDpi = 100;

  String? _statusMessage;
  bool _statusIsError = false;
  bool _closeDialogOpen = false;
  bool _isUpdatingBeta = false;
  Timer? _hotkeyTimer;

  MonitorInfo get _activeMonitor =>
      _monitors.isNotEmpty ? _monitors[_selectedMonitorIdx] : const MonitorInfo(device: '', index: 1, isPrimary: true);

  @override
  void initState() {
    super.initState();
    _loadMonitorsAndState();
    _core.setHotkey(_hotkeys.toggle.modifiers, _hotkeys.toggle.vk);
    _core.setRotateHotkey(_hotkeys.rotate.modifiers, _hotkeys.rotate.vk);
    _hotkeyTimer = Timer.periodic(const Duration(milliseconds: 120), (_) {
      if (_core.pollHotkey()) {
        _loadMonitorsAndState();
        _focusQuickInput();
      }
      final rotateSteps = _core.pollRotateHotkey();
      if (rotateSteps > 0) {
        _rotateActiveMonitor(rotateSteps);
      }
    });

    _windowChannel.setMethodCallHandler((call) async {
      if (call.method == 'onCloseRequested') {
        await _showClosePrompt();
      } else if (call.method == 'onRestored') {
        _loadMonitorsAndState();
        _focusQuickInput();
      }
    });

    WidgetsBinding.instance.addPostFrameCallback((_) => _focusQuickInput());
  }

  void _focusQuickInput() {
    if (!mounted) return;
    _quickFocusNode.requestFocus();
  }

  @override
  void dispose() {
    _hotkeyTimer?.cancel();
    _quickCtrl.dispose();
    _quickFocusNode.dispose();
    _customDpiCtrl.dispose();
    _scrollCtrl.dispose();
    super.dispose();
  }

  void _loadMonitorsAndState({int? monitorIdx}) {
    final monitors = _core.getMonitors();
    final nextIdx = (monitorIdx != null && monitorIdx < monitors.length)
        ? monitorIdx
        : (_selectedMonitorIdx < monitors.length ? _selectedMonitorIdx : 0);
    final isMulti = monitors.length > 1 ? _isMultiMonitor : false;
    final targetDevice = isMulti ? monitors[nextIdx].device : null;

    final resList = _core.getSupportedResolutions(device: targetDevice);
    final state = _core.getCurrentState(device: targetDevice);

    final currentResStr = state.resolutionString;
    var chosenIdx = resList.indexOf(currentResStr);
    if (chosenIdx < 0) chosenIdx = 0;

    final dpiList = _computeStdDpiList(resList[chosenIdx]);
    var chosenStd = state.dpiPercent;
    if (!dpiList.contains(chosenStd)) {
      chosenStd = dpiList.first;
    }

    setState(() {
      _monitors = monitors;
      _selectedMonitorIdx = nextIdx;
      _isMultiMonitor = isMulti;
      _resolutions = resList;
      _selectedResIndex = chosenIdx;
      _isPortrait = state.isPortrait;
      _isCustomDpi = state.isCustomDpi;
      _stdDpiList = dpiList;
      _selectedStdDpi = chosenStd;
      _customDpiCtrl.text = state.isCustomDpi ? '${state.dpiPercent}' : '80';
      _statusMessage = null;
      _statusIsError = false;
    });
  }

  List<int> _computeStdDpiList(String resStr) {
    final parts = resStr.split('x');
    if (parts.length != 2) return [100];
    final w = int.tryParse(parts[0]) ?? 1920;
    final h = int.tryParse(parts[1]) ?? 1080;
    final minDim = math.min(w, h);
    var maxDpi = (minDim ~/ 150) * 25;
    if (maxDpi < 100) maxDpi = 100;

    final list = <int>[];
    for (var d = 100; d <= maxDpi; d += 25) {
      list.add(d);
    }
    return list;
  }

  void _onSelectResolution(int index) {
    final newDpiList = _computeStdDpiList(_resolutions[index]);
    var nextStd = _selectedStdDpi;
    if (!newDpiList.contains(nextStd)) {
      nextStd = newDpiList.last;
    }
    setState(() {
      _selectedResIndex = index;
      _stdDpiList = newDpiList;
      _selectedStdDpi = nextStd;
      _quickCtrl.clear();
    });
  }

  void _showStatus(String msg, {bool isError = false}) {
    setState(() {
      _statusMessage = msg;
      _statusIsError = isError;
    });
  }

  void _rotateActiveMonitor(int steps) {
    final s = widget.strings;
    final device = _isMultiMonitor ? _activeMonitor.device : null;
    final monitorIndex = _isMultiMonitor ? _activeMonitor.index : 1;
    final current = _core.getCurrentState(device: device);
    // Win32 dmDisplayOrientation: 0=Landscape, 1=Portrait, 2=Landscape Flipped, 3=Portrait Flipped
    // Clockwise 90°: 0 -> 3 -> 2 -> 1 -> 0
    // Counter-clockwise 90°: 0 -> 1 -> 2 -> 3 -> 0
    final delta = _hotkeys.rotateClockwise ? -steps : steps;
    final nextOri = ((current.orientation + delta) % 4 + 4) % 4;
    final nextPortrait = nextOri == 1 || nextOri == 3;

    final result = _core.applySettings(
      device: device,
      baseWidth: current.width,
      baseHeight: current.height,
      isPortrait: nextPortrait,
      orientationOverride: nextOri,
      isCustomDpi: current.isCustomDpi,
      dpiPercent: current.dpiPercent,
    );

    if (result.status == ApplyStatus.success ||
        result.status == ApplyStatus.dpiClamped ||
        result.status == ApplyStatus.signOutRecommended) {
      setState(() => _isPortrait = nextPortrait);
      _showStatus(s.msgRotatedOri(monitorIndex, nextOri));
    } else {
      _showStatus(s.errChangeFailed, isError: true);
    }
    _focusQuickInput();
  }

  Future<void> _applySettings() async {
    final s = widget.strings;
    final quick = _quickCtrl.text.trim();

    String targetResStr;
    bool targetPortrait;

    if (quick.isNotEmpty) {
      final match = RegExp(r'^(\d+)\s*([lpLP])$').firstMatch(quick);
      if (match == null) {
        _showStatus(s.errSyntaxBody, isError: true);
        _focusQuickInput();
        return;
      }
      final idx = int.tryParse(match.group(1)!) ?? 0;
      if (idx < 1 || idx > _resolutions.length) {
        _showStatus(s.errIndexOutOfRange(idx), isError: true);
        _focusQuickInput();
        return;
      }
      targetResStr = _resolutions[idx - 1];
      targetPortrait = match.group(2)!.toLowerCase() == 'p';
      setState(() {
        _selectedResIndex = idx - 1;
        _isPortrait = targetPortrait;
      });
    } else {
      if (_resolutions.isEmpty) {
        _showStatus(s.errNoResSelected, isError: true);
        _focusQuickInput();
        return;
      }
      targetResStr = _resolutions[_selectedResIndex];
      targetPortrait = _isPortrait;
    }

    final parts = targetResStr.split('x');
    if (parts.length != 2) {
      _focusQuickInput();
      return;
    }
    final baseW = int.tryParse(parts[0]) ?? 1920;
    final baseH = int.tryParse(parts[1]) ?? 1080;

    int targetDpi;
    if (!_isCustomDpi) {
      targetDpi = _selectedStdDpi;
    } else {
      final parsed = int.tryParse(_customDpiCtrl.text.trim());
      if (parsed == null || parsed < 20 || parsed > 500) {
        _showStatus(s.errInvalidCustomDpi, isError: true);
        _focusQuickInput();
        return;
      }
      targetDpi = parsed;
    }

    final device = _isMultiMonitor ? _activeMonitor.device : null;
    final monitorIndex = _isMultiMonitor ? _activeMonitor.index : 1;
    final previous = _core.getCurrentState(device: device);

    final result = _core.applySettings(
      device: device,
      baseWidth: baseW,
      baseHeight: baseH,
      isPortrait: targetPortrait,
      isCustomDpi: _isCustomDpi,
      dpiPercent: targetDpi,
    );

    switch (result.status) {
      case ApplyStatus.success:
        _showStatus(
          s.msgAppliedMonitor(monitorIndex, targetResStr, targetPortrait, result.appliedDpi),
        );
      case ApplyStatus.dpiClamped:
        _showStatus(s.msgDpiClamped(result.appliedDpi));
      case ApplyStatus.signOutRecommended:
        _showStatus(s.msgSignOut);
      case ApplyStatus.modeNotFound:
        _showStatus(s.errModeNotFound, isError: true);
        _focusQuickInput();
        return;
      case ApplyStatus.changeFailed:
        _showStatus(s.errChangeFailed, isError: true);
        _focusQuickInput();
        return;
      case ApplyStatus.invalidCustomDpi:
        _showStatus(s.errInvalidCustomDpi, isError: true);
        _focusQuickInput();
        return;
      case ApplyStatus.dllUnavailable:
        _showStatus(s.errDllMissing, isError: true);
        _focusQuickInput();
        return;
    }

    final keep = await _showKeepRevertDialog();
    if (!keep) {
      _core.applySettings(
        device: device,
        baseWidth: previous.width,
        baseHeight: previous.height,
        isPortrait: previous.isPortrait,
        orientationOverride: previous.orientation,
        isCustomDpi: previous.isCustomDpi,
        dpiPercent: previous.dpiPercent,
      );
      _loadMonitorsAndState();
      _showStatus(s.msgReverted);
    }
    _focusQuickInput();
  }

  Future<bool> _showKeepRevertDialog() async {
    if (!mounted) return true;
    final p = widget.palette;
    final s = widget.strings;
    final dialogFocus = FocusNode();

    final result = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => KeyboardListener(
        focusNode: dialogFocus,
        autofocus: true,
        onKeyEvent: (event) {
          if (event is KeyDownEvent) {
            if (event.logicalKey == LogicalKeyboardKey.enter ||
                event.logicalKey == LogicalKeyboardKey.numpadEnter) {
              Navigator.of(ctx).pop(true);
            } else if (event.logicalKey == LogicalKeyboardKey.escape) {
              Navigator.of(ctx).pop(false);
            }
          }
        },
        child: AlertDialog(
          backgroundColor: p.cardBg,
          title: Text(
            s.keepRevertTitle,
            style: TextStyle(
              color: p.textPrimary,
              fontSize: 16,
              fontWeight: FontWeight.w700,
            ),
          ),
          content: Text(
            s.keepRevertBody,
            style: TextStyle(color: p.textSecondary, fontSize: 13.5),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: Text(
                s.revertBtn,
                style: const TextStyle(color: Color(0xFFEF4444)),
              ),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: p.radioActive,
                foregroundColor: Colors.white,
              ),
              onPressed: () => Navigator.of(ctx).pop(true),
              child: Text(s.keepBtn),
            ),
          ],
        ),
      ),
    );
    dialogFocus.dispose();
    return result ?? false;
  }

  Future<void> _showClosePrompt() async {
    if (_closeDialogOpen || !mounted) return;
    _closeDialogOpen = true;
    final p = widget.palette;
    final s = widget.strings;

    final choice = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: p.cardBg,
        title: Text(
          s.closeDialogTitle,
          style: TextStyle(
            color: p.textPrimary,
            fontSize: 16,
            fontWeight: FontWeight.w700,
          ),
        ),
        content: Text(
          s.closeDialogBody,
          style: TextStyle(color: p.textSecondary, fontSize: 13.5),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop('cancel'),
            child: Text(s.cancelBtn, style: TextStyle(color: p.textSecondary)),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop('quit'),
            child: Text(
              s.quitAppBtn,
              style: const TextStyle(color: Color(0xFFEF4444)),
            ),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: p.radioActive,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.of(ctx).pop('tray'),
            child: Text(s.closeToTrayBtn),
          ),
        ],
      ),
    );
    _closeDialogOpen = false;

    if (choice == 'tray') {
      await _windowChannel.invokeMethod('hideToTray');
    } else if (choice == 'quit') {
      await _windowChannel.invokeMethod('quitApp');
    } else {
      _focusQuickInput();
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final s = widget.strings;

    return Scaffold(
      body: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [p.bgTop, p.bgBottom],
          ),
        ),
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 12, 18, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _buildTopBar(p, s),
                const SizedBox(height: 14),
                Expanded(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // LEFT COLUMN: Resolution Panel
                      Expanded(
                        flex: 52,
                        child: _buildCard(
                          p,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              _buildSectionHeader(
                                p,
                                icon: Icons.monitor_outlined,
                                label: s.panelResolution,
                              ),
                              const SizedBox(height: 12),
                              _buildFieldLabel(p, Icons.bolt_rounded, s.quickInputLabel),
                              const SizedBox(height: 6),
                              _buildQuickInput(p, s),
                              const SizedBox(height: 12),
                              _buildFieldLabel(p, Icons.mouse_outlined, s.selectResLabel),
                              const SizedBox(height: 6),
                              Expanded(child: _buildResolutionList(p)),
                              const SizedBox(height: 12),
                              _buildFieldLabel(
                                p,
                                p.isDark ? Icons.mouse_outlined : Icons.explore_outlined,
                                s.orientationLabel,
                              ),
                              const SizedBox(height: 8),
                              _buildOrientationRow(p, s),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(width: 14),
                      // RIGHT COLUMN: Display Mode + DPI Panel + Status
                      Expanded(
                        flex: 48,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            _buildCard(
                              p,
                              child: _buildDisplayModeSection(p, s),
                            ),
                            const SizedBox(height: 14),
                            _buildCard(
                              p,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  _buildSectionHeader(
                                    p,
                                    icon: Icons.dashboard_customize_outlined,
                                    label: s.panelDpi,
                                  ),
                                  const SizedBox(height: 12),
                                  _buildStandardDpiSection(p, s),
                                  const SizedBox(height: 12),
                                  _buildCustomDpiSection(p, s),
                                ],
                              ),
                            ),
                            const SizedBox(height: 14),
                            _buildCard(
                              p,
                              child: _buildStatusSummaryCard(p, s),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                _buildApplyButton(p, s),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildCard(AppPalette p, {required Widget child}) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: p.cardBg,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: p.borderSubtle.withValues(alpha: p.isDark ? 0.65 : 0.75),
          width: 1,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: p.isDark ? 0.22 : 0.05),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: child,
    );
  }

  Widget _buildTopBar(AppPalette p, AppStrings s) {
    return Row(
      children: [
        Container(
          width: 30,
          height: 30,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(8),
            gradient: const LinearGradient(
              colors: [Color(0xFF4ADE80), Color(0xFF16A34A)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
          ),
          alignment: Alignment.center,
          child: const Text(
            'H',
            style: TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.w800,
              fontSize: 17,
            ),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            s.appTitle,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: p.textPrimary,
              fontSize: 16,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        _buildIconChip(
          p,
          label: s.isVi ? 'VI' : 'EN',
          tooltip: s.langTooltip,
          onTap: widget.onToggleLang,
        ),
        const SizedBox(width: 6),
        Tooltip(
          message: s.updateBetaTooltip,
          child: InkWell(
            onTap: _isUpdatingBeta ? null : _startBetaUpdate,
            borderRadius: BorderRadius.circular(6),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(6),
                gradient: p.accentGradient,
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    _isUpdatingBeta
                        ? Icons.downloading_rounded
                        : Icons.system_update_alt_rounded,
                    size: 13,
                    color: Colors.white,
                  ),
                  const SizedBox(width: 4),
                  Text(
                    s.updateBetaBtn,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(width: 6),
        IconButton(
          tooltip: s.hotkeyTooltip,
          onPressed: _openHotkeyDialog,
          iconSize: 18,
          visualDensity: VisualDensity.compact,
          color: p.textSecondary,
          icon: const Icon(Icons.keyboard_alt_outlined),
        ),
        IconButton(
          tooltip: s.themeTooltip,
          onPressed: widget.onToggleTheme,
          iconSize: 18,
          visualDensity: VisualDensity.compact,
          color: p.textSecondary,
          icon: Icon(
            p.isDark ? Icons.light_mode_outlined : Icons.dark_mode_outlined,
          ),
        ),
        IconButton(
          tooltip: s.refreshTooltip,
          onPressed: _loadMonitorsAndState,
          iconSize: 18,
          visualDensity: VisualDensity.compact,
          color: p.textSecondary,
          icon: const Icon(Icons.refresh_rounded),
        ),
      ],
    );
  }

  Widget _buildDisplayModeSection(AppPalette p, AppStrings s) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildSectionHeader(
          p,
          icon: Icons.desktop_windows_outlined,
          label: s.panelDisplayMode,
        ),
        const SizedBox(height: 12),
        Container(
          decoration: BoxDecoration(
            color: p.inputBg,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: p.borderSubtle),
          ),
          padding: const EdgeInsets.all(3),
          child: Row(
            children: [
              Expanded(
                child: _buildModeSegment(
                  p,
                  selected: !_isMultiMonitor,
                  icon: Icons.monitor_outlined,
                  label: s.singleMonitor,
                  onTap: () {
                    setState(() => _isMultiMonitor = false);
                    _loadMonitorsAndState(monitorIdx: 0);
                  },
                ),
              ),
              Expanded(
                child: _buildModeSegment(
                  p,
                  selected: _isMultiMonitor,
                  icon: Icons.devices_outlined,
                  label: s.multiMonitor,
                  onTap: () {
                    setState(() => _isMultiMonitor = true);
                    _loadMonitorsAndState();
                  },
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Text(
          s.selectMonitorLabel,
          style: TextStyle(color: p.textSecondary, fontSize: 12.2),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: List.generate(_monitors.length, (i) {
            final m = _monitors[i];
            final selected = _isMultiMonitor
                ? i == _selectedMonitorIdx
                : m.isPrimary || i == 0;
            return InkWell(
              onTap: () {
                if (!_isMultiMonitor) {
                  setState(() => _isMultiMonitor = true);
                }
                _loadMonitorsAndState(monitorIdx: i);
              },
              borderRadius: BorderRadius.circular(8),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                decoration: BoxDecoration(
                  color: selected ? p.selectedCardBg : p.inputBg,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: selected ? p.selectedCardBorder : p.borderSubtle,
                    width: selected ? 1.4 : 1.0,
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.monitor_outlined,
                      size: 14,
                      color: selected ? p.radioActive : p.textSecondary,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      s.monitorChipLabel(m.index, m.isPrimary),
                      style: TextStyle(
                        color: p.textPrimary,
                        fontSize: 12.2,
                        fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                      ),
                    ),
                    if (selected) ...[
                      const SizedBox(width: 6),
                      Icon(Icons.check_circle_rounded, size: 14, color: p.radioActive),
                    ],
                  ],
                ),
              ),
            );
          }),
        ),
      ],
    );
  }

  Widget _buildModeSegment(
    AppPalette p, {
    required bool selected,
    required IconData icon,
    required String label,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 8),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(8),
          gradient: selected ? p.accentGradient : null,
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              icon,
              size: 15,
              color: selected ? Colors.white : p.textSecondary,
            ),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                label,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: selected ? Colors.white : p.textPrimary,
                  fontSize: 12.2,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStatusSummaryCard(AppPalette p, AppStrings s) {
    final currentRes = _resolutions.isNotEmpty
        ? _resolutions[_selectedResIndex]
        : '—';
    final dpiVal = _isCustomDpi
        ? (int.tryParse(_customDpiCtrl.text.trim()) ?? 80)
        : _selectedStdDpi;
    final text = _statusMessage ??
        s.statusReady(
          _isMultiMonitor ? _activeMonitor.index : 1,
          currentRes,
          _isPortrait,
          dpiVal,
        );
    final dotColor = _statusIsError
        ? const Color(0xFFEF4444)
        : const Color(0xFF22C55E);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Icon(Icons.bar_chart_rounded, size: 16, color: p.radioActive),
            const SizedBox(width: 6),
            Text(
              s.statusPanelTitle,
              style: TextStyle(
                color: p.textPrimary,
                fontSize: 13,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
          decoration: BoxDecoration(
            color: dotColor.withValues(alpha: p.isDark ? 0.14 : 0.09),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
              color: dotColor.withValues(alpha: 0.45),
            ),
          ),
          child: Row(
            children: [
              Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: dotColor,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  text,
                  style: TextStyle(
                    color: p.textPrimary,
                    fontSize: 12.2,
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildIconChip(
    AppPalette p, {
    required String label,
    required String tooltip,
    required VoidCallback onTap,
  }) {
    return Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(6),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(6),
            border: Border.all(color: p.borderSubtle),
            color: p.cardBg,
          ),
          child: Text(
            label,
            style: TextStyle(
              color: p.textPrimary,
              fontSize: 11,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSectionHeader(
    AppPalette p, {
    required IconData icon,
    required String label,
  }) {
    if (!p.isDark) {
      return Row(
        children: [
          Expanded(
            child: Container(
              height: 2,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [p.accentStart.withValues(alpha: 0.05), p.accentStart],
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, size: 15, color: p.accentStart),
                const SizedBox(width: 5),
                Text(
                  label,
                  style: TextStyle(
                    color: p.accentStart,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.5,
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: Container(
              height: 2,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [p.accentEnd, p.accentEnd.withValues(alpha: 0.05)],
                ),
              ),
            ),
          ),
        ],
      );
    }

    return Row(
      children: [
        Icon(icon, size: 16, color: p.accentEnd),
        const SizedBox(width: 7),
        Text(
          label,
          style: TextStyle(
            color: p.textPrimary,
            fontSize: 12.5,
            fontWeight: FontWeight.w800,
            letterSpacing: 0.5,
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Container(
            height: 2,
            decoration: BoxDecoration(
              gradient: p.accentGradient,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildFieldLabel(AppPalette p, IconData icon, String text) {
    return Row(
      children: [
        Icon(icon, size: 14, color: p.isDark ? p.textSecondary : p.accentStart),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            text,
            style: TextStyle(
              color: p.textSecondary,
              fontSize: 12.3,
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildQuickInput(AppPalette p, AppStrings s) {
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(8),
        gradient: p.accentGradient,
      ),
      padding: const EdgeInsets.all(1.3),
      child: Container(
        decoration: BoxDecoration(
          color: p.inputBg,
          borderRadius: BorderRadius.circular(7),
        ),
        child: TextField(
          controller: _quickCtrl,
          focusNode: _quickFocusNode,
          autofocus: true,
          onSubmitted: (_) => _applySettings(),
          style: TextStyle(color: p.textPrimary, fontSize: 13.5),
          decoration: InputDecoration(
            isDense: true,
            hintText: s.quickInputHint,
            hintStyle: TextStyle(
              color: p.textSecondary.withValues(alpha: 0.6),
              fontSize: 12.5,
            ),
            contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            border: InputBorder.none,
            suffixIcon: Icon(
              Icons.keyboard_outlined,
              size: 17,
              color: p.textSecondary.withValues(alpha: 0.7),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildResolutionList(AppPalette p) {
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(10),
        gradient: p.isDark ? null : p.accentGradient,
        border: p.isDark ? Border.all(color: p.borderSubtle, width: 1.2) : null,
      ),
      padding: EdgeInsets.all(p.isDark ? 0 : 1.3),
      child: Container(
        decoration: BoxDecoration(
          color: p.inputBg,
          borderRadius: BorderRadius.circular(9),
        ),
        child: Scrollbar(
          controller: _scrollCtrl,
          thumbVisibility: true,
          child: ListView.builder(
            controller: _scrollCtrl,
            padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 4),
            itemCount: _resolutions.length,
            itemBuilder: (context, idx) {
              final selected = idx == _selectedResIndex;
              return InkWell(
                onTap: () => _onSelectResolution(idx),
                borderRadius: BorderRadius.circular(6),
                child: Container(
                  margin: const EdgeInsets.symmetric(vertical: 1.2),
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5.5),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(6),
                    gradient: selected ? p.accentGradient : null,
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          '${idx + 1}. ${_resolutions[idx]}',
                          style: TextStyle(
                            color: selected ? Colors.white : p.textPrimary,
                            fontSize: 13,
                            fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                          ),
                        ),
                      ),
                      if (selected && !p.isDark)
                        const Icon(Icons.check_rounded, size: 15, color: Colors.white),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _buildOrientationRow(AppPalette p, AppStrings s) {
    return Row(
      children: [
        Expanded(
          child: _buildOrientationCard(
            p,
            selected: !_isPortrait,
            label: s.landscape,
            onTap: () => setState(() => _isPortrait = false),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: _buildOrientationCard(
            p,
            selected: _isPortrait,
            label: s.portrait,
            onTap: () => setState(() => _isPortrait = true),
          ),
        ),
      ],
    );
  }

  Widget _buildOrientationCard(
    AppPalette p, {
    required bool selected,
    required String label,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(8),
          color: selected ? p.selectedCardBg : p.inputBg,
          border: Border.all(
            color: selected ? p.selectedCardBorder : p.borderSubtle,
            width: selected ? 1.4 : 1.0,
          ),
        ),
        child: Row(
          children: [
            _buildRadioDot(p, selected, p.radioActive),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                label,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: p.textPrimary,
                  fontSize: 12.2,
                  fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                ),
              ),
            ),
            if (selected)
              Icon(Icons.check_circle_rounded, size: 15, color: p.radioActive),
          ],
        ),
      ),
    );
  }

  Widget _buildRadioDot(AppPalette p, bool selected, Color activeColor) {
    return Container(
      width: 15,
      height: 15,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(
          color: selected ? activeColor : p.borderSubtle,
          width: 1.6,
        ),
      ),
      alignment: Alignment.center,
      child: selected
          ? Container(
              width: 7,
              height: 7,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: activeColor,
              ),
            )
          : null,
    );
  }

  Widget _buildStandardDpiSection(AppPalette p, AppStrings s) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        InkWell(
          onTap: () => setState(() => _isCustomDpi = false),
          borderRadius: BorderRadius.circular(6),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 2),
            child: Row(
              children: [
                _buildRadioDot(
                  p,
                  !_isCustomDpi,
                  p.isDark ? p.accentStart : p.radioActive,
                ),
                const SizedBox(width: 8),
                Text(
                  s.standardDpi,
                  style: TextStyle(
                    color: p.textPrimary,
                    fontSize: 12.8,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 6),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(
            color: p.inputBg,
            borderRadius: BorderRadius.circular(7),
            border: Border.all(color: p.borderSubtle),
          ),
          child: DropdownButtonHideUnderline(
            child: DropdownButton<int>(
              value: _stdDpiList.contains(_selectedStdDpi)
                  ? _selectedStdDpi
                  : _stdDpiList.first,
              isExpanded: true,
              dropdownColor: p.cardBg,
              style: TextStyle(color: p.textPrimary, fontSize: 13.5),
              items: _stdDpiList
                  .map(
                    (val) => DropdownMenuItem<int>(
                      value: val,
                      child: Text('$val'),
                    ),
                  )
                  .toList(),
              onChanged: (val) {
                if (val == null) return;
                setState(() {
                  _isCustomDpi = false;
                  _selectedStdDpi = val;
                });
              },
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildCustomDpiSection(AppPalette p, AppStrings s) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        InkWell(
          onTap: () => setState(() => _isCustomDpi = true),
          borderRadius: BorderRadius.circular(6),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 2),
            child: Row(
              children: [
                _buildRadioDot(
                  p,
                  _isCustomDpi,
                  p.isDark ? p.accentStart : p.radioActive,
                ),
                const SizedBox(width: 8),
                Text(
                  s.customDpi,
                  style: TextStyle(
                    color: p.textPrimary,
                    fontSize: 12.8,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 6),
        Container(
          decoration: BoxDecoration(
            color: p.inputBg,
            borderRadius: BorderRadius.circular(7),
            border: Border.all(color: p.borderSubtle),
          ),
          child: TextField(
            controller: _customDpiCtrl,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            onChanged: (_) => setState(() => _isCustomDpi = true),
            onSubmitted: (_) => _applySettings(),
            style: TextStyle(color: p.textPrimary, fontSize: 13.5),
            decoration: const InputDecoration(
              isDense: true,
              contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              border: InputBorder.none,
            ),
          ),
        ),
      ],
    );
  }

  Future<void> _openHotkeyDialog() async {
    final p = widget.palette;
    final s = widget.strings;
    var activeTab = 0; // 0 = toggle app, 1 = rotate screen

    var toggle = _hotkeys.toggle;
    var rotate = _hotkeys.rotate;
    var rotateClockwise = _hotkeys.rotateClockwise;
    String? errorText;

    final saved = await showDialog<HotkeySettings>(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setDialogState) {
            final current = activeTab == 0 ? toggle : rotate;
            void updateCurrent(HotkeyConfig next) {
              if (activeTab == 0) {
                toggle = next;
              } else {
                rotate = next;
              }
            }

            Widget modBox(String label, bool val, ValueChanged<bool> onChanged) {
              return InkWell(
                onTap: () => setDialogState(() {
                  errorText = null;
                  onChanged(!val);
                }),
                borderRadius: BorderRadius.circular(6),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Checkbox(
                      value: val,
                      visualDensity: VisualDensity.compact,
                      activeColor: p.radioActive,
                      onChanged: (v) => setDialogState(() {
                        errorText = null;
                        onChanged(v ?? false);
                      }),
                    ),
                    Text(
                      label,
                      style: TextStyle(color: p.textPrimary, fontSize: 13),
                    ),
                  ],
                ),
              );
            }

            return AlertDialog(
              backgroundColor: p.cardBg,
              title: Text(
                s.hotkeyTitle,
                style: TextStyle(
                  color: p.textPrimary,
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                ),
              ),
              content: SizedBox(
                width: 340,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Container(
                      decoration: BoxDecoration(
                        color: p.inputBg,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: p.borderSubtle),
                      ),
                      padding: const EdgeInsets.all(3),
                      child: Row(
                        children: [
                          Expanded(
                            child: _buildModeSegment(
                              p,
                              selected: activeTab == 0,
                              icon: Icons.visibility_outlined,
                              label: s.hotkeyToggleTab,
                              onTap: () => setDialogState(() {
                                activeTab = 0;
                                errorText = null;
                              }),
                            ),
                          ),
                          Expanded(
                            child: _buildModeSegment(
                              p,
                              selected: activeTab == 1,
                              icon: Icons.screen_rotation_outlined,
                              label: s.hotkeyRotateTab,
                              onTap: () => setDialogState(() {
                                activeTab = 1;
                                errorText = null;
                              }),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      children: [
                        modBox(
                          'Ctrl',
                          current.ctrl,
                          (v) => updateCurrent(HotkeyConfig(
                            ctrl: v,
                            shift: current.shift,
                            alt: current.alt,
                            win: current.win,
                            vk: current.vk,
                          )),
                        ),
                        modBox(
                          'Shift',
                          current.shift,
                          (v) => updateCurrent(HotkeyConfig(
                            ctrl: current.ctrl,
                            shift: v,
                            alt: current.alt,
                            win: current.win,
                            vk: current.vk,
                          )),
                        ),
                        modBox(
                          'Alt',
                          current.alt,
                          (v) => updateCurrent(HotkeyConfig(
                            ctrl: current.ctrl,
                            shift: current.shift,
                            alt: v,
                            win: current.win,
                            vk: current.vk,
                          )),
                        ),
                        modBox(
                          'Win',
                          current.win,
                          (v) => updateCurrent(HotkeyConfig(
                            ctrl: current.ctrl,
                            shift: current.shift,
                            alt: current.alt,
                            win: v,
                            vk: current.vk,
                          )),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Text(
                      s.hotkeyKeyLabel,
                      style: TextStyle(color: p.textSecondary, fontSize: 12.5),
                    ),
                    const SizedBox(height: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      decoration: BoxDecoration(
                        color: p.inputBg,
                        borderRadius: BorderRadius.circular(7),
                        border: Border.all(color: p.borderSubtle),
                      ),
                      child: DropdownButtonHideUnderline(
                        child: DropdownButton<int>(
                          value: HotkeyConfig.availableKeys
                                  .any((k) => k.vk == current.vk)
                              ? current.vk
                              : 0x45,
                          isExpanded: true,
                          dropdownColor: p.cardBg,
                          style: TextStyle(color: p.textPrimary, fontSize: 13.5),
                          items: HotkeyConfig.availableKeys
                              .map(
                                (opt) => DropdownMenuItem<int>(
                                  value: opt.vk,
                                  child: Text(opt.label),
                                ),
                              )
                              .toList(),
                          onChanged: (v) {
                            if (v != null) {
                              setDialogState(() {
                                updateCurrent(HotkeyConfig(
                                  ctrl: current.ctrl,
                                  shift: current.shift,
                                  alt: current.alt,
                                  win: current.win,
                                  vk: v,
                                ));
                                errorText = null;
                              });
                            }
                          },
                        ),
                      ),
                    ),
                    if (activeTab == 1) ...[
                      const SizedBox(height: 12),
                      Text(
                        s.rotateDirectionLabel,
                        style: TextStyle(color: p.textSecondary, fontSize: 12.5),
                      ),
                      const SizedBox(height: 6),
                      _buildOrientationCard(
                        p,
                        selected: rotateClockwise,
                        label: s.rotateClockwise,
                        onTap: () => setDialogState(() => rotateClockwise = true),
                      ),
                      const SizedBox(height: 6),
                      _buildOrientationCard(
                        p,
                        selected: !rotateClockwise,
                        label: s.rotateCounterClockwise,
                        onTap: () => setDialogState(() => rotateClockwise = false),
                      ),
                    ],
                    const SizedBox(height: 10),
                    Text(
                      '${s.hotkeyToggleTab}: ${toggle.format()}  •  ${s.hotkeyRotateTab}: ${rotate.format()}',
                      style: TextStyle(
                        color: p.radioActive,
                        fontSize: 11.8,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    if (errorText != null) ...[
                      const SizedBox(height: 6),
                      Text(
                        errorText!,
                        style: const TextStyle(
                          color: Color(0xFFEF4444),
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(ctx).pop(),
                  child: Text(
                    s.hotkeyCancel,
                    style: TextStyle(color: p.textSecondary),
                  ),
                ),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: p.radioActive,
                    foregroundColor: Colors.white,
                  ),
                  onPressed: () {
                    if ((!toggle.ctrl && !toggle.shift && !toggle.alt && !toggle.win) ||
                        (!rotate.ctrl && !rotate.shift && !rotate.alt && !rotate.win)) {
                      setDialogState(() => errorText = s.hotkeyNeedModifier);
                      return;
                    }
                    Navigator.of(ctx).pop(
                      HotkeySettings(
                        toggle: toggle,
                        rotate: rotate,
                        rotateClockwise: rotateClockwise,
                      ),
                    );
                  },
                  child: Text(s.hotkeySave),
                ),
              ],
            );
          },
        );
      },
    );

    if (saved != null) {
      setState(() => _hotkeys = saved);
      saved.save();
      _core.setHotkey(saved.toggle.modifiers, saved.toggle.vk);
      _core.setRotateHotkey(saved.rotate.modifiers, saved.rotate.vk);
      _showStatus(
        s.msgHotkeySaved('${saved.toggle.format()} | ${saved.rotate.format()}'),
      );
    }
    _focusQuickInput();
  }

  Future<void> _startBetaUpdate() async {
    final s = widget.strings;
    setState(() => _isUpdatingBeta = true);
    _showStatus(s.msgUpdateChecking());

    final err = await BetaUpdater.downloadAndApplyUpdate(
      onProgress: (progress, detail) {
        if (!mounted) return;
        _showStatus('Update Beta: $detail');
      },
      onBeforeExit: () async {
        await _windowChannel.invokeMethod('quitApp');
      },
    );

    if (!mounted) return;
    setState(() => _isUpdatingBeta = false);
    if (err != null) {
      _showStatus(s.msgUpdateFailed(err), isError: true);
    }
    _focusQuickInput();
  }

  Widget _buildApplyButton(AppPalette p, AppStrings s) {
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: p.accentGradient,
        borderRadius: BorderRadius.circular(10),
        boxShadow: [
          BoxShadow(
            color: p.accentEnd.withValues(alpha: 0.25),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: _applySettings,
          borderRadius: BorderRadius.circular(10),
          child: Container(
            height: 44,
            alignment: Alignment.center,
            child: Text(
              s.applyButton,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 15,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.3,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
