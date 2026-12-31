import 'package:rafiq/core/help/help_button.dart';
import 'package:rafiq/core/theme/rafiq_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rafiq/core/providers/core_providers.dart';
import 'package:rafiq/features/quran/data/offline_quran_data.dart';
import 'package:rafiq/features/exams/data/mushaf_line_table.dart';
import 'package:rafiq/features/exams/domain/typed_exam_builder.dart';
import 'package:rafiq/features/exams/domain/exam_models.dart';
import 'package:rafiq/features/exams/presentation/exam_preview_screen.dart';
import 'package:rafiq/features/quran/domain/entities/quran_entities.dart';

class ExamSetupScreen extends ConsumerStatefulWidget {
  const ExamSetupScreen({super.key, required this.manual});
  final bool manual;

  @override
  ConsumerState<ExamSetupScreen> createState() => _ExamSetupScreenState();
}

class _ManualRange {
  _ManualRange(this.startSurah, this.startAyah, this.endSurah, this.endAyah);
  int startSurah, startAyah, endSurah, endAyah;
}

class _ExamSetupScreenState extends ConsumerState<ExamSetupScreen> {
  final _title = TextEditingController(text: 'اختبار تسميع القرآن');
  final _count = TextEditingController(text: '5');
  final _manualRanges = <_ManualRange>[];
  int _scopeType = 0; // 0 جزء، 1 سور، 2 صفحات
  int _scopeNumber = 1; // رقم الجزء
  int _fromSurah = 1;
  int _toSurah = 1;
  final _fromPage = TextEditingController(text: '1');
  final _toPage = TextEditingController(text: '604');
  // صفحة -> اسم السورة التي تبدأ فيها، وعدد آيات كل صفحة (لعرض ملخص النطاق).
  Map<int, String> _pageSurah = const {};
  Map<int, int> _pageCount = const {};
  String? _progress;
  final _lines = TextEditingController(text: '10');
  final _models = TextEditingController(text: '1');
  final Set<ExamQuestionType> _types = {ExamQuestionType.fromTo};
  List<String> _notes = const [];
  bool _cumulative = false;
  bool _allowRepeats = true; // models in one batch may share questions
  int _direction = 0; // 0: memorising Fatiha to Nas, 1: Nas to Fatiha
  bool _busy = false;
  List<Surah> _surahs = const [];

  @override
  void initState() {
    super.initState();
    _loadSurahs();
  }

  Future<void> _loadSurahs() async {
    try {
      final repository = ref.read(examQuranRepositoryProvider);
      final result = await repository.getSurahs();
      final ayahs = await repository.getAyahs();
      final pageSurah = <int, String>{};
      final pageCount = <int, int>{};
      for (final a in ayahs) {
        pageSurah.putIfAbsent(a.page, () => a.surahName);
        pageCount[a.page] = (pageCount[a.page] ?? 0) + 1;
      }
      if (mounted) {
        setState(() {
          _surahs = result;
          _pageSurah = pageSurah;
          _pageCount = pageCount;
        });
      }
    } catch (e) {
      if (mounted) _message('تعذر تحميل قائمة السور: $e');
    }
  }

  @override
  void dispose() {
    _title.dispose();
    _count.dispose();
    _fromPage.dispose();
    _toPage.dispose();
    _lines.dispose();
    _models.dispose();
    super.dispose();
  }

