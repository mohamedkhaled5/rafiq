// شاشة المتشابهات الجزئية: تقارن الآيات ببعضها وتبين نسبة التشابه والفرق،
// من غير ما تغيّر أي نص. المحرك القديم (العبارات المكررة 100%) شغال زي ما هو
// في شاشة تانية ومحرك تاني.

import 'package:rafiq/core/theme/rafiq_theme.dart';
import 'package:rafiq/core/help/help_button.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:qvp_flutter/qvp_flutter.dart';
import 'package:rafiq/features/mutashabihat_export/data/mut_export_options.dart';
import 'package:rafiq/features/mutashabihat_export/domain/mut_export_content.dart';
import 'package:rafiq/features/mutashabihat_export/export/mut_export_service.dart';
import 'package:rafiq/features/mutashabihat_export/export/mut_mushaf_ayah_renderer.dart';
import 'package:rafiq/features/mutashabihat_export/presentation/mut_export_progress.dart';
import 'package:rafiq/features/mutashabihat_export/presentation/mut_export_sheet.dart';
import 'package:rafiq/features/mutashabihat_filter/data/mut_scope.dart';
import 'package:rafiq/features/mutashabihat_filter/presentation/mut_scope_sheet.dart';
import 'package:rafiq/features/quran/data/offline_quran_data.dart';
import 'package:rafiq/features/quran/domain/entities/quran_entities.dart';
import 'package:rafiq/features/search/data/mushaf_search_index.dart';
import 'package:rafiq/features/similar_ayat/domain/similar_ayat_engine.dart';
import 'package:rafiq/features/similar_ayat/domain/similar_ayat_models.dart';

class SimilarAyatScreen extends ConsumerStatefulWidget {
  const SimilarAyatScreen({super.key});

  @override
  ConsumerState<SimilarAyatScreen> createState() => _SimilarAyatScreenState();
}

class _SimilarAyatScreenState extends ConsumerState<SimilarAyatScreen> {
  final _fromCtl = TextEditingController(text: '1');
  final _toCtl = TextEditingController(text: '114');
  final _sharedCtl = TextEditingController(text: '4');

