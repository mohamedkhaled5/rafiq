import 'dart:io';

import 'package:path_provider/path_provider.dart';
import 'package:rafiq/features/exams/domain/exam_models.dart';
import 'package:rafiq/features/exams/export/exam_docx_exporter.dart';
import 'package:rafiq/features/exams/export/exam_export_content.dart';
import 'package:rafiq/features/exams/export/exam_pdf_exporter.dart';
import 'package:share_plus/share_plus.dart';

enum ExamExportFormat { pdf, docx }

/// Creates the file in the app's temporary folder and opens the phone's share
/// sheet (save to Files, send by WhatsApp, and so on). Works offline.
class ExamExportService {
  Future<void> export(
    ExamRecord exam, {
    required ExamExportFormat format,
    required bool teacher,
    required String Function(int surahNumber) surahName,
  }) async {
    final content = ExamExportContent.from(exam, surahName: surahName, teacher: teacher);
    final bytes = format == ExamExportFormat.pdf
        ? await ExamPdfExporter().build(content)
        : ExamDocxExporter().build(content);
    final ext = format == ExamExportFormat.pdf ? 'pdf' : 'docx';
    final safeTitle = exam.title.replaceAll(RegExp(r'[\\/:*?"<>|]'), '_').trim();
    final name = '${safeTitle.isEmpty ? 'exam' : safeTitle}_${teacher ? 'teacher' : 'student'}.$ext';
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
