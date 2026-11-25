import 'package:rafiq/features/exams/domain/exam_models.dart';

enum ExportStyle { title, subtitle, label, plain, ayah, option, note }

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

  /// [teacher] adds the passage reference (surah, ayahs, lines) and the right
  /// answer of multiple choice questions. The student copy has neither.
  factory ExamExportContent.from(
    ExamRecord exam, {
    required String Function(int surahNumber) surahName,
    required bool teacher,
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
        if (q.type == ExamQuestionType.multipleChoice &&
            q.correctIndex >= 0 &&
            q.correctIndex < _letters.length) {
          lines.add(ExportLine(
            'الإجابة الصحيحة: ${_letters[q.correctIndex]}',
            ExportStyle.note,
          ));
        }
      }
      blocks.add(lines);
    }
    return ExamExportContent(
      title: exam.title,
      subtitle: teacher ? '${exam.scopeLabel} - نسخة المعلم' : exam.scopeLabel,
      blocks: blocks,
    );
  }
}
