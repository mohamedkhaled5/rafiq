import 'package:flutter/material.dart';
import 'package:rafiq/core/theme/mushaf_page_ink.dart';
import 'package:rafiq/core/theme/rafiq_palette.dart';

/// ألوان رفيق اللي مش موجودة في ColorScheme: أسطح صفحة المصحف، تظليلات
/// البحث والصوت والورد، ولون التنبيه. بتتقرأ من الثيم بـ [RafiqColors.of].
@immutable
class RafiqColors extends ThemeExtension<RafiqColors> {
  const RafiqColors({
    required this.palette,
    required this.brightness,
    required this.treatment,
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
    required this.pagePaper,
    required this.pageInk,
    required this.pageOrnament,
  });

  final RafiqPalette palette;
  final Brightness brightness;
  final MushafPageTreatment treatment;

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

  /// ورق وحبر وزخرفة صفحة المصحف نفسها (مش أسطح الواجهة).
  final Color pagePaper;
  final Color pageInk;
  final Color pageOrnament;

  static RafiqColors of(BuildContext context) {
    final ext = Theme.of(context).extension<RafiqColors>();
    if (ext != null) return ext;
    return rafiqColorsFor(
      palette: RafiqPalette.zamarud,
      brightness: Brightness.light,
      treatment: MushafPageTreatment.warmNight,
    );
  }

  @override
  RafiqColors copyWith({
    RafiqPalette? palette,
    Brightness? brightness,
    MushafPageTreatment? treatment,
    Color? ground,
    Color? paper,
    Color? ink,
    Color? ornament,
    Color? barSurface,
    Color? barInk,
    Color? accent,
    Color? onAccent,
    Color? accentFill,
    Color? mutedInk,
    Color? lines,
    Color? searchHighlight,
    Color? onSearchHighlight,
    Color? audioHighlight,
    Color? wirdHighlight,
    Color? error,
    Color? warning,
    Color? success,
    Color? pageShadow,
    Color? pagePaper,
    Color? pageInk,
    Color? pageOrnament,
  }) {
    return RafiqColors(
      palette: palette ?? this.palette,
      brightness: brightness ?? this.brightness,
      treatment: treatment ?? this.treatment,
      ground: ground ?? this.ground,
      paper: paper ?? this.paper,
      ink: ink ?? this.ink,
      ornament: ornament ?? this.ornament,
      barSurface: barSurface ?? this.barSurface,
      barInk: barInk ?? this.barInk,
      accent: accent ?? this.accent,
      onAccent: onAccent ?? this.onAccent,
      accentFill: accentFill ?? this.accentFill,
      mutedInk: mutedInk ?? this.mutedInk,
      lines: lines ?? this.lines,
      searchHighlight: searchHighlight ?? this.searchHighlight,
      onSearchHighlight: onSearchHighlight ?? this.onSearchHighlight,
      audioHighlight: audioHighlight ?? this.audioHighlight,
      wirdHighlight: wirdHighlight ?? this.wirdHighlight,
      error: error ?? this.error,
      warning: warning ?? this.warning,
      success: success ?? this.success,
      pageShadow: pageShadow ?? this.pageShadow,
      pagePaper: pagePaper ?? this.pagePaper,
      pageInk: pageInk ?? this.pageInk,
      pageOrnament: pageOrnament ?? this.pageOrnament,
    );
  }

  @override
  RafiqColors lerp(ThemeExtension<RafiqColors>? other, double t) {
    if (other is! RafiqColors) return this;
    Color mix(Color a, Color b) => Color.lerp(a, b, t)!;
    return RafiqColors(
      palette: t < 0.5 ? palette : other.palette,
      brightness: t < 0.5 ? brightness : other.brightness,
      treatment: t < 0.5 ? treatment : other.treatment,
      ground: mix(ground, other.ground),
      paper: mix(paper, other.paper),
      ink: mix(ink, other.ink),
      ornament: mix(ornament, other.ornament),
      barSurface: mix(barSurface, other.barSurface),
      barInk: mix(barInk, other.barInk),
      accent: mix(accent, other.accent),
      onAccent: mix(onAccent, other.onAccent),
      accentFill: mix(accentFill, other.accentFill),
      mutedInk: mix(mutedInk, other.mutedInk),
      lines: mix(lines, other.lines),
      searchHighlight: mix(searchHighlight, other.searchHighlight),
      onSearchHighlight: mix(onSearchHighlight, other.onSearchHighlight),
      audioHighlight: mix(audioHighlight, other.audioHighlight),
      wirdHighlight: mix(wirdHighlight, other.wirdHighlight),
      error: mix(error, other.error),
      warning: mix(warning, other.warning),
      success: mix(success, other.success),
      pageShadow: mix(pageShadow, other.pageShadow),
      pagePaper: mix(pagePaper, other.pagePaper),
      pageInk: mix(pageInk, other.pageInk),
      pageOrnament: mix(pageOrnament, other.pageOrnament),
    );
  }
}

