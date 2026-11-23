import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rafiq/core/providers/core_providers.dart';
import 'package:rafiq/features/exams/domain/balanced_exam_generator.dart';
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
  int _targetPages = 1;
  bool _excludePrevious = true;
  bool _busy = false;
  List<Surah> _surahs = const [];

  @override
  void initState() {
    super.initState();
    _loadSurahs();
  }

  Future<void> _loadSurahs() async {
    try {
      final result = await ref.read(quranRepositoryProvider).getSurahs();
      if (mounted) setState(() => _surahs = result);
    } catch (e) {
      if (mounted) _message('تعذر تحميل قائمة السور: $e');
    }
  }

  @override
  void dispose() {
    _title.dispose();
    _count.dispose();
    super.dispose();
  }

  void _message(String value) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(value)));
  }

  Future<List<QuranAyah>> _loadScope() async {
    final repository = ref.read(quranRepositoryProvider);
    if (_scopeType == 0) return repository.getJuz(_scopeNumber);
    return repository.getSurah(_scopeNumber);
  }

  Future<void> _create() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final questions = <ExamQuestion>[];
      if (widget.manual) {
        if (_manualRanges.isEmpty) {
          throw StateError('أضف سؤالًا واحدًا على الأقل.');
        }
        for (var i = 0; i < _manualRanges.length; i++) {
          final range = _manualRanges[i];
          final startAyahs = await ref.read(quranRepositoryProvider).getSurah(range.startSurah);
          final endAyahs = range.startSurah == range.endSurah
              ? startAyahs
              : await ref.read(quranRepositoryProvider).getSurah(range.endSurah);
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
        final generated = BalancedExamGenerator().generate(
          range: range,
          questionCount: count,
          targetPages: _targetPages,
          excludePreviouslyAsked: false, // history integration added in next persistence step
        );
        questions.addAll(generated);
      }

      final exam = ExamRecord(
        id: DateTime.now().microsecondsSinceEpoch.toString(),
        title: _title.text.trim().isEmpty ? 'اختبار تسميع القرآن' : _title.text.trim(),
        mode: widget.manual ? ExamCreationMode.manual : ExamCreationMode.balancedRandom,
        scopeLabel: widget.manual ? 'اختيار يدوي' : (_scopeType == 0 ? 'الجزء $_scopeNumber' : _surahName(_scopeNumber)),
        questions: questions,
        createdAt: DateTime.now(),
      );
      if (!mounted) return;
      await Navigator.push(context, MaterialPageRoute(
        builder: (_) => ExamPreviewScreen(exam: exam),
      ));
    } catch (e) {
      if (mounted) _message('تعذر إنشاء الاختبار: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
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
              onSelectionChanged: (v) => setState(() { _scopeType = v.first; _scopeNumber = 1; }),
            ),
            DropdownButtonFormField<int>(
              value: _scopeNumber,
              decoration: InputDecoration(labelText: _scopeType == 0 ? 'الجزء' : 'السورة'),
              items: _scopeType == 0
                  ? List.generate(30, (i) => DropdownMenuItem(value: i + 1, child: Text('الجزء ${i + 1}')))
                  : surahItems,
              onChanged: (v) => setState(() => _scopeNumber = v ?? 1),
            ),
            TextField(controller: _count, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'عدد الأسئلة')),
            DropdownButtonFormField<int>(
              value: _targetPages,
              decoration: const InputDecoration(labelText: 'مقدار السؤال'),
              items: const [
                DropdownMenuItem(value: 1, child: Text('صفحة تقريبًا')),
                DropdownMenuItem(value: 2, child: Text('صفحتان تقريبًا')),
                DropdownMenuItem(value: 3, child: Text('ثلاث صفحات تقريبًا')),
              ],
              onChanged: (v) => setState(() => _targetPages = v ?? 1),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: _excludePrevious,
              onChanged: (v) => setState(() => _excludePrevious = v),
              title: const Text('استبعاد الأسئلة السابقة'),
              subtitle: const Text('سيتم تفعيل سجل الاستبعاد في مرحلة الحفظ المحلية'),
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
