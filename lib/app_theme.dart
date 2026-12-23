import 'package:material_ui/material_ui.dart';

class AppPalette {
  final bool isDark;
  final Color bgTop;
  final Color bgBottom;
  final Color cardBg;
  final Color inputBg;
  final Color textPrimary;
  final Color textSecondary;
  final Color borderSubtle;
  final Color accentStart;
  final Color accentMid;
  final Color accentEnd;
  final Color selectedCardBg;
  final Color selectedCardBorder;
  final Color radioActive;

  const AppPalette({
    required this.isDark,
    required this.bgTop,
    required this.bgBottom,
    required this.cardBg,
    required this.inputBg,
    required this.textPrimary,
    required this.textSecondary,
    required this.borderSubtle,
    required this.accentStart,
    required this.accentMid,
    required this.accentEnd,
    required this.selectedCardBg,
    required this.selectedCardBorder,
    required this.radioActive,
  });

  LinearGradient get accentGradient => LinearGradient(
        colors: [accentStart, accentMid, accentEnd],
        begin: Alignment.centerLeft,
        end: Alignment.centerRight,
      );

  static const dark = AppPalette(
    isDark: true,
    bgTop: Color(0xFF1A1F30),
    bgBottom: Color(0xFF141824),
    cardBg: Color(0xFF21273A),
    inputBg: Color(0xFF232A3E),
    textPrimary: Color(0xFFF3F6FC),
    textSecondary: Color(0xFFA6B2CC),
    borderSubtle: Color(0xFF39445F),
    accentStart: Color(0xFFFF7E5F),
    accentMid: Color(0xFF8AA89C),
    accentEnd: Color(0xFF2ED8C3),
    selectedCardBg: Color(0xFF1B3A42),
    selectedCardBorder: Color(0xFF2ED8C3),
    radioActive: Color(0xFF2ED8C3),
  );

  static const light = AppPalette(
    isDark: false,
    bgTop: Color(0xFFF4F7FC),
    bgBottom: Color(0xFFE9EFF8),
    cardBg: Color(0xFFFFFFFF),
    inputBg: Color(0xFFF8FAFE),
    textPrimary: Color(0xFF182235),
    textSecondary: Color(0xFF4F5E78),
    borderSubtle: Color(0xFFC5D0E4),
    accentStart: Color(0xFF22D3EE),
    accentMid: Color(0xFF8B5CF6),
    accentEnd: Color(0xFFE879F9),
    selectedCardBg: Color(0xFFE6F6FC),
    selectedCardBorder: Color(0xFF38BDF8),
    radioActive: Color(0xFF22B8CF),
  );
}
