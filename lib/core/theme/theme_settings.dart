import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';
import 'package:rafiq/core/theme/mushaf_page_ink.dart';
import 'package:rafiq/core/theme/rafiq_palette.dart';

/// اختيارات المستخدم التلاتة: النظام اللوني، الوضع (نهاري/ليلي/مع النظام)،
/// وشكل صفحة المصحف في الوضع الليلي.
@immutable
class RafiqThemeSettings {
  const RafiqThemeSettings({
    this.palette = RafiqPalette.zamarud,
    this.mode = ThemeMode.light,
    this.treatment = MushafPageTreatment.warmNight,
  });

  final RafiqPalette palette;
  final ThemeMode mode;
  final MushafPageTreatment treatment;

  /// الافتراضي: زمردي، نهاري، وورق ليلي دافئ — يعني المستخدم اللي مش بيفتح
  /// الإعدادات بيفضل على هوية التطبيق زي ما هي.
  static const RafiqThemeSettings defaults = RafiqThemeSettings();

  RafiqThemeSettings copyWith({
    RafiqPalette? palette,
    ThemeMode? mode,
    MushafPageTreatment? treatment,
  }) {
    return RafiqThemeSettings(
      palette: palette ?? this.palette,
      mode: mode ?? this.mode,
      treatment: treatment ?? this.treatment,
    );
  }

  Map<String, Object?> toJson() => <String, Object?>{
    'palette': palette.storageKey,
    'mode': switch (mode) {
      ThemeMode.system => 'system',
      ThemeMode.dark => 'dark',
      ThemeMode.light => 'light',
    },
    'pageTreatment': treatment.storageKey,
  };

  /// أي مفتاح ناقص أو غلط بيرجع للافتراضي، فملف قديم أو تالف مايكسرش التطبيق.
  factory RafiqThemeSettings.fromJson(Map<String, Object?> json) {
    final mode = switch (json['mode']) {
      'system' => ThemeMode.system,
      'dark' => ThemeMode.dark,
      _ => ThemeMode.light,
    };
    return RafiqThemeSettings(
      palette: RafiqPaletteLabel.fromStorageKey(json['palette'] as String?),
      mode: mode,
      treatment: MushafPageTreatmentLabel.fromStorageKey(
        json['pageTreatment'] as String?,
      ),
    );
  }

  @override
  bool operator ==(Object other) =>
      other is RafiqThemeSettings &&
      other.palette == palette &&
      other.mode == mode &&
      other.treatment == treatment;

  @override
  int get hashCode => Object.hash(palette, mode, treatment);
}

/// حفظ الاختيارات في ملف صغير في مجلد التطبيق، زي ملف شرح الصفحات
/// (help_seen.json) بالظبط.
class RafiqThemeStore {
  static const _fileName = 'theme_settings.json';

  static Future<File> _file() async {
    final dir = await getApplicationDocumentsDirectory();
    return File('${dir.path}/$_fileName');
  }

  static Future<RafiqThemeSettings> load() async {
    try {
      final file = await _file();
      if (!await file.exists()) return RafiqThemeSettings.defaults;
      final data = jsonDecode(await file.readAsString());
      if (data is! Map) return RafiqThemeSettings.defaults;
      return RafiqThemeSettings.fromJson(Map<String, Object?>.from(data));
    } catch (e) {
      debugPrint('RafiqThemeStore.load failed: $e');
      return RafiqThemeSettings.defaults;
    }
  }

  static Future<void> save(RafiqThemeSettings settings) async {
    try {
      final file = await _file();
      await file.writeAsString(jsonEncode(settings.toJson()), flush: true);
    } catch (e) {
      debugPrint('RafiqThemeStore.save failed: $e');
    }
  }
}

/// الاختيارات اللي اتقرت من الملف قبل ما التطبيق يفتح (main بيحطها هنا).
/// من غيرها الافتراضي هو زمردي نهاري.
final initialThemeSettingsProvider = Provider<RafiqThemeSettings>(
  (ref) => RafiqThemeSettings.defaults,
);

/// الاختيارات الحالية. أي تغيير بيتحفظ في الملف على طول.
final themeSettingsProvider =
    NotifierProvider<ThemeSettingsController, RafiqThemeSettings>(
      ThemeSettingsController.new,
    );

class ThemeSettingsController extends Notifier<RafiqThemeSettings> {
  @override
  RafiqThemeSettings build() => ref.watch(initialThemeSettingsProvider);

  Future<void> setPalette(RafiqPalette palette) =>
      _update(state.copyWith(palette: palette));

  Future<void> setMode(ThemeMode mode) => _update(state.copyWith(mode: mode));

  Future<void> setTreatment(MushafPageTreatment treatment) =>
      _update(state.copyWith(treatment: treatment));

  Future<void> _update(RafiqThemeSettings next) async {
    if (next == state) return;
    state = next;
    await RafiqThemeStore.save(next);
  }
}
