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
      itemBuilder: (context, i) => ListTile(
        leading: CircleAvatar(
          child: Text('${i + 1}', style: const TextStyle(fontSize: 13)),
        ),
        title: Text(
          title(i),
          style: TextStyle(
            fontSize: 17,
            fontWeight: (bold?.call(i) ?? true)
                ? FontWeight.w600
                : FontWeight.normal,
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
      ),
    );
  }

  static const _quarterNames = ['', 'ربع ', 'نصف ', 'ثلاثة أرباع '];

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
            _list(
              hizbQuarterStarts,
              (i) => '${_quarterNames[i % 4]}الحزب ${i ~/ 4 + 1}',
              bold: (i) => i % 4 == 0,
              showText: true,
            ),
            _list(manzilStarts, (i) => 'المنزل ${i + 1}'),
          ],
        ),
      ),
    );
  }
}
