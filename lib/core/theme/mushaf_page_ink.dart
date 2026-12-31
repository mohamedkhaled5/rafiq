import 'package:flutter/material.dart';
import 'package:rafiq/core/theme/rafiq_palette.dart';

/// شكل صفحة المصحف في الوضع الليلي. الوضع النهاري بياخد ورق وحبر النظام اللوني
/// نفسه، فالاختيار ده مابيأثرش عليه.
enum MushafPageTreatment { warmNight, cream, black }

extension MushafPageTreatmentLabel on MushafPageTreatment {
  String get label => switch (this) {
    MushafPageTreatment.warmNight => 'ورق ليلي دافئ',
    MushafPageTreatment.cream => 'صفحة كريمي',
    MushafPageTreatment.black => 'صفحة سودا وحروف بيضا',
  };

  String get description => switch (this) {
    MushafPageTreatment.warmNight => 'ورق دافئ غامق وحبر كريمي. أهدى اختيار بالليل وبيشتغل مع الزخرفة من غير ما نغيّر لونها.',
    MushafPageTreatment.cream => 'نفس ورق المصحف النهاري بالظبط. أقوى تباين، بس الشاشة بتبقى منوّرة بالليل.',
    MushafPageTreatment.black =>
      'صفحة سودا وحروف بيضا. أعلى تباين، والزخرفة بتتلوّن ذهبي علشان تبان.',
  };

  String get storageKey => switch (this) {
    MushafPageTreatment.warmNight => 'warmNight',
    MushafPageTreatment.cream => 'cream',
    MushafPageTreatment.black => 'black',
  };

  static MushafPageTreatment fromStorageKey(String? key) => switch (key) {
    'cream' => MushafPageTreatment.cream,
    'black' => MushafPageTreatment.black,
    _ => MushafPageTreatment.warmNight,
  };
}

/// ورق وحبر وزخرفة الصفحة نفسها (مش أسطح الواجهة).
@immutable
class MushafPageInk {
  const MushafPageInk({
    required this.paper,
    required this.ink,
    required this.ornament,
  });

  final Color paper;
  final Color ink;
  final Color ornament;
}

/// ألوان الصفحة: في النهاري ورق النظام اللوني، وفي الليلي اللي المستخدم اختاره.
MushafPageInk mushafPageInk({
  required RafiqPalette palette,
  required Brightness brightness,
  required MushafPageTreatment treatment,
}) {
  final colors = rafiqPaletteColors(palette, brightness);
  if (brightness != Brightness.dark) {
    return MushafPageInk(
      paper: colors.paper,
      ink: colors.ink,
      ornament: colors.ornament,
    );
  }

  switch (treatment) {
    case MushafPageTreatment.cream:
      // ورق المصحف الكريمي زي ما هو، في التلات أنظمة.
      return const MushafPageInk(
        paper: Color(0xFFFFFDF7),
        ink: Color(0xFF231F20),
        ornament: Color(0xFFC9A961),
      );
    case MushafPageTreatment.black:
      return switch (palette) {
        RafiqPalette.navyGold => const MushafPageInk(
          paper: Color(0xFF0A0B0E),
          ink: Color(0xFFF6F6F2),
          ornament: Color(0xFFD3AE55),
        ),
        _ => const MushafPageInk(
          paper: Color(0xFF0A0A0B),
          ink: Color(0xFFFFFFFF),
          ornament: Color(0xFFD8B76A),
        ),
      };
    case MushafPageTreatment.warmNight:
      return switch (palette) {
        RafiqPalette.zamarud => const MushafPageInk(
          paper: Color(0xFF23261F),
          ink: Color(0xFFE2DCC9),
          ornament: Color(0xFFB99B5C),
        ),
        RafiqPalette.navyGold => const MushafPageInk(
          paper: Color(0xFF232838),
          ink: Color(0xFFE4E7F0),
          ornament: Color(0xFFC2A25A),
        ),
        RafiqPalette.warmPaper => const MushafPageInk(
          paper: Color(0xFF2A241C),
          ink: Color(0xFFE9DCC4),
          ornament: Color(0xFFC29A5B),
        ),
      };
  }
}
