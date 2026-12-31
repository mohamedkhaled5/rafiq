import 'package:rafiq/core/theme/rafiq_theme.dart';
import 'package:rafiq/core/help/help_button.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rafiq/core/providers/core_providers.dart';
import 'package:rafiq/core/text/arabic_count.dart';
import 'package:rafiq/features/mutashabihat_export/domain/mut_export_content.dart' show arDigits;
import 'package:rafiq/features/search/data/mushaf_search_index.dart';
import 'package:rafiq/features/downloads/presentation/download_progress.dart';
import 'package:rafiq/features/text_search/presentation/text_search_screen.dart';

class MushafSearchScreen extends ConsumerStatefulWidget {
  const MushafSearchScreen({super.key});
  @override
  ConsumerState<MushafSearchScreen> createState() => _MushafSearchScreenState();
}

class _MushafSearchScreenState extends ConsumerState<MushafSearchScreen> {
  final _controller = TextEditingController();
  Future<MushafSearchIndex>? _index;
  List<MushafSearchHit> _results = const [];
  MushafSearchStats? _stats;
  bool _busy = false;
  String? _error;

  @override
  void initState() { super.initState(); _index = MushafSearchIndex.load(); }
  @override
  void dispose() { _controller.dispose(); super.dispose(); }

  Future<void> _search() async {
    final query = _controller.text.trim();
    if (query.isEmpty) return;
    setState(() { _busy = true; _error = null; _stats = null; _results = const []; });
    try {
      final index = await (_index ??= MushafSearchIndex.load());
      final result = index.searchWithStats(query);
      if (mounted) {
        setState(() {
          _results = result.hits;
          _stats = result.stats;
        });
      }
    } catch (e) { if (mounted) setState(() => _error = 'تعذر تحميل فهرس البحث: $e'); }
    finally { if (mounted) setState(() => _busy = false); }
  }

  String _surahLabel(int number) {
    final list = ref.watch(surahsProvider).value;
    if (list != null) {
      for (final s in list) {
        if (s.number == number) return '${s.name} ($number)';
      }
    }
    return '$number';
  }

  List<InlineSpan> _highlightAyah(MushafSearchHit hit) {
    final words = hit.text.split(' ');
    final rc = RafiqColors.of(context);
    return [
      for (var i = 0; i < words.length; i++) ...[
        if (i > 0) const TextSpan(text: ' '),
        TextSpan(
          text: words[i],
          style:
              (i >= hit.wordNumber - 1 &&
                  i < hit.wordNumber - 1 + hit.matchLength)
              ? TextStyle(
                  backgroundColor: rc.searchHighlight,
                  color: rc.onSearchHighlight,
                  fontWeight: FontWeight.bold,
                )
              : null,
        ),
      ],
    ];
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
 actions: [
      IconButton(
        tooltip: 'بحث في التفسير والمعاني',
        icon: const Icon(Icons.menu_book_outlined),
        onPressed: () async {
          final page = await Navigator.of(context).push<int>(
            MaterialPageRoute<int>(builder: (_) => const TextSearchScreen()),
          );
          if (page != null && context.mounted) {
            Navigator.pop(context, {'page': page});
          }
        },
      ),
      const HelpButton(helpKey: 'mushaf_search'),
    ],
title: const Text('البحث في المصحف')),
    body: Column(children: [
      Padding(padding: const EdgeInsets.all(12), child: Row(children: [
        Expanded(child: TextField(controller: _controller, textDirection: TextDirection.rtl, textInputAction: TextInputAction.search, onSubmitted: (_) => _search(), decoration: const InputDecoration(hintText: 'اكتب كلمة من القرآن', prefixIcon: Icon(Icons.search), border: OutlineInputBorder()))),
        const SizedBox(width: 8), FilledButton(onPressed: _busy ? null : _search, child: const Text('بحث')),
      ])),
      if (_stats != null && _stats!.totalMatches > 0)
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
          child: _StatsBar(stats: _stats!, shown: _results.length),
        ),
      if (_busy)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: ValueListenableBuilder<double?>(
            valueListenable: MushafSearchIndex.buildingProgress,
            builder: (context, value, _) => value == null
                ? const LinearProgressIndicator()
                : Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      ProgressRing(value: value, size: 40),
                      const SizedBox(width: 10),
                      const Text('بنجهّز فهرس البحث أول مرة...'),
                    ],
                  ),
          ),
        ),
      if (_error != null) Padding(padding: const EdgeInsets.all(12), child: Text(_error!, textDirection: TextDirection.rtl)),
      if (!_busy && _results.isEmpty && _controller.text.isNotEmpty) const Padding(padding: EdgeInsets.all(20), child: Text('لا توجد نتائج')),
      Expanded(child: ListView.separated(itemCount: _results.length, separatorBuilder: (_, _) => const Divider(height: 1), itemBuilder: (context, i) {
        final hit = _results[i];
        return ListTile(
          title: RichText(textDirection: TextDirection.rtl, textAlign: TextAlign.justify, text: TextSpan(style: TextStyle(color: Theme.of(context).colorScheme.onSurface, fontSize: 20, height: 1.8), children: _highlightAyah(hit))),
          subtitle: Text('سورة ${_surahLabel(hit.surah)} • الآية ${hit.ayah} • صفحة ${hit.page}${hit.isLooseMatch ? ' • تطابق مرن' : ''}', textDirection: TextDirection.rtl),
          trailing: const Icon(Icons.chevron_left),
          onTap: () => Navigator.pop(context, {'page': hit.page, 'key': hit.key, 'query': _controller.text.trim(), 'len': hit.matchLength}),
        );
      })),
    ]),
  );
}

/// سطر الإحصاء اللي تحت خانة البحث: كل النتائج بالتكرار، والآيات والسور من غير تكرار.
class _StatsBar extends StatelessWidget {
  const _StatsBar({required this.stats, required this.shown});

  final MushafSearchStats stats;

  /// عدد الصفوف المعروضة في القائمة (بنسيب البحث عند حد أقصى).
  final int shown;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final parts = <String>[
      resultsPhrase(stats.totalMatches, format: arDigits),
      ayahsPhrase(stats.ayahs, format: arDigits),
      surahsPhrase(stats.surahs, format: arDigits),
      if (shown < stats.ayahs) 'بنعرض أول ${ayahsPhrase(shown, format: arDigits)}',
    ];
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(color: scheme.surfaceContainerHighest, borderRadius: BorderRadius.circular(10)),
      child: Text(
        parts.join(' • '),
        textDirection: TextDirection.rtl,
        style: Theme.of(context).textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w600),
      ),
    );
  }
}
