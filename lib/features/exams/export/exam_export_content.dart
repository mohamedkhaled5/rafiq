import 'package:rafiq/features/exams/domain/exam_models.dart';
import 'package:rafiq/features/quran/domain/entities/quran_entities.dart';

enum ExportStyle { title, subtitle, label, plain, ayah, option, note, modelTitle }

class ExportLine {
  const ExportLine(this.text, this.style);
  final String text;
  final ExportStyle style;
}

/// Plain content of an exam sheet, shared by the PDF and Word exporters.
/// Ayah text is copied unchanged from the questions. Nothing about the
/// history log (asked-before marks) is ever part of this content.
class ExamExportContent {
  const ExamExportContent({
    required this.title,
    required this.subtitle,
    required this.blocks,
  });

  final String title;
  final String subtitle;

  /// One block per question; blocks are never split across pages.
  final List<List<ExportLine>> blocks;

  static const _letters = ['أ', 'ب', 'ج'];

  static String _arabicDigits(int n) {
    const d = ['٠', '١', '٢', '٣', '٤', '٥', '٦', '٧', '٨', '٩'];
    return '$n'.split('').map((c) => d[int.parse(c)]).join();
  }

  /// [teacher] adds the passage reference (surah, ayahs, lines) and the right
  /// answer of multiple choice questions. The student copy has neither.
  factory ExamExportContent.from(
    ExamRecord exam, {
    required String Function(int surahNumber) surahName,
    required bool teacher,
    Map<int, List<QuranAyah>> fullAnswers = const {},
  }) {
    return ExamExportContent(
      title: exam.title,
      subtitle: teacher ? '${exam.scopeLabel} - نسخة المعلم' : exam.scopeLabel,
      blocks: _questionBlocks(exam, surahName: surahName, teacher: teacher, fullAnswers: fullAnswers),
    );
  }

  /// Several exam models in one sheet. Each model starts with its own title
  /// ("النموذج 1", "النموذج 2", ...) and question numbers restart at 1.
  /// [fullAnswers] has one map per model (same order as [exams]).
  factory ExamExportContent.fromModels(
    List<ExamRecord> exams, {
    required String Function(int surahNumber) surahName,
    required bool teacher,
    required List<Map<int, List<QuranAyah>>> fullAnswers,
  }) {
    final blocks = <List<ExportLine>>[];
    for (var m = 0; m < exams.length; m++) {
      blocks.add([ExportLine('النموذج ${m + 1}', ExportStyle.modelTitle)]);
      blocks.addAll(_questionBlocks(
        exams[m],
        surahName: surahName,
        teacher: teacher,
        fullAnswers: fullAnswers[m],
      ));
    }
    final first = exams.first;
    return ExamExportContent(
      title: first.title,
      subtitle: '${first.scopeLabel} - ${exams.length} نماذج${teacher ? ' - نسخة المعلم' : ''}',
      blocks: blocks,
    );
  }

  static List<List<ExportLine>> _questionBlocks(
    ExamRecord exam, {
    required String Function(int surahNumber) surahName,
    required bool teacher,
    required Map<int, List<QuranAyah>> fullAnswers,
  }) {
    final blocks = <List<ExportLine>>[];
    for (final q in exam.questions) {
      final lines = <ExportLine>[
        ExportLine('س${q.order}:', ExportStyle.label),
      ];
      switch (q.type) {
        case ExamQuestionType.fromTo:
          lines.addAll([
            const ExportLine('اذكر من قوله تعالى:', ExportStyle.plain),
            ExportLine('﴿${q.startText}﴾', ExportStyle.ayah),
            const ExportLine('إلى قوله تعالى:', ExportStyle.plain),
            ExportLine('﴿${q.endText}﴾', ExportStyle.ayah),
          ]);
        case ExamQuestionType.wholeSurah:
          lines.add(ExportLine(
            'اذكر سورة ${surahName(q.startSurah)} كاملة.',
            ExportStyle.plain,
          ));
        case ExamQuestionType.surahStartToAyah:
          lines.addAll([
            ExportLine(
              'اذكر من أول سورة ${surahName(q.startSurah)} إلى قوله تعالى:',
              ExportStyle.plain,
            ),
            ExportLine('﴿${q.endText}﴾', ExportStyle.ayah),
          ]);
        case ExamQuestionType.multipleChoice:
          lines.addAll([
            const ExportLine(
              'اختر الإجابة الصحيحة التي تلي قوله تعالى:',
              ExportStyle.plain,
            ),
            ExportLine('﴿${q.startText}﴾', ExportStyle.ayah),
            for (var i = 0; i < q.options.length && i < _letters.length; i++)
              ExportLine('${_letters[i]}- ﴿${q.options[i]}﴾', ExportStyle.option),
          ]);
      }
      if (teacher) {
        final ref =
            'المرجع: سورة ${surahName(q.startSurah)} الآية ${q.startAyah} إلى سورة ${surahName(q.endSurah)} الآية ${q.endAyah}'
            '${q.lines > 0 ? ' (${q.lines} سطر)' : ''}';
        lines.add(ExportLine(ref, ExportStyle.note));
        // Teacher copy: the complete answer, from the first to the last ayah of
        // the question. Ayah text is copied unchanged from the Quran data.
        final answer = fullAnswers[q.order];
        if (answer != null && answer.isNotEmpty) {
          lines.add(const ExportLine('الإجابة الكاملة:', ExportStyle.label));
          var lastSurah = -1;
          for (final a in answer) {
            if (lastSurah != -1 && a.surahNumber != lastSurah) {
              lines.add(ExportLine('سورة ${surahName(a.surahNumber)}', ExportStyle.note));
            }
            lastSurah = a.surahNumber;
            lines.add(ExportLine('${a.text} ﴿${_arabicDigits(a.numberInSurah)}﴾', ExportStyle.ayah));
          }
        }
        if (q.type == ExamQuestionType.multipleChoice &&
            q.correctIndex >= 0 &&
            q.correctIndex < _letters.length) {
          lines.add(ExportLine(
            'الإجابة الصحيحة: ${_letters[q.correctIndex]}',
            ExportStyle.note,
          ));
          if (q.correctIndex < q.options.length) {
            lines.add(ExportLine('﴿${q.options[q.correctIndex]}﴾', ExportStyle.ayah));
          }
        }
      }
      blocks.add(lines);
    }
    return blocks;
  }
}
