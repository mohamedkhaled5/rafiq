import 'package:rafiq/core/theme/rafiq_theme.dart';
import 'package:rafiq/core/help/help_button.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:qvp_flutter/qvp_flutter.dart';
import 'package:rafiq/core/providers/core_providers.dart';
import 'package:rafiq/core/text/arabic_count.dart';
import 'package:rafiq/features/mutashabihat/data/mutashabihat_finder.dart';
import 'package:rafiq/features/mutashabihat_export/data/mut_export_options.dart';
import 'package:rafiq/features/mutashabihat_export/domain/mut_export_content.dart';
import 'package:rafiq/features/mutashabihat_export/export/mut_export_service.dart';
import 'package:rafiq/features/mutashabihat_export/presentation/mut_export_progress.dart';
import 'package:rafiq/features/mutashabihat_export/presentation/mut_export_sheet.dart';
import 'package:rafiq/features/mutashabihat_filter/data/mut_scope.dart';
import 'package:rafiq/features/mutashabihat_filter/presentation/mut_scope_sheet.dart';
import 'package:rafiq/features/search/data/mushaf_search_index.dart';

/// العبارات المكررة في المصحف: تحسب من نص المصحف نفسه بدون إنترنت.
/// عند الضغط على موضع ترجع الشاشة بنفس نتيجة البحث ليفتحه المصحف ويظلله.
class MutashabihatScreen extends ConsumerStatefulWidget {
  const MutashabihatScreen({super.key});

  @override
  ConsumerState<MutashabihatScreen> createState() => _MutashabihatScreenState();
}

class _MutashabihatScreenState extends ConsumerState<MutashabihatScreen> {
  final _lengthCtl = TextEditingController(text: '3');
  final _minCtl = TextEditingController(text: '2');
  final _fromCtl = TextEditingController(text: '1');
  final _toCtl = TextEditingController(text: '114');

  int _scope = 0; // 0 كل القرآن، 1 سور، 2 أجزاء، 3 صفحات
  bool _ignoreTashkeel = true;
  bool _hideInsideLonger = true;
  bool _busy = false;
  bool _exporting = false;
  String? _error;
  MutResult? _result;
  int _usedLength = 3;
  MutScope? _scopeFilter; // الفلتر: أساس واحد والمقارنة بيه
  MutScopeData? _sdata;

  static const _scopeNames = ['كل القرآن', 'سور', 'أجزاء', 'صفحات'];
  static const _scopeMax = [0, 114, 30, 604];

  @override
  void initState() {
    super.initState();
    MutScopeData.load().then((d) {
      if (mounted) setState(() => _sdata = d);
    });
  }

  Future<void> _editScope() async {
    final c = await pickMutScope(context, _scopeFilter);
    if (c == null || !mounted) return;
    setState(() {
      _sdata = c.data;
      _scopeFilter = c.scope;
    });
  }

  @override
  void dispose() {
    _lengthCtl.dispose();
    _minCtl.dispose();
    _fromCtl.dispose();
    _toCtl.dispose();
    super.dispose();
  }

