// بطاقة الآية: بتظهر بالضغط المطوّل على كلمة. فيها الآية كاملة (تتقلب بالسحب)،
// الكلمة المختارة بلون مختلف، وتحتها تبويبات: المعنى / الإعراب / القراءات.
// نص الآية بيتعرض زي ما هو من غير أي تعديل.

import 'package:flutter/material.dart';
import 'package:rafiq/features/mushaf/presentation/tafsir_screen.dart';
import 'package:rafiq/features/quran/data/offline_quran_data.dart';
import 'package:rafiq/features/quran/domain/entities/quran_entities.dart';
import 'package:rafiq/features/quran_tools/data/quran_tools_api.dart';
import 'package:rafiq/features/quran_tools/data/quran_tools_store.dart';
import 'package:rafiq/features/share_ayah/presentation/share_ayah_sheet.dart';
import 'package:rafiq/features/wird/presentation/wird_mark.dart';
import 'package:rafiq/features/word_meanings/data/word_meanings_repository.dart';

/// بيفتح البطاقة. [onAyahChanged] بيتنادى بالرقم العام للآية لما تتغير بالسحب.
Future<void> showAyahCard(
  BuildContext context, {
  required int global,
  required int word,
  required bool wirdHere,
  required ValueChanged<int> onAyahChanged,
}) async {
  final quran = await OfflineQuranData.load();
  if (!context.mounted) return;
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (sheetContext) => _AyahCard(
      parentContext: context,
      quran: quran,
      startGlobal: global,
      startWord: word,
      wirdHere: wirdHere,
      onAyahChanged: onAyahChanged,
    ),
  );
}

class _Tools {
  _Tools(this.ierab, this.tajweed, this.qiraat, this.qiraatOnline);
  final String? ierab;
  final String? tajweed;
  final String? qiraat;
  final bool qiraatOnline;
}

Future<_Tools> _loadTools(int sura, int ayah, int word) async {
  String? ierab;
  var online = true;
  final ierabSura = await QuranToolsStore.readSura(QuranToolsStore.ierab, sura);
  final ierabAyah = ierabSura?[ayah];
  if (ierabAyah != null) {
    final lines = parseIerab(ierabAyah);
    if (word >= 1 && word <= lines.length) ierab = lines[word - 1].text;
  }
  final tajweedSura =
      await QuranToolsStore.readSura(QuranToolsStore.tajweed, sura);
  final tajweed = tajweedSura?[ayah];
  var words = await QuranToolsStore.readQiraatAyah(sura, ayah);
  if (words == null) {
    try {
      words = await QuranToolsApi.instance.fetchQiraatAyah(sura, ayah);
      await QuranToolsStore.writeQiraatAyah(sura, ayah, words);
    } catch (_) {
      online = false;
    }
  }
  return _Tools(ierab, tajweed, words?[word], online);
}

class _AyahCard extends StatefulWidget {
  const _AyahCard({
    required this.parentContext,
    required this.quran,
    required this.startGlobal,
    required this.startWord,
    required this.wirdHere,
    required this.onAyahChanged,
  });

  final BuildContext parentContext;
  final OfflineQuranData quran;
  final int startGlobal;
  final int startWord;
  final bool wirdHere;
  final ValueChanged<int> onAyahChanged;

  @override
  State<_AyahCard> createState() => _AyahCardState();
}

class _AyahCardState extends State<_AyahCard> {
  late final PageController _pages;
  late int _global;
  late int _word;
  int _tab = 0;
  Future<WordMeanings>? _meanings;
  Future<_Tools>? _tools;

  @override
  void initState() {
    super.initState();
    _global = widget.startGlobal;
    _word = widget.startWord < 1 ? 1 : widget.startWord;
    _pages = PageController(initialPage: _global - 1);
    _refresh();
  }

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  QuranAyah get _ayah => widget.quran.ayahs[_global - 1];

