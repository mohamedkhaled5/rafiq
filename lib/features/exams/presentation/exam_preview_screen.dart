import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rafiq/core/providers/core_providers.dart';
import 'package:rafiq/features/quran/data/offline_quran_data.dart';
import 'package:rafiq/features/exams/data/exam_history_store.dart';
import 'package:rafiq/features/exams/domain/exam_models.dart';
import 'package:rafiq/features/exams/export/exam_export_service.dart';

class ExamPreviewScreen extends ConsumerStatefulWidget {
  const ExamPreviewScreen({
    super.key,
    required this.exam,
    this.notes = const [],
    this.alreadySaved = false,
    this.models = const [],
  });

  /// All models when several were created together (the first is [exam]).
  /// Empty for a normal single exam.
  final List<ExamRecord> models;
  final ExamRecord exam;
  final List<String> notes;
  final bool alreadySaved;

  @override
  ConsumerState<ExamPreviewScreen> createState() => _ExamPreviewScreenState();
}

class _ExamPreviewScreenState extends ConsumerState<ExamPreviewScreen> {
  Map<int, List<PreviousQuestionMatch>> _previous = const {};
  late bool _saved = widget.alreadySaved;
  bool _saving = false;
  bool _exporting = false;
  int _sel = 0;

  bool get _multi => widget.models.length > 1;
  ExamRecord get _exam => _multi ? widget.models[_sel] : widget.exam;

  @override
  void initState() {
    super.initState();
    _loadPrevious();
  }

  ExamHistoryStore get _store => ExamHistoryStore(ref.read(databaseProvider));

  Future<void> _loadPrevious() async {
    try {
      final found = await _store.findPrevious(_exam);
      if (mounted) setState(() => _previous = found);
    } catch (_) {
      // The history check is informational only; ignore failures.
    }
  }

