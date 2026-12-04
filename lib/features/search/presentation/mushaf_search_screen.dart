import 'package:rafiq/core/help/help_button.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rafiq/core/providers/core_providers.dart';
import 'package:rafiq/features/search/data/mushaf_search_index.dart';

class MushafSearchScreen extends ConsumerStatefulWidget {
  const MushafSearchScreen({super.key});
  @override
  ConsumerState<MushafSearchScreen> createState() => _MushafSearchScreenState();
}

class _MushafSearchScreenState extends ConsumerState<MushafSearchScreen> {
  final _controller = TextEditingController();
  Future<MushafSearchIndex>? _index;
  List<MushafSearchHit> _results = const [];
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _index = MushafSearchIndex.load();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _search() async {
    final query = _controller.text.trim();
    if (query.isEmpty) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final index = await (_index ??= MushafSearchIndex.load());
      final results = index.search(query);
      if (mounted) setState(() => _results = results);
    } catch (e) {
      if (mounted) setState(() => _error = 'تعذر تحميل فهرس البحث: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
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
    return [
      for (var i = 0; i < words.length; i++) ...[
        if (i > 0) const TextSpan(text: ' '),
        TextSpan(
          text: words[i],
          style:
              (i >= hit.wordNumber - 1 &&
                  i < hit.wordNumber - 1 + hit.matchLength)
              ? const TextStyle(
                  backgroundColor: Color(0xFFFFE082),
                  color: Colors.black87,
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
      actions: [const HelpButton(helpKey: 'mushaf_search')],
      title: const Text('البحث في المصحف'),
    ),
    body: Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _controller,
                  textDirection: TextDirection.rtl,
                  textInputAction: TextInputAction.search,
                  onSubmitted: (_) => _search(),
                  decoration: const InputDecoration(
                    hintText: 'اكتب كلمة من القرآن',
                    prefixIcon: Icon(Icons.search),
                    border: OutlineInputBorder(),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              FilledButton(
                onPressed: _busy ? null : _search,
                child: const Text('بحث'),
              ),
            ],
          ),
        ),
        if (_busy) const LinearProgressIndicator(),
        if (_error != null)
          Padding(
            padding: const EdgeInsets.all(12),
            child: Text(_error!, textDirection: TextDirection.rtl),
          ),
        if (!_busy && _results.isEmpty && _controller.text.isNotEmpty)
          const Padding(
            padding: EdgeInsets.all(20),
            child: Text('لا توجد نتائج'),
          ),
        Expanded(
          child: ListView.separated(
            itemCount: _results.length,
            separatorBuilder: (_, _) => const Divider(height: 1),
            itemBuilder: (context, i) {
              final hit = _results[i];
              return ListTile(
                title: RichText(
                  textDirection: TextDirection.rtl,
                  textAlign: TextAlign.justify,
                  text: TextSpan(
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.onSurface,
                      fontSize: 20,
                      height: 1.8,
                    ),
                    children: _highlightAyah(hit),
                  ),
                ),
                subtitle: Text(
                  'سورة ${_surahLabel(hit.surah)} • الآية ${hit.ayah} • صفحة ${hit.page}${hit.isLooseMatch ? ' • تطابق مرن' : ''}',
                  textDirection: TextDirection.rtl,
                ),
                trailing: const Icon(Icons.chevron_left),
                onTap: () => Navigator.pop(context, {
                  'page': hit.page,
                  'key': hit.key,
                  'query': _controller.text.trim(),
                  'len': hit.matchLength,
                }),
              );
            },
          ),
        ),
      ],
    ),
  );
}
