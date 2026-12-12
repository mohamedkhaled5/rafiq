import 'dart:io';

import 'package:path_provider/path_provider.dart';
import 'package:rafiq/features/exams/data/exam_sheet_settings.dart';
import 'package:rafiq/features/mutashabihat_export/data/mut_export_options.dart';
import 'package:rafiq/features/mutashabihat_export/domain/mut_export_content.dart';
import 'package:rafiq/features/mutashabihat_export/export/mut_export_docx.dart';
import 'package:rafiq/features/mutashabihat_export/export/mut_export_pdf.dart';
import 'package:rafiq/features/mutashabihat_export/export/mut_mushaf_ayah_renderer.dart';
import 'package:share_plus/share_plus.dart';

/// Writes the sheet into the app's temporary folder and opens the phone's share
/// sheet (save to Files, send by WhatsApp, and so on). Works offline.
class MutExportService {
  Future<List<String>> export({
    required MutExportDoc doc,
    required MutExportOptions options,
    required String baseName,
    MutMushafAyahRenderer? mushaf,
    void Function(String label, double? value)? onProgress,
  }) async {
    final sheet = await ExamSheetSettings.load();
    final dir = await getTemporaryDirectory();
    final files = <XFile>[];
    final paths = <String>[];
    try {
      if (options.format != MutExportFormat.docx) {
        onProgress?.call('بجهّز ملف الـPDF…', null);
        final bytes = await MutExportPdf().build(
          doc,
          options,
          mushaf: mushaf,
          sheet: sheet,
          onProgress: onProgress,
        );
        final file = File('${dir.path}/$baseName.pdf');
        await file.writeAsBytes(bytes, flush: true);
        files.add(XFile(file.path, mimeType: 'application/pdf'));
        paths.add(file.path);
      }
      if (options.format != MutExportFormat.pdf) {
        onProgress?.call('بكتب ملف الـWord…', null);
        final bytes = MutExportDocx().build(doc, options, sheet: sheet);
        final file = File('${dir.path}/$baseName.docx');
        await file.writeAsBytes(bytes, flush: true);
        files.add(XFile(
          file.path,
          mimeType: 'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
        ));
        paths.add(file.path);
      }
    } finally {
      mushaf?.dispose();
    }
    if (files.isEmpty) return paths;
    onProgress?.call('بفتح شاشة المشاركة…', 1);
    await SharePlus.instance.share(ShareParams(files: files));
    return paths;
  }
}
