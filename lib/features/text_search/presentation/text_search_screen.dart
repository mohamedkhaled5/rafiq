// البحث بدون نت في التفسير (المحمّل) وفي معاني الكلمات.
// بيرجّع رقم الصفحة للمصحف لما تضغط على نتيجة. مفيش أي تعديل على الآيات.

import 'package:rafiq/core/theme/rafiq_theme.dart';
import 'package:rafiq/core/help/help_button.dart';
import 'package:flutter/material.dart';
import 'package:rafiq/features/downloads/data/download_manager.dart';
import 'package:rafiq/features/quran/data/offline_quran_data.dart';
import 'package:rafiq/features/text_search/data/arabic_norm.dart';
import 'package:rafiq/features/text_search/data/text_search_data.dart';

class TextSearchScreen extends StatelessWidget {
  const TextSearchScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
          appBar: AppBar(
            actions: [const HelpButton(helpKey: 'text_search')],

            title: const Text('بحث في التفسير والمعاني'),
            bottom: const TabBar(
              tabs: [
                Tab(text: 'معاني الكلمات'),
                Tab(text: 'التفسير'),
              ],
            ),
          ),
          body: const TabBarView(children: [_MeaningsTab(), _TafsirTab()]),
        ),
      ),
    );
  }
}

/// يعمل تظليل للجزء المطابق جوه النص الأصلي (النص نفسه ما بيتغيرش).
List<InlineSpan> _highlight(
  String original,
  String query,
  TextStyle base, {
  Color markBackground = const Color(0x55FFC107),
  Color? markInk,
}) {
  final q = ArabicNorm.plain(query).trim();
  if (q.isEmpty) return [TextSpan(text: original, style: base)];
  final n = ArabicNorm.full(original);
  final at = n.text.indexOf(q);
  if (at < 0) return [TextSpan(text: original, style: base)];
  final from = n.map[at];
  final lastNorm = at + q.length - 1;
  final to = n.map[lastNorm] + 1;
  return [
    TextSpan(text: original.substring(0, from), style: base),
    TextSpan(
      text: original.substring(from, to),
      style: base.copyWith(
        fontWeight: FontWeight.bold,
        backgroundColor: markBackground,
        color: markInk,
      ),
    ),
    TextSpan(text: original.substring(to), style: base),
  ];
}

String _snippet(String original, String query) {
  final q = ArabicNorm.plain(query).trim();
  final n = ArabicNorm.full(original);
  final at = n.text.indexOf(q);
  if (at < 0 || original.length <= 220) {
    return original.length <= 220
        ? original
        : '${original.substring(0, 220)}...';
  }
  final center = n.map[at];
  var start = center - 90;
  if (start < 0) start = 0;
  var end = start + 220;
  if (end > original.length) end = original.length;
  return '${start > 0 ? '...' : ''}${original.substring(start, end)}${end < original.length ? '...' : ''}';
}

mixin _AyahLookup<T extends StatefulWidget> on State<T> {
  OfflineQuranData? quran;

  Future<void> loadQuran() async {
    final q = await OfflineQuranData.load();
    if (mounted) setState(() => quran = q);
  }

  String ref(int global) {
    final a = quran!.ayahs[global - 1];
    return '${a.surahName} : ${a.numberInSurah}';
  }

  void openPage(int global) {
    Navigator.of(context).pop<int>(quran!.ayahs[global - 1].page);
  }
}

class _MeaningsTab extends StatefulWidget {
  const _MeaningsTab();

  @override
  State<_MeaningsTab> createState() => _MeaningsTabState();
}