  Future<void> _save() async {
    if (_saving || _saved) return;
    setState(() => _saving = true);
    try {
      if (_multi) {
        // Every model is saved as its own exam in the history.
        for (var i = 0; i < widget.models.length; i++) {
          final m = widget.models[i];
          await _store.save(ExamRecord(
            id: m.id,
            title: '${m.title} - النموذج ${i + 1}',
            mode: m.mode,
            scopeLabel: m.scopeLabel,
            questions: m.questions,
            createdAt: m.createdAt,
          ));
        }
      } else {
        await _store.save(widget.exam);
      }
      if (mounted) setState(() => _saved = true);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('تم حفظ الاختبار في السجل')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('تعذر الحفظ: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  String _plainSurahName(int number) {
    final list = ref.read(examSurahsProvider).value;
    if (list != null) {
      for (final s in list) {
        if (s.number == number) return s.name;
      }
    }
    return 'رقم $number';
  }

  Future<void> _export() async {
    if (_exporting) return;
    final choice = await showModalBottomSheet<(ExamExportFormat, bool)>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const ListTile(title: Text('تصدير الاختبار', style: TextStyle(fontWeight: FontWeight.bold))),
          ListTile(
            leading: const Icon(Icons.picture_as_pdf),
            title: const Text('PDF - نسخة الطالب'),
            subtitle: const Text('الأسئلة فقط'),
            onTap: () => Navigator.pop(ctx, (ExamExportFormat.pdf, false)),
          ),
          ListTile(
            leading: const Icon(Icons.picture_as_pdf),
            title: const Text('PDF - نسخة المعلم'),
            subtitle: const Text('مع المرجع (السورة والآيات والأسطر) وإجابة اختر الصحيح'),
            onTap: () => Navigator.pop(ctx, (ExamExportFormat.pdf, true)),
          ),
          ListTile(
            leading: const Icon(Icons.description),
            title: const Text('Word - نسخة الطالب'),
            subtitle: const Text('الأسئلة فقط، قابل للتعديل'),
            onTap: () => Navigator.pop(ctx, (ExamExportFormat.docx, false)),
          ),
          ListTile(
            leading: const Icon(Icons.description),
            title: const Text('Word - نسخة المعلم'),
            subtitle: const Text('مع المرجع والإجابات'),
            onTap: () => Navigator.pop(ctx, (ExamExportFormat.docx, true)),
          ),
        ]),
      ),
    );
    if (choice == null || !mounted) return;
    setState(() => _exporting = true);
    try {
      await ExamExportService().export(
        widget.exam,
        models: widget.models,
        format: choice.$1,
        teacher: choice.$2,
        surahName: _plainSurahName,
        loadSurah: (n) => ref.read(examQuranRepositoryProvider).getSurah(n),
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('تعذر التصدير: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  String _date(DateTime d) =>
      '${d.year}/${d.month.toString().padLeft(2, '0')}/${d.day.toString().padLeft(2, '0')}';

  String _range(ExamQuestion q) {
    final start = 'سورة ${_surahName(q.startSurah)}، الآية ${q.startAyah}';
    final end = 'سورة ${_surahName(q.endSurah)}، الآية ${q.endAyah}';
    return '$start إلى $end';
  }

  static const _ayahStyle = TextStyle(fontSize: 19, height: 1.8);

  List<Widget> _body(ExamQuestion q) {
    switch (q.type) {
      case ExamQuestionType.fromTo:
        return [
          const Text('اذكر من قوله تعالى:'),
          Text('﴿${q.startText}﴾', textDirection: TextDirection.rtl, style: _ayahStyle),
          const Text('إلى قوله تعالى:'),
          Text('﴿${q.endText}﴾', textDirection: TextDirection.rtl, style: _ayahStyle),
        ];
      case ExamQuestionType.wholeSurah:
        return [
          Text('اذكر سورة ${_surahLabel(q)} كاملة.', style: const TextStyle(fontSize: 18)),
        ];
      case ExamQuestionType.surahStartToAyah:
        return [
          Text('اذكر من أول سورة ${_surahLabel(q)} إلى قوله تعالى:'),
          Text('﴿${q.endText}﴾', textDirection: TextDirection.rtl, style: _ayahStyle),
        ];
      case ExamQuestionType.multipleChoice:
        return [
          const Text('اختر الإجابة الصحيحة التي تلي قوله تعالى:'),
          Text('﴿${q.startText}﴾', textDirection: TextDirection.rtl, style: _ayahStyle),
          const SizedBox(height: 6),
          for (var i = 0; i < q.options.length; i++)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 2),
              child: Text(
                '${_letters[i]}- ﴿${q.options[i]}﴾',
                textDirection: TextDirection.rtl,
                style: _ayahStyle,
              ),
            ),
          Text(
            'الإجابة: ${_letters[q.correctIndex]}',
            style: TextStyle(color: Theme.of(context).colorScheme.primary),
          ),
        ];
    }
  }

  static const _letters = ['أ', 'ب', 'ج'];

  /// Surah name from the app's own surah list, with its number: "البقرة (2)".
  String _surahName(int number) {
    final list = ref.watch(examSurahsProvider).value;
    if (list != null) {
      for (final s in list) {
        if (s.number == number) return '${s.name} ($number)';
      }
    }
    return '$number';
  }

  String _surahLabel(ExamQuestion q) {
    final list = ref.watch(examSurahsProvider).value;
    if (list == null) return 'رقم ${q.startSurah}';
    for (final s in list) {
      if (s.number == q.startSurah) return s.name;
    }
    return 'رقم ${q.startSurah}';
  }

  Widget _badge(List<PreviousQuestionMatch> matches) {
    final exactOnes = matches.where((m) => m.exact).toList();
    final first = (exactOnes.isNotEmpty ? exactOnes : matches).first;
    final text = first.exact
        ? 'اتسأل قبل كده بنفس النطاق: "${first.examTitle}" بتاريخ ${_date(first.date)}'
        : 'يتداخل مع سؤال سابق: "${first.examTitle}" بتاريخ ${_date(first.date)}';
    final more = matches.length > 1 ? ' (+${matches.length - 1})' : '';
    return Container(
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: Colors.amber.shade100,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(children: [
        const Icon(Icons.history, size: 18),
        const SizedBox(width: 6),
        Expanded(child: Text('$text$more', style: const TextStyle(fontSize: 13))),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final exam = _exam;
    return Scaffold(
      appBar: AppBar(title: const Text('معاينة الاختبار')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (_multi)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Wrap(
                alignment: WrapAlignment.center,
                spacing: 8,
                children: [
                  for (var i = 0; i < widget.models.length; i++)
                    ChoiceChip(
                      label: Text('النموذج ${i + 1}'),
                      selected: _sel == i,
                      onSelected: (_) {
                        setState(() {
                          _sel = i;
                          _previous = const {};
                        });
                        _loadPrevious();
                      },
                    ),
                ],
              ),
            ),
          Text(exam.title, textAlign: TextAlign.center, style: Theme.of(context).textTheme.headlineSmall),
          Text(exam.scopeLabel, textAlign: TextAlign.center),
          for (final n in widget.notes)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(n, textAlign: TextAlign.center, style: const TextStyle(fontSize: 12)),
            ),
          const SizedBox(height: 20),
          for (final q in exam.questions)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Text('السؤال ${q.order} - ${q.type.label}', style: const TextStyle(fontWeight: FontWeight.bold)),
                  const SizedBox(height: 8),
                  ..._body(q),
                  const SizedBox(height: 6),
                  Text(
                    q.lines > 0 ? '${_range(q)}  -  ${q.lines} سطر' : _range(q),
                    textAlign: TextAlign.end,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                  if (_previous[q.order] != null) _badge(_previous[q.order]!),
                ]),
              ),
            ),
          const SizedBox(height: 8),
          FilledButton.icon(
            onPressed: (_saved || _saving) ? null : _save,
            icon: Icon(_saved ? Icons.check : Icons.save_outlined),
            label: Text(_saved ? 'محفوظ في السجل' : (_multi ? 'حفظ كل النماذج في السجل' : 'حفظ في السجل')),
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: _exporting ? null : _export,
            icon: _exporting
                ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.ios_share),
            label: Text(_exporting ? 'جارٍ التصدير...' : (_multi ? 'تصدير كل النماذج في ملف واحد (PDF / Word)' : 'تصدير PDF / Word')),
          ),
        ],
      ),
    );
  }
}
