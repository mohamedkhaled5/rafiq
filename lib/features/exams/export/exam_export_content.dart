import 'package:rafiq/features/exams/domain/exam_models.dart';
import 'package:rafiq/features/exams/export/mushaf_band_renderer.dart';
import 'package:rafiq/features/quran/domain/entities/quran_entities.dart';

enum ExportStyle { title, subtitle, label, plain, ayah, option, note, modelTitle, keyTitle, formTable, mushafAnswer }

class ExportLine {
  const ExportLine(this.text, this.style, {this.band});
  final String text;
  final ExportStyle style;

  /// Teacher copy only: the passage drawn from the printed mushaf page. When it
  /// is set the line carries no text; the exporter draws the band instead.
  final MushafAnswerRange? band;
}

/// Plain content of an exam sheet, shared by the PDF and Word exporters.
/// Ayah text is copied unchanged from the questions. Nothing about the
/// history log (asked-before marks) is ever part of this content.
class ExamExportContent {
  const ExamExportContent({
    required this.title,
    required this.subtitle,
    required this.blocks,
    this.showForm = false,
  });

  final String title;

  /// Student copy of a single exam: the name / grade / signature table under
  /// the subtitle. With several models each model gets its own table block.
  final bool showForm;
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
    bool trimAyahs = false,
    bool mushafAnswers = false,
  }) {
    final blocks = _questionBlocks(exam, surahName: surahName, teacher: teacher, fullAnswers: fullAnswers, trimAyahs: trimAyahs, mushafAnswers: mushafAnswers);
    if (teacher) blocks.addAll(_answerKey([exam], surahName, withModelNames: false));
    return ExamExportContent(
      title: exam.title,
      subtitle: teacher ? '${exam.scopeLabel} - نسخة المعلم' : exam.scopeLabel,
      blocks: blocks,
      showForm: !teacher,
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
    bool trimAyahs = false,
    bool mushafAnswers = false,
  }) {
    final blocks = <List<ExportLine>>[];
    for (var m = 0; m < exams.length; m++) {
      blocks.add([ExportLine('النموذج ${m + 1}', ExportStyle.modelTitle)]);
      if (!teacher) blocks.add([const ExportLine('', ExportStyle.formTable)]);
      blocks.addAll(_questionBlocks(
        exams[m],
        surahName: surahName,
        teacher: teacher,
        fullAnswers: fullAnswers[m],
        trimAyahs: trimAyahs,
        mushafAnswers: mushafAnswers,
      ));
    }
    if (teacher) blocks.addAll(_answerKey(exams, surahName, withModelNames: true));
    final first = exams.first;
    return ExamExportContent(
      showForm: false,
      title: first.title,
      subtitle: '${first.scopeLabel} - ${exams.length} نماذج${teacher ? ' - نسخة المعلم' : ''}',
      blocks: blocks,
    );
  }

  /// One page at the end of the teacher copy: for every question, where the
  /// answer is (surah and ayahs) and the right letter of multiple choice.
  /// Only references, no ayah text, so it fits on one page.
  static List<List<ExportLine>> _answerKey(
    List<ExamRecord> exams,
    String Function(int surahNumber) surahName, {
    required bool withModelNames,
  }) {
    final lines = <ExportLine>[];
    for (var m = 0; m < exams.length; m++) {
      if (withModelNames) {
        lines.add(ExportLine('النموذج ${m + 1}', ExportStyle.label));
      }
      for (final q in exams[m].questions) {
        final String ref;
        if (q.startSurah == q.endSurah) {
          ref = q.startAyah == q.endAyah
              ? 'سورة ${surahName(q.startSurah)} الآية ${q.startAyah}'
              : 'سورة ${surahName(q.startSurah)} الآيات ${q.startAyah} إلى ${q.endAyah}';
        } else {
          ref = 'من سورة ${surahName(q.startSurah)} الآية ${q.startAyah} إلى سورة ${surahName(q.endSurah)} الآية ${q.endAyah}';
        }
        final choice = q.type == ExamQuestionType.multipleChoice &&
                q.correctIndex >= 0 &&
                q.correctIndex < _letters.length
            ? 'الإجابة ${_letters[q.correctIndex]} - '
            : '';
        lines.add(ExportLine('س${q.order}: $choice$ref', ExportStyle.plain));
      }
    }
    return [
      [const ExportLine('مفتاح الإجابة', ExportStyle.keyTitle)],
      lines,
    ];
  }

  /// Words of an ayah as stored. A lone stop sign or mark that sits between
  /// spaces stays with the word before it, so it is never cut off alone.
  static List<String> _words(String text) {
    bool isMark(int r) =>
        (r >= 0x0610 && r <= 0x061A) ||
        (r >= 0x064B && r <= 0x065F) ||
        (r >= 0x06D6 && r <= 0x06ED) ||
        (r >= 0x08D3 && r <= 0x08FF) ||
        r == 0x0670;
    final words = <String>[];
    for (final t in text.split(RegExp(r'\s+')).where((t) => t.isNotEmpty)) {
      if (words.isNotEmpty && t.runes.every(isMark)) {
        words[words.length - 1] = '${words.last} $t';
      } else {
        words.add(t);
      }
    }
    return words;
  }

  /// First [n] words followed by "…". An ayah of [n] words or fewer is
  /// returned exactly as stored. The words themselves are never changed.
  static String firstWords(String text, int n) {
    final w = _words(text);
    if (w.length <= n) return text;
    return '${w.take(n).join(' ')} …';
  }

  /// "…" followed by the last [n] words (same rule as [firstWords]).
  static String lastWords(String text, int n) {
    final w = _words(text);
    if (w.length <= n) return text;
    return '… ${w.skip(w.length - n).join(' ')}';
  }

  static List<List<ExportLine>> _questionBlocks(
    ExamRecord exam, {
    required String Function(int surahNumber) surahName,
    required bool teacher,
    required Map<int, List<QuranAyah>> fullAnswers,
    bool trimAyahs = false,
    bool mushafAnswers = false,
  }) {
    String first3(String t) => trimAyahs ? firstWords(t, 3) : t;
    String last3(String t) => trimAyahs ? lastWords(t, 3) : t;
    final blocks = <List<ExportLine>>[];
    for (final q in exam.questions) {
      final lines = <ExportLine>[
        ExportLine('س${q.order}:', ExportStyle.label),
      ];
      switch (q.type) {
        case ExamQuestionType.fromTo:
          lines.addAll([
            const ExportLine('اذكر من قوله تعالى:', ExportStyle.plain),
            ExportLine('﴿${first3(q.startText)}﴾', ExportStyle.ayah),
            const ExportLine('إلى قوله تعالى:', ExportStyle.plain),
            ExportLine('﴿${last3(q.endText)}﴾', ExportStyle.ayah),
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
            ExportLine('﴿${last3(q.endText)}﴾', ExportStyle.ayah),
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
        if (mushafAnswers) {
          // The answer as the mushaf page prints it: one band per printed page,
          // from the first line of the first ayah to the last line of the last
          // one. The exporter draws it from the page files the reader uses.
          lines.add(const ExportLine('الإجابة الكاملة:', ExportStyle.label));
          lines.add(ExportLine(
            '',
            ExportStyle.mushafAnswer,
            band: MushafAnswerRange(
              startSurah: q.startSurah,
              startAyah: q.startAyah,
              endSurah: q.endSurah,
              endAyah: q.endAyah,
            ),
          ));
        } else if (answer != null && answer.isNotEmpty) {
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
