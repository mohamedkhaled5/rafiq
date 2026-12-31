import 'package:flutter/material.dart';

/// أنظمة الألوان التلاتة بتاعة رفيق. «زمردي» هو الافتراضي،
/// فالمستخدم اللي مش بيفتح الإعدادات بيفضل على هوية التطبيق زي ما هي.
enum RafiqPalette { zamarud, navyGold, warmPaper }

extension RafiqPaletteLabel on RafiqPalette {
  String get label => switch (this) {
    RafiqPalette.zamarud => 'زمردي',
    RafiqPalette.navyGold => 'كحلي وذهبي',
    RafiqPalette.warmPaper => 'ورقي دافئ',
  };

  String get description => switch (this) {
    RafiqPalette.zamarud => 'هوية رفيق: أخضر زمردي غامق وورق كريمي ولمسة ذهبية. أهدى على العين للساعات الطويلة.',
    RafiqPalette.navyGold => 'كحلي عميق مع ذهبي بالليل، وورق فاتح بارد ونضيف بالنهار. للي بيقرا بالليل أكتر.',
    RafiqPalette.warmPaper => 'إحساس المخطوطة: بني دافئ وطيني وورق عاجي وحبر بني غامق. للي بيحب الورق والدفء.',
  };

  /// الألوان دي جاية من ملف الأنظمة التلاتة (نهاري وليلي) بالظبط.
  String get _id => switch (this) {
    RafiqPalette.zamarud => 'zamarud',
    RafiqPalette.navyGold => 'navyGold',
    RafiqPalette.warmPaper => 'warmPaper',
  };

  /// الاسم اللي بيتحفظ في ملف الإعدادات.
  String get storageKey => _id;

  static RafiqPalette fromStorageKey(String? key) => switch (key) {
    'navyGold' => RafiqPalette.navyGold,
    'warmPaper' => RafiqPalette.warmPaper,
    _ => RafiqPalette.zamarud,
  };
}

/// كل أسطح نظام لوني واحد، نهاري أو ليلي.
///
/// [ground] أرضية الشاشة، [paper] و[ink] و[ornament] بتاعة صفحة المصحف،
/// [barSurface] و[barInk] للشريط والشيتات والقوايم، والباقي أسطح مساعدة.
@immutable
class RafiqPaletteColors {
  const RafiqPaletteColors({
    required this.ground,
    required this.paper,
    required this.ink,
    required this.ornament,
    required this.barSurface,
    required this.barInk,
    required this.accent,
    required this.onAccent,
    required this.accentFill,
    required this.mutedInk,
    required this.lines,
    required this.searchHighlight,
    required this.onSearchHighlight,
    required this.audioHighlight,
    required this.wirdHighlight,
    required this.error,
    required this.warning,
    required this.success,
    required this.pageShadow,
  });

  final Color ground;
  final Color paper;
  final Color ink;
  final Color ornament;
  final Color barSurface;
  final Color barInk;
  final Color accent;
  final Color onAccent;
  final Color accentFill;
  final Color mutedInk;
  final Color lines;
  final Color searchHighlight;
  final Color onSearchHighlight;
  final Color audioHighlight;
  final Color wirdHighlight;
  final Color error;
  final Color warning;
  final Color success;
  final Color pageShadow;
}

const RafiqPaletteColors _zamarudLight = RafiqPaletteColors(
  ground: Color(0xFFE9E2D2),
  paper: Color(0xFFFFFCF3),
  ink: Color(0xFF1E2A23),
  ornament: Color(0xFFA98B45),
  barSurface: Color(0xFFF5F0E3),
  barInk: Color(0xFF1C2A24),
  accent: Color(0xFF1B5E4A),
  onAccent: Color(0xFFFBF7EC),
  accentFill: Color(0xFFDCE8DF),
  mutedInk: Color(0xFF5F685D),
  lines: Color(0xFFD7CDB7),
  searchHighlight: Color(0xFFF2D98B),
  onSearchHighlight: Color(0xFF1E2A23),
  audioHighlight: Color(0xFFEFE0B2),
  wirdHighlight: Color(0xFFC6DFC9),
  error: Color(0xFF932C2C),
  warning: Color(0xFF7C5310),
  success: Color(0xFF1B5E4A),
  pageShadow: Color(0x2E382E1A),
);

const RafiqPaletteColors _zamarudDark = RafiqPaletteColors(
  ground: Color(0xFF0E1411),
  paper: Color(0xFFFFFDF7),
  ink: Color(0xFF231F20),
  ornament: Color(0xFFC9A961),
  barSurface: Color(0xFF151C18),
  barInk: Color(0xFFE9E7DC),
  accent: Color(0xFF66BC9C),
  onAccent: Color(0xFF0D1A15),
  accentFill: Color(0xFF1F2D26),
  mutedInk: Color(0xFF9AA79E),
  lines: Color(0xFF26332C),
  searchHighlight: Color(0xFFFFD54F),
  onSearchHighlight: Color(0xFF17251D),
  audioHighlight: Color(0xFFFFD76A),
  wirdHighlight: Color(0xFFA5D6A7),
  error: Color(0xFFE39B9B),
  warning: Color(0xFFD9A64C),
  success: Color(0xFF66BC9C),
  pageShadow: Color(0x8C000000),
);

