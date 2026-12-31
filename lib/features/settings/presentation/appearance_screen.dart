import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rafiq/core/help/help_button.dart';
import 'package:rafiq/core/theme/mushaf_page_ink.dart';
import 'package:rafiq/core/theme/rafiq_palette.dart';
import 'package:rafiq/core/theme/theme_settings.dart';

/// شاشة المظهر: نظام الألوان، الوضع (نهاري/ليلي)، وشكل صفحة المصحف بالليل.
/// الاختيارات بتتحفظ في ملف الإعدادات وبترجع زي ما هي أول ما التطبيق يفتح.
class AppearanceScreen extends ConsumerWidget {
  const AppearanceScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(themeSettingsProvider);
    final controller = ref.read(themeSettingsProvider.notifier);

    return Scaffold(
      appBar: AppBar(
        title: const Text('المظهر والألوان'),
        actions: const [HelpButton(helpKey: 'appearance')],
      ),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 24),
        children: [
          _sectionTitle(context, 'نظام الألوان'),
          for (final palette in RafiqPalette.values)
            _ChoiceTile(
              title: palette.label,
              subtitle: palette.description,
              selected: settings.palette == palette,
              onTap: () => controller.setPalette(palette),
              leading: _PaletteSwatch(palette: palette),
            ),
          _sectionTitle(context, 'الوضع'),
          for (final option in _modeOptions)
            _ChoiceTile(
              title: option.label,
              subtitle: option.description,
              selected: settings.mode == option.mode,
              onTap: () => controller.setMode(option.mode),
              leading: _IconBadge(icon: option.icon),
            ),
          _sectionTitle(context, 'صفحة المصحف في الوضع الليلي'),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
            child: Text(
              settings.mode == ThemeMode.light
                  ? 'الاختيار ده بيظهر لما تحوّل على الوضع الليلي. في النهاري الصفحة بتاخد ورق النظام اللوني نفسه.'
                  : 'شكل ورق الصفحة وحبرها. الواجهة كلها بتفضل على النظام اللوني اللي اخترته.',
              style: TextStyle(
                fontSize: 12,
                height: 1.5,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          for (final treatment in MushafPageTreatment.values)
            _ChoiceTile(
              title: treatment.label,
              subtitle: treatment.description,
              selected: settings.treatment == treatment,
              onTap: () => controller.setTreatment(treatment),
              leading: _PageSwatch(
                treatment: treatment,
                palette: settings.palette,
              ),
            ),
          const SizedBox(height: 18),
          _sectionTitle(context, 'معاينة'),
          _PreviewCard(settings: settings),
        ],
      ),
    );
  }

  Widget _sectionTitle(BuildContext context, String text) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 18, 16, 6),
    child: Text(
      text,
      style: Theme.of(context).textTheme.titleMedium?.copyWith(
        fontWeight: FontWeight.bold,
        color: Theme.of(context).colorScheme.primary,
      ),
    ),
  );
}

class _ModeOption {
  const _ModeOption(this.mode, this.label, this.description, this.icon);
  final ThemeMode mode;
  final String label;
  final String description;
  final IconData icon;
}

const List<_ModeOption> _modeOptions = [
  _ModeOption(
    ThemeMode.system,
    'مع النظام',
    'التطبيق بيمشي مع وضع الموبايل: نهاري أو ليلي لوحده.',
    Icons.brightness_auto_outlined,
  ),
  _ModeOption(
    ThemeMode.light,
    'نهاري',
    'الشاشة نهارية دايماً، زي التطبيق من الأول.',
    Icons.light_mode_outlined,
  ),
  _ModeOption(
    ThemeMode.dark,
    'ليلي',
    'الشاشة ليلية دايماً.',
    Icons.dark_mode_outlined,
  ),
];

class _ChoiceTile extends StatelessWidget {
  const _ChoiceTile({
    required this.title,
    required this.subtitle,
    required this.selected,
    required this.onTap,
    this.leading,
  });

