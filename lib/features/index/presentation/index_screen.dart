import 'package:rafiq/core/help/help_button.dart';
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

  String _where(List<int> data, int i) {
    final surah = data[i * 3];
    final ayah = data[i * 3 + 1];
    final page = data[i * 3 + 2];
    return 'سورة ${_names[surah] ?? surah} • الآية $ayah • صفحة $page';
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
    return ListTile(
      tileColor: color,
      leading: CircleAvatar(
        child: Text('${i + 1}', style: const TextStyle(fontSize: 13)),
      ),
      title: Text(
        title,
        style: TextStyle(
          fontSize: 17,
          fontWeight: bold ? FontWeight.w600 : FontWeight.normal,
        ),
      ),
      subtitle: showText
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (_texts[data[i * 3] * 1000 + data[i * 3 + 1]] != null)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 3),
                    child: Text(
                      _texts[data[i * 3] * 1000 + data[i * 3 + 1]]!,
                      textDirection: TextDirection.rtl,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 16, height: 1.5),
                    ),
                  ),
                Text(_where(data, i)),
              ],
            )
          : Text(_where(data, i)),
      trailing: const Icon(Icons.chevron_left),
      onTap: () => _open(data, i),
    );
  }

  Widget _list(
    List<int> data,
    String Function(int) title, {
    bool Function(int)? bold,
    bool showText = false,
  }) {
    final count = data.length ~/ 3;
    return ListView.separated(
      itemCount: count,
      separatorBuilder: (_, _) =>
          const Divider(height: 1, indent: 16, endIndent: 16),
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
              SliverList.separated(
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
                separatorBuilder: (_, _) =>
                    const Divider(height: 1, indent: 16, endIndent: 16),
              ),
            ],
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 4,
      child: Scaffold(
        appBar: AppBar(
          actions: [const HelpButton(helpKey: 'index')],

          title: const Text('الفهرس'),
          centerTitle: true,
          bottom: const TabBar(
            isScrollable: true,
            tabs: [
              Tab(text: 'السور'),
              Tab(text: 'الأجزاء'),
              Tab(text: 'الأحزاب'),
              Tab(text: 'المنازل'),
            ],
          ),
        ),
        body: TabBarView(
          children: [
            const SurahsScreen(embedded: true),
            _list(juzStarts, (i) => 'الجزء ${i + 1}', showText: true),
            _hizbList(context),
            _list(manzilStarts, (i) => 'المنزل ${i + 1}'),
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