  int _scope = 0; // 0 كل القرآن، 1 سور، 2 أجزاء، 3 صفحات
  int _minScore = 70;
  bool _includeExact = false;
  bool _grouped = true; // عرض مجموعات (الافتراضي) أو أزواج
  bool _busy = false;
  bool _exporting = false;
  String? _error;
  SimilarAyatResult? _result;
  int _usedScore = 70;
  int _usedShared = 4;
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
    _fromCtl.dispose();
    _toCtl.dispose();
    _sharedCtl.dispose();
    super.dispose();
  }

  Future<(int, int)> _juzPages(int from, int to) async {
    final engine = QvpEngine.open();
    QvpAtlas? atlas;
    try {
      final data = await rootBundle.load('assets/mushaf/pages/atlas.qva');
      atlas = engine.loadAtlas(
        data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
      );
      final first = atlas.pagesOfJuz(from);
      final last = atlas.pagesOfJuz(to);
      if (first == null || last == null) {
        throw StateError('تعذر تحديد صفحات الجزء.');
      }
      return (first.first, last.last);
    } finally {
      atlas?.dispose();
      engine.dispose();
    }
  }

  /// يحضّر آيات النطاق من كلمات المصحف المحفوظة في التطبيق (بدون إنترنت).
  /// لو [resolver] موجود، الآيات بتتاخد من الأساس والمقارنة بس.
  Future<List<SimilarAyah>> _loadAyahs(
    int from,
    int to,
    MutScopeResolver? resolver,
  ) async {
    final index = await MushafSearchIndex.load();
    var firstPage = 1;
    var lastPage = 604;
    var firstSurah = 1;
    var lastSurah = 114;
    if (resolver == null) {
      if (_scope == 1) {
        firstSurah = from;
        lastSurah = to;
      } else if (_scope == 2) {
        final pages = await _juzPages(from, to);
        firstPage = pages.$1;
        lastPage = pages.$2;
      } else if (_scope == 3) {
        firstPage = from;
        lastPage = to;
      }
    }

    final byAyah = <int, List<MushafSearchHit>>{};
    for (final hit in index.allWords) {
      if (resolver == null) {
        if (hit.surah < firstSurah || hit.surah > lastSurah) continue;
        if (hit.page < firstPage || hit.page > lastPage) continue;
      } else if (!resolver.inEither(
        resolver.data.member(hit.surah, hit.ayah, hit.page),
      )) {
        continue;
      }
      (byAyah[hit.surah * 1000 + hit.ayah] ??= <MushafSearchHit>[]).add(hit);
    }

    final ayahs = <SimilarAyah>[];
    for (final entry in byAyah.entries) {
      final words = [...entry.value]
        ..sort((a, b) => a.wordNumber.compareTo(b.wordNumber));
      // كلمات الآية كما هي في المصحف (للعرض فقط)، ومفاتيح المقارنة بدون تشكيل.
      final parts = words.first.text.split(' ');
      final shown = <String>[];
      final keys = <String>[];
      for (final w in words) {
        final at = w.wordNumber - 1;
        shown.add(at >= 0 && at < parts.length ? parts[at] : w.word);
        // علامة الوقف مفتاحها فاضي، فالمحرك بيتجاهلها في المقارنة (وبتفضل ظاهرة).
        keys.add(w.normalizedWord);
      }
      ayahs.add(
        SimilarAyah(
          surah: words.first.surah,
          ayah: words.first.ayah,
          page: words.first.page,
          keys: keys,
          shown: shown,
        ),
      );
    }
    return ayahs;
  }

  Future<void> _run() async {
    final shared = int.tryParse(_sharedCtl.text.trim());
    if (shared == null || shared < 2 || shared > 50) {
      setState(() => _error = 'أقل عدد كلمات مشتركة لازم يكون من 2 إلى 50.');
      return;
    }
    var from = 1;
    var to = 1;
    final scopeFilter = _scopeFilter;
    final sdata = _sdata;
    final resolver = (scopeFilter != null && sdata != null)
        ? MutScopeResolver(sdata, scopeFilter)
        : null;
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
      final ayahs = await _loadAyahs(from, to, resolver);
      final Set<int>? baseIds = resolver == null
          ? null
          : <int>{
              for (final a in ayahs)
                if (resolver.inBase(
                  resolver.data.member(a.surah, a.ayah, a.page),
                ))
                  a.id,
            };
      final result = const SimilarAyatEngine().find(
        ayahs,
        minScore: _minScore / 100,
        minShared: shared,
        includeExact: _includeExact,
        baseIds: baseIds,
        includeInsideBase: resolver?.scope.includeInsideBase ?? false,
      );
      if (!mounted) return;
      setState(() {
        _result = result;
        _usedScore = _minScore;
        _usedShared = shared;
      });
    } catch (e) {
      if (mounted) setState(() => _error = 'تعذر البحث: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// يفتح الآية في المصحف (نفس نتيجة شاشة البحث).
  void _open(SimilarAyah ayah) {
    Navigator.pop(context, <String, dynamic>{
      'page': ayah.page,
      'key': '${ayah.surah}:${ayah.ayah}:1',
      'len': ayah.wordCount,
    });
  }

  String _surahName(List<Surah> surahs, int number) {
    for (final s in surahs) {
      if (s.number == number) return s.name;
    }
    return '$number';
  }

  /// اسم السورة بالعربي، للتصدير.
  String _nameOf(int number) {
    final list = ref.read(examSurahsProvider).value;
    if (list != null) {
      for (final s in list) {
        if (s.number == number) return s.name;
      }
    }
    return 'رقم $number';
  }

  String _exportName(bool pairs, bool single) {
    final d = DateTime.now();
    final stamp = '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
    return 'mutashabihat_${pairs ? 'pairs' : 'groups'}${single ? '_one' : ''}_$stamp';
  }

  /// تصدير اللي على الشاشة (بعد الفلتر) PDF أو Word، مع تعليم الأصفر والأحمر
  /// زي ما هما. [only] بيصدّر مجموعة واحدة بس.
  Future<void> _export({SimilarGroup? only}) async {
    final result = _result;
    if (result == null || _exporting) return;
    final f = _scopeFilter;
    final d = _sdata;
    final resolver = (f != null && d != null) ? MutScopeResolver(d, f) : null;
    final groups = resolver != null
        ? filterSimilarGroups(result.groups, resolver)
        : result.groups;
    final pairs = resolver != null
        ? filterSimilarPairs(result.pairs, resolver)
        : result.pairs;
    final single = only != null;
    if (!single && groups.isEmpty && pairs.isEmpty) return;

    final saved = await MutExportOptionsStore.load();
    if (!mounted) return;
    final options = await showMutExportSheet(
      context,
      initial: saved.copyWith(usePairs: !_grouped),
      partial: true,
      hasPairs: pairs.isNotEmpty,
      singleGroup: single,
    );
    if (options == null || !mounted) return;
    await MutExportOptionsStore.save(options);
    if (!mounted) return;
    final go = await confirmMutExport(context, options);
    if (!go || !mounted) return;

    final usePairs = !single && options.usePairs && pairs.isNotEmpty;
    final count = single ? 1 : (usePairs ? pairs.length : groups.length);
    final scopeLabel = f == null ? _scopeNames[_scope] : 'الفلتر: أساس ومقارنة';
    final settings = <String>[
      'المتشابهات الجزئية',
      scopeLabel,
      'أقل تشابه ${arDigits(_usedScore)}٪',
      'أقل ${arDigits(_usedShared)} كلمات مشتركة',
      '${arDigits(count)} ${usePairs ? 'زوج' : 'مجموعة'}',
    ].join(' • ');

    final doc = single
        ? buildSimilarGroupsDoc(
            groups: [only],
            surahName: _nameOf,
            settingsLine: settings,
          )
        : usePairs
            ? buildSimilarPairsDoc(
                pairs: pairs,
                surahName: _nameOf,
                settingsLine: settings,
                limit: options.limit,
              )
            : buildSimilarGroupsDoc(
                groups: groups,
                surahName: _nameOf,
                settingsLine: settings,
                limit: options.limit,
              );

    setState(() => _exporting = true);
    final progress = showExportProgress(context);
    try {
      final mushaf = options.ayahStyle == MutAyahStyle.mushafPage && options.format != MutExportFormat.docx
          ? MutMushafAyahRenderer()
          : null;
      await MutExportService().export(
        doc: doc,
        options: options,
        baseName: _exportName(usePairs, single),
        mushaf: mushaf,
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

  Widget _numField(TextEditingController controller, String label, {bool hint = false}) => Expanded(
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: TextField(
        controller: controller,
        keyboardType: TextInputType.number,
        inputFormatters: [FilteringTextInputFormatter.digitsOnly],
        onChanged: hint ? (_) => setState(() {}) : null,
        decoration: InputDecoration(
          labelText: label,
          helperText: hint ? scopeRangeHint(_sdata, _scope, controller.text) : null,
          helperMaxLines: 2,
          border: const OutlineInputBorder(),
          isDense: true,
        ),
      ),
    ),
  );

  TextStyle? _markStyle(WordMark mark) {
    final scheme = Theme.of(context).colorScheme;
    final rc = RafiqColors.of(context);
    switch (mark) {
      case WordMark.changed:
        return TextStyle(
          backgroundColor: rc.searchHighlight,
          color: rc.onSearchHighlight,
          fontWeight: FontWeight.bold,
        );
      case WordMark.extra:
        return TextStyle(
          backgroundColor: scheme.errorContainer,
          color: scheme.onErrorContainer,
        );
      case WordMark.same:
        return null;
    }
  }

  Widget _ayahBlock(SimilarAyah ayah, List<WordMark> marks, List<Surah> surahs) {
    return InkWell(
      onTap: () => _open(ayah),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'سورة ${_surahName(surahs, ayah.surah)} • الآية ${ayah.ayah} • صفحة ${ayah.page}',
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: 4),
          RichText(
            textDirection: TextDirection.rtl,
            text: TextSpan(
              style: TextStyle(
                color: Theme.of(context).colorScheme.onSurface,
                fontSize: 20,
                height: 1.9,
              ),
              children: [
                for (var i = 0; i < ayah.shown.length; i++) ...[
                  if (i > 0) const TextSpan(text: ' '),
                  TextSpan(
                    text: ayah.shown[i],
                    style: _markStyle(
                      i < marks.length ? marks[i] : WordMark.same,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _groupCard(SimilarGroup group, List<Surah> surahs) {
    final small = Theme.of(context).textTheme.bodySmall;
    final range = group.minPercent == group.maxPercent
        ? '${group.maxPercent}%'
        : 'من ${group.minPercent}% إلى ${group.maxPercent}%';
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              spacing: 10,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  '${group.ayahs.length} آيات',
                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                ),
                Text('التشابه $range', style: small),
                IconButton(
                  visualDensity: VisualDensity.compact,
                  onPressed: _exporting ? null : () => _export(only: group),
                  icon: const Icon(Icons.ios_share, size: 18),
                  tooltip: 'صدّر المجموعة دي لوحدها',
                ),
              ],
            ),
            for (var i = 0; i < group.ayahs.length; i++) ...[
              const Divider(height: 22),
              if (identical(group.ayahs[i], group.base) && group.ayahs.length > 2)
                Padding(
                  padding: const EdgeInsets.only(bottom: 2),
                  child: Text('الآية الأساس (الباقي متقارن بيها)', style: small),
                ),
              _ayahBlock(group.ayahs[i], group.marks[i], surahs),
            ],
          ],
        ),
      ),
    );
  }

  Widget _pairCard(SimilarPair pair, List<Surah> surahs) {
    final small = Theme.of(context).textTheme.bodySmall;
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              spacing: 10,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  '${pair.percent}%',
                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                ),
                Text('${pair.sharedWords} كلمة مشتركة', style: small),
                if (pair.sameWordsReordered)
                  Text('نفس الكلمات بترتيب مختلف', style: small),
                if (pair.repeats > 1) Text('ظهرت ${pair.repeats} مرة', style: small),
              ],
            ),
            const SizedBox(height: 8),
            _ayahBlock(pair.a, pair.aMarks, surahs),
            const Divider(height: 22),
            _ayahBlock(pair.b, pair.bMarks, surahs),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final surahs = ref.watch(examSurahsProvider).value ?? const <Surah>[];
    final result = _result;
    final f = _scopeFilter;
    final d = _sdata;
    final resolver = (f != null && d != null) ? MutScopeResolver(d, f) : null;
    final shownGroups = result == null
        ? const <SimilarGroup>[]
        : (resolver != null ? filterSimilarGroups(result.groups, resolver) : result.groups);
    final shownPairs = result == null
        ? const <SimilarPair>[]
        : (resolver != null ? filterSimilarPairs(result.pairs, resolver) : result.pairs);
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
          const HelpButton(helpKey: 'similar_ayat'),
        ],
        title: const Text('المتشابهات الجزئية'),
        centerTitle: true,
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 8, 8, 0),
            child: Column(
              children: [
                if (f == null) Row(
                  children: [
                    Expanded(
                      child: DropdownButtonFormField<int>(
                        initialValue: _scope,
                        isExpanded: true,
                        decoration: const InputDecoration(
                          labelText: 'النطاق',
                          border: OutlineInputBorder(),
                          isDense: true,
                        ),
                        items: [
                          for (var i = 0; i < _scopeNames.length; i++)
                            DropdownMenuItem(value: i, child: Text(_scopeNames[i])),
                        ],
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
                    if (_scope != 0) ...[
                      _numField(_fromCtl, 'من', hint: true),
                      _numField(_toCtl, 'إلى', hint: true),
                    ],
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: DropdownButtonFormField<int>(
                        initialValue: _minScore,
                        isExpanded: true,
                        decoration: const InputDecoration(
                          labelText: 'أقل نسبة تشابه',
                          border: OutlineInputBorder(),
                          isDense: true,
                        ),
                        items: const [
                          DropdownMenuItem(value: 100, child: Text('100%')),
                          DropdownMenuItem(value: 90, child: Text('90%')),
                          DropdownMenuItem(value: 80, child: Text('80%')),
                          DropdownMenuItem(value: 70, child: Text('70%')),
                          DropdownMenuItem(value: 60, child: Text('60%')),
                        ],
                        onChanged: (v) => setState(() => _minScore = v ?? 70),
                      ),
                    ),
                    _numField(_sharedCtl, 'أقل كلمات مشتركة'),
                  ],
                ),
                SwitchListTile(
                  dense: true,
                  contentPadding: const EdgeInsets.symmetric(horizontal: 4),
                  value: _includeExact,
                  onChanged: (v) => setState(() => _includeExact = v),
                  title: const Text('إظهار المطابق تمامًا كمان'),
                  subtitle: const Text('مقفول: بيعرض التشابه الجزئي بس. مفتوح: بيعرض اللي نفس الكلمات بنفس الترتيب كمان.'),
                ),
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: SegmentedButton<bool>(
                    segments: const [
                      ButtonSegment(value: true, label: Text('مجموعات')),
                      ButtonSegment(value: false, label: Text('أزواج')),
                    ],
                    selected: {_grouped},
                    onSelectionChanged: (v) => setState(() => _grouped = v.first),
                  ),
                ),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: _busy ? null : _run,
                    icon: const Icon(Icons.compare_arrows),
                    label: const Text('ابحث عن المتشابهات'),
                  ),
                ),
              ],
            ),
          ),
          if (_busy)
            const Padding(
              padding: EdgeInsets.all(16),
              child: Column(
                children: [
                  LinearProgressIndicator(),
                  SizedBox(height: 8),
                  Text('جارٍ المقارنة (كل القرآن أول مرة بياخد ثواني)...'),
                ],
              ),
            ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.all(12),
              child: Text(_error!, textAlign: TextAlign.center),
            ),
          if (result != null && !_busy)
            Expanded(
              child: Column(
                children: [
                  MutScopeBar(
                    state: f,
                    data: d,
                    shown: _grouped ? shownGroups.length : shownPairs.length,
                    total: _grouped ? result.groups.length : result.pairs.length,
                    onEdit: _editScope,
                    onClear: () => setState(() => _scopeFilter = null),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          (_grouped ? shownGroups.isEmpty : shownPairs.isEmpty)
                              ? (resolver == null
                                    ? 'مفيش نتائج بالدرجة دي. جرّب تنزّل النسبة أو تقلّل الكلمات المشتركة.'
                                    : 'مفيش متشابهات جوه الأساس اللي اخترته. جرّب تنزّل النسبة أو الكلمات المشتركة، أو قارن بباقي القرآن.')
                              : _grouped
                              ? (result.groups.length >= 300
                                    ? 'أول 300 مجموعة، الأكبر الأول (أقل نسبة $_usedScore%، وأقل $_usedShared كلمة مشتركة).'
                                    : '${shownGroups.length} مجموعة، الأكبر الأول (أقل نسبة $_usedScore%، وأقل $_usedShared كلمة مشتركة).')
                              : (result.pairs.length >= 300
                                    ? 'أول 300 زوج (أقل نسبة $_usedScore%، وأقل $_usedShared كلمة مشتركة).'
                                    : '${shownPairs.length} زوج (أقل نسبة $_usedScore%، وأقل $_usedShared كلمة مشتركة).'),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'الأصفر: كلمة مختلفة. الأحمر: كلمة زيادة أو ناقصة. دوس على الآية تفتحها في المصحف.',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                  Expanded(
                    child: ListView.builder(
                      padding: const EdgeInsets.fromLTRB(8, 0, 8, 16),
                      itemCount: _grouped ? shownGroups.length : shownPairs.length,
                      itemBuilder: (context, i) => _grouped
                          ? _groupCard(shownGroups[i], surahs)
                          : _pairCard(shownPairs[i], surahs),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