  Future<(int, int)> _pageRange(int from, int to) async {
    final engine = QvpEngine.open();
    QvpAtlas? atlas;
    try {
      final data = await rootBundle.load('assets/mushaf/pages/atlas.qva');
      atlas = engine.loadAtlas(data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes));
      final a = atlas.pagesOfJuz(from);
      final b = atlas.pagesOfJuz(to);
      if (a == null || b == null) throw StateError('تعذر تحديد صفحات الجزء.');
      return (a.first, b.last);
    } finally {
      atlas?.dispose();
      engine.dispose();
    }
  }

  Future<void> _run() async {
    final length = int.tryParse(_lengthCtl.text.trim());
    final minOcc = int.tryParse(_minCtl.text.trim());
    if (length == null || length < 2 || length > 20) {
      setState(() => _error = 'عدد الكلمات لازم يكون من 2 إلى 20.');
      return;
    }
    if (minOcc == null || minOcc < 2 || minOcc > 1000) {
      setState(() => _error = 'أقل عدد تكرار لازم يكون 2 أو أكثر.');
      return;
    }
    final scopeFilter = _scopeFilter;
    final sdata = _sdata;
    final resolver = (scopeFilter != null && sdata != null)
        ? MutScopeResolver(sdata, scopeFilter)
        : null;
    var from = 1, to = 1;
    if (resolver == null && _scope != 0) {
      final f = int.tryParse(_fromCtl.text.trim());
      final t = int.tryParse(_toCtl.text.trim());
      final max = _scopeMax[_scope];
      if (f == null || t == null || f < 1 || t > max || f > t) {
        setState(() => _error = 'النطاق غير صحيح. الأرقام من 1 إلى $max والبداية قبل النهاية.');
        return;
      }
      from = f;
      to = t;
    }
    setState(() {
      _busy = true;
      _error = null;
      _result = null;
    });
    await Future<void>.delayed(const Duration(milliseconds: 30));
    try {
      final index = await MushafSearchIndex.load();
      var firstPage = 1, lastPage = 604, firstSurah = 1, lastSurah = 114;
      if (resolver == null) {
        if (_scope == 1) {
          firstSurah = from;
          lastSurah = to;
        } else if (_scope == 2) {
          (firstPage, lastPage) = await _pageRange(from, to);
        } else if (_scope == 3) {
          firstPage = from;
          lastPage = to;
        }
      }
      final words = <MutWord>[];
      for (final h in index.allWords) {
        if (resolver == null) {
          if (h.surah < firstSurah || h.surah > lastSurah) continue;
          if (h.page < firstPage || h.page > lastPage) continue;
        } else if (!resolver.inEither(
          resolver.data.member(h.surah, h.ayah, h.page),
        )) {
          continue;
        }
        final parts = h.text.split(' ');
        final shown = h.wordNumber - 1 < parts.length ? parts[h.wordNumber - 1] : h.word;
        words.add(MutWord(
          page: h.page,
          surah: h.surah,
          ayah: h.ayah,
          wordNumber: h.wordNumber,
          key: _ignoreTashkeel ? h.normalizedWord : shown,
          shown: shown,
          ayahText: h.text,
        ));
      }
      final result = const MutashabihatFinder().find(
        words,
        length: length,
        minOccurrences: minOcc,
        hideInsideLonger: _hideInsideLonger,
      );
      if (mounted) {
        setState(() {
          _result = result;
          _usedLength = length;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = 'تعذر الحساب: $e');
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

  /// اسم السورة بالعربي، للتصدير.
  String _nameOf(int number) {
    final list = ref.read(surahsProvider).value;
    if (list != null) {
      for (final s in list) {
        if (s.number == number) return s.name;
      }
    }
    return 'رقم $number';
  }

  String _exportName(bool single) {
    final d = DateTime.now();
    final stamp = '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
    return 'mutashabihat_repeated${single ? '_one' : ''}_$stamp';
  }

  /// تصدير العبارات المكررة PDF أو Word، والعبارة نفسها معلّمة أصفر في كل
  /// موضع زي الشاشة. [only] بيصدّر عبارة واحدة بس.
  Future<void> _export({MutGroup? only}) async {
    final r = _result;
    if (r == null || _exporting) return;
    final f = _scopeFilter;
    final d = _sdata;
    final resolver = (f != null && d != null) ? MutScopeResolver(d, f) : null;
    final groups = resolver != null ? filterMutGroups(r, resolver) : r.groups;
    final single = only != null;
    if (!single && groups.isEmpty) return;

    final saved = await MutExportOptionsStore.load();
    if (!mounted) return;
    final options = await showMutExportSheet(
      context,
      initial: saved.copyWith(usePairs: false),
      partial: false,
      hasPairs: false,
      singleGroup: single,
    );
    if (options == null || !mounted) return;
    await MutExportOptionsStore.save(options);
    if (!mounted) return;
    final go = await confirmMutExport(context, options);
    if (!go || !mounted) return;

    final count = single ? 1 : groups.length;
    final settings = <String>[
      'العبارات المكررة',
      f == null ? _scopeNames[_scope] : 'الفلتر: أساس ومقارنة',
      '${arDigits(_usedLength)} كلمات',
      '${arDigits(count)} عبارة',
    ].join(' • ');

    final doc = buildRepeatedDoc(
      result: r,
      groups: single ? [only] : groups,
      surahName: _nameOf,
      settingsLine: settings,
      limit: single ? 0 : options.limit,
    );

    setState(() => _exporting = true);
    final progress = showExportProgress(context);
    try {
      await MutExportService().export(
        doc: doc,
        options: options,
        baseName: _exportName(single),
        onProgress: progress.update,
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('تعذر التصدير: $e')),
        );
      }
    } finally {
      progress.close();
      if (mounted) setState(() => _exporting = false);
    }
  }

  Widget _field(TextEditingController c, String label, {bool hint = false}) => Expanded(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: TextField(
            controller: c,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            onChanged: hint ? (_) => setState(() {}) : null,
            decoration: InputDecoration(
              labelText: label,
              helperText: hint ? scopeRangeHint(_sdata, _scope, c.text) : null,
              helperMaxLines: 2,
              border: const OutlineInputBorder(),
              isDense: true,
            ),
          ),
        ),
      );

  Widget _occurrence(MutResult r, MutGroup g, int start) {
    final w = r.words[start];
    final parts = w.ayahText.split(' ');
    final from = w.wordNumber - 1;
    final spans = <InlineSpan>[
      for (var i = 0; i < parts.length; i++) ...[
        if (i > 0) const TextSpan(text: ' '),
        TextSpan(
          text: parts[i],
          style: (i >= from && i < from + g.length)
              ? TextStyle(
                  backgroundColor: RafiqColors.of(context).searchHighlight,
                  color: RafiqColors.of(context).onSearchHighlight,
                  fontWeight: FontWeight.bold,
                )
              : null,
        ),
      ],
    ];
    return ListTile(
      title: RichText(
        textDirection: TextDirection.rtl,
        text: TextSpan(
          style: TextStyle(color: Theme.of(context).colorScheme.onSurface, fontSize: 19, height: 1.8),
          children: spans,
        ),
      ),
      subtitle: Text('سورة ${_surahLabel(w.surah)} • الآية ${w.ayah} • صفحة ${w.page}'),
      onTap: () => Navigator.pop(context, {
        'page': w.page,
        'key': '${w.surah}:${w.ayah}:${w.wordNumber}',
        'len': g.length,
      }),
    );
  }

  @override
  Widget build(BuildContext context) {
    final r = _result;
    final f = _scopeFilter;
    final d = _sdata;
    final resolver = (f != null && d != null) ? MutScopeResolver(d, f) : null;
    final shownGroups = r == null
        ? const <MutGroup>[]
        : (resolver != null ? filterMutGroups(r, resolver) : r.groups);
    return Scaffold(
      appBar: AppBar(
        actions: [
          IconButton(
            onPressed: _busy ? null : _editScope,
            icon: Icon(f == null ? Icons.filter_alt_outlined : Icons.filter_alt),
            color: f == null ? null : Theme.of(context).colorScheme.primary,
            tooltip: 'فلتر المتشابهات',
          ),
          IconButton(
            onPressed: (_result == null || _exporting) ? null : () => _export(),
            icon: _exporting
                ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.ios_share),
            tooltip: 'تصدير النتائج (PDF / Word)',
          ),
          const HelpButton(helpKey: 'mutashabihat'),
        ],
        title: const Text('المتشابهات (عبارات مكررة)'),
        centerTitle: true,
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 8, 8, 0),
            child: Column(children: [
              Row(children: [
                _field(_lengthCtl, 'عدد الكلمات المتشابهة'),
                _field(_minCtl, 'أقل عدد تكرار'),
              ]),
              const SizedBox(height: 8),
              if (f == null) Row(children: [
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: DropdownButtonFormField<int>(
                      initialValue: _scope,
                      isExpanded: true,
                      decoration: const InputDecoration(labelText: 'النطاق', border: OutlineInputBorder(), isDense: true),
                      items: [for (var i = 0; i < _scopeNames.length; i++) DropdownMenuItem(value: i, child: Text(_scopeNames[i]))],
                      onChanged: (v) {
                        if (v == null) return;
                        setState(() {
                          _scope = v;
                          _fromCtl.text = '1';
                          _toCtl.text = v == 0 ? '1' : '${_scopeMax[v]}';
                        });
                      },
                    ),
                  ),
                ),
                if (_scope != 0) ...[
                  _field(_fromCtl, 'من', hint: true),
                  _field(_toCtl, 'إلى', hint: true),
                ],
              ]),
              SwitchListTile(
                dense: true,
                contentPadding: const EdgeInsets.symmetric(horizontal: 4),
                title: const Text('تجاهل التشكيل'),
                value: _ignoreTashkeel,
                onChanged: (v) => setState(() => _ignoreTashkeel = v),
              ),
              SwitchListTile(
                dense: true,
                contentPadding: const EdgeInsets.symmetric(horizontal: 4),
                title: const Text('إخفاء العبارة لو كانت جزءًا من عبارة مكررة أطول'),
                value: _hideInsideLonger,
                onChanged: (v) => setState(() => _hideInsideLonger = v),
              ),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: _busy ? null : _run,
                  icon: const Icon(Icons.search),
                  label: const Text('اعرض العبارات المكررة'),
                ),
              ),
            ]),
          ),
          if (_busy)
            const Padding(
              padding: EdgeInsets.all(16),
              child: Column(children: [LinearProgressIndicator(), SizedBox(height: 8), Text('جارٍ الحساب (أول مرة أبطأ)...')]),
            ),
          if (_error != null) Padding(padding: const EdgeInsets.all(12), child: Text(_error!)),
          if (r != null && !_busy) ...[
            MutScopeBar(
              state: f,
              data: d,
              shown: shownGroups.length,
              total: r.groups.length,
              onEdit: _editScope,
              onClear: () => setState(() => _scopeFilter = null),
            ),
            Padding(
              padding: const EdgeInsets.all(12),
              child: Text(
                shownGroups.isEmpty
                    ? (resolver == null
                        ? 'لا توجد عبارات مكررة بهذه الإعدادات.'
                        : 'مفيش عبارات متكررة جوه الأساس اللي اخترته ومقارنته. جرّب تقلّل عدد الكلمات أو أقل عدد تكرار، أو غيّر المقارنة.')
                    : '${shownGroups.length} عبارة من $_usedLength كلمات (الأكثر تكرارًا أولًا). مرّر لأسفل لرؤية الكل.',
              ),
            ),
            Expanded(
              child: ListView.builder(
                itemCount: shownGroups.length,
                itemBuilder: (context, i) {
                  final g = shownGroups[i];
                  return ExpansionTile(
                    title: Text(g.phrase, textDirection: TextDirection.rtl, style: const TextStyle(fontSize: 20, height: 1.8)),
                    subtitle: Text('تكررت ${timesPhrase(g.count)}'),
                    children: [
                      Align(
                        alignment: AlignmentDirectional.centerStart,
                        child: TextButton.icon(
                          onPressed: _exporting ? null : () => _export(only: g),
                          icon: const Icon(Icons.ios_share, size: 18),
                          label: const Text('صدّر العبارة دي لوحدها'),
                        ),
                      ),
                      for (final s in g.starts) _occurrence(r, g, s),
                    ],
                  );
                },
              ),
            ),
          ] else
            const Spacer(),
        ],
      ),
    );
  }
}