  final String title;
  final String subtitle;
  final bool selected;
  final VoidCallback onTap;
  final Widget? leading;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final titleColor = selected ? scheme.onPrimaryContainer : scheme.onSurface;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      child: Material(
        color: selected ? scheme.primaryContainer : scheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
            child: Row(
              children: [
                if (leading != null) ...[leading!, const SizedBox(width: 12)],
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          color: titleColor,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        subtitle,
                        style: TextStyle(
                          fontSize: 12,
                          height: 1.45,
                          color: selected
                              ? titleColor.withValues(alpha: 0.85)
                              : scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Icon(
                  selected ? Icons.check_circle : Icons.circle_outlined,
                  color: selected ? scheme.primary : scheme.outline,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// تلات دواير صغيرين: أرضية الشاشة، ورق المصحف، والأكسنت.
class _PaletteSwatch extends StatelessWidget {
  const _PaletteSwatch({required this.palette});

  final RafiqPalette palette;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final colors = rafiqPaletteColors(
      palette,
      dark ? Brightness.dark : Brightness.light,
    );
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final color in [colors.ground, colors.paper, colors.accent])
          Container(
            width: 16,
            height: 30,
            margin: const EdgeInsetsDirectional.only(end: 3),
            decoration: BoxDecoration(
              color: color,
              borderRadius: BorderRadius.circular(5),
              border: Border.all(
                color: Theme.of(context).colorScheme.outlineVariant,
              ),
            ),
          ),
      ],
    );
  }
}

class _IconBadge extends StatelessWidget {
  const _IconBadge({required this.icon});

  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      width: 30,
      height: 30,
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(9),
      ),
      child: Icon(icon, size: 18, color: scheme.primary),
    );
  }
}

/// مربع صغير بشكل الصفحة: الورق والحبر والزخرفة.
class _PageSwatch extends StatelessWidget {
  const _PageSwatch({required this.treatment, required this.palette});

  final MushafPageTreatment treatment;
  final RafiqPalette palette;

  @override
  Widget build(BuildContext context) {
    final page = mushafPageInk(
      palette: palette,
      brightness: Brightness.dark,
      treatment: treatment,
    );
    return Container(
      width: 34,
      height: 30,
      decoration: BoxDecoration(
        color: page.paper,
        borderRadius: BorderRadius.circular(5),
        border: Border.all(color: page.ornament, width: 1.5),
      ),
      alignment: Alignment.center,
      child: Text('ﷲ', style: TextStyle(color: page.ink, fontSize: 14)),
    );
  }
}

/// معاينة حية: الورق والحبر والزخرفة والتظليلات بالألوان المختارة دلوقتي.
class _PreviewCard extends StatelessWidget {
  const _PreviewCard({required this.settings});

  final RafiqThemeSettings settings;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final page = mushafPageInk(
      palette: settings.palette,
      brightness: dark ? Brightness.dark : Brightness.light,
      treatment: settings.treatment,
    );
    final colors = rafiqPaletteColors(
      settings.palette,
      dark ? Brightness.dark : Brightness.light,
    );

    Widget strip(Color color, String label) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 14,
          height: 14,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(4),
            border: Border.all(color: scheme.outlineVariant),
          ),
        ),
        const SizedBox(width: 4),
        Text(
          label,
          style: TextStyle(fontSize: 11, color: scheme.onSurfaceVariant),
        ),
      ],
    );

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Container(
        padding: const EdgeInsets.fromLTRB(14, 14, 14, 12),
        decoration: BoxDecoration(
          color: page.paper,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: page.ornament, width: 2),
          boxShadow: [
            BoxShadow(
              color: colors.pageShadow,
              blurRadius: 12,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Column(
          children: [
            Text(
              'بِسْمِ اللَّهِ الرَّحْمَٰنِ الرَّحِيمِ ﴿١﴾',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 22, height: 1.9, color: page.ink),
            ),
            const SizedBox(height: 6),
            Wrap(
              alignment: WrapAlignment.center,
              spacing: 12,
              runSpacing: 6,
              children: [
                strip(colors.searchHighlight, 'البحث'),
                strip(colors.audioHighlight, 'الصوت'),
                strip(colors.wirdHighlight, 'الورد'),
              ],
            ),
            const SizedBox(height: 10),
            Wrap(
              alignment: WrapAlignment.center,
              spacing: 10,
              runSpacing: 6,
              children: [
                _chip(scheme, scheme.primary, scheme.onPrimary, 'الشريط'),
                _chip(
                  scheme,
                  scheme.surfaceContainerLow,
                  scheme.onSurface,
                  'سطح',
                ),
                Text(
                  'تنبيه',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    color: colors.warning,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _chip(
    ColorScheme scheme,
    Color background,
    Color foreground,
    String label,
  ) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: Text(label, style: TextStyle(fontSize: 11, color: foreground)),
    );
  }
}