class _MeaningsTabState extends State<_MeaningsTab>
    with _AyahLookup<_MeaningsTab> {
  final _controller = TextEditingController();
  List<MeaningHit> _hits = const [];
  String _query = '';
  bool _inMeaning = false;
  bool _busy = false;
  bool _searched = false;

  @override
  void initState() {
    super.initState();
    loadQuran();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _run() async {
    final q = _controller.text.trim();
    if (q.isEmpty) return;
    setState(() => _busy = true);
    final hits = await TextSearchData.searchMeanings(
      q,
      inMeaningToo: _inMeaning,
    );
    if (!mounted) return;
    setState(() {
      _hits = hits;
      _query = q;
      _busy = false;
      _searched = true;
    });
  }

  @override
  Widget build(BuildContext context) {
    final shown = _hits.length > 300 ? _hits.sublist(0, 300) : _hits;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
          child: TextField(
            controller: _controller,
            textDirection: TextDirection.rtl,
            textInputAction: TextInputAction.search,
            onSubmitted: (_) => _run(),
            decoration: InputDecoration(
              hintText: 'اكتب كلمة (من غير تشكيل)',
              border: const OutlineInputBorder(),
              suffixIcon: IconButton(
                icon: const Icon(Icons.search),
                onPressed: _run,
              ),
            ),
          ),
        ),
        SwitchListTile(
          dense: true,
          title: const Text('ابحث كمان جوه نص الشرح'),
          value: _inMeaning,
          onChanged: (v) => setState(() => _inMeaning = v),
        ),
        if (_busy) const LinearProgressIndicator(),
        if (_searched && !_busy)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            child: Align(
              alignment: Alignment.centerRight,
              child: Text(
                _hits.isEmpty
                    ? 'مفيش نتائج. جرّب كلمة أقصر.'
                    : 'عدد النتائج: ${_hits.length}${_hits.length > 300 ? ' (بنعرض أول 300)' : ''}',
              ),
            ),
          ),
        Expanded(
          child: quran == null
              ? const Center(child: CircularProgressIndicator())
              : ListView.separated(
                  itemCount: shown.length,
                  separatorBuilder: (_, _) => const Divider(height: 1),
                  itemBuilder: (_, i) {
                    final h = shown[i];
                    const base = TextStyle(fontSize: 16, height: 1.6);
                    return ListTile(
                      onTap: () => openPage(h.global),
                      title: Text.rich(
                        TextSpan(
                          children: _highlight(
                            h.phrase,
                            _query,
                            base.copyWith(fontSize: 18),
                            markBackground: RafiqColors.of(context)
                                .searchHighlight,
                            markInk: RafiqColors.of(context).onSearchHighlight,
                          ),
                        ),
                        textDirection: TextDirection.rtl,
                      ),
                      subtitle: Text.rich(
                        TextSpan(
                          children: [
                            ..._highlight(
                              h.meaning,
                              h.inPhrase ? '' : _query,
                              base,
                              markBackground: RafiqColors.of(context)
                                  .searchHighlight,
                              markInk: RafiqColors.of(context)
                                  .onSearchHighlight,
                            ),
                            TextSpan(
                              text: '\n${ref(h.global)}  •  ${h.book}',
                              style: TextStyle(
                                fontSize: 12,
                                color: Theme.of(context)
                                    .colorScheme
                                    .onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                        textDirection: TextDirection.rtl,
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }
}

class _TafsirTab extends StatefulWidget {
  const _TafsirTab();

  @override
  State<_TafsirTab> createState() => _TafsirTabState();
}

class _TafsirTabState extends State<_TafsirTab> with _AyahLookup<_TafsirTab> {
  final _controller = TextEditingController();
  List<TafsirInfo>? _available;
  TafsirInfo? _selected;
  List<int> _hits = const [];
  String _query = '';
  double? _progress;
  bool _searched = false;

  @override
  void initState() {
    super.initState();
    loadQuran();
    TextSearchData.downloadedTafsirs().then((list) {
      if (!mounted) return;
      setState(() {
        _available = list;
        if (list.isNotEmpty) _selected = list.first;
      });
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _run() async {
    final q = _controller.text.trim();
    final t = _selected;
    if (q.isEmpty || t == null) return;
    setState(() {
      _progress = 0;
    });
    await TextSearchData.prepareTafsir(t.id, (p) {
      if (mounted) setState(() => _progress = p);
    });
    final hits = TextSearchData.searchTafsir(q);
    if (!mounted) return;
    setState(() {
      _hits = hits;
      _query = q;
      _progress = null;
      _searched = true;
    });
  }

  Future<void> _showFull(int global) async {
    final t = _selected;
    if (t == null) return;
    final text = await DownloadManager.instance.localTafsirText(t.id, global);
    if (!mounted || text == null) return;
    final a = quran!.ayahs[global - 1];
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: DraggableScrollableSheet(
          expand: false,
          initialChildSize: 0.8,
          builder: (_, sc) => ListView(
            controller: sc,
            padding: const EdgeInsets.all(16),
            children: [
              Text(a.text, style: const TextStyle(fontSize: 20, height: 1.9)),
              Text(
                '${ref(global)}  •  ${t.name}',
                style: TextStyle(
                  color: Theme.of(ctx).colorScheme.onSurfaceVariant,
                ),
              ),
              const Divider(),
              SelectableText.rich(
                TextSpan(
                  children: _highlight(
                    text,
                    _query,
                    const TextStyle(fontSize: 17, height: 1.9),
                    markBackground: RafiqColors.of(ctx).searchHighlight,
                    markInk: RafiqColors.of(ctx).onSearchHighlight,
                  ),
                ),
              ),
              const SizedBox(height: 12),
              FilledButton(
                onPressed: () {
                  Navigator.of(ctx).pop();
                  openPage(global);
                },
                child: const Text('افتح الصفحة في المصحف'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final list = _available;
    if (list == null) return const Center(child: CircularProgressIndicator());
    if (list.isEmpty) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Text(
            'مفيش تفسير محمّل. نزّل تفسير من (التحميلات) الأول، وبعدين ابحث فيه بدون نت.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 16, height: 1.7),
          ),
        ),
      );
    }
    final shown = _hits;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
          child: Wrap(
            spacing: 8,
            children: [
              for (final t in list)
                ChoiceChip(
                  label: Text(t.name),
                  selected: _selected?.id == t.id,
                  onSelected: (_) => setState(() {
                    _selected = t;
                    _hits = const [];
                    _searched = false;
                  }),
                ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
          child: TextField(
            controller: _controller,
            textDirection: TextDirection.rtl,
            textInputAction: TextInputAction.search,
            onSubmitted: (_) => _run(),
            decoration: InputDecoration(
              hintText: 'اكتب كلمة أو جملة (من غير تشكيل)',
              border: const OutlineInputBorder(),
              suffixIcon: IconButton(
                icon: const Icon(Icons.search),
                onPressed: _run,
              ),
            ),
          ),
        ),
        if (_progress != null)
          Padding(
            padding: const EdgeInsets.all(8),
            child: Column(
              children: [
                const Text('بنجهّز التفسير للبحث (أول مرة بس)...'),
                LinearProgressIndicator(value: _progress),
              ],
            ),
          ),
        if (_searched && _progress == null)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            child: Align(
              alignment: Alignment.centerRight,
              child: Text(
                shown.isEmpty
                    ? 'مفيش نتائج. جرّب كلمة أقصر.'
                    : 'الآيات اللي تفسيرها فيه الكلمة: ${shown.length}${shown.length >= 300 ? '+ (بنعرض أول 300)' : ''}',
              ),
            ),
          ),
        Expanded(
          child: quran == null
              ? const SizedBox.shrink()
              : ListView.separated(
                  itemCount: shown.length,
                  separatorBuilder: (_, _) => const Divider(height: 1),
                  itemBuilder: (_, i) {
                    final g = shown[i];
                    final a = quran!.ayahs[g - 1];
                    return ListTile(
                      onTap: () => _showFull(g),
                      title: Text(
                        a.text,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        textDirection: TextDirection.rtl,
                        style: const TextStyle(fontSize: 18, height: 1.7),
                      ),
                      subtitle: Text(ref(g), textDirection: TextDirection.rtl),
                    );
                  },
                ),
        ),
      ],
    );
  }
}