/// الألوان النهائية لنظام لوني ووضع وشكل صفحة واحد.
RafiqColors rafiqColorsFor({
  required RafiqPalette palette,
  required Brightness brightness,
  required MushafPageTreatment treatment,
}) {
  final c = rafiqPaletteColors(palette, brightness);
  final page = mushafPageInk(
    palette: palette,
    brightness: brightness,
    treatment: treatment,
  );
  return RafiqColors(
    palette: palette,
    brightness: brightness,
    treatment: treatment,
    ground: c.ground,
    paper: c.paper,
    ink: c.ink,
    ornament: c.ornament,
    barSurface: c.barSurface,
    barInk: c.barInk,
    accent: c.accent,
    onAccent: c.onAccent,
    accentFill: c.accentFill,
    mutedInk: c.mutedInk,
    lines: c.lines,
    searchHighlight: c.searchHighlight,
    onSearchHighlight: c.onSearchHighlight,
    audioHighlight: c.audioHighlight,
    wirdHighlight: c.wirdHighlight,
    error: c.error,
    warning: c.warning,
    success: c.success,
    pageShadow: c.pageShadow,
    pagePaper: page.paper,
    pageInk: page.ink,
    pageOrnament: page.ornament,
  );
}

/// ThemeData كاملة لنظام لوني واحد في وضع نهاري أو ليلي.
///
/// كل سطح في التطبيق بياخد لونه من [ColorScheme]، والأسطح اللي مالهاش مكان
/// في الـ ColorScheme (تظليل البحث، ورق المصحف، لون الزخرفة) بتتقرأ من
/// [RafiqColors].
ThemeData rafiqThemeData({
  required RafiqPalette palette,
  required Brightness brightness,
  required MushafPageTreatment treatment,
}) {
  final colors = rafiqColorsFor(
    palette: palette,
    brightness: brightness,
    treatment: treatment,
  );
  final dark = brightness == Brightness.dark;
  final onError = dark ? colors.ground : colors.paper;

  final scheme = ColorScheme(
    brightness: brightness,
    primary: colors.accent,
    onPrimary: colors.onAccent,
    primaryContainer: colors.accentFill,
    onPrimaryContainer: colors.accent,
    secondary: colors.accent,
    onSecondary: colors.onAccent,
    secondaryContainer: colors.accentFill,
    onSecondaryContainer: colors.barInk,
    tertiary: colors.ornament,
    onTertiary: dark ? colors.ground : colors.barSurface,
    tertiaryContainer: Color.lerp(colors.barSurface, colors.ornament, 0.18)!,
    onTertiaryContainer: colors.barInk,
    error: colors.error,
    onError: onError,
    errorContainer: Color.lerp(colors.barSurface, colors.error, 0.18)!,
    onErrorContainer: colors.barInk,
    surface: colors.ground,
    onSurface: colors.barInk,
    onSurfaceVariant: colors.mutedInk,
    surfaceContainerLowest: colors.barSurface,
    surfaceContainerLow: colors.barSurface,
    surfaceContainer: colors.barSurface,
    surfaceContainerHigh: Color.lerp(colors.barSurface, colors.lines, 0.45)!,
    surfaceContainerHighest: colors.lines,
    outline: colors.lines,
    outlineVariant: Color.lerp(colors.lines, colors.barSurface, 0.45)!,
    shadow: colors.pageShadow,
    scrim: const Color(0x66000000),
    inverseSurface: colors.barInk,
    onInverseSurface: colors.barSurface,
    inversePrimary: colors.accentFill,
    surfaceTint: colors.accent,
  );

  return ThemeData(
    useMaterial3: true,
    brightness: brightness,
    colorScheme: scheme,
    scaffoldBackgroundColor: colors.ground,
    canvasColor: colors.barSurface,
    cardColor: colors.barSurface,
    dividerColor: colors.lines,
    appBarTheme: AppBarTheme(
      backgroundColor: colors.barSurface,
      foregroundColor: colors.barInk,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
    ),
    drawerTheme: DrawerThemeData(
      backgroundColor: colors.barSurface,
      surfaceTintColor: Colors.transparent,
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: colors.barSurface,
      modalBackgroundColor: colors.barSurface,
      surfaceTintColor: Colors.transparent,
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: colors.barSurface,
      surfaceTintColor: Colors.transparent,
    ),
    cardTheme: CardThemeData(
      color: colors.barSurface,
      surfaceTintColor: Colors.transparent,
    ),
    dividerTheme: DividerThemeData(color: colors.lines, space: 1, thickness: 1),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: colors.barInk,
      contentTextStyle: TextStyle(color: colors.barSurface, fontSize: 14),
      actionTextColor: colors.accent,
    ),
    progressIndicatorTheme: ProgressIndicatorThemeData(color: colors.accent),
    extensions: <ThemeExtension<dynamic>>[colors],
  );
}
