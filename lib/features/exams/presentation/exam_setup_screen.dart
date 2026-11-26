import 'package:flutter/material.dart';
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
  int _scopeType = 0; // 0 juz, 1 surah
  int _scopeNumber = 1;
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
      final result = await ref.read(examQuranRepositoryProvider).getSurahs();
      if (mounted) setState(() => _surahs = result);
    } catch (e) {
      if (mounted) _message('تعذر تحميل قائمة السور: $e');
    }
  }

  @override
  void dispose() {
    _title.dispose();
    _count.dispose();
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
    return repository.getSurah(_scopeNumber);
  }

  Future<void> _create() async {
    if (_busy) return;
    setState(() => _busy = true);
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
          final startAyahs = await ref.read(examQuranRepositoryProvider).getSurah(range.startSurah);
          final endAyahs = range.startSurah == range.endSurah
              ? startAyahs
              : await ref.read(examQuranRepositoryProvider).getSurah(range.endSurah);
          final start = startAyahs.where((a) => a.numberInSurah == range.startAyah).firstOrNull;
          final end = endAyahs.where((a) => a.numberInSurah == range.endAyah).firstOrNull;
          if (start == null || end == null || start.number > end.number) {
            throw StateError('السؤال ${i + 1}: نطاق الآيات غير صحيح.');
          }
          questions.add(ExamQuestion(
            order: i + 1,
            startGlobalAyah: start.number,
            endGlobalAyah: end.number,
            startSurah: start.surahNumber,
            startAyah: start.numberInSurah,
            endSurah: end.surahNumber,
            endAyah: end.numberInSurah,
            startText: start.text,
            endText: end.text,
          ));
        }
      } else {
        final range = await _loadScope();
        final count = int.tryParse(_count.text.trim()) ?? 0;
        final targetLines = int.tryParse(_lines.text.trim()) ?? 0;
        if (targetLines < 1) throw StateError('اكتب عدد أسطر صحيح (مثلا 10).');
        // Real printed line positions come from the QVP page files, cached locally.
        final lineTable = await MushafLineLoader(ref.read(databaseProvider)).loadForRange(range);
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
        final notes = <String>[for (final n in result.notes) multiM ? 'النموذج 1 - $n' : n];
        // Switch off: later models avoid the first ayah of every question
        // already used in this batch.
        final usedStarts = <int>{for (final q in result.questions) q.startGlobalAyah};
        var unavoidable = 0;
        // More models: the same settings, built again (each one is random).
        // Repeated questions between models are allowed.
        final modelCount = int.tryParse(_models.text.trim()) ?? 1;
        if (modelCount < 1 || modelCount > 20) throw StateError('عدد النماذج من 1 إلى 20.');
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
          repeatWarning = 'النطاق صغير: لم أتمكن من منع التكرار بالكامل بين النماذج. تكرر $unavoidable سؤال (نفس آية البداية). وسّع النطاق أو قلّل عدد الأسئلة أو عدد النماذج.';
          notes.insert(0, 'تنبيه: $repeatWarning');
        }
        _notes = notes;
      }

      final baseId = DateTime.now().microsecondsSinceEpoch;
      final title = _title.text.trim().isEmpty ? 'اختبار تسميع القرآن' : _title.text.trim();
      ExamRecord makeRecord(int index, List<ExamQuestion> qs) => ExamRecord(
            id: index == 0 ? baseId.toString() : '${baseId}_$index',
            title: title,
            mode: widget.manual ? ExamCreationMode.manual : ExamCreationMode.balancedRandom,
            scopeLabel: widget.manual ? 'اختيار يدوي' : _scopeLabel(),
            questions: qs,
            createdAt: DateTime.now(),
          );
      final exam = makeRecord(0, questions);
      final models = [exam, for (var i = 0; i < extraModels.length; i++) makeRecord(i + 1, extraModels[i])];
      if (!mounted) return;
      if (repeatWarning != null) {
        await showDialog<void>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('تنبيه: تكرار بين النماذج'),
            content: Text(repeatWarning!),
            actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('حسنًا'))],
          ),
        );
        if (!mounted) return;
      }
      await Navigator.push(context, MaterialPageRoute(
        builder: (_) => ExamPreviewScreen(exam: exam, notes: _notes, models: models.length > 1 ? models : const []),
      ));
    } catch (e) {
      if (mounted) _message('تعذر إنشاء الاختبار: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String _scopeLabel() {
    if (_scopeType != 0) return _surahName(_scopeNumber);
    if (!_cumulative) return 'الجزء $_scopeNumber';
    return _direction == 0
        ? 'تراكمي: من الجزء 1 إلى الجزء $_scopeNumber'
        : 'تراكمي: من الجزء $_scopeNumber إلى الجزء 30';
  }

  String _surahName(int number) {
    final matches = _surahs.where((s) => s.number == number);
    return matches.isEmpty ? 'السورة $number' : matches.first.name;
  }

  @override
  Widget build(BuildContext context) {
    final surahItems = _surahs.map((s) => DropdownMenuItem(value: s.number, child: Text('${s.number}. ${s.name}'))).toList();
    return Scaffold(
      appBar: AppBar(title: Text(widget.manual ? 'اختبار يدوي' : 'اختبار عشوائي')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          TextField(controller: _title, decoration: const InputDecoration(labelText: 'اسم الاختبار')),
          const SizedBox(height: 16),
          if (!widget.manual) ...[
            const Text('نطاق الاختبار', style: TextStyle(fontWeight: FontWeight.bold)),
            SegmentedButton<int>(
              segments: const [
                ButtonSegment(value: 0, label: Text('جزء')),
                ButtonSegment(value: 1, label: Text('سورة')),
              ],
              selected: {_scopeType},
              onSelectionChanged: (v) => setState(() {
                _scopeType = v.first;
                _scopeNumber = 1;
                if (_scopeType != 0) _cumulative = false;
              }),
            ),
            DropdownButtonFormField<int>(
              value: _scopeNumber,
              decoration: InputDecoration(labelText: _scopeType == 0 ? 'الجزء' : 'السورة'),
              items: _scopeType == 0
                  ? List.generate(30, (i) => DropdownMenuItem(value: i + 1, child: Text('الجزء ${i + 1}')))
                  : surahItems,
              onChanged: (v) => setState(() => _scopeNumber = v ?? 1),
            ),
            if (_scopeType == 0) ...[
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                value: _cumulative,
                onChanged: (v) => setState(() => _cumulative = v),
                title: const Text('اختبار تراكمي'),
                subtitle: const Text('يشمل الأجزاء المحفوظة قبل الجزء المختار'),
              ),
              if (_cumulative) ...[
                const Text('اتجاه الحفظ', style: TextStyle(fontWeight: FontWeight.bold)),
                SegmentedButton<int>(
                  segments: const [
                    ButtonSegment(value: 0, label: Text('من الفاتحة إلى الناس')),
                    ButtonSegment(value: 1, label: Text('من الناس إلى الفاتحة')),
                  ],
                  selected: {_direction},
                  onSelectionChanged: (v) => setState(() => _direction = v.first),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Text(_scopeLabel(), style: Theme.of(context).textTheme.bodySmall),
                ),
              ],
            ],
            TextField(controller: _count, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'عدد الأسئلة')),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: _allowRepeats,
              onChanged: (v) => setState(() => _allowRepeats = v),
              title: const Text('السماح بتكرار الأسئلة بين النماذج'),
              subtitle: const Text('مفعّل: ممكن يتكرر سؤال في أكثر من نموذج. مغلق: كل سؤال يظهر في نموذج واحد فقط (يُقارن بآية بداية السؤال). يعمل لما يكون عدد النماذج أكثر من 1.'),
            ),
            TextField(
              controller: _models,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: 'عدد النماذج',
                helperText: 'مثلا 5 ينشئ 5 نماذج بنفس الإعدادات، وتتصدّر في ملف واحد. التكرار بين النماذج مسموح.',
              ),
            ),
            TextField(
              controller: _lines,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: 'عدد الأسطر',
                helperText: 'تقريبي: الآية التي يقع فيها آخر سطر تكتمل. لا تُعد أسطر اسم السورة والبسملة.',
              ),
            ),
            const SizedBox(height: 8),
            const Text('أنواع الأسئلة', style: TextStyle(fontWeight: FontWeight.bold)),
            for (final t in ExamQuestionType.values)
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                value: _types.contains(t),
                title: Text(t.label),
                onChanged: (v) => setState(() {
                  if (v == true) {
                    _types.add(t);
                  } else if (_types.length > 1) {
                    _types.remove(t);
                  }
                }),
              ),
          ] else ...[
            const Text('أضف نطاق كل سؤال يدويًا', style: TextStyle(fontWeight: FontWeight.bold)),
            for (var i = 0; i < _manualRanges.length; i++)
              _manualQuestionEditor(i, surahItems),
            OutlinedButton.icon(
              onPressed: () => setState(() => _manualRanges.add(_ManualRange(1, 1, 1, 7))),
              icon: const Icon(Icons.add),
              label: const Text('إضافة سؤال'),
            ),
          ],
          const SizedBox(height: 24),
          FilledButton.icon(
            onPressed: _busy ? null : _create,
            icon: _busy ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.auto_awesome),
            label: Text(_busy ? 'جارٍ إنشاء الاختبار...' : 'إنشاء ومعاينة الاختبار'),
          ),
        ],
      ),
    );
  }

  Widget _manualQuestionEditor(int index, List<DropdownMenuItem<int>> surahItems) {
    final q = _manualRanges[index];
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(child: Text('السؤال ${index + 1}', style: const TextStyle(fontWeight: FontWeight.bold))),
            IconButton(onPressed: () => setState(() => _manualRanges.removeAt(index)), icon: const Icon(Icons.delete_outline)),
          ]),
          const Text('من سورة'),
          DropdownButtonFormField<int>(
            value: q.startSurah,
            items: surahItems,
            onChanged: (v) => setState(() { q.startSurah = v ?? 1; if (q.endSurah < q.startSurah) q.endSurah = q.startSurah; }),
          ),
          TextFormField(
            initialValue: '${q.startAyah}',
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(labelText: 'رقم آية البداية'),
            onChanged: (v) => q.startAyah = int.tryParse(v) ?? 0,
          ),
          const Text('إلى سورة'),
          DropdownButtonFormField<int>(
            value: q.endSurah,
            items: surahItems,
            onChanged: (v) => setState(() => q.endSurah = v ?? q.startSurah),
          ),
          TextFormField(
            initialValue: '${q.endAyah}',
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(labelText: 'رقم آية النهاية'),
            onChanged: (v) => q.endAyah = int.tryParse(v) ?? 0,
          ),
        ]),
      ),
    );
  }
}