  void _message(String value) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(value)));
  }

  Future<List<QuranAyah>> _loadScope() async {
    final repository = ref.read(examQuranRepositoryProvider);
    if (_scopeType == 0 && _cumulative) {
      // Direction 0 (Fatiha -> Nas): juz 1 up to the chosen juz.
      // Direction 1 (Nas -> Fatiha): the chosen juz up to juz 30.
      final from = _direction == 0 ? 1 : _scopeNumber;
      final to = _direction == 0 ? _scopeNumber : 30;
      final all = <QuranAyah>[];
      for (var j = from; j <= to; j++) {
        all.addAll(await repository.getJuz(j));
      }
      return all;
    }
    if (_scopeType == 0) return repository.getJuz(_scopeNumber);
    if (_scopeType == 1) {
      return _fromSurah == _toSurah
          ? repository.getSurah(_fromSurah)
          : repository.getSurahRange(_fromSurah, _toSurah);
    }
    final from = int.tryParse(_fromPage.text.trim()) ?? 0;
    final to = int.tryParse(_toPage.text.trim()) ?? 0;
    if (from < 1 || to > 604 || from > to) {
      throw StateError(
        'نطاق الصفحات غير صحيح: من 1 إلى 604، وصفحة البداية قبل صفحة النهاية.',
      );
    }
    return repository.getPageRange(from, to);
  }

  Future<void> _create() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _progress = null;
    });
    try {
      final questions = <ExamQuestion>[];
      final extraModels = <List<ExamQuestion>>[];
      String? repeatWarning;
      if (widget.manual) {
        if (_manualRanges.isEmpty) {
          throw StateError('أضف سؤالًا واحدًا على الأقل.');
        }
        for (var i = 0; i < _manualRanges.length; i++) {
          final range = _manualRanges[i];
          final startAyahs = await ref
              .read(examQuranRepositoryProvider)
              .getSurah(range.startSurah);
          final endAyahs = range.startSurah == range.endSurah
              ? startAyahs
              : await ref
                    .read(examQuranRepositoryProvider)
                    .getSurah(range.endSurah);
          final start = startAyahs
              .where((a) => a.numberInSurah == range.startAyah)
              .firstOrNull;
          final end = endAyahs
              .where((a) => a.numberInSurah == range.endAyah)
              .firstOrNull;
          if (start == null || end == null || start.number > end.number) {
            throw StateError('السؤال ${i + 1}: نطاق الآيات غير صحيح.');
          }
          questions.add(
            ExamQuestion(
              order: i + 1,
              startGlobalAyah: start.number,
              endGlobalAyah: end.number,
              startSurah: start.surahNumber,
              startAyah: start.numberInSurah,
              endSurah: end.surahNumber,
              endAyah: end.numberInSurah,
              startText: start.text,
              endText: end.text,
            ),
          );
        }
      } else {
        final range = await _loadScope();
        final count = int.tryParse(_count.text.trim()) ?? 0;
        final targetLines = int.tryParse(_lines.text.trim()) ?? 0;
        if (targetLines < 1) throw StateError('اكتب عدد أسطر صحيح (مثلا 10).');
        // Real printed line positions come from the QVP page files, cached locally.
        final lineTable = await MushafLineLoader(ref.read(databaseProvider))
            .loadForRange(
              range,
              onProgress: (done, total) {
                if (!mounted) return;
                if (done != total && done % 5 != 0) return;
                setState(() => _progress = 'تجهيز أسطر المصحف: $done/$total');
              },
            );
        if (mounted) setState(() => _progress = null);
        final result = TypedExamBuilder().build(
          range: range,
          surahs: _surahs,
          questionCount: count,
          lineTable: lineTable,
          targetLines: targetLines,
          types: _types,
        );
        questions.addAll(result.questions);
        final multiM = (int.tryParse(_models.text.trim()) ?? 1) > 1;
        final notes = <String>[
          for (final n in result.notes) multiM ? 'النموذج 1 - $n' : n,
        ];
        // Switch off: later models avoid the first ayah of every question
        // already used in this batch.
        final usedStarts = <int>{
          for (final q in result.questions) q.startGlobalAyah,
        };
        var unavoidable = 0;
        // More models: the same settings, built again (each one is random).
        // Repeated questions between models are allowed.
        final modelCount = int.tryParse(_models.text.trim()) ?? 1;
        if (modelCount < 1 || modelCount > 20) {
          throw StateError('عدد النماذج من 1 إلى 20.');
        }
        for (var m = 1; m < modelCount; m++) {
          final next = TypedExamBuilder().build(
            range: range,
            surahs: _surahs,
            questionCount: count,
            lineTable: lineTable,
            targetLines: targetLines,
            types: _types,
            avoidStarts: _allowRepeats ? null : usedStarts,
          );
          extraModels.add(next.questions);
          unavoidable += next.repeatedCount;
          usedStarts.addAll(next.questions.map((q) => q.startGlobalAyah));
          for (final n in next.notes) {
            notes.add('النموذج ${m + 1} - $n');
          }
        }
        if (!_allowRepeats && unavoidable > 0) {
          repeatWarning =
              'النطاق صغير: لم أتمكن من منع التكرار بالكامل بين النماذج. تكرر $unavoidable سؤال (نفس آية البداية). وسّع النطاق أو قلّل عدد الأسئلة أو عدد النماذج.';
          notes.insert(0, 'تنبيه: $repeatWarning');
        }
        _notes = notes;
      }

      final baseId = DateTime.now().microsecondsSinceEpoch;
      final title = _title.text.trim().isEmpty
          ? 'اختبار تسميع القرآن'
          : _title.text.trim();
      ExamRecord makeRecord(int index, List<ExamQuestion> qs) => ExamRecord(
        id: index == 0 ? baseId.toString() : '${baseId}_$index',
        title: title,
        mode: widget.manual
            ? ExamCreationMode.manual
            : ExamCreationMode.balancedRandom,
        scopeLabel: widget.manual ? 'اختيار يدوي' : _scopeLabel(),
        questions: qs,
        createdAt: DateTime.now(),
      );
      final exam = makeRecord(0, questions);
      final models = [
        exam,
        for (var i = 0; i < extraModels.length; i++)
          makeRecord(i + 1, extraModels[i]),
      ];
      if (!mounted) return;
      if (repeatWarning != null) {
        await showDialog<void>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('تنبيه: تكرار بين النماذج'),
            content: Text(repeatWarning!),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('حسنًا'),
              ),
            ],
          ),
        );
        if (!mounted) return;
      }
      await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => ExamPreviewScreen(
            exam: exam,
            notes: _notes,
            models: models.length > 1 ? models : const [],
          ),
        ),
      );
    } catch (e) {
      if (mounted) _message('تعذر إنشاء الاختبار: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String _scopeLabel() {
    if (_scopeType == 1) {
      if (_fromSurah == _toSurah) return _surahName(_fromSurah);
      return 'من سورة ${_surahName(_fromSurah)} إلى سورة ${_surahName(_toSurah)}';
    }
    if (_scopeType == 2) {
      final from = int.tryParse(_fromPage.text.trim());
      final to = int.tryParse(_toPage.text.trim());
      if (from == null || to == null) return 'نطاق صفحات';
      return from == to ? 'صفحة $from' : 'من صفحة $from إلى صفحة $to';
    }
    if (!_cumulative) return 'الجزء $_scopeNumber';
    return _direction == 0
        ? 'تراكمي: من الجزء 1 إلى الجزء $_scopeNumber'
        : 'تراكمي: من الجزء $_scopeNumber إلى الجزء 30';
  }

  String _surahRangeHint() {
    final first = _fromSurah <= _toSurah ? _fromSurah : _toSurah;
    final last = _fromSurah <= _toSurah ? _toSurah : _fromSurah;
    var count = 0;
    for (final s in _surahs) {
      if (s.number >= first && s.number <= last) count += s.numberOfAyahs;
    }
    if (first == last) return '$count آية';
    return '$count آية في ${last - first + 1} سورة';
  }

  String _pageRangeHint() {
    final from = int.tryParse(_fromPage.text.trim());
    final to = int.tryParse(_toPage.text.trim());
    if (from == null || to == null) return 'اكتب رقم الصفحة.';
    if (from < 1 || to > 604 || from > to) {
      return 'أرقام الصفحات من 1 إلى 604، وصفحة البداية قبل صفحة النهاية.';
    }
    var count = 0;
    for (var p = from; p <= to; p++) {
      count += _pageCount[p] ?? 0;
    }
    final first = _pageSurah[from];
    final last = _pageSurah[to];
    final where = first == null || last == null
        ? ''
        : (first == last
              ? ' في سورة $first'
              : ' من سورة $first إلى سورة $last');
    return '$count آية$where';
  }

  Widget _pageField(TextEditingController controller, String label) =>
      TextField(
        controller: controller,
        keyboardType: TextInputType.number,
        inputFormatters: [FilteringTextInputFormatter.digitsOnly],
        decoration: InputDecoration(labelText: label),
        onChanged: (_) => setState(() {}),
      );

  String _surahName(int number) {
    final matches = _surahs.where((s) => s.number == number);
    return matches.isEmpty ? 'السورة $number' : matches.first.name;
  }

  /// كارت بلمّ مجموعة حقول تحت عنوان صغير وأيقونة.
  Widget _card(String title, IconData icon, List<Widget> children) {
    final colors = RafiqColors.of(context);
    return Container(
      margin: const EdgeInsets.only(bottom: 9),
      padding: const EdgeInsets.fromLTRB(10, 9, 10, 10),
      decoration: BoxDecoration(
        color: colors.barSurface,
        borderRadius: BorderRadius.circular(15),
        border: Border.all(color: colors.lines),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(icon, size: 14, color: colors.accent),
              const SizedBox(width: 7),
              Expanded(
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.bold,
                    color: colors.accent,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          ...children,
        ],
      ),
    );
  }

  Widget _fieldLabel(String text) {
    return Padding(
      padding: const EdgeInsets.only(top: 6, bottom: 4),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w600,
          color: RafiqColors.of(context).mutedInk,
        ),
      ),
    );
  }

  /// حقل رقمي بعدّاد: تقدر تكتب الرقم زي الأول، أو تزوّده وتقلّله بالزرارين.
  Widget _numberField(
    TextEditingController controller, {
    required String label,
    required int min,
    required int max,
  }) {
    final colors = RafiqColors.of(context);
    void bump(int delta) {
      final current = int.tryParse(controller.text.trim()) ?? min;
      final next = (current + delta).clamp(min, max);
      if (next == current) return;
      setState(() => controller.text = '$next');
    }

    Widget stepButton(IconData icon, int delta) {
      return InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: () => bump(delta),
        child: Container(
          width: 30,
          height: 28,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: colors.accentFill,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Icon(icon, size: 15, color: colors.accent),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _fieldLabel(label),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 3),
          decoration: BoxDecoration(
            color: colors.ground,
            borderRadius: BorderRadius.circular(11),
            border: Border.all(color: colors.lines),
          ),
          child: Row(
            children: [
              stepButton(Icons.add, 1),
              Expanded(
                child: TextField(
                  controller: controller,
                  textAlign: TextAlign.center,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  decoration: const InputDecoration(
                    isDense: true,
                    border: InputBorder.none,
                    contentPadding: EdgeInsets.symmetric(vertical: 6),
                  ),
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: colors.barInk,
                  ),
                ),
              ),
              stepButton(Icons.remove, -1),
            ],
          ),
        ),
      ],
    );
  }

  /// أنواع الأسئلة كشيبس في سطرين بدل أربع صناديق صح.
  Widget _typeChips() {
    final colors = RafiqColors.of(context);
    return Wrap(
      spacing: 7,
      runSpacing: 7,
      children: [
        for (final type in ExamQuestionType.values)
          FilterChip(
            selected: _types.contains(type),
            showCheckmark: true,
            checkmarkColor: colors.accent,
            backgroundColor: colors.ground,
            selectedColor: colors.accentFill,
            side: BorderSide(color: colors.lines),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(11),
            ),
            labelStyle: TextStyle(
              fontSize: 12,
              fontWeight: _types.contains(type)
                  ? FontWeight.w700
                  : FontWeight.w500,
              color: _types.contains(type) ? colors.accent : colors.barInk,
            ),
            label: Text(type.label),
            onSelected: (value) => setState(() {
              if (value) {
                _types.add(type);
              } else if (_types.length > 1) {
                _types.remove(type);
              }
            }),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = RafiqColors.of(context);
    final surahItems = _surahs
        .map(
          (s) => DropdownMenuItem(
            value: s.number,
            child: Text('${s.number}. ${s.name}'),
          ),
        )
        .toList();
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.manual ? 'اختبار يدوي' : 'اختبار عشوائي'),
        actions: const [HelpButton(helpKey: 'exam_setup')],
      ),
      body: Column(
        children: [
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
              children: [
                _card('اسم الاختبار', Icons.edit_outlined, [
                  TextField(
                    controller: _title,
                    decoration: const InputDecoration(
                      isDense: true,
                      border: OutlineInputBorder(),
                    ),
                  ),
                ]),
                if (!widget.manual) ...[
                  _card('نطاق الاختبار', Icons.list, [
                    SegmentedButton<int>(
                      segments: const [
                        ButtonSegment(value: 0, label: Text('جزء')),
                        ButtonSegment(value: 1, label: Text('سور')),
                        ButtonSegment(value: 2, label: Text('صفحات')),
                      ],
                      selected: {_scopeType},
                      onSelectionChanged: (v) => setState(() {
                        _scopeType = v.first;
                        _scopeNumber = 1;
                        if (_scopeType != 0) _cumulative = false;
                        if (_scopeType == 1) {
                          _fromSurah = 1;
                          _toSurah = 1;
                        }
                      }),
                    ),
                    if (_scopeType == 0)
                      DropdownButtonFormField<int>(
                        initialValue: _scopeNumber,
                        decoration: const InputDecoration(labelText: 'الجزء'),
                        items: List.generate(
                          30,
                          (i) => DropdownMenuItem(
                            value: i + 1,
                            child: Text('الجزء ${i + 1}'),
                          ),
                        ),
                        onChanged: (v) => setState(() => _scopeNumber = v ?? 1),
                      ),
                    if (_scopeType == 1) ...[
                      if (_surahs.isEmpty)
                        const Padding(
                          padding: EdgeInsets.symmetric(vertical: 8),
                          child: Text('جارٍ تحميل قائمة السور...'),
                        )
                      else ...[
                        Row(
                          children: [
                            Expanded(
                              child: DropdownButtonFormField<int>(
                                initialValue: _fromSurah,
                                isExpanded: true,
                                decoration: const InputDecoration(
                                  labelText: 'من سورة',
                                ),
                                items: surahItems,
                                onChanged: (v) => setState(() {
                                  _fromSurah = v ?? 1;
                                  if (_toSurah < _fromSurah) {
                                    _toSurah = _fromSurah;
                                  }
                                }),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: DropdownButtonFormField<int>(
                                initialValue: _toSurah,
                                isExpanded: true,
                                decoration: const InputDecoration(
                                  labelText: 'إلى سورة',
                                ),
                                items: surahItems,
                                onChanged: (v) =>
                                    setState(() => _toSurah = v ?? _fromSurah),
                              ),
                            ),
                          ],
                        ),
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 6),
                          child: Text(
                            _surahRangeHint(),
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ),
                      ],
                    ],
                    if (_scopeType == 2) ...[
                      Row(
                        children: [
                          Expanded(child: _pageField(_fromPage, 'من صفحة')),
                          const SizedBox(width: 8),
                          Expanded(child: _pageField(_toPage, 'إلى صفحة')),
                        ],
                      ),
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 6),
                        child: Text(
                          _pageRangeHint(),
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ),
                    ],
                    if (_scopeType == 0) ...[
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        value: _cumulative,
                        onChanged: (v) => setState(() => _cumulative = v),
                        title: const Text('اختبار تراكمي'),
                        subtitle: const Text(
                          'يشمل الأجزاء المحفوظة قبل الجزء المختار',
                        ),
                      ),
                      if (_cumulative) ...[
                        const Text(
                          'اتجاه الحفظ',
                          style: TextStyle(fontWeight: FontWeight.bold),
                        ),
                        SegmentedButton<int>(
                          segments: const [
                            ButtonSegment(
                              value: 0,
                              label: Text('من الفاتحة إلى الناس'),
                            ),
                            ButtonSegment(
                              value: 1,
                              label: Text('من الناس إلى الفاتحة'),
                            ),
                          ],
                          selected: {_direction},
                          onSelectionChanged: (v) =>
                              setState(() => _direction = v.first),
                        ),
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 6),
                          child: Text(
                            _scopeLabel(),
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ),
                      ],
                    ],
                  ]),
                  _card('الأسئلة والنماذج', Icons.quiz_outlined, [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: _numberField(
                            _count,
                            label: 'عدد الأسئلة',
                            min: 1,
                            max: 100,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: _numberField(
                            _models,
                            label: 'عدد النماذج',
                            min: 1,
                            max: 20,
                          ),
                        ),
                      ],
                    ),
                    _numberField(
                      _lines,
                      label: 'عدد الأسطر',
                      min: 1,
                      max: 50,
                    ),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      value: _allowRepeats,
                      onChanged: (v) => setState(() => _allowRepeats = v),
                      title: const Text('السماح بتكرار الأسئلة بين النماذج'),
                    ),
                  ]),
                  _card('أنواع الأسئلة', Icons.check, [_typeChips()]),
                ] else ...[
                  _card('أضف نطاق كل سؤال يدويًا', Icons.edit_note, [
                    for (var i = 0; i < _manualRanges.length; i++)
                      _manualQuestionEditor(i, surahItems),
                    OutlinedButton.icon(
                      onPressed: () => setState(
                        () => _manualRanges.add(_ManualRange(1, 1, 1, 7)),
                      ),
                      icon: const Icon(Icons.add),
                      label: const Text('إضافة سؤال'),
                    ),
                  ]),
                ],
              ],
            ),
          ),
          // الزرار الأساسي ثابت تحت، مش محتاج تنزل لآخر الفورم.
          SafeArea(
            top: false,
            child: Container(
              padding: const EdgeInsets.fromLTRB(14, 8, 14, 10),
              decoration: BoxDecoration(
                color: colors.ground,
                border: Border(top: BorderSide(color: colors.lines)),
              ),
              child: SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: _busy ? null : _create,
                  icon: _busy
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.auto_awesome),
                  label: Text(
                    _busy
                        ? (_progress ?? 'جارٍ إنشاء الاختبار...')
                        : 'إنشاء ومعاينة الاختبار',
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _manualQuestionEditor(
    int index,
    List<DropdownMenuItem<int>> surahItems,
  ) {
    final q = _manualRanges[index];
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'السؤال ${index + 1}',
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                ),
                IconButton(
                  onPressed: () =>
                      setState(() => _manualRanges.removeAt(index)),
                  icon: const Icon(Icons.delete_outline),
                ),
              ],
            ),
            const Text('من سورة'),
            DropdownButtonFormField<int>(
              initialValue: q.startSurah,
              items: surahItems,
              onChanged: (v) => setState(() {
                q.startSurah = v ?? 1;
                if (q.endSurah < q.startSurah) q.endSurah = q.startSurah;
              }),
            ),
            TextFormField(
              initialValue: '${q.startAyah}',
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'رقم آية البداية'),
              onChanged: (v) => q.startAyah = int.tryParse(v) ?? 0,
            ),
            const Text('إلى سورة'),
            DropdownButtonFormField<int>(
              initialValue: q.endSurah,
              items: surahItems,
              onChanged: (v) => setState(() => q.endSurah = v ?? q.startSurah),
            ),
            TextFormField(
              initialValue: '${q.endAyah}',
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'رقم آية النهاية'),
              onChanged: (v) => q.endAyah = int.tryParse(v) ?? 0,
            ),
          ],
        ),
      ),
    );
  }
}