  void _refresh() {
    final a = _ayah;
    _meanings = WordMeaningsRepository.lookup(a.surahNumber, a.numberInSurah, _word);
    _tools = _loadTools(a.surahNumber, a.numberInSurah, _word);
  }

  void _pickWord(int w) {
    setState(() {
      _word = w;
      _refresh();
    });
  }

  Widget _ayahPage(int index) {
    final a = widget.quran.ayahs[index];
    final words = a.text.split(' ');
    final isCurrent = a.number == _global;
    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      child: Wrap(
        alignment: WrapAlignment.center,
        textDirection: TextDirection.rtl,
        spacing: 2,
        runSpacing: 2,
        children: [
          for (var i = 0; i < words.length; i++)
            GestureDetector(
              onTap: isCurrent ? () => _pickWord(i + 1) : null,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                decoration: BoxDecoration(
                  color: (isCurrent && i + 1 == _word)
                      ? const Color(0xFFF6C445)
                      : null,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  words[i],
                  textDirection: TextDirection.rtl,
                  style: const TextStyle(
                    fontSize: 25,
                    height: 1.9,
                    color: Colors.black87,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _tabButton(int i, String label) {
    final on = _tab == i;
    final color = Theme.of(context).colorScheme.primary;
    return Expanded(
      child: InkWell(
        onTap: () => setState(() => _tab = i),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 8),
          decoration: BoxDecoration(
            border: Border(
              bottom: BorderSide(
                width: 3,
                color: on ? color : Colors.black12,
              ),
            ),
          ),
          child: Text(
            label,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontWeight: on ? FontWeight.bold : FontWeight.normal,
              color: on ? color : null,
            ),
          ),
        ),
      ),
    );
  }

  Widget _note(String text) => Padding(
    padding: const EdgeInsets.all(4),
    child: Text(text, style: const TextStyle(fontSize: 16, height: 1.6)),
  );

  Widget _meaningBody() {
    return FutureBuilder<WordMeanings>(
      future: _meanings,
      builder: (context, snap) {
        if (snap.connectionState != ConnectionState.done) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snap.hasError || snap.data == null) {
          return _note('تعذر تحميل معنى الكلمة.');
        }
        final m = snap.data!;
        final spans = <InlineSpan>[];
        for (var b = 0; b < m.bookNames.length; b++) {
          final list = m.forBook(b);
          if (list.isEmpty) continue;
          spans.add(
            TextSpan(
              text: 'من: ${m.bookNames[b][0]}\n',
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.bold,
                color: Theme.of(context).colorScheme.primary,
              ),
            ),
          );
          for (final e in list) {
            spans.add(
              TextSpan(
                text: '${e.isPhrase ? '${e.phrase}: ' : ''}${e.meaning}\n',
                style: const TextStyle(fontSize: 18, height: 1.6),
              ),
            );
          }
        }
        if (spans.isEmpty) return _note('مفيش معنى للكلمة دي في مصادرنا.');
        return SelectableText.rich(
          TextSpan(children: spans),
          textDirection: TextDirection.rtl,
        );
      },
    );
  }

  Widget _toolsBody(int tab) {
    return FutureBuilder<_Tools>(
      future: _tools,
      builder: (context, snap) {
        if (snap.connectionState != ConnectionState.done) {
          return const Center(child: CircularProgressIndicator());
        }
        final d = snap.data;
        final spans = <InlineSpan>[];
        TextSpan head(String t) => TextSpan(
          text: '$t\n',
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.bold,
            color: Theme.of(context).colorScheme.primary,
          ),
        );
        TextSpan body(String t) =>
            TextSpan(text: '$t\n', style: const TextStyle(fontSize: 18, height: 1.6));
        if (tab == 1) {
          spans.add(head('إعراب الكلمة'));
          final i = d?.ierab;
          spans.add(body(
            (i == null || i.trim().isEmpty)
                ? 'الإعراب لسه بيتنزل، جرب بعد شوية.'
                : i,
          ));
        } else if (tab == 2) {
          spans.add(head('تجويد الآية'));
          final t = d?.tajweed;
          spans.add(body(
            (t == null || t.trim().isEmpty)
                ? 'شرح التجويد لسه بيتنزل، جرب بعد شوية.'
                : t,
          ));
        } else {
          final q = d?.qiraat;
          final noDiff =
              q != null && q.contains('لا خلاف بين القراء') && !q.contains('@');
          spans.add(head('قراءات الكلمة'));
          spans.add(body(
            noDiff
                ? 'مفيش خلاف بين القراء في الكلمة دي.'
                : (q == null || q.trim().isEmpty)
                ? ((d?.qiraatOnline ?? false)
                      ? 'مفيش قراءات متاحة للكلمة دي.'
                      : 'القراءات محتاجة نت أول مرة.')
                : q,
          ));
        }
        spans.add(
          const TextSpan(
            text: 'المحتوى من مركز تفسير للدراسات القرآنية - مصحف سورة.',
            style: TextStyle(fontSize: 12, color: Colors.black54),
          ),
        );
        return SelectableText.rich(
          TextSpan(children: spans),
          textDirection: TextDirection.rtl,
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final a = _ayah;
    final maxH = MediaQuery.of(context).size.height * 0.92;
    return Directionality(
      textDirection: TextDirection.rtl,
      child: SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: maxH),
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 10),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  '${a.surahNumber} • ${a.surahName} - الآية ${a.numberInSurah} - الكلمة $_word',
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
                Container(
                  height: 150,
                  margin: const EdgeInsets.only(top: 8),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF4EFE0),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: PageView.builder(
                    controller: _pages,
                    itemCount: widget.quran.ayahs.length,
                    onPageChanged: (i) {
                      setState(() {
                        _global = i + 1;
                        _word = 1;
                        _refresh();
                      });
                      widget.onAyahChanged(_global);
                    },
                    itemBuilder: (_, i) => _ayahPage(i),
                  ),
                ),
                const Padding(
                  padding: EdgeInsets.only(top: 2),
                  child: Text(
                    'اسحب يمين وشمال للآية اللي قبلها وبعدها. اضغط على أي كلمة لاختيارها.',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 11, color: Colors.black54),
                  ),
                ),
                Row(
                  children: [
                    _tabButton(0, 'المعنى'),
                    _tabButton(1, 'الإعراب'),
                    _tabButton(2, 'التجويد'),
                    _tabButton(3, 'القراءات'),
                  ],
                ),
                Container(
                  height: 170,
                  margin: const EdgeInsets.only(top: 8),
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    border: Border.all(color: Colors.black26),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Scrollbar(
                    child: SingleChildScrollView(
                      child: SizedBox(
                        width: double.infinity,
                        child: _tab == 0
                            ? _meaningBody()
                            : _toolsBody(_tab),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: FilledButton.icon(
                        onPressed: () => Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => TafsirScreen(global: _global),
                          ),
                        ),
                        icon: const Icon(Icons.menu_book_outlined),
                        label: const Text('تفسير الآية'),
                      ),
                    ),
                    IconButton(
                      tooltip: 'مشاركة الآية',
                      icon: const Icon(Icons.share_outlined),
                      onPressed: () {
                        final g = _global;
                        final ctx = widget.parentContext;
                        Navigator.of(context).pop();
                        if (ctx.mounted) showShareAyahSheet(ctx, g);
                      },
                    ),
                    if (widget.wirdHere)
                      IconButton(
                        tooltip: 'تمت القراءة حتى هنا',
                        icon: const Icon(Icons.done_all),
                        onPressed: () {
                          final g = _global;
                          final ctx = widget.parentContext;
                          Navigator.of(context).pop();
                          if (ctx.mounted) WirdMark.untilAyah(ctx, g);
                        },
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
