// بطاقة الآية: بتظهر بالضغط المطوّل على كلمة. فيها الآية كاملة (تتقلب بالسحب)،
// الكلمة المختارة بلون مختلف، وتحتها تبويبات: المعنى / الإعراب / القراءات.
// نص الآية بيتعرض زي ما هو من غير أي تعديل.

import 'package:flutter/material.dart';
import 'package:rafiq/core/theme/rafiq_theme.dart';
import 'package:rafiq/features/mushaf/presentation/tafsir_screen.dart';
import 'package:rafiq/features/quran/data/offline_quran_data.dart';
import 'package:rafiq/features/quran/domain/entities/quran_entities.dart';
import 'package:rafiq/features/quran_tools/data/quran_tools_api.dart';
import 'package:rafiq/features/quran_tools/data/quran_tools_store.dart';
import 'package:rafiq/features/share_ayah/presentation/share_ayah_sheet.dart';
import 'package:rafiq/features/wird/data/wird_quran.dart';
import 'package:rafiq/features/wird/data/wird_store.dart';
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

  /// الأوراد والختمات اللي المستخدم عملها — شيب تحت المحتوى. null لحد ما تتحمل.
  List<WirdPlan>? _plans;
  WirdQuran? _wirdQuran;

  /// رسالة بتظهر تحت الشيب لو الآية مش في الورد (أو متسجلة قبل كده).
  String? _chipNote;

  @override
  void initState() {
    super.initState();
    _global = widget.startGlobal;
    _word = widget.startWord < 1 ? 1 : widget.startWord;
    _pages = PageController(initialPage: _global - 1);
    _refresh();
    _loadWirds();
  }

  Future<void> _loadWirds() async {
    try {
      final data = await WirdStore.load();
      final q = await WirdQuran.load();
      if (!mounted) return;
      setState(() {
        _plans = data.plans;
        _wirdQuran = q;
      });
    } catch (e) {
      debugPrint('ayah card wirds failed: $e');
      if (mounted) setState(() => _plans = const <WirdPlan>[]);
    }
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

  /// دوسة على شيب ورد: يسجّل في الورد ده لحد الآية اللي في البطاقة.
  /// لو الآية برّه الورد، بنقول للمستخدم هنا في البطاقة ونغيّرش حاجة.
  void _tapWirdChip(WirdPlan plan) {
    final q = _wirdQuran;
    if (q == null) return;
    final g = _global;
    final fit = WirdStore.fitOf(plan, q, g);
    if (fit != WirdAyahFit.inside) {
      setState(() => _chipNote = _chipNoteFor(plan, q, fit));
      return;
    }
    final ctx = widget.parentContext;
    Navigator.of(context).pop();
    if (ctx.mounted) WirdMark.planAt(ctx, plan, g);
  }

  String _chipNoteFor(WirdPlan plan, WirdQuran q, WirdAyahFit fit) {
    final span = WirdStore.spanLabel(plan, q);
    return switch (fit) {
      WirdAyahFit.finished => '«${plan.name}» خلص خلاص، مفيش فيه نصيب فاضل.',
      WirdAyahFit.alreadyRead =>
        '«${plan.name}»: الآية دي متسجلة قبل كده، مفيش حاجة اتغيرت.',
      WirdAyahFit.outside =>
        'الآية دي خارج نطاق «${plan.name}»'
            '${span.isEmpty ? '' : ' ($span)'}. مفيش حاجة اتسجلت.',
      WirdAyahFit.inside => '',
    };
  }

  Widget _wirdChip(WirdPlan plan, WirdQuran? q) {
    final theme = Theme.of(context);
    final color = theme.colorScheme.primary;
    final fits =
        q != null && WirdStore.fitOf(plan, q, _global) == WirdAyahFit.inside;
    return Opacity(
      opacity: fits ? 1 : 0.55,
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: q == null ? null : () => _tapWirdChip(plan),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.10),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: color.withValues(alpha: 0.35)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.event_available_outlined, size: 20, color: color),
              const SizedBox(width: 6),
              Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    plan.name,
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  Text(
                    plan.kind.label,
                    style: TextStyle(
                      fontSize: 10,
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// شيب الأوراد والختمات اللي المستخدم عملها. كل شيب بيسجّل في ورده لحد
  /// الآية اللي في البطاقة.
  Widget _wirdChips() {
    final plans = _plans;
    if (plans == null || plans.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 10, bottom: 6),
          child: Text(
            'دوس على وردك علشان تسجّل إنك قريت لحد الآية دي.',
            style: TextStyle(
              fontSize: 11,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
        ),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              for (final plan in plans)
                Padding(
                  padding: const EdgeInsetsDirectional.only(end: 8),
                  child: _wirdChip(plan, _wirdQuran),
                ),
            ],
          ),
        ),
        if (_chipNote != null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              _chipNote!,
              style: TextStyle(
                fontSize: 12,
                color: Theme.of(context).colorScheme.error,
              ),
            ),
          ),
      ],
    );
  }

  Widget _ayahPage(int index) {
    final a = widget.quran.ayahs[index];
    final words = a.text.split(' ');
    final isCurrent = a.number == _global;
    // آية صغيرة على ورق المصحف: نفس ورق وحبر الصفحة اللي المستخدم اختارها.
    final rc = RafiqColors.of(context);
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
                      ? rc.searchHighlight
                      : null,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  words[i],
                  textDirection: TextDirection.rtl,
                  style: TextStyle(
                    fontSize: 25,
                    height: 1.9,
                    color: (isCurrent && i + 1 == _word)
                        ? rc.onSearchHighlight
                        : rc.pageInk,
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
                color: on ? color : Theme.of(context).colorScheme.outlineVariant,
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
          TextSpan(
            text: 'المحتوى من مركز تفسير للدراسات القرآنية - مصحف سورة.',
            style: TextStyle(
              fontSize: 12,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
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
    final rc = RafiqColors.of(context);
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
                    color: rc.pagePaper,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: PageView.builder(
                    controller: _pages,
                    itemCount: widget.quran.ayahs.length,
                    onPageChanged: (i) {
                      setState(() {
                        _global = i + 1;
                        _word = 1;
                        _chipNote = null;
                        _refresh();
                      });
                      widget.onAyahChanged(_global);
                    },
                    itemBuilder: (_, i) => _ayahPage(i),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Text(
                    'اسحب يمين وشمال للآية اللي قبلها وبعدها. اضغط على أي كلمة لاختيارها.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 11,
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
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
                    border: Border.all(
                      color: Theme.of(context).colorScheme.outline,
                    ),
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
                _wirdChips(),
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
