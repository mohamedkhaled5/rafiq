import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rafiq/core/theme/mushaf_page_ink.dart';
import 'package:rafiq/core/theme/rafiq_palette.dart';
import 'package:rafiq/core/theme/rafiq_theme.dart';
import 'package:rafiq/core/theme/theme_settings.dart';
import 'package:rafiq/features/settings/presentation/appearance_screen.dart';

/// نسبة التباين بين لونين زي ما WCAG بتحسبها.
double _contrast(Color a, Color b) {
  final la = a.computeLuminance();
  final lb = b.computeLuminance();
  final hi = la > lb ? la : lb;
  final lo = la > lb ? lb : la;
  return (hi + 0.05) / (lo + 0.05);
}

void main() {
  test('التلات أنظمة بتبني ثيم نهاري وليلي بألوانها', () {
    for (final palette in RafiqPalette.values) {
      for (final brightness in Brightness.values) {
        final theme = rafiqThemeData(
          palette: palette,
          brightness: brightness,
          treatment: MushafPageTreatment.warmNight,
        );
        expect(theme.brightness, brightness);
        expect(
          theme.scaffoldBackgroundColor,
          isNot(theme.colorScheme.surfaceContainerLow),
        );
        final colors = theme.extension<RafiqColors>();
        expect(colors, isNotNull, reason: '$palette $brightness');
        expect(colors!.palette, palette);
        expect(colors.brightness, brightness);
        // كل سطح في الواجهة بياخد لونه من الـ ColorScheme.
        expect(theme.colorScheme.primary, colors.accent);
        expect(theme.colorScheme.onPrimary, colors.onAccent);
        expect(theme.colorScheme.surface, colors.ground);
        expect(theme.colorScheme.onSurface, colors.barInk);
        expect(theme.appBarTheme.backgroundColor, colors.barSurface);
      }
    }
  });

  test('التباين في كل نظام لوني وشكل صفحة كفاية للقراءة', () {
    for (final palette in RafiqPalette.values) {
      for (final brightness in Brightness.values) {
        final theme = rafiqThemeData(
          palette: palette,
          brightness: brightness,
          treatment: MushafPageTreatment.warmNight,
        );
        final scheme = theme.colorScheme;
        // نص الواجهة على سطح الشريط.
        expect(
          _contrast(scheme.onSurface, scheme.surfaceContainerLow),
          greaterThan(4.5),
          reason: '$palette $brightness علىSurface',
        );
        // حبر الشريط على الأكسنت (الشريط السفلي).
        expect(
          _contrast(scheme.onPrimary, scheme.primary),
          greaterThan(4.5),
          reason: '$palette $brightness onPrimary',
        );
        // ورق الصفحة وحبرها في التلات معالجات.
        for (final treatment in MushafPageTreatment.values) {
          final page = mushafPageInk(
            palette: palette,
            brightness: brightness,
            treatment: treatment,
          );
          expect(
            _contrast(page.ink, page.paper),
            greaterThan(7),
            reason: '$palette $brightness $treatment',
          );
        }
      }
    }
  });

  test('الافتراضي زمردي، نهاري، وورق ليلي دافئ', () {
    const settings = RafiqThemeSettings.defaults;
    expect(settings.palette, RafiqPalette.zamarud);
    expect(settings.mode, ThemeMode.light);
    expect(settings.treatment, MushafPageTreatment.warmNight);
  });

  test('الاختيارات بتتحفظ وترجع زي ما هي', () {
    const settings = RafiqThemeSettings(
      palette: RafiqPalette.navyGold,
      mode: ThemeMode.dark,
      treatment: MushafPageTreatment.black,
    );
    final back = RafiqThemeSettings.fromJson(settings.toJson());
    expect(back, settings);

    // ملف قديم أو ناقص مايكسرش التطبيق: بيرجع للافتراضي.
    final broken = RafiqThemeSettings.fromJson(const {
      'palette': '???',
      'mode': '???',
    });
    expect(broken, RafiqThemeSettings.defaults);
  });

  test('الصفحة في النهاري بتاخد ورق النظام اللوني مهما كان اختيار الليل', () {
    for (final treatment in MushafPageTreatment.values) {
      final page = mushafPageInk(
        palette: RafiqPalette.warmPaper,
        brightness: Brightness.light,
        treatment: treatment,
      );
      final colors = rafiqPaletteColors(
        RafiqPalette.warmPaper,
        Brightness.light,
      );
      expect(page.paper, colors.paper);
      expect(page.ink, colors.ink);
    }
  });

  testWidgets('شاشة المظهر بتغيّر الاختيار وبتحفظه في الحالة', (tester) async {
    final container = ProviderContainer();
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: Consumer(
          builder: (context, ref, _) {
            final settings = ref.watch(themeSettingsProvider);
            return MaterialApp(
              theme: rafiqThemeData(
                palette: settings.palette,
                brightness: Brightness.light,
                treatment: settings.treatment,
              ),
              home: const AppearanceScreen(),
            );
          },
        ),
      ),
    );
    await tester.pumpAndSettle();

    // شرح الصفحة بيظهر أول مرة لوحده؛ بنقفله علشان نكمل.
    if (find.text('تمام').evaluate().isNotEmpty) {
      await tester.tap(find.text('تمام'));
      await tester.pumpAndSettle();
    }

    expect(container.read(themeSettingsProvider).palette, RafiqPalette.zamarud);

    await tester.tap(find.text('كحلي وذهبي'));
    await tester.pumpAndSettle();
    expect(
      container.read(themeSettingsProvider).palette,
      RafiqPalette.navyGold,
    );

    final darkOption = find.text('ليلي');
    await tester.scrollUntilVisible(
      darkOption,
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await tester.tap(darkOption);
    await tester.pumpAndSettle();
    expect(container.read(themeSettingsProvider).mode, ThemeMode.dark);
  });
}
