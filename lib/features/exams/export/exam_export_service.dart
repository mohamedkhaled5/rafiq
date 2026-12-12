import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:rafiq/features/exams/data/exam_sheet_settings.dart';
import 'package:rafiq/features/exams/domain/exam_models.dart';
import 'package:rafiq/features/exams/export/exam_docx_exporter.dart';
import 'package:rafiq/features/exams/export/exam_export_content.dart';
import 'package:rafiq/features/exams/export/exam_pdf_exporter.dart';
import 'package:rafiq/features/exams/export/mushaf_band_renderer.dart';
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
    // Teacher PDF only: every answer is drawn from the printed mushaf page the
    // reader uses, instead of one ayah per line.
    var mushafAnswers = teacher && format == ExamExportFormat.pdf;
    final renderer = mushafAnswers ? MushafBandRenderer() : null;
    if (renderer != null) {
      try {
        await renderer.open();
      } catch (error) {
        // No engine or atlas: the text answers are still better than nothing.
        debugPrint('Mushaf answer pages unavailable: $error');
        mushafAnswers = false;
      }
    }

    Future<ExamExportContent> buildContent({required bool bands}) async {
      if (models.length > 1) {
        // Several models in one file: each one gets its own title and page.
        final cache = <int, List<QuranAyah>>{};
        final answers = <Map<int, List<QuranAyah>>>[];
        for (final m in models) {
          answers.add(teacher && !bands
              ? await _loadFullAnswers(m, loadSurah, cache)
              : <int, List<QuranAyah>>{});
        }
        return ExamExportContent.fromModels(
          models,
          surahName: surahName,
          teacher: teacher,
          fullAnswers: answers,
          trimAyahs: trim,
          mushafAnswers: bands,
        );
      }
      final fullAnswers = teacher && !bands
          ? await _loadFullAnswers(exam, loadSurah)
          : <int, List<QuranAyah>>{};
      return ExamExportContent.from(
        exam,
        surahName: surahName,
        teacher: teacher,
        fullAnswers: fullAnswers,
        trimAyahs: trim,
        mushafAnswers: bands,
      );
    }

    var content = await buildContent(bands: mushafAnswers);
    final sheet = await ExamSheetSettings.load();
    Uint8List bytes;
    if (format != ExamExportFormat.pdf) {
      bytes = ExamDocxExporter().build(content, sheet);
    } else {
      Uint8List? pdf;
      if (mushafAnswers && renderer != null) {
        try {
          pdf = await ExamPdfExporter().build(
            content,
            sheet,
            bands: renderer,
            surahName: surahName,
          );
        } catch (error) {
          // A page that will not draw must not cost the teacher the whole
          // sheet: fall back to the text answers.
          debugPrint('Mushaf answer pages failed, using text answers: $error');
          mushafAnswers = false;
        }
      }
      if (pdf == null) {
        content = await buildContent(bands: false);
        pdf = await ExamPdfExporter().build(content, sheet);
      }
      bytes = pdf;
    }
    renderer?.dispose();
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