const RafiqPaletteColors _navyGoldLight = RafiqPaletteColors(
  ground: Color(0xFFE4E8EF),
  paper: Color(0xFFF8F9FC),
  ink: Color(0xFF1A2333),
  ornament: Color(0xFFB3892F),
  barSurface: Color(0xFFF0F3F8),
  barInk: Color(0xFF17233C),
  accent: Color(0xFF1E3A6E),
  onAccent: Color(0xFFF6F8FF),
  accentFill: Color(0xFFDBE3F1),
  mutedInk: Color(0xFF576379),
  lines: Color(0xFFD1D8E5),
  searchHighlight: Color(0xFFF0D68A),
  onSearchHighlight: Color(0xFF1A2333),
  audioHighlight: Color(0xFFCFDFF2),
  wirdHighlight: Color(0xFFC7E2D6),
  error: Color(0xFF982A2A),
  warning: Color(0xFF78540F),
  success: Color(0xFF23624A),
  pageShadow: Color(0x291C2434),
);

const RafiqPaletteColors _navyGoldDark = RafiqPaletteColors(
  ground: Color(0xFF070B14),
  paper: Color(0xFF0A0B0E),
  ink: Color(0xFFF6F6F2),
  ornament: Color(0xFFD3AE55),
  barSurface: Color(0xFF101827),
  barInk: Color(0xFFE7EBF5),
  accent: Color(0xFFCFA83C),
  onAccent: Color(0xFF121A2B),
  accentFill: Color(0xFF1D2841),
  mutedInk: Color(0xFF96A1B7),
  lines: Color(0xFF212D45),
  searchHighlight: Color(0xFF4A3E14),
  onSearchHighlight: Color(0xFFFFFFFF),
  audioHighlight: Color(0xFF26324A),
  wirdHighlight: Color(0xFF1E3A2E),
  error: Color(0xFFE59292),
  warning: Color(0xFFDDB35F),
  success: Color(0xFF7FC9A6),
  pageShadow: Color(0x99000000),
);

const RafiqPaletteColors _warmPaperLight = RafiqPaletteColors(
  ground: Color(0xFFE0D2BB),
  paper: Color(0xFFFBF3E2),
  ink: Color(0xFF3A2B1E),
  ornament: Color(0xFFA9762F),
  barSurface: Color(0xFFF1E6D2),
  barInk: Color(0xFF33251A),
  accent: Color(0xFF8A4B2A),
  onAccent: Color(0xFFFDF6E9),
  accentFill: Color(0xFFEADBC4),
  mutedInk: Color(0xFF6F5B45),
  lines: Color(0xFFD5C2A3),
  searchHighlight: Color(0xFFEFD08A),
  onSearchHighlight: Color(0xFF3A2B1E),
  audioHighlight: Color(0xFFE4CBA8),
  wirdHighlight: Color(0xFFCBD9B4),
  error: Color(0xFF8C2E22),
  warning: Color(0xFF7E520E),
  success: Color(0xFF4C6636),
  pageShadow: Color(0x333A2818),
);

const RafiqPaletteColors _warmPaperDark = RafiqPaletteColors(
  ground: Color(0xFF120E0A),
  paper: Color(0xFF2A241C),
  ink: Color(0xFFE9DCC4),
  ornament: Color(0xFFC29A5B),
  barSurface: Color(0xFF1C1712),
  barInk: Color(0xFFEEE2CE),
  accent: Color(0xFFCB8C4E),
  onAccent: Color(0xFF1A120C),
  accentFill: Color(0xFF2D2318),
  mutedInk: Color(0xFFA8957C),
  lines: Color(0xFF322A20),
  searchHighlight: Color(0xFF4A3A1C),
  onSearchHighlight: Color(0xFFF3E7D2),
  audioHighlight: Color(0xFF3E3220),
  wirdHighlight: Color(0xFF2C3A26),
  error: Color(0xFFE0988C),
  warning: Color(0xFFDEB878),
  success: Color(0xFF9BC08A),
  pageShadow: Color(0x99000000),
);

/// ألوان نظام لوني واحد في وضع نهاري أو ليلي.
RafiqPaletteColors rafiqPaletteColors(
  RafiqPalette palette,
  Brightness brightness,
) {
  final dark = brightness == Brightness.dark;
  return switch (palette) {
    RafiqPalette.zamarud => dark ? _zamarudDark : _zamarudLight,
    RafiqPalette.navyGold => dark ? _navyGoldDark : _navyGoldLight,
    RafiqPalette.warmPaper => dark ? _warmPaperDark : _warmPaperLight,
  };
}
