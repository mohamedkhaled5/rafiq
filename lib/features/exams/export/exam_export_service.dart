import 'dart:io';

import 'package:path_provider/path_provider.dart';
import 'package:rafiq/features/exams/data/exam_sheet_settings.dart';
import 'package:rafiq/features/exams/domain/exam_models.dart';
import 'package:rafiq/features/exams/export/exam_docx_exporter.dart';
import 'package:rafiq/features/exams/export/exam_export_content.dart';
import 'package:rafiq/features/exams/export/exam_pdf_exporter.dart';
import 'package:rafiq/features/quran/domain/entities/quran_entities.dart';
import 'package:share_plus/share_plus.dart';

enum ExamExportFormat { pdf, docx }

/// Creates the file in the app's temporary folder and opens the phone's share
/// sheet (save to Files, send by WhatsApp, and so on). Works offline.
class ExamExportService {
  /// For every question except multiple choice: all ayahs from the first to
  /// the last ayah of the question, from the same Quran data the exam used.
  Future<Map<int, List<QuranAyah>>> _loadFullAnswers(
    ExamRecord exam,
    Future<List<QuranAyah>> Function(int surahNumber) loadSurah, [
    Map<int, List<QuranAyah>>? sharedCache,
  ]) async {
    final cache = sharedCache ?? <int, List<QuranAyah>>{};
    Future<List<QuranAyah>> surah(int n) async => cache[n] ??= await loadSurah(n);
    final result = <int, List<QuranAyah>>{};
    for (final q in exam.questions) {
      if (q.type == ExamQuestionType.multipleChoice) continue;
      final list = <QuranAyah>[];
      for (var s = q.startSurah; s <= q.endSurah; s++) {
        for (final a in await surah(s)) {
          if (a.number >= q.startGlobalAyah && a.number <= q.endGlobalAyah) list.add(a);
        }
      }
      if (list.isEmpty) {
        throw StateError('تعذر تحميل نص الإجابة للسؤال ${q.order}. تحقق من الاتصال بالإنترنت.');
      }
      result[q.order] = list;
    }
    return result;
  }

  Future<void> export(
    ExamRecord exam, {
    required ExamExportFormat format,
    required bool teacher,
    required String Function(int surahNumber) surahName,
    required Future<List<QuranAyah>> Function(int surahNumber) loadSurah,
    List<ExamRecord> models = const [],
  }) async {
    // Student PDF only: question ayahs are shortened to 3 words.
    final trim = !teacher && format == ExamExportFormat.pdf;
    final ExamExportContent content;
    if (models.length > 1) {
      // Several models in one file: each one gets its own title and page.
      final cache = <int, List<QuranAyah>>{};
      final answers = <Map<int, List<QuranAyah>>>[];
      for (final m in models) {
        answers.add(teacher ? await _loadFullAnswers(m, loadSurah, cache) : <int, List<QuranAyah>>{});
      }
      content = ExamExportContent.fromModels(
        models,
        surahName: surahName,
        teacher: teacher,
        fullAnswers: answers,
        trimAyahs: trim,
      );
    } else {
      final fullAnswers = teacher ? await _loadFullAnswers(exam, loadSurah) : <int, List<QuranAyah>>{};
      content = ExamExportContent.from(
        exam,
        surahName: surahName,
        teacher: teacher,
        fullAnswers: fullAnswers,
        trimAyahs: trim,
      );
    }
    final sheet = await ExamSheetSettings.load();
    final bytes = format == ExamExportFormat.pdf
        ? await ExamPdfExporter().build(content, sheet)
        : ExamDocxExporter().build(content, sheet);
    final ext = format == ExamExportFormat.pdf ? 'pdf' : 'docx';
    final safeTitle = exam.title.replaceAll(RegExp(r'[\\/:*?"<>|]'), '_').trim();
    final modelsPart = models.length > 1 ? '_${models.length}models' : '';
    final name = '${safeTitle.isEmpty ? 'exam' : safeTitle}$modelsPart${teacher ? '_teacher' : '_student'}.$ext';
    final dir = await getTemporaryDirectory();
    final file = File('${dir.path}/$name');
    await file.writeAsBytes(bytes, flush: true);
    await SharePlus.instance.share(ShareParams(
      files: [
        XFile(
          file.path,
          mimeType: format == ExamExportFormat.pdf
              ? 'application/pdf'
              : 'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
        ),
      ],
    ));
  }
}
