import 'package:rafiq/core/help/help_button.dart';
import 'package:rafiq/core/theme/rafiq_theme.dart';
import 'package:flutter/material.dart';
import 'package:rafiq/features/index/data/quran_index_data.dart';
import 'package:rafiq/features/mushaf/presentation/mushaf_reader_screen.dart';
import 'package:rafiq/features/quran/data/offline_quran_data.dart';
import 'package:rafiq/features/quran/presentation/surahs_screen.dart';

/// Index with side-by-side tabs: surahs, juz, hizb, manzil.
class IndexScreen extends StatefulWidget {
  const IndexScreen({super.key});
  @override
  State<IndexScreen> createState() => _IndexScreenState();
}

class _IndexScreenState extends State<IndexScreen> {
  Map<int, String> _names = const {};
  Map<int, String> _texts = const {}; // surah * 1000 + ayah -> ayah text

  @override
  void initState() {
    super.initState();
    OfflineQuranData.load()
        .then((d) {
          if (mounted) {
            setState(() {
              _names = {for (final s in d.surahs) s.number: s.name};
              _texts = {
                for (final a in d.ayahs)
                  a.surahNumber * 1000 + a.numberInSurah: a.text,
              };
            });
          }
        })
        .catchError((_) {});
  }

  void _open(List<int> data, int i) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => MushafReaderScreen(initialPage: data[i * 3 + 2]),
      ),
    );
  }

  Widget _tile(
    List<int> data,
    int i, {
    required String title,
    bool bold = true,
    bool showText = false,
    Color? color,
  }) {
    final colors = RafiqColors.of(context);
    final surah = data[i * 3];
    final ayah = data[i * 3 + 1];
    final page = data[i * 3 + 2];
    final ayahText = _texts[surah * 1000 + ayah];
    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 4, 10, 4),
      child: Material(
        color: color ?? colors.barSurface,
        borderRadius: BorderRadius.circular(13),
        child: InkWell(
          borderRadius: BorderRadius.circular(13),
          onTap: () => _open(data, i),
          child: Container(
            padding: const EdgeInsets.fromLTRB(12, 9, 12, 9),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(13),
              border: Border.all(color: colors.lines),
            ),
            child: Row(
              children: [
                // رقم العنصر في الترتيب، مش رقم الصفحة.
                Container(
                  width: 28,
                  height: 28,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: colors.accentFill,
                    borderRadius: BorderRadius.circular(9),
                  ),
                  child: Text(
                    '${i + 1}',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: colors.accent,
                    ),
                  ),
                ),
                const SizedBox(width: 11),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: bold ? FontWeight.w700 : FontWeight.w600,
                          color: colors.barInk,
                        ),
                      ),
                      // أول آية في العنصر، على ورق زي صفحة المصحف، في سطر واحد.
                      if (showText && ayahText != null)
                        Container(
                          margin: const EdgeInsets.only(top: 4),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 1,
                          ),
                          decoration: BoxDecoration(
                            color: colors.pagePaper,
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(
                              color: colors.pageOrnament.withValues(
                                alpha: 0.35,
                              ),
                            ),
                          ),
                          child: Text(
                            ayahText,
                            textDirection: TextDirection.rtl,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 15,
                              height: 1.5,
                              color: colors.pageInk,
                            ),
                          ),
                        ),
                      Padding(
                        padding: const EdgeInsets.only(top: 3),
                        child: Text(
                          'سورة ${_names[surah] ?? surah} • الآية $ayah',
                          style: TextStyle(
                            fontSize: 10.5,
                            color: colors.mutedInk,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                // رقم الصفحة هو اللي بيتضغط، فبقاله شيب واضح.
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: colors.accentFill,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    'صفحة $page',
                    style: TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w700,
                      color: colors.accent,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _list(
    List<int> data,
    String Function(int) title, {
    bool Function(int)? bold,
    bool showText = false,
  }) {
    final count = data.length ~/ 3;
    return ListView.builder(
      padding: const EdgeInsets.only(top: 4, bottom: 12),
      itemCount: count,
      itemBuilder: (context, i) => _tile(
        data,
        i,
        title: title(i),
        bold: bold?.call(i) ?? true,
        showText: showText,
      ),
    );
  }

  static const _quarterNames = ['', 'ربع ', 'نصف ', 'ثلاثة أرباع '];

  /// أسماء الأجزاء بالترتيب، من الجزء الأول للجزء الثلاثين.
  static const List<String> _juzNames = [
    'الأول',
    'الثاني',
    'الثالث',
    'الرابع',
    'الخامس',
    'السادس',
    'السابع',
    'الثامن',
    'التاسع',
    'العاشر',
    'الحادي عشر',
    'الثاني عشر',
    'الثالث عشر',
    'الرابع عشر',
    'الخامس عشر',
    'السادس عشر',
    'السابع عشر',
    'الثامن عشر',
    'التاسع عشر',
    'العشرون',
    'الحادي والعشرون',
    'الثاني والعشرون',
    'الثالث والعشرون',
    'الرابع والعشرون',
    'الخامس والعشرون',
    'السادس والعشرون',
    'السابع والعشرون',
    'الثامن والعشرون',
    'التاسع والعشرون',
    'الثلاثون',
  ];

  static const int _quartersPerHizb = 4;
  static const int _hizbsPerJuz = 2;

  /// تبويب الأحزاب: كل جزئين (٨ أرباع) تحت عنوان جزئهم، والعنوان بيثبت في
  /// أعلى الشاشة لحد ما عنوان الجزء اللي بعده ياخد مكانه. صف الحزب نفسه
  /// (اللي من غير ربع أو نصف أو ثلاثة أرباع) خلفيته خضراء فاتحة.
  Widget _hizbList(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final hizbColor = colors.primary.withValues(alpha: 0.15);
    final count = hizbQuarterStarts.length ~/ 3;
    const perJuz = _hizbsPerJuz * _quartersPerHizb;
    final juzCount = (count + perJuz - 1) ~/ perJuz;
    return CustomScrollView(
      slivers: [
        for (var j = 0; j < juzCount; j++)
          // كل جزء مجموعة لوحده، فالعنوان بيثبت جوّه مجموعته بس، وأول ما
          // تيجي مجموعة الجزء اللي بعده بتزقّه لفوق وتاخد مكانه.
          SliverMainAxisGroup(
            slivers: [
              SliverPersistentHeader(
                pinned: true,
                delegate: _JuzHeaderDelegate(
                  label: 'الجزء ${_juzNames[j]}',
                  background: colors.surface,
                  foreground: colors.primary,
                  dividerColor: colors.outlineVariant,
                ),
              ),
              SliverList.builder(
                itemCount: count - j * perJuz < perJuz
                    ? count - j * perJuz
                    : perJuz,
                itemBuilder: (context, k) {
                  final i = j * perJuz + k;
                  final quarter = i % _quartersPerHizb;
                  final hizb = i ~/ _quartersPerHizb + 1;
                  return _tile(
                    hizbQuarterStarts,
                    i,
                    title: '${_quarterNames[quarter]}الحزب $hizb',
                    bold: quarter == 0,
                    showText: true,
                    color: quarter == 0 ? hizbColor : null,
                  );
                },
              ),
            ],
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = RafiqColors.of(context);
    return DefaultTabController(
      length: 4,
      child: Scaffold(
        appBar: AppBar(
          actions: [const HelpButton(helpKey: 'index')],
          title: const Text('الفهرس'),
          centerTitle: true,
        ),
        body: Column(
          children: [
            // التبويبات أزرار في أول الصفحة بدل خط تحت العنوان.
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 2),
              child: Container(
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  color: colors.barSurface,
                  borderRadius: BorderRadius.circular(13),
                  border: Border.all(color: colors.lines),
                ),
                child: TabBar(
                  isScrollable: false,
                  dividerColor: Colors.transparent,
                  dividerHeight: 0,
                  indicatorSize: TabBarIndicatorSize.tab,
                  indicator: BoxDecoration(
                    color: colors.accent,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  labelColor: colors.onAccent,
                  unselectedLabelColor: colors.mutedInk,
                  labelStyle: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                  unselectedLabelStyle: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                  labelPadding: EdgeInsets.zero,
                  tabs: const [
                    Tab(height: 34, text: 'السور'),
                    Tab(height: 34, text: 'الأجزاء'),
                    Tab(height: 34, text: 'الأحزاب'),
                    Tab(height: 34, text: 'المنازل'),
                  ],
                ),
              ),
            ),
            Expanded(
              child: TabBarView(
                children: [
                  const SurahsScreen(embedded: true),
                  _list(juzStarts, (i) => 'الجزء ${i + 1}', showText: true),
                  _hizbList(context),
                  _list(manzilStarts, (i) => 'المنزل ${i + 1}'),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// عنوان الجزء اللي بيثبت في أعلى تبويب الأحزاب لحد ما اللي بعده يزقّه.
class _JuzHeaderDelegate extends SliverPersistentHeaderDelegate {
  const _JuzHeaderDelegate({
    required this.label,
    required this.background,
    required this.foreground,
    required this.dividerColor,
  });

  final String label;
  final Color background;
  final Color foreground;
  final Color dividerColor;

  static const double _height = 38;

  @override
  double get minExtent => _height;

  @override
  double get maxExtent => _height;

  @override
  Widget build(
    BuildContext context,
    double shrinkOffset,
    bool overlapsContent,
  ) {
    return Container(
      height: _height,
      alignment: AlignmentDirectional.centerStart,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      decoration: BoxDecoration(
        color: background,
        border: Border(bottom: BorderSide(color: dividerColor)),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 15,
          fontWeight: FontWeight.w700,
          color: foreground,
        ),
      ),
    );
  }

  @override
  bool shouldRebuild(_JuzHeaderDelegate oldDelegate) =>
      oldDelegate.label != label ||
      oldDelegate.background != background ||
      oldDelegate.foreground != foreground ||
      oldDelegate.dividerColor != dividerColor;
}
